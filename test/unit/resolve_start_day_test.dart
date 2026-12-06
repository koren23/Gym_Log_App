import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/models/workout_day_def.dart';
import 'package:gym_tracker/screens/log_workout/log_workout_screen.dart';

const _push = WorkoutDayDef(id: 'push', label: 'Push', muscleGroups: []);
const _arms = WorkoutDayDef(id: 'arms', label: 'Arms', muscleGroups: []);

void main() {
  group('resolveStartDay', () {
    test('a day-only draft (Arms) does not beat the widget\'s Push', () {
      expect(
        resolveStartDay(
          draftDay: _arms,
          draftHasWork: false,
          initialDay: _push,
        ),
        _push,
      );
    });

    test('a draft with real work keeps its own day', () {
      expect(
        resolveStartDay(draftDay: _arms, draftHasWork: true, initialDay: _push),
        _arms,
      );
    });

    test('opened from inside the app, the draft day is kept', () {
      expect(
        resolveStartDay(
          draftDay: _arms,
          draftHasWork: false,
          initialDay: null,
        ),
        _arms,
      );
    });

    test('no draft: the widget\'s day is used', () {
      expect(
        resolveStartDay(
          draftDay: null,
          draftHasWork: false,
          initialDay: _push,
        ),
        _push,
      );
    });

    test('a work draft with no day still gets the widget\'s day', () {
      expect(
        resolveStartDay(draftDay: null, draftHasWork: true, initialDay: _push),
        _push,
      );
    });
  });
}
