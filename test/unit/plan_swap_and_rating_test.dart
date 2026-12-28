import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/constants/muscle_groups.dart';
import 'package:gym_tracker/models/history_entry.dart';
import 'package:gym_tracker/models/planned_exercise.dart';
import 'package:gym_tracker/models/year_sheet_data.dart';
import 'package:gym_tracker/services/analysis/app_rating.dart';
import 'package:gym_tracker/services/analysis/stats_engine.dart';

void main() {
  const a = PlannedExercise(name: 'A');
  const b = PlannedExercise(name: 'B');
  const c = PlannedExercise(name: 'C');
  const d = PlannedExercise(name: 'D');
  const deadlift = PlannedExercise(name: 'Deadlift');
  const pulldown = PlannedExercise(name: 'Lat Pulldown');

  MuscleGroup? groups(String n) => switch (n) {
    'Deadlift' => MuscleGroup.lowerBack,
    'Lat Pulldown' || 'Lat Pulldown Machine' => MuscleGroup.lats,
    _ => null,
  };

  group('plan swaps', () {
    test('a and c done suggests b, then d', () {
      final plan = [a, b, c, d];
      expect(nextPlannedExercise(plan, ['A', 'C']), b);
      expect(nextPlannedExercise(plan, ['A', 'C', 'B']), d);
      expect(nextPlannedExercise(plan, ['A', 'B', 'C', 'D']), isNull);
    });

    test('a swap for the same muscle fills the planned slot', () {
      final plan = [deadlift, pulldown, c];
      final next = nextPlannedExercise(
        plan,
        ['Deadlift', 'Lat Pulldown Machine'],
        groupOf: groups,
      );
      expect(next, c);
    });

    test('without a muscle lookup only exact names count', () {
      final plan = [deadlift, pulldown];
      expect(
        nextPlannedExercise(plan, ['Deadlift', 'Lat Pulldown Machine']),
        pulldown,
      );
    });

    test('an exercise outside the plan fills nothing', () {
      final plan = [deadlift, pulldown];
      expect(
        nextPlannedExercise(plan, ['Mystery'], groupOf: groups),
        deadlift,
      );
    });
  });

  group('overall rating', () {
    test('is the average, in half stars', () {
      const app = AppRating(stars: 3.0, score: 50, reasons: []);
      expect(overallRating(4.0, app), 3.5);
      expect(overallRating(4.5, app), 4.0); // 3.75 -> nearest half
    });

    test('falls back to mine when the app cannot judge', () {
      expect(overallRating(4.0, const AppRating.unavailable()), 4.0);
    });
  });

  group('computeAppRating', () {
    HistoryEntry entry(
      String id,
      DateTime date,
      List<(String, List<int>, double)> exercises, {
      String day = 'push',
    }) {
      final meta = MetaRow(
        rowIndex: 0,
        visitId: id,
        date: date,
        isoWeek: 1,
        isoYear: date.year,
        muscleGroups: const [],
        sourceTab: 't',
        workoutDayId: day,
        exercises: [
          for (final (name, reps, weight) in exercises)
            LoggedExerciseRepRange(
              exerciseName: name,
              repRangeLow: 8,
              repRangeHigh: 12,
              actualReps: reps,
              actualWeights: [for (final _ in reps) weight],
            ),
        ],
      );
      return HistoryEntry(
        date: date,
        isoWeek: 1,
        isoYear: date.year,
        exerciseNames: [for (final e in exercises) e.$1],
        muscleGroups: const [],
        metaRow: meta,
      );
    }

    final history = [
      entry('1', DateTime(2026, 1, 5), [('Bench', [10, 10, 10], 50)]),
      entry('2', DateTime(2026, 1, 12), [('Bench', [10, 10, 10], 50)]),
    ];

    test('first workout with nothing to compare is unavailable', () {
      final only = entry('1', DateTime(2026, 1, 5), [
        ('Bench', [10, 10], 50),
      ]);
      final r = computeAppRating(
        visit: only,
        realEntries: [only],
        prHistory: prsByExercise([only]),
      );
      expect(r.isAvailable, isFalse);
    });

    test('an improving workout rates higher than a slipping one', () {
      final better = entry('3', DateTime(2026, 1, 19), [
        ('Bench', [10, 10, 10, 10], 55),
      ]);
      final worse = entry('4', DateTime(2026, 1, 19), [
        ('Bench', [5, 5], 40),
      ]);
      final up = computeAppRating(
        visit: better,
        realEntries: [...history, better],
        prHistory: prsByExercise([...history, better]),
      );
      final down = computeAppRating(
        visit: worse,
        realEntries: [...history, worse],
        prHistory: prsByExercise([...history, worse]),
      );
      expect(up.stars!, greaterThan(down.stars!));
      expect(up.reasonLine, contains('1 exercise improved'));
      expect(up.reasonLine, contains('PR'));
      expect(down.reasonLine, contains('1 slipped'));
      expect(up.stars! * 2, (up.stars! * 2).roundToDouble()); // half steps
    });

    test('a plan fully done adds the planned-sets reason', () {
      final done = entry('3', DateTime(2026, 1, 19), [
        ('Bench', [10, 10, 10], 50),
      ]);
      final r = computeAppRating(
        visit: done,
        realEntries: [...history, done],
        prHistory: prsByExercise([...history, done]),
        plan: const [
          PlannedExercise(name: 'Bench', sets: 3, repLow: 8, repHigh: 12),
        ],
      );
      expect(r.reasonLine, contains('ll planned sets done'));
    });

    test('a skipped planned slot costs points', () {
      final done = entry('3', DateTime(2026, 1, 19), [
        ('Bench', [10, 10, 10], 50),
      ]);
      const plan = [
        PlannedExercise(name: 'Bench', sets: 3),
        PlannedExercise(name: 'Fly', sets: 3),
      ];
      final withSkip = computeAppRating(
        visit: done,
        realEntries: [...history, done],
        prHistory: prsByExercise([...history, done]),
        plan: plan,
      );
      final without = computeAppRating(
        visit: done,
        realEntries: [...history, done],
        prHistory: prsByExercise([...history, done]),
        plan: const [PlannedExercise(name: 'Bench', sets: 3)],
      );
      expect(withSkip.score!, lessThan(without.score!));
      expect(withSkip.reasonLine, contains('of 6 planned sets'));
    });
  });
}
