import '../../models/body_weight_entry.dart';
import '../../models/history_entry.dart';
import 'stats_engine.dart';
import 'volume.dart';

/// XP is fully recomputed from existing history on every load — never
/// persisted to the sheet, consistent with every other derived stat in
/// this app, and trivially correct after a retroactive log edit.
///
/// Always earned: +10 per visit, +2 per set, PR bonuses, body-weight PRs.
///
/// With [decaySince] set (the v5.0.0 install date), these also count — but
/// only from then on, never retroactively:
/// * weekly results ([weeklyXp]): keeping the streak and hitting your usual
///   number of workouts earn XP; a missed week or a short week costs XP;
/// * exercise trends ([exerciseTrendXp]): beating an exercise's recent
///   average earns XP, falling clearly below it costs XP.
/// Gains are always easier to get than losses, and the total never drops
/// below 0. [visitDates] (all visits, Sheets-only ones included) decides
/// which weeks count as worked out.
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

  final base =
      10 * totalRealVisits +
      2 * totalSetsLoggedAllTime +
      25 * prHistory.weightPrCount +
      15 * prHistory.volumePrCount +
      bodyWeightPrXp(bodyWeightEntries);
  if (decaySince == null) return base;
  final total =
      base +
      weeklyXp(
        visitDates ?? realEntries.map((e) => e.date).toList(),
        since: decaySince,
        now: now,
      ) +
      exerciseTrendXp(realEntries, since: decaySince);
  return total < 0 ? 0 : total;
}

/// +20 for a finished week with at least your usual number of workouts.
const int kUsualWeekBonus = 20;

/// +10 for a finished week that keeps the weekly streak alive (it and the
/// week before both had a workout).
const int kStreakKeptBonus = 10;

/// XP lost for the Nth missed week in a row: 30, 45, then 60 each. Kept
/// well below what a single workout earns (10 + 2/set, ~40-60), so one
/// session a week always more than covers the loss.
int missedWeekCost(int consecutiveMisses) => switch (consecutiveMisses) {
  <= 1 => 30,
  2 => 45,
  _ => 60,
};

/// XP lost for a week that had workouts, but [missing] fewer than usual:
/// 10 per missing workout, capped at 20 — always less than a missed week.
int shortWeekCost(int missing) =>
    missing <= 0 ? 0 : (10 * missing).clamp(0, 20);

Map<DateTime, int> _countsByWeek(List<DateTime> visitDates) {
  final counts = <DateTime, int>{};
  for (final d in visitDates) {
    final m = weekStartOf(d);
    counts[m] = (counts[m] ?? 0) + 1;
  }
  return counts;
}

/// How many workouts a week you "usually" do before [monday]: the rounded
/// average over up to the 8 previous weeks (never earlier than your first
/// logged week), clamped to 1..7. 1 with no earlier history.
int usualWorkoutsPerWeek(List<DateTime> visitDates, DateTime monday) =>
    _usualFor(_countsByWeek(visitDates), weekStartOf(monday));

int _usualFor(Map<DateTime, int> counts, DateTime monday) {
  if (counts.isEmpty) return 1;
  final firstWeek = counts.keys.reduce((a, b) => a.isBefore(b) ? a : b);
  var weeks = 0;
  var total = 0;
  var week = _previousWeek(monday);
  while (weeks < 8 && !week.isBefore(firstWeek)) {
    weeks++;
    total += counts[week] ?? 0;
    week = _previousWeek(week);
  }
  if (weeks == 0) return 1;
  return (total / weeks).round().clamp(1, 7);
}

/// Net XP from every finished Sun–Sat week after [since]'s week (the
/// install week is free), up to — not including — the current week:
/// * no workout: −30 / −45 / −60 for consecutive misses ([missedWeekCost]);
/// * fewer than usual: −10 per missing workout, max −20 ([shortWeekCost]);
/// * usual amount or more: +20 ([kUsualWeekBonus]);
/// * streak kept (this week and the previous one both trained): +10.
int weeklyXp(
  List<DateTime> visitDates, {
  required DateTime since,
  DateTime? now,
}) {
  final counts = _countsByWeek(visitDates);
  final currentWeek = weekStartOf(now ?? DateTime.now());
  var week = _nextWeek(weekStartOf(since));
  var misses = 0;
  var total = 0;
  while (week.isBefore(currentWeek)) {
    final count = counts[week] ?? 0;
    if (count == 0) {
      misses++;
      total -= missedWeekCost(misses);
    } else {
      misses = 0;
      final usual = _usualFor(counts, week);
      total += count >= usual
          ? kUsualWeekBonus
          : -shortWeekCost(usual - count);
      if ((counts[_previousWeek(week)] ?? 0) > 0) total += kStreakKeptBonus;
    }
    week = _nextWeek(week);
  }
  return total;
}

/// Where the current (unfinished) week stands.
class WeekStatus {
  const WeekStatus({
    required this.count,
    required this.usual,
    required this.atRisk,
    this.isFreeWeek = false,
  });

