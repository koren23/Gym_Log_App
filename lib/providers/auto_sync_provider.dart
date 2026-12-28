import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/result.dart';
import '../services/sync/shared_state.dart';
import 'settings_providers.dart';
import 'sheet_data_providers.dart';

/// Keeps two phones on the same account up to date: pushes anything still
/// queued, pulls the sheet into the local database ("sheet wins" except for
/// edits not yet pushed) and merges the shared settings. Runs when the app
/// opens, when it comes back to the front and shortly after each save —
/// never more than once every [minGap], and never twice at once. Silent on
/// any failure (offline etc.); the next trigger simply tries again.
class AutoSync {
  AutoSync(this._ref);

  final Ref _ref;
  static const Duration minGap = Duration(seconds: 30);

  DateTime? _lastRun;
  bool _running = false;

  Future<void> run({bool force = false}) async {
    if (_running) return;
    final last = _lastRun;
    if (!force && last != null && DateTime.now().difference(last) < minGap) {
      return;
    }
    if (_ref.read(spreadsheetIdProvider) == null) return;
    _running = true;
    try {
      final snapshot = _ref.read(snapshotProvider.notifier);
      await snapshot.retryPendingSyncs();
      await snapshot.importFromSheet();
      await _syncSharedState();
    } catch (_) {
      // Offline or signed out — try again at the next trigger.
    } finally {
      _running = false;
      _lastRun = DateTime.now();
    }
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
        if (!'$error'.contains('Unable to parse range')) return;
    }

    final merge = mergeSharedState(settings.sharedItems, remote);
    for (final e in merge.applyLocally.entries) {
      await settings.applySharedItem(e.key, e.value);
    }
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
