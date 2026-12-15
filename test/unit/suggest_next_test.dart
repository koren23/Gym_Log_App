import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/constants/muscle_groups.dart';
import 'package:gym_tracker/screens/log_workout/log_workout_screen.dart';

void main() {
  final groups = <String, MuscleGroup>{
    'Bench Press': MuscleGroup.upperChest,
    'Incline Press': MuscleGroup.upperChest,
    'Overhead Press': MuscleGroup.lateralDelt,
    'Triceps Pushdown': MuscleGroup.triceps,
  };
  MuscleGroup? groupOf(String name) => groups[name];
  const order = [
    'Bench Press',
    'Incline Press',
    'Overhead Press',
    'Triceps Pushdown',
  ];

  String? next(Iterable<String> ticked) =>
      suggestNextExercise(usualOrder: order, ticked: ticked, groupOf: groupOf);

  test('starts with the first exercise of the usual order', () {
    expect(next(const []), 'Bench Press');
  });

  test('a ticked exercise is never suggested, even with no data', () {
    expect(next(const ['Bench Press']), isNot('Bench Press'));
    expect(next(const ['Overhead Press']), 'Bench Press');
  });

  test('ticking an exercise skips others of the same muscle group', () {
    expect(next(const ['Bench Press']), 'Overhead Press');
  });

  test('a substitute covers its group like the usual exercise', () {
    expect(next(const ['Incline Press']), 'Overhead Press');
  });

  test('falls back to a covered group rather than suggesting nothing', () {
    expect(
      next(const ['Bench Press', 'Overhead Press', 'Triceps Pushdown']),
      'Incline Press',
    );
  });

  test('nothing left once everything is ticked', () {
    expect(next(order), isNull);
  });

  test('unticking brings an exercise back', () {
    expect(next(const ['Bench Press']), isNot('Bench Press'));
    expect(next(const []), 'Bench Press');
  });
}
