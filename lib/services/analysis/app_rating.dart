import '../../core/constants/muscle_groups.dart';
import '../../models/history_entry.dart';
import '../../models/planned_exercise.dart';
import '../../models/rating_relevance.dart';
import '../../models/year_sheet_data.dart';
import 'stats_engine.dart';
import 'volume.dart';

/// The app's own rating of a workout, from how it went on paper rather than
/// how it felt: improvement, plan goals, personal records and doing your
/// usual amount. Worked out on the spot from the saved workout (never
/// stored), so editing the workout changes it.
class AppRating {
  const AppRating({
    required this.stars,
    required this.score,
    required this.reasons,
    this.notCountedInTrends = false,
  });

  /// Not enough history yet to judge (a first workout with nothing to
  /// compare against and no plan).
  const AppRating.unavailable()
    : stars = null,
      score = null,
      reasons = const [],
      notCountedInTrends = false;

  /// 1 to 5, in half-star steps; null when [isAvailable] is false.
  final double? stars;

  /// 0 to 100 before it was turned into stars.
  final int? score;

  /// Short phrases behind the rating, most important first.
  final List<String> reasons;

  /// The workout was marked "not 100%", so it won't count toward trends.
  final bool notCountedInTrends;

  bool get isAvailable => stars != null;

  /// One line for under the stars, e.g. "3 exercises improved, 1 new PR".
  String get reasonLine {
    if (!isAvailable) return 'Needs a few more sessions to compare against.';
    final text = reasons.isEmpty ? 'Steady session' : reasons.join(', ');
    final capitalised = '${text[0].toUpperCase()}${text.substring(1)}';
    return notCountedInTrends
        ? "$capitalised · won't count toward trends"
        : capitalised;
  }
}

/// Rounds to the nearest half step.
double roundToHalf(double value) => (value * 2).round() / 2;

/// The overall rating: the plain average of yours and the app's, in half
/// stars. Without an app rating it is just yours.
double overallRating(double mine, AppRating app) {
  final appStars = app.stars;
  if (appStars == null) return mine;
  return roundToHalf((mine + appStars) / 2);
}

const double _wImprovement = 40;
const double _wPlan = 25;
const double _wRecords = 15;
const double _wUsual = 20;

int _setsDone(LoggedExerciseRepRange range) {
  if (range.actualReps.isNotEmpty) return range.actualReps.length;
  if (range.actualWeights.isNotEmpty) return range.actualWeights.length;
  return range.setCount ?? 0;
}

