import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/services/accounts/accounts_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences prefs;
  late AccountsService accounts;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'workout_plans_v1': '{"a":1}',
      'default_set_count': 5,
      'has_seeded_workout_days': true,
      'temporary_day_ids_v1': ['x'],
      'color_app_bar': 123, // shared by every account
    });
    prefs = await SharedPreferences.getInstance();
    accounts = AccountsService(prefs);
  });

  test('nothing registered keeps today\'s database file', () {
    expect(accounts.hasAccounts, isFalse);
    expect(accounts.activeDbFile, kFirstDbFile);
  });

  test('adopting current data makes it the first account\'s', () async {
    await accounts.adoptCurrentData('A@Gmail.com');
    expect(accounts.activeEmail, 'a@gmail.com');
    expect(accounts.activeDbFile, kFirstDbFile);
    expect(prefs.getString('workout_plans_v1'), '{"a":1}');
  });

  test('a second account starts empty and the first is parked', () async {
    await accounts.adoptCurrentData('a@gmail.com');
    final dbB = await accounts.create('b@gmail.com');
    expect(dbB, isNot(kFirstDbFile));
    expect(prefs.getString('workout_plans_v1'), isNull);
    expect(prefs.getInt('default_set_count'), isNull);
    expect(prefs.getBool('has_seeded_workout_days'), isNull);
    expect(prefs.getInt('color_app_bar'), 123);

    await prefs.setString('workout_plans_v1', '{"b":2}');
    final dbA = await accounts.activate('a@gmail.com');
    expect(dbA, kFirstDbFile);
    expect(prefs.getString('workout_plans_v1'), '{"a":1}');
    expect(prefs.getInt('default_set_count'), 5);
    expect(prefs.getStringList('temporary_day_ids_v1'), ['x']);

    await accounts.activate('b@gmail.com');
    expect(prefs.getString('workout_plans_v1'), '{"b":2}');
    expect(accounts.activeDbFile, dbB);
  });

  test('data kept separate becomes This phone and the new one is empty',
      () async {
    final db = await accounts.keepCurrentDataSeparate('new@gmail.com');
    expect(db, isNot(kFirstDbFile));
    expect(prefs.getString('workout_plans_v1'), isNull);
    expect(accounts.visible.map((a) => a.email), ['', 'new@gmail.com']);
    await accounts.activate('');
    expect(prefs.getString('workout_plans_v1'), '{"a":1}');
    expect(accounts.activeDbFile, kFirstDbFile);
  });

  test('removing hides but keeps the data; adding it back restores it',
      () async {
    await accounts.adoptCurrentData('a@gmail.com');
    await accounts.create('b@gmail.com');
    await prefs.setString('workout_plans_v1', '{"b":2}');

    final next = await accounts.remove('b@gmail.com');
    expect(next, 'a@gmail.com');
    expect(accounts.visible.map((a) => a.email), ['a@gmail.com']);
    expect(prefs.getString('workout_plans_v1'), '{"a":1}');

    await accounts.create('b@gmail.com');
    expect(accounts.visible.length, 2);
    expect(prefs.getString('workout_plans_v1'), '{"b":2}');
  });

  test('removing a background account changes nothing on screen', () async {
    await accounts.adoptCurrentData('a@gmail.com');
    await accounts.create('b@gmail.com');
    await accounts.activate('a@gmail.com');
    expect(await accounts.remove('b@gmail.com'), isNull);
    expect(accounts.activeEmail, 'a@gmail.com');
  });
}