  /// The install week: nothing is gained or lost for it.
  final bool isFreeWeek;

  /// Workouts logged so far this week.
  final int count;

  /// Your usual number per week ([usualWorkoutsPerWeek]).
  final int usual;

  /// XP lost next Sunday if nothing more is logged (0 if safe, and
  /// always 0 during the install week).
  final int atRisk;
}

WeekStatus currentWeekStatus(
  List<DateTime> visitDates, {
  required DateTime since,
  DateTime? now,
}) {
  final counts = _countsByWeek(visitDates);
  final currentWeek = weekStartOf(now ?? DateTime.now());
  final count = counts[currentWeek] ?? 0;
  final usual = _usualFor(counts, currentWeek);
  if (!currentWeek.isAfter(weekStartOf(since))) {
    return WeekStatus(
      count: count,
      usual: usual,
      atRisk: 0,
      isFreeWeek: true,
    );
  }
  if (count > 0) {
    return WeekStatus(
      count: count,
      usual: usual,
      atRisk: shortWeekCost(usual - count),
    );
  }
  // This week would extend any run of already-missed weeks.
  var misses = 1;
  var week = _previousWeek(currentWeek);
  while (week.isAfter(weekStartOf(since)) && (counts[week] ?? 0) == 0) {
    misses++;
    week = _previousWeek(week);
  }
  return WeekStatus(count: 0, usual: usual, atRisk: missedWeekCost(misses));
}

/// +8 when an exercise beats its recent average volume by more than 2%.
const int kImprovedExerciseXp = 8;

/// −5 when an exercise falls more than 10% below its recent average.
const int kRegressedExerciseXp = -5;

/// Net XP from exercise trends on real visits from [since] on: each logged
/// exercise (with exact per-set weights and reps) is compared to the
/// average volume of its previous (up to) 3 sessions. Improving is easier
/// and worth more (+8 past +2%) than regressing (−5 past −10%), so normal
/// day-to-day variation never costs anything. Earlier sessions still count
/// as the baseline.
int exerciseTrendXp(List<HistoryEntry> realEntries, {required DateTime since}) {
  final sinceDay = DateTime(since.year, since.month, since.day);
  final ascending = [...realEntries]..sort((a, b) => a.date.compareTo(b.date));
  final history = <String, List<double>>{};
  var total = 0;
  for (final entry in ascending) {
    for (final range in entry.metaRow.exercises) {
      final result = instanceVolumeDetailed(range);
      if (result == null || result.method != VolumeMethod.exact) continue;
      if (result.volume <= 0) continue;
      final key = range.exerciseName.trim().toLowerCase();
      final previous = history.putIfAbsent(key, () => []);
      if (previous.isNotEmpty && !entry.date.isBefore(sinceDay)) {
        final window = previous.length > 3
            ? previous.sublist(previous.length - 3)
            : previous;
        final avg = window.reduce((a, b) => a + b) / window.length;
        if (result.volume > avg * 1.02) {
          total += kImprovedExerciseXp;
        } else if (result.volume < avg * 0.90) {
          total += kRegressedExerciseXp;
        }
      }
      previous.add(result.volume);
    }
  }
  return total;
}

DateTime _nextWeek(DateTime monday) =>
    DateTime(monday.year, monday.month, monday.day + 7);

DateTime _previousWeek(DateTime monday) =>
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
  XpTier('Immortal', '♾️', 42000, 52000),
  XpTier('Celestial', '🌟', 52000, 64000),
  XpTier('Ascendant', '🌌', 64000, 78000),
  XpTier('Eternal', '☄️', 78000, 94000),
  XpTier('Apex', '🏔️', 94000, 112000),
  XpTier('Transcendent', '🪐', 112000, 135000),
  XpTier('Godlike', '🌠', 135000, 160000),
  XpTier('Omnipotent', '🔆', 160000, null),
];

/// Division inside the current league: 3 (just arrived), 2, then 1 (about to
/// move up), each a third of the league's XP range — like "Gold III" up to
/// "Gold I". Null in the top league, which has no range.
int? tierDivision(int xp) {
  final tier = xpTierFor(xp);
  if (tier.maxXp == null) return null;
  final p = xpTierProgress(xp);
  if (p < 1 / 3) return 3;
  if (p < 2 / 3) return 2;
  return 1;
}

/// "Gold II" for [xp]; just "Omnipotent" in the top league.
String leagueLabel(int xp) {
  final division = tierDivision(xp);
  final name = xpTierFor(xp).name;
  return switch (division) {
    3 => '$name III',
    2 => '$name II',
    1 => '$name I',
    _ => name,
  };
}

/// XP still needed to reach the next division (or league), or null in the
/// top league.
int? xpToNextDivision(int xp) {
  final tier = xpTierFor(xp);
  final max = tier.maxXp;
  if (max == null) return null;
  final third = (max - tier.minXp) / 3;
  for (var i = 1; i <= 3; i++) {
    final edge = (tier.minXp + third * i).ceil();
    if (xp < edge) return edge - xp;
  }
  return max - xp;
}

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
