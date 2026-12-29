import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/result.dart';
import '../services/settings/app_settings_service.dart';
import 'db_providers.dart';
import 'local_history_providers.dart';
import '../services/sync/shared_state.dart';
import 'settings_providers.dart';
import 'sheet_data_providers.dart';

/// What the Settings line "Synced just now / Syncing / Not synced" shows.
class SyncStatus {
  const SyncStatus({this.running = false, this.lastOk, this.error});

  final bool running;
  final DateTime? lastOk;

  /// Why the last attempt failed; null when it worked (or none ran yet).
  final String? error;

  SyncStatus copyWith({
    bool? running,
    DateTime? lastOk,
    String? error,
    bool clearError = false,
  }) => SyncStatus(
    running: running ?? this.running,
    lastOk: lastOk ?? this.lastOk,
    error: clearError ? null : (error ?? this.error),
  );
}

class SyncStatusNotifier extends Notifier<SyncStatus> {
  @override
  SyncStatus build() => const SyncStatus();

  void set(SyncStatus value) => state = value;
}

final syncStatusProvider = NotifierProvider<SyncStatusNotifier, SyncStatus>(
  SyncStatusNotifier.new,
);

/// Keeps two phones on the same account up to date: sends what is queued
/// (saves, deletes), pulls the sheet into the local database ("sheet wins"
/// except for edits not yet pushed) and merges the shared settings. Runs
/// when the app opens, when it comes back to the front, a few seconds after
/// any change, and about once a minute while open. Never twice at once.
class AutoSync {
  AutoSync(this._ref) {
    _ref.onDispose(() {
      _timer?.cancel();
      _debounce?.cancel();
    });
  }

  final Ref _ref;
  static const Duration minGap = Duration(seconds: 20);
  static const Duration period = Duration(seconds: 60);

  DateTime? _lastRun;
  bool _running = false;
  bool _again = false;
  Timer? _timer;
  Timer? _debounce;

  /// Checks the sheet about once a minute for as long as the app is open.
  void startPeriodic() {
    _timer ??= Timer.periodic(period, (_) => run());
    _ref.read(appSettingsServiceProvider).onSharedChanged = kick;
  }

  /// Something changed on this phone: sync in a few seconds (several quick
  /// changes become one sync).
  void kick() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 4), () => run(force: true));
  }

  /// Returns the error text, or null when the sync worked (or was skipped).
  Future<String?> run({bool force = false}) async {
    if (_running) {
      if (force) _again = true;
      return null;
    }
    final last = _lastRun;
    if (!force && last != null && DateTime.now().difference(last) < minGap) {
      return null;
    }
    if (_ref.read(spreadsheetIdProvider) == null) return null;
    _running = true;
    final status = _ref.read(syncStatusProvider.notifier);
    status.set(_ref.read(syncStatusProvider).copyWith(running: true));
    String? error;
    try {
      final snapshot = _ref.read(snapshotProvider.notifier);
      await snapshot.flushPendingDeletes();
      await snapshot.flushPendingDayChanges();
      await snapshot.flushPendingWeightDeletes();
      await snapshot.retryPendingSyncs();
      await snapshot.importFromSheet();
      await _syncSharedState();
    } catch (e) {
      error = '$e';
    } finally {
      _running = false;
      _lastRun = DateTime.now();
      final now = _ref.read(syncStatusProvider);
      status.set(
        error == null
            ? SyncStatus(lastOk: DateTime.now())
            : SyncStatus(lastOk: now.lastOk, error: error),
      );
    }
    if (_again) {
      _again = false;
      return run(force: true).then((e) => error ?? e);
    }
    return error;
  }

  /// Exercises deleted on any phone disappear here too.
  Future<void> _applyExerciseDeletes(AppSettingsService settings) async {
    final dao = _ref.read(exerciseDaoProvider);
    var changed = false;
    for (final name in settings.deletedExerciseNames) {
      if (await dao.getByName(name) != null) {
        await dao.softDelete(name);
        changed = true;
      }
    }
    if (changed) _ref.invalidate(localExercisesProvider);
  }

  Future<void> _syncSharedState() async {
    final repository = await _ref.read(sheetsRepositoryProvider.future);
    final settings = _ref.read(appSettingsServiceProvider);

    final loaded = await repository.loadAppState();
    var remote = <String, SharedItem>{};
    switch (loaded) {
      case Ok<Map<String, SharedItem>>(:final value):
        remote = value;
      case Err<Map<String, SharedItem>>(:final error):
        // Only a tab that doesn't exist yet counts as empty; any other
        // failure (offline, quota) must not overwrite what's on the sheet.
        if (!'$error'.contains('Unable to parse range')) throw error;
    }

    final dayDao = _ref.read(workoutDayDaoProvider);
    final localItems = {
      ...settings.sharedItems,
      kSharedDayOrder: SharedItem(
        jsonEncode([for (final d in await dayDao.getAll()) d.id]),
        settings.dayOrderTime,
      ),
    };
    final merge = mergeSharedState(localItems, remote);
    for (final e in merge.applyLocally.entries) {
      if (e.key == kSharedDayOrder) {
        try {
          await dayDao.applyOrder([
            for (final id in jsonDecode(e.value.value) as List) '$id',
          ]);
          await settings.adoptDayOrderTime(e.value.time);
          await _ref.read(workoutDayDefsProvider.notifier).reloadFromDb();
        } catch (_) {
          // An order this version can't read is ignored.
        }
        continue;
      }
      await settings.applySharedItem(e.key, e.value);
    }
    await _applyExerciseDeletes(settings);
    if (merge.applyLocally.isNotEmpty) {
      _ref.invalidate(workoutPlansProvider);
      _ref.invalidate(planEnabledDayIdsProvider);
      _ref.invalidate(temporaryDayIdsProvider);
      _ref.invalidate(workoutDefaultsProvider);
    }

    var changedRemote = merge.merged.length != remote.length;
    for (final e in merge.merged.entries) {
      if (remote[e.key] != e.value) changedRemote = true;
    }
    if (changedRemote) await repository.saveAppState(merge.merged);
  }
}

final autoSyncProvider = Provider<AutoSync>((ref) => AutoSync(ref));
