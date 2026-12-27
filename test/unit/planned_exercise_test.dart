import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/models/planned_exercise.dart';

void main() {
  const bench = PlannedExercise(
    name: 'Bench Press',
    sets: 4,
    repLow: 6,
    repHigh: 10,
    weight: 60,
  );
  const fly = PlannedExercise(name: 'Cable Fly');
  const dips = PlannedExercise(name: 'Dips', sets: 3, repLow: 8, repHigh: 8);

  group('PlannedExercise', () {
    test('shows sets and a rep range, not exact reps', () {
      expect(bench.setsAndReps, '4 × 6–10');
      expect(dips.setsAndReps, '3 × 8');
    });

    test('weight is optional and can be cleared', () {
      expect(fly.weight, isNull);
      expect(bench.withoutWeight().weight, isNull);
      expect(bench.withoutWeight().sets, 4);
      expect(fly.copyWith(weight: 12.5).weight, 12.5);
    });

    test('survives a JSON round trip, with and without weight', () {
      expect(PlannedExercise.fromJson(bench.toJson()), bench);
      expect(PlannedExercise.fromJson(fly.toJson()), fly);
    });

    test('a swapped or odd rep range is repaired when loaded', () {
      final loaded = PlannedExercise.fromJson({
        'name': 'X',
        'sets': 0,
        'repLow': 12,
        'repHigh': 8,
      })!;
      expect(loaded.repLow, 8);
      expect(loaded.repHigh, 12);
      expect(loaded.sets, 1);
    });

    test('an entry without a name is dropped', () {
      expect(PlannedExercise.fromJson({'sets': 3}), isNull);
      expect(PlannedExercise.fromJson('nope'), isNull);
    });
  });

  group('plans in settings', () {
    test('encode and decode keep order and days', () {
      final plans = {
        'push': [bench, fly],
        'legs': [dips],
      };
      final decoded = decodeWorkoutPlans(encodeWorkoutPlans(plans));
      expect(decoded['push'], [bench, fly]);
      expect(decoded['legs'], [dips]);
    });

    test('empty plans are not stored', () {
      expect(decodeWorkoutPlans(encodeWorkoutPlans({'push': []})), isEmpty);
    });

    test('missing or corrupt data gives no plans instead of crashing', () {
      expect(decodeWorkoutPlans(null), isEmpty);
      expect(decodeWorkoutPlans(''), isEmpty);
      expect(decodeWorkoutPlans('not json'), isEmpty);
      expect(decodeWorkoutPlans('[1,2]'), isEmpty);
      expect(decodeWorkoutPlans('{"push": 5}'), isEmpty);
    });
  });

  group('nextPlannedExercise', () {
    final plan = [bench, fly, dips];

    test('starts with the first planned exercise', () {
      expect(nextPlannedExercise(plan, const []), bench);
    });

    test('skips ticked exercises, with or without data', () {
      expect(nextPlannedExercise(plan, const ['Bench Press']), fly);
      expect(
        nextPlannedExercise(plan, const ['Bench Press', 'Cable Fly']),
        dips,
      );
    });

    test('a ticked exercise out of order does not break the order', () {
      expect(nextPlannedExercise(plan, const ['Cable Fly']), bench);
    });

    test('null once the whole plan is ticked, or the plan is empty', () {
      expect(
        nextPlannedExercise(plan, const ['Bench Press', 'Cable Fly', 'Dips']),
        isNull,
      );
      expect(nextPlannedExercise(const [], const []), isNull);
    });

    test('an exercise that no longer exists is skipped', () {
      expect(
        nextPlannedExercise(plan, const [], knownNames: {'Cable Fly', 'Dips'}),
        fly,
      );
    });
  });
}