String _key(String name) => name.trim().toLowerCase();

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Rates [visit]. [realEntries] is every real logged workout (including
/// [visit] itself), [prHistory] is `prsByExercise(realEntries)`. [plan] is
/// the plan followed for this workout, empty if none; [groupOf] lets a
/// swapped exercise count for its planned slot (see [matchPlanSlots]).
AppRating computeAppRating({
  required HistoryEntry visit,
  required List<HistoryEntry> realEntries,
  required PrsByExercise prHistory,
  List<PlannedExercise> plan = const [],
  MuscleGroup? Function(String name)? groupOf,
}) {
  final ranges = visit.metaRow.exercises;
  final earlier = [
    for (final e in realEntries)
      if (e.metaRow.visitId != visit.metaRow.visitId &&
          e.date.isBefore(visit.date))
        e,
  ]..sort((a, b) => a.date.compareTo(b.date));

  final reasons = <String>[];
  final parts = <(double weight, double score)>[];

  // --- Improvement: each exercise's volume against its last three sessions.
  var improved = 0;
  var slipped = 0;
  var steady = 0;
  for (final range in ranges) {
    final now = instanceVolumeDetailed(range);
    if (now == null || now.method != VolumeMethod.exact || now.volume <= 0) {
      continue;
    }
    final previous = <double>[];
    for (final e in earlier) {
      for (final r in e.metaRow.exercises) {
        if (_key(r.exerciseName) != _key(range.exerciseName)) continue;
        final v = instanceVolumeDetailed(r);
        if (v != null && v.method == VolumeMethod.exact && v.volume > 0) {
          previous.add(v.volume);
        }
      }
    }
    if (previous.isEmpty) continue;
    final window = previous.length > 3
        ? previous.sublist(previous.length - 3)
        : previous;
    final avg = window.reduce((a, b) => a + b) / window.length;
    if (now.volume > avg * 1.02) {
      improved++;
    } else if (now.volume < avg * 0.90) {
      slipped++;
    } else {
      steady++;
    }
  }
  final compared = improved + slipped + steady;
  if (compared > 0) {
    parts.add((
      _wImprovement,
      (improved * 100 + steady * 60 + slipped * 20) / compared,
    ));
    if (improved > 0) {
      reasons.add('$improved exercise${improved == 1 ? '' : 's'} improved');
    }
    if (slipped > 0) reasons.add('$slipped slipped');
  }

  // --- Plan goals: planned sets done, reps in range, target weight reached.
  if (plan.isNotEmpty) {
    final doneNames = [for (final r in ranges) r.exerciseName];
    final filled = matchPlanSlots(plan, doneNames, groupOf: groupOf);
    var plannedSets = 0;
    var doneSets = 0;
    var total = 0.0;
    for (final slot in plan) {
      plannedSets += slot.sets;
      final doneName = filled[slot];
      if (doneName == null) continue; // skipped slot scores 0
      final range = ranges.firstWhere((r) => r.exerciseName == doneName);
      final sets = _setsDone(range);
      doneSets += sets < slot.sets ? sets : slot.sets;
      final setsRatio = sets >= slot.sets ? 1.0 : sets / slot.sets;
      final components = <double>[setsRatio];
      if (range.actualReps.isNotEmpty) {
        final hit = range.actualReps.where((r) => r >= slot.repLow).length;
        components.add(hit / range.actualReps.length);
      }
      if (slot.weight != null && range.actualWeights.isNotEmpty) {
        final hit = range.actualWeights
            .where((w) => w >= slot.weight! - 0.001)
            .length;
        components.add(hit / range.actualWeights.length);
      }
      total += components.reduce((a, b) => a + b) / components.length;
    }
    parts.add((_wPlan, total / plan.length * 100));
    reasons.add(
      doneSets >= plannedSets
          ? 'all planned sets done'
          : '$doneSets of $plannedSets planned sets done',
    );
  }

  // --- Usual amount: sets against the same workout day's recent average.
  final dayId = visit.metaRow.workoutDayId;
  if (dayId != null) {
    final sameDay = [
      for (final e in earlier)
        if (e.metaRow.workoutDayId == dayId) e,
    ];
    if (sameDay.isNotEmpty) {
      final recent = sameDay.length > 4
          ? sameDay.sublist(sameDay.length - 4)
          : sameDay;
      var sum = 0;
      for (final e in recent) {
        for (final r in e.metaRow.exercises) {
          sum += _setsDone(r);
        }
      }
      final avgSets = sum / recent.length;
      if (avgSets > 0) {
        var mine = 0;
        for (final r in ranges) {
          mine += _setsDone(r);
        }
        final ratio = mine / avgSets;
        parts.add((_wUsual, (ratio >= 1 ? 1.0 : ratio) * 100));
        reasons.add(
          ratio >= 1.1
              ? 'more than your usual'
              : ratio >= 0.9
              ? 'about your usual amount'
              : 'less than your usual',
        );
      }
    }
  }

  // Nothing to compare against and no plan: don't pretend to judge.
  if (parts.isEmpty) return const AppRating.unavailable();

  // --- New personal records set in this workout.
  final prNames = <String>{
    for (final e in prHistory.maxWeightDate.entries)
      if (_sameDay(e.value, visit.date)) e.key,
    for (final e in prHistory.maxVolumeDate.entries)
      if (_sameDay(e.value, visit.date)) e.key,
  };
  final prs = prNames.length;
  parts.add((
    _wRecords,
    switch (prs) {
      0 => 40.0,
      1 => 70.0,
      2 => 85.0,
      _ => 100.0,
    },
  ));
  if (prs > 0) reasons.add('$prs new PR${prs == 1 ? '' : 's'}');

  final weightSum = parts.fold<double>(0, (s, p) => s + p.$1);
  final score =
      parts.fold<double>(0, (s, p) => s + p.$1 * p.$2) / weightSum;
  final stars = roundToHalf(1 + 4 * score / 100).clamp(1.0, 5.0);
  return AppRating(
    stars: stars,
    score: score.round(),
    reasons: reasons,
    notCountedInTrends:
        visit.metaRow.ratingRelevance == RatingRelevance.unrelated,
  );
}
