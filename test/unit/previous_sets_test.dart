import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/constants/muscle_groups.dart';
import 'package:gym_tracker/models/exercise.dart';
import 'package:gym_tracker/models/rating_relevance.dart';
import 'package:gym_tracker/models/year_sheet_data.dart';
import 'package:gym_tracker/providers/analysis_providers.dart';
import 'package:gym_tracker/screens/log_workout/log_workout_screen.dart';
import 'package:gym_tracker/widgets/exercise_tile.dart';

LoggedExerciseRepRange _range(List<double> weights, List<int> reps) =>
    LoggedExerciseRepRange(
      exerciseName: 'Bench Press',
      repRangeLow: 8,
      repRangeHigh: 12,
      actualWeights: weights,
      actualReps: reps,
    );

MetaRow _visit(
  DateTime date,
  LoggedExerciseRepRange range, {
  RatingRelevance relevance = RatingRelevance.normal,
}) => MetaRow(
  rowIndex: 1,
  visitId: 'v-${date.toIso8601String()}',
  date: date,
  isoWeek: 1,
  isoYear: date.year,
  muscleGroups: const [],
  exercises: [range],
  sourceTab: '${date.year}',
  ratingRelevance: relevance,
);

ExerciseDraft _draft() => ExerciseDraft(
  Exercise(
    name: 'Bench Press',
    muscleGroup: MuscleGroup.values.first,
  ),
  setCount: 3,
  repRangeLow: 8,
  repRangeHigh: 12,
);

void main() {
  group('previousLoggedSets', () {
    test('returns the latest usable weights and reps', () {
      final result = previousLoggedSets(
        visits: [
          _visit(DateTime(2026, 1, 1), _range([50], [10])),
          _visit(DateTime(2026, 1, 8), _range([55, 60], [8, 6])),
          _visit(
            DateTime(2026, 1, 15),
            _range([20], [20]),
            relevance: RatingRelevance.unrelated,
          ),
        ],
        exerciseName: 'bench press',
      );

      expect(result?.actualWeights, [55, 60]);
      expect(result?.actualReps, [8, 6]);
    });

    test('is null for an exercise never logged', () {
      expect(
        previousLoggedSets(visits: const [], exerciseName: 'Squat'),
        isNull,
      );
    });
  });

  test('an untouched set reads as a dash in "Workout so far"', () {
    final draft = _draft()..setWeights[0] = 50;
    draft.setReps[0] = 8;

    expect(completedRowSetsSummary(draft), '50.0kg×8, –, –');
  });

  testWidgets('each set shows its own previous weight and reps', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SetsEditor(
            draft: _draft(),
            previous: _range([55, 60], [8, 6]),
            onChanged: () {},
          ),
        ),
      ),
    );

    expect(find.textContaining('Last: 55'), findsOneWidget);
    expect(find.textContaining('Last: 60'), findsOneWidget);
    expect(find.text('Last: 8'), findsOneWidget);
    expect(find.text('Last: 6'), findsOneWidget);
    // Nothing was done for a third set last time.
    expect(find.textContaining('Last:'), findsNWidgets(4));
  });
}
