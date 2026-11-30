import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/analysis/stats_engine.dart';
import '../services/analysis/xp_engine.dart';
import 'analysis_providers.dart';
import 'local_history_providers.dart';
import 'settings_providers.dart';
import 'sheet_data_providers.dart';

/// Current XP plus what this week puts at stake — the one place XP is
/// computed, so the Stats tab, the widget and league notifications always
/// agree.
class XpState {
  const XpState({required this.xp, required this.atRiskThisWeek});

  final int xp;

  /// XP lost at next Monday if this week stays workout-free (0 if safe).
  final int atRiskThisWeek;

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
  if (visits == null) return null;
  final bodyWeightEntries = ref.watch(bodyWeightEntriesProvider);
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
    atRiskThisWeek: xpAtRiskThisWeek(visitDates, since: since),
  );
});
