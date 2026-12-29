import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/models/planned_exercise.dart';
import 'package:gym_tracker/services/settings/app_settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppSettingsService settings;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    settings = AppSettingsService(await SharedPreferences.getInstance());
  });

  test('deletes waiting for the sheet are remembered until cleared', () async {
    expect(settings.pendingVisitDeletes, isEmpty);
    await settings.setPendingVisitDeletes(['a', 'b']);
    expect(settings.pendingVisitDeletes, ['a', 'b']);
    await settings.setPendingVisitDeletes(['b']);
    expect(settings.pendingVisitDeletes, ['b']);
    await settings.setPendingVisitDeletes([]);
    expect(settings.pendingVisitDeletes, isEmpty);
  });

  test('a plan edit triggers a sync and is stamped', () async {
    var kicks = 0;
    settings.onSharedChanged = () => kicks++;
    await settings.setWorkoutPlans({
      'push': [const PlannedExercise(name: 'Bench')],
    });
    expect(kicks, 1);
    expect(
      settings.sharedItems['plans']!.time.isAfter(DateTime.utc(2000)),
      isTrue,
    );
  });

  test('a change that arrived from the sheet does not trigger a sync', () async {
    var kicks = 0;
    settings.onSharedChanged = () => kicks++;
    final item = settings.sharedItems['planDays']!;
    await settings.applySharedItem('planDays', item);
    expect(kicks, 0);
  });

  test('sign-in remembers the account it replaced', () async {
    await settings.rememberSignIn('a@x.com');
    expect(settings.previousSignedInEmail, isNull);
    await settings.rememberSignIn('b@x.com');
    expect(settings.previousSignedInEmail, 'a@x.com');
    expect(settings.lastSignedInEmail, 'b@x.com');
    await settings.rememberSignIn('b@x.com');
    expect(settings.previousSignedInEmail, 'a@x.com');
  });

  test('pending day and weight changes are remembered', () async {
    await settings.setPendingDayDeletes(['d1']);
    await settings.setPendingDayUpdates(['d2']);
    await settings.setPendingWeightDeletes(['2026-01-02']);
    expect(settings.pendingDayDeletes, ['d1']);
    expect(settings.pendingDayUpdates, ['d2']);
    expect(settings.pendingWeightDeletes, ['2026-01-02']);
    await settings.setPendingDayDeletes([]);
    expect(settings.pendingDayDeletes, isEmpty);
  });

  test('a deleted exercise is remembered until it is added back', () async {
    var kicks = 0;
    settings.onSharedChanged = () => kicks++;
    await settings.markExerciseDeleted('Curl');
    expect(settings.deletedExerciseNames, {'curl'});
    expect(kicks, 1);
    await settings.markExerciseRestored('curl');
    expect(settings.deletedExerciseNames, isEmpty);
  });

  test('the day order is stamped when it changes here', () async {
    expect(settings.dayOrderTime, DateTime.utc(1970));
    await settings.markDayOrderChanged();
    expect(settings.dayOrderTime.isAfter(DateTime.utc(2000)), isTrue);
  });
}
