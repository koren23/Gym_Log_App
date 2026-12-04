import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/analysis/stats_engine.dart';
import '../services/analysis/xp_engine.dart';
import 'analysis_providers.dart';
import 'local_history_providers.dart';
import 'settings_providers.dart';

/// Current XP plus where this week stands — the one place XP is computed,
/// so the Stats tab, the widget and league notifications always agree.
class XpState {
  const XpState({required this.xp, required this.week});

  final int xp;

  /// This (unfinished) week: workouts so far, your usual, XP at stake.
  final WeekStatus week;

  /// XP lost at next Monday if nothing more is logged this week (0 = safe).
  int get atRiskThisWeek => week.atRisk;

  XpTier get tier => xpTierFor(xp);

  /// The league a loss of [atRiskThisWeek] would drop to, or null if it
  /// wouldn't change leagues.
  XpTier? get demotionAtRisk {
    if (atRiskThisWeek == 0) return null;
    final after = xpTierFor((xp - atRiskThisWeek).clamp(0, xp));
    return after.name == tier.name ? null : after;
  }
}

final xpProvider = Provider<XpState?>((ref) {
  final visits = ref.watch(localVisitsProvider).value;
  // Never publish a partial total: XP computed before the body-weight log
  // loads is too low, which read as a demotion and then a promotion (with
  // notifications) on every app open.
  final bodyWeightEntries = ref.watch(localBodyWeightProvider).value;
  if (visits == null || bodyWeightEntries == null) return null;
  final since = ref.watch(appSettingsServiceProvider).xpDecaySince;
  final entries = buildHistoryEntries(visits);
  final realEntries = entries.where((e) => !e.isSynthetic).toList();
  final visitDates = entries.map((e) => e.date).toList();
  return XpState(
    xp: computeXp(
      realEntries: realEntries,
      prHistory: prsByExercise(realEntries),
      bodyWeightEntries: bodyWeightEntries,
      visitDates: visitDates,
      decaySince: since,
    ),
    week: currentWeekStatus(visitDates, since: since),
  );
});
