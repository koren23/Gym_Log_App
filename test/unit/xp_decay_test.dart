import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/models/history_entry.dart';
import 'package:gym_tracker/models/year_sheet_data.dart';
import 'package:gym_tracker/services/analysis/stats_engine.dart';
import 'package:gym_tracker/services/analysis/xp_engine.dart';

/// A real visit with one exercise: 3 sets of 10 reps at [weight] kg
/// (volume = 30 × weight).
HistoryEntry _bench(DateTime date, double weight) {
  final range = LoggedExerciseRepRange(
    exerciseName: 'Bench Press',
    repRangeLow: 8,
    repRangeHigh: 12,
    actualReps: const [10, 10, 10],
    actualWeights: [weight, weight, weight],
  );
  return HistoryEntry(
    date: date,
    isoWeek: 1,
    isoYear: date.year,
    exerciseNames: const ['Bench Press'],
    muscleGroups: const [],
    metaRow: MetaRow(
      rowIndex: 1,
      visitId: 'v-${date.toIso8601String()}',
      date: date,
      isoWeek: 1,
      isoYear: date.year,
      muscleGroups: const [],
      exercises: [range],
      sourceTab: '${date.year}',
    ),
  );
}

void main() {
  // Installed Wed Jan 7, 2026 (week of Mon Jan 5 — free). "Now" is Wed
  // Feb 4, so the finished weeks that count are Jan 12, Jan 19 and Jan 26.
  final since = DateTime(2026, 1, 7);
  final now = DateTime(2026, 2, 4);

  group('weeklyXp', () {
    test('consecutive missed weeks escalate −30, −45, −60', () {
      expect(weeklyXp(const [], since: since, now: now), -135);
    });

    test('a workout resets the missed-week escalation', () {
      // Jan 12 missed (−30), Jan 19 trained (usual 1: +20, no streak),
      // Jan 26 missed (−30 again, not −45).
      expect(weeklyXp([DateTime(2026, 1, 20)], since: since, now: now), -40);
    });

    test('usual amount earns +20 and keeping the streak +10', () {
      // One workout every week, usual = 1. Jan 12: +20 +10 (install week
      // trained). Jan 19 and Jan 26: +20 +10 each.
      final dates = [
        DateTime(2026, 1, 6),
        DateTime(2026, 1, 13),
        DateTime(2026, 1, 20),
        DateTime(2026, 1, 27),
      ];
      expect(weeklyXp(dates, since: since, now: now), 90);
    });

    test('fewer workouts than usual costs 10 each, max 20', () {
      // 3 a week Dec 8 – Jan 4, then an empty install week: usual before
      // Jan 12 is 12 / 5 weeks = 2.4 → 2. Just 1 in the Jan 12 week.
      final dates = <DateTime>[
        for (var w = 0; w < 4; w++)
          for (var d = 0; d < 3; d++) DateTime(2025, 12, 8 + 7 * w + d),
        DateTime(2026, 1, 13),
      ];
      expect(usualWorkoutsPerWeek(dates, DateTime(2026, 1, 12)), 2);
      // Jan 12 week: short by 1 → −10; the Jan 5 week had none, so no
      // streak +10. Only that week is finished (now = Jan 21).
      expect(weeklyXp(dates, since: since, now: DateTime(2026, 1, 21)), -10);
      expect(shortWeekCost(1), 10);
      expect(shortWeekCost(5), 20);
    });

    test('the install week and the current week never count', () {
      expect(weeklyXp(const [], since: since, now: DateTime(2026, 1, 11)), 0);
      expect(weeklyXp(const [], since: since, now: DateTime(2026, 1, 21)), -30);
    });

    test('gains always outweigh the matching losses', () {
      // A typical single workout (10 + 2/set, ~15 sets) beats the first
      // missed week, and a short week always costs less than a missed one.
      expect(10 + 2 * 15, greaterThan(missedWeekCost(1)));
      expect(kImprovedExerciseXp, greaterThan(-kRegressedExerciseXp));
      expect(shortWeekCost(99), lessThan(missedWeekCost(1)));
    });
  });

  group('currentWeekStatus', () {
    test('safe once this week reaches your usual', () {
      final s = currentWeekStatus(
        [DateTime(2026, 2, 3)],
        since: since,
        now: now,
      );
      expect(s.count, 1);
      expect(s.atRisk, 0);
    });

    test('free during the install week', () {
      final s = currentWeekStatus(
        const [],
        since: since,
        now: DateTime(2026, 1, 9),
      );
      expect(s.isFreeWeek, isTrue);
      expect(s.atRisk, 0);
    });

    test('an empty week extends an ongoing run of misses', () {
      // Jan 26 week missed, Jan 19 trained → this week is miss #2.
      final s = currentWeekStatus(
        [DateTime(2026, 1, 20)],
        since: since,
        now: now,
      );
      expect(s.atRisk, 45);
    });
  });

  group('exerciseTrendXp', () {
    test('beating the recent average earns +8', () {
      final entries = [
        _bench(DateTime(2026, 1, 1), 60),
        _bench(DateTime(2026, 1, 13), 62.5),
      ];
      expect(exerciseTrendXp(entries, since: since), kImprovedExerciseXp);
    });

    test('falling more than 10% below it costs 5', () {
      final entries = [
        _bench(DateTime(2026, 1, 1), 60),
        _bench(DateTime(2026, 1, 13), 50),
      ];
      expect(exerciseTrendXp(entries, since: since), kRegressedExerciseXp);
    });

    test('a small dip costs nothing', () {
      final entries = [
        _bench(DateTime(2026, 1, 1), 60),
        _bench(DateTime(2026, 1, 13), 57.5),
      ];
      expect(exerciseTrendXp(entries, since: since), 0);
    });

    test('sessions before the install date are only a baseline', () {
      final entries = [
        _bench(DateTime(2025, 12, 1), 40),
        _bench(DateTime(2025, 12, 8), 60),
      ];
      expect(exerciseTrendXp(entries, since: since), 0);
    });
  });

  group('computeXp with decay', () {
    test('is unchanged without decaySince', () {
      final entries = [_bench(DateTime(2026, 1, 13), 60)];
      // 10 per visit + 2 × 3 sets + PRs, nothing weekly or trend-based.
      expect(
        computeXp(
          realEntries: entries,
          prHistory: prsByExercise(entries),
          now: now,
        ),
        computeXp(
          realEntries: entries,
          prHistory: prsByExercise(entries),
          visitDates: const [],
          now: now,
        ),
      );
    });

    test('never goes below 0', () {
      expect(
        computeXp(
          realEntries: const [],
          prHistory: prsByExercise(const []),
          visitDates: const [],
          decaySince: since,
          now: now,
        ),
        0,
      );
    });
  });
}
