import '../../models/body_weight_entry.dart';
import '../../models/history_entry.dart';
import 'stats_engine.dart';
import 'volume.dart';

/// XP is fully recomputed from existing history on every load — never
/// persisted to the sheet, consistent with every other derived stat in
/// this app, and trivially correct after a retroactive log edit.
///
/// With [decaySince] set, finished weeks without a workout since then cost
/// XP (see [missedWeekPenalty]); [visitDates] (all visits, Sheets-only ones
/// included) decides which weeks count as worked out. Never below 0.
int computeXp({
  required List<HistoryEntry> realEntries,
  required PrsByExercise prHistory,
  List<BodyWeightEntry> bodyWeightEntries = const [],
  List<DateTime>? visitDates,
  DateTime? decaySince,
  DateTime? now,
}) {
  final totalRealVisits = realEntries.length;
  var totalSetsLoggedAllTime = 0;
  for (final entry in realEntries) {
    for (final range in entry.metaRow.exercises) {
      totalSetsLoggedAllTime += range.setCount ?? 0;
    }
  }

  final gains =
      10 * totalRealVisits +
      2 * totalSetsLoggedAllTime +
      25 * prHistory.weightPrCount +
      15 * prHistory.volumePrCount +
      bodyWeightPrXp(bodyWeightEntries);
  if (decaySince == null) return gains;
  final penalty = missedWeekPenalty(
    visitDates ?? realEntries.map((e) => e.date).toList(),
    since: decaySince,
    now: now,
  );
  return gains - penalty < 0 ? 0 : gains - penalty;
}

/// XP lost for the Nth missed week in a row: 30, 45, then 60 each. Kept
/// well below what a single workout earns (10 + 2/set, ~40-60), so one
/// session a week always more than covers the loss.
int missedWeekCost(int consecutiveMisses) => switch (consecutiveMisses) {
  <= 1 => 30,
  2 => 45,
  _ => 60,
};

/// Total XP lost to finished Mon–Sun weeks with no visit, counted from the
/// week *after* [since]'s (the install week is free) up to, not including,
/// the current week. A workout resets the escalation.
int missedWeekPenalty(
  List<DateTime> visitDates, {
  required DateTime since,
  DateTime? now,
}) {
  final visitedMondays = visitDates.map(mondayOf).toSet();
  final currentMonday = mondayOf(now ?? DateTime.now());
  var week = _nextMonday(mondayOf(since));
  var streakOfMisses = 0;
  var total = 0;
  while (week.isBefore(currentMonday)) {
    if (visitedMondays.contains(week)) {
      streakOfMisses = 0;
    } else {
      streakOfMisses++;
      total += missedWeekCost(streakOfMisses);
    }
    week = _nextMonday(week);
  }
  return total;
}

/// XP that will be lost at the next Monday if the current week stays
/// empty — 0 if this week already has a visit, or it's the install week.
int xpAtRiskThisWeek(
  List<DateTime> visitDates, {
  required DateTime since,
  DateTime? now,
}) {
  final today = now ?? DateTime.now();
  final currentMonday = mondayOf(today);
  if (!currentMonday.isAfter(mondayOf(since))) return 0;
  final visitedMondays = visitDates.map(mondayOf).toSet();
  if (visitedMondays.contains(currentMonday)) return 0;
  // How many weeks in a row (before this one, since the install week)
  // were already missed — this week would extend that run.
  var misses = 1;
  var week = _previousMonday(currentMonday);
  while (week.isAfter(mondayOf(since)) && !visitedMondays.contains(week)) {
    misses++;
    week = _previousMonday(week);
  }
  return missedWeekCost(misses);
}

DateTime _nextMonday(DateTime monday) =>
    DateTime(monday.year, monday.month, monday.day + 7);

DateTime _previousMonday(DateTime monday) =>
    DateTime(monday.year, monday.month, monday.day - 7);

/// XP for all-time body-weight PRs: `+20` for each new all-time low or
/// high, walked chronologically. The first entry ever logged only seeds
/// the running min/max — it's a baseline, not a PR.
int bodyWeightPrXp(List<BodyWeightEntry> entries) {
  if (entries.isEmpty) return 0;
  final ascending = [...entries]..sort((a, b) => a.date.compareTo(b.date));
  var min = ascending.first.weightKg;
  var max = ascending.first.weightKg;
  var xp = 0;
  for (final entry in ascending.skip(1)) {
    if (entry.weightKg < min) {
      min = entry.weightKg;
      xp += 20;
    } else if (entry.weightKg > max) {
      max = entry.weightKg;
      xp += 20;
    }
  }
  return xp;
}

/// XP earned for one just-logged [HistoryEntry], broken into the same
/// per-visit/per-set/per-PR components [computeXp] folds into its all-time
/// total, plus two bonuses that only make sense per-workout: a streak-upkeep
/// bonus (this workout keeps an active weekly streak going) and an
/// improvement bonus (this workout's total volume beat its own recent
/// trailing average).
class WorkoutXpBreakdown {
  const WorkoutXpBreakdown({
    required this.base,
    required this.prBonus,
    required this.streakBonus,
    required this.improvementBonus,
  });

  /// `10` for logging a visit at all, `+2` per set.
  final int base;

  /// `25` per new weight PR set this workout, `15` per new volume PR.
  final int prBonus;

  /// Extra XP for keeping an at-least-2-week streak alive.
  final int streakBonus;

