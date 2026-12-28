import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'models/workout_day_def.dart';
import 'providers/accounts_providers.dart';
import 'providers/db_providers.dart';
import 'providers/settings_providers.dart';
import 'services/accounts/accounts_service.dart';
import 'services/db/app_database.dart';
import 'services/db/body_weight_dao.dart';
import 'services/db/exercise_dao.dart';
import 'services/db/exercise_note_dao.dart';
import 'services/db/workout_dao.dart';
import 'services/db/workout_day_dao.dart';
import 'services/settings/app_settings_service.dart';
import 'services/sync/pending_sync_queue.dart';

/// Opens the active account's database and builds every provider override.
/// Run at startup and again after switching accounts, so every screen and
/// cached provider starts over on the other account's data.
Future<List<Override>> buildOverrides() async {
  final prefs = await SharedPreferences.getInstance();
  AppDatabase.fileName = AccountsService(prefs).activeDbFile;
  final appDatabase = await AppDatabase.open();
  final settings = AppSettingsService(prefs);
  final workoutDayDao = WorkoutDayDao(appDatabase);

  // Resolved once, synchronously, here — so `workoutDayDefsProvider` can
  // stay a plain synchronous `Notifier<List<WorkoutDayDef>>` with no
  // `AsyncValue` ripple into its many synchronous consumers.
  var workoutDays = await workoutDayDao.getAll();
  if (workoutDays.isEmpty && !settings.hasSeededWorkoutDays) {
    await settings.setHasSeededWorkoutDays(true);
    await workoutDayDao.upsertAll(kWorkoutDaySeed);
    workoutDays = kWorkoutDaySeed;
  }

  // One-time: pin each row's current list position as its `sort_order` —
  // on a fresh install this just re-confirms the seed order above; on an
  // upgrade from pre-v4, it freezes whatever order `getAll()` happened to
  // return (an unstable rowid artifact until now) so nothing visibly
  // reshuffles the first time this runs.
  if (!settings.hasBackfilledWorkoutDaySortOrder) {
    final reindexed = [
      for (var i = 0; i < workoutDays.length; i++)
        WorkoutDayDef(
          id: workoutDays[i].id,
          label: workoutDays[i].label,
          muscleGroups: workoutDays[i].muscleGroups,
          legacyDay: workoutDays[i].legacyDay,
          sheetRowIndex: workoutDays[i].sheetRowIndex,
          sortOrder: i,
        ),
    ];
    await workoutDayDao.upsertAll(reindexed);
    workoutDays = reindexed;
    await settings.setHasBackfilledWorkoutDaySortOrder(true);
  }

  return [
    appSettingsServiceProvider.overrideWithValue(settings),
    accountsServiceProvider.overrideWithValue(AccountsService(prefs)),
    pendingSyncQueueProvider.overrideWithValue(PendingSyncQueue(prefs)),
    appDatabaseProvider.overrideWithValue(appDatabase),
    exerciseDaoProvider.overrideWithValue(ExerciseDao(appDatabase)),
    workoutDayDaoProvider.overrideWithValue(workoutDayDao),
    bodyWeightDaoProvider.overrideWithValue(BodyWeightDao(appDatabase)),
    exerciseNoteDaoProvider.overrideWithValue(ExerciseNoteDao(appDatabase)),
    workoutDaoProvider.overrideWithValue(WorkoutDao(appDatabase)),
    workoutDayDefsProvider.overrideWith(
      () => WorkoutDayDefsNotifier(workoutDays),
    ),
  ];
}

/// Starts the app, and can start it over on another account's data.
class AppBootstrap extends StatefulWidget {
  const AppBootstrap({super.key});

  /// Closes the current database, opens [dbFile] and rebuilds the whole app
  /// on top of it. Callers must have already swapped the account settings.
  static Future<void> restart(String dbFile) async {
    // Take the old screens away first, so nothing reads a closed database.
    await _state?._suspend();
    await AppDatabase.switchTo(dbFile);
    await _state?._rebuild();
  }

  static _AppBootstrapState? _state;

  @override
  State<AppBootstrap> createState() => _AppBootstrapState();
}

class _AppBootstrapState extends State<AppBootstrap> {
  List<Override>? _overrides;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    AppBootstrap._state = this;
    _rebuild();
  }

  Future<void> _suspend() async {
    if (!mounted) return;
    setState(() => _overrides = null);
    await WidgetsBinding.instance.endOfFrame;
  }

  Future<void> _rebuild() async {
    final overrides = await buildOverrides();
    if (!mounted) return;
    setState(() {
      _overrides = overrides;
      _generation++;
    });
  }

  @override
  void dispose() {
    if (AppBootstrap._state == this) AppBootstrap._state = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final overrides = _overrides;
    if (overrides == null) {
      return const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(body: Center(child: CircularProgressIndicator())),
      );
    }
    return ProviderScope(
      key: ValueKey(_generation),
      overrides: overrides,
      child: const GymTrackerApp(),
    );
  }
}