  /// Extra XP for beating this exercise set's recent trailing-average volume.
  final int improvementBonus;

  int get total => base + prBonus + streakBonus + improvementBonus;
}

bool _isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

double? _totalVolume(HistoryEntry entry) {
  double? total;
  for (final range in entry.metaRow.exercises) {
    final volume = instanceVolume(range);
    if (volume == null) continue;
    total = (total ?? 0) + volume;
  }
  return total;
}

/// Computes [visit]'s XP breakdown. [realEntries] must include [visit]
/// itself, and [prHistory] must be `prsByExercise(realEntries)` — same
/// inputs the caller already has on hand for [computeXp]. [allVisitDates],
/// if provided, is used for the streak bonus in place of [realEntries]'
/// dates, so Sheets-only-logged workouts also keep a streak alive.
WorkoutXpBreakdown computeWorkoutXp({
  required HistoryEntry visit,
  required List<HistoryEntry> realEntries,
  required PrsByExercise prHistory,
  List<DateTime>? allVisitDates,
}) {
  final ranges = visit.metaRow.exercises;
  var setCount = 0;
  for (final range in ranges) {
    setCount += range.setCount ?? 0;
  }
  final base = 10 + 2 * setCount;

  final weightPrs = prHistory.maxWeightDate.values
      .where((date) => _isSameDay(date, visit.date))
      .length;
  final volumePrs = prHistory.maxVolumeDate.values
      .where((date) => _isSameDay(date, visit.date))
      .length;
  final prBonus = 25 * weightPrs + 15 * volumePrs;

  final visitDates = allVisitDates ?? realEntries.map((e) => e.date).toList();
  final streakWeeks = currentStreakWeeks(visitDates);
  final streakBonus = streakWeeks >= 2 ? 10 * streakWeeks.clamp(0, 8) : 0;

  final priorVisits = realEntries.where((e) => e.date.isBefore(visit.date)).toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  var improvementBonus = 0;
  final thisVolume = _totalVolume(visit);
  if (thisVolume != null && priorVisits.isNotEmpty) {
    final window = priorVisits.length > 3
        ? priorVisits.sublist(priorVisits.length - 3)
        : priorVisits;
    final baselineVolumes = window.map(_totalVolume).whereType<double>().toList();
    if (baselineVolumes.isNotEmpty) {
      final baseline =
          baselineVolumes.reduce((a, b) => a + b) / baselineVolumes.length;
      if (baseline > 0 && thisVolume > baseline * 1.02) {
        final pctOver = ((thisVolume - baseline) / baseline * 100).clamp(0, 50);
        improvementBonus = 10 + pctOver.round();
      }
    }
  }

  return WorkoutXpBreakdown(
    base: base,
    prBonus: prBonus,
    streakBonus: streakBonus,
    improvementBonus: improvementBonus,
  );
}

class XpTier {
  const XpTier(this.name, this.icon, this.minXp, this.maxXp);
  final String name;

  /// Emoji badge, shared by the Stats tab and the home-screen widget.
  final String icon;
  final int minXp;

  /// Exclusive upper bound, or null for the top (unbounded) tier.
  final int? maxXp;
}

/// Starting-point thresholds — not final; sanity-check against this user's
/// real visit/set counts once computed, and rescale if Gold would be
/// reached in weeks rather than roughly a year of active use.
const List<XpTier> kXpTiers = [
  XpTier('Wood', '🪵', 0, 150),
  XpTier('Stone', '🪨', 150, 350),
  XpTier('Copper', '🟤', 350, 600),
  XpTier('Bronze', '🥉', 600, 1000),
  XpTier('Iron', '⛓️', 1000, 1500),
  XpTier('Silver', '🥈', 1500, 2200),
  XpTier('Gold', '🥇', 2200, 3000),
  XpTier('Platinum', '💠', 3000, 4000),
  XpTier('Emerald', '💚', 4000, 5200),
  XpTier('Sapphire', '🔷', 5200, 6600),
  XpTier('Ruby', '🔴', 6600, 8200),
  XpTier('Diamond', '💎', 8200, 10000),
  XpTier('Master', '🎖️', 10000, 12500),
  XpTier('Grandmaster', '🏅', 12500, 15500),
  XpTier('Champion', '⚔️', 15500, 19000),
  XpTier('Legend', '👑', 19000, 23000),
  XpTier('Mythic', '🐉', 23000, 28000),
  XpTier('Titan', '⚡', 28000, 34000),
  XpTier('Olympian', '🔱', 34000, 42000),
  XpTier('Immortal', '♾️', 42000, null),
];

/// The tier right above [tier], or null for the top tier.
XpTier? nextTierAfter(XpTier tier) {
  final i = kXpTiers.indexOf(tier);
  return i >= 0 && i < kXpTiers.length - 1 ? kXpTiers[i + 1] : null;
}

XpTier xpTierFor(int xp) {
  for (final tier in kXpTiers) {
    if (xp >= tier.minXp && (tier.maxXp == null || xp < tier.maxXp!)) {
      return tier;
    }
  }
  return kXpTiers.last;
}

/// Progress (0.0-1.0) through the current tier, for the barbell bar.
double xpTierProgress(int xp) {
  final tier = xpTierFor(xp);
  if (tier.maxXp == null) return 1.0;
  final span = tier.maxXp! - tier.minXp;
  if (span <= 0) return 1.0;
  return ((xp - tier.minXp) / span).clamp(0.0, 1.0);
}
