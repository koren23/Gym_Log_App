import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../models/app_colors.dart';
import '../../providers/auth_providers.dart';
import '../../providers/auto_sync_provider.dart';
import '../../providers/db_providers.dart';
import '../../providers/local_history_providers.dart';
import '../../core/app_page_route.dart';
import '../../providers/settings_providers.dart';
import '../plan/planned_workout_screen.dart';
import '../../providers/sheet_data_providers.dart';
import '../../services/db/default_exercise_data_seeder.dart';
import '../../services/settings/app_settings_service.dart';
import '../../widgets/app_snack_bar.dart';
import '../onboarding/sheet_url_entry_screen.dart';
import 'accounts_screen.dart';
import 'add_workout_day_dialog.dart';
import 'algorithms_info_screen.dart';
import 'changelog_screen.dart';
import 'manage_exercises_screen.dart';

final _dateFormat = DateFormat.yMMMd();

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _backfilling = false;
  bool _syncing = false;

  /// Manual "Sync now" — runs the same "sheet wins" reconciliation pass as
  /// first-connecting a sheet (see [SnapshotNotifier.importFromSheet]), for
  /// pulling in changes made directly on the sheet since the last sync.
  String _syncLine(SyncStatus status) {
    if (status.running) return 'Syncing...';
    final error = status.error;
    if (error != null) return 'Not synced: $error';
    final at = status.lastOk;
    if (at == null) return 'Pull in changes from your other phone';
    final secs = DateTime.now().difference(at).inSeconds;
    if (secs < 60) return 'Synced just now';
    if (secs < 3600) return 'Synced ${secs ~/ 60} min ago';
    return 'Synced ${secs ~/ 3600} h ago';
  }

  Future<void> _syncNow() async {
    setState(() => _syncing = true);
    String? error;
    // The full sync: sends queued saves and deletes, reads the sheet fresh,
    // pulls changes and merges plans and settings.
    error = await ref.read(autoSyncProvider).run(force: true);
    if (!mounted) return;
    setState(() => _syncing = false);
    showAppSnackBar(
      context,
      error == null ? 'Synced with sheet.' : 'Sync failed: $error',
      isError: error != null,
    );
  }

  Future<void> _confirmBackfillExerciseInfo() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Fill in missing exercise info?'),
        content: const Text(
          "This writes to your sheet's Exercises tab: any exercise missing "
          "a unit gets kg, and any exercise missing a muscle-group entry "
          "gets added to its muscle's column (based on where it already "
          "appears in your logs). Nothing already set is changed.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Fill in'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _backfilling = true);
    final result = await ref
        .read(snapshotProvider.notifier)
        .backfillMissingExerciseInfo();
    if (!mounted) return;
    setState(() => _backfilling = false);

    final message = result.unitsFilled == 0 && result.musclesFilled == 0
        ? 'Nothing was missing — every exercise already had a unit and '
              'muscle group.'
        : 'Filled in ${result.unitsFilled} unit '
              '${result.unitsFilled == 1 ? 'entry' : 'entries'} and '
              '${result.musclesFilled} muscle-group '
              '${result.musclesFilled == 1 ? 'entry' : 'entries'}.';
    showAppSnackBar(context, message);
  }

  Future<void> _editHeight() async {
    final settings = ref.read(appSettingsServiceProvider);
    final controller = TextEditingController(
      text: settings.heightCm == null
          ? ''
          : settings.heightCm!.toStringAsFixed(0),
    );
    final result = await showDialog<double?>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Height'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
          decoration: const InputDecoration(suffixText: 'cm'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(context).pop(double.tryParse(controller.text)),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result == null || !mounted) return;
    await settings.setHeightCm(result > 0 ? result : null);
    setState(() {});
  }

  Future<void> _editTrainingStartDate() async {
    final settings = ref.read(appSettingsServiceProvider);
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: settings.trainingStartDate ?? now,
      firstDate: DateTime(1950),
      lastDate: now,
      helpText: 'When did you start working out?',
    );
    if (picked == null || !mounted) return;
    await settings.setTrainingStartDate(picked);
    setState(() {});
  }

  Future<void> _editSex() async {
    final settings = ref.read(appSettingsServiceProvider);
    final result = await showDialog<BiologicalSex?>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Sex'),
        children: [
          for (final sex in BiologicalSex.values)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(sex),
              child: Text(sex == BiologicalSex.male ? 'Male' : 'Female'),
            ),
        ],
      ),
    );
    if (result == null || !mounted) return;
    await settings.setBiologicalSex(result);
    setState(() {});
  }

  Future<void> _editWorkoutDefaults() async {
    final defaults = ref.read(workoutDefaultsProvider);
    final lowController = TextEditingController(
      text: defaults.repRangeLow.toString(),
    );
    final highController = TextEditingController(
      text: defaults.repRangeHigh.toString(),
    );
    final setsController = TextEditingController(
      text: defaults.setCount.toString(),
    );
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Default rep range & set count'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Used for logging any exercise that has no override of its '
              'own set in Manage Exercises.',
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: lowController,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'Reps from'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: highController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'Reps to'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: setsController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'Sets'),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result != true || !mounted) return;

    final low = int.tryParse(lowController.text) ?? defaults.repRangeLow;
    final high = int.tryParse(highController.text) ?? defaults.repRangeHigh;
    final sets = int.tryParse(setsController.text) ?? defaults.setCount;
    final notifier = ref.read(workoutDefaultsProvider.notifier);
    await notifier.setRepRange(low, high);
    await notifier.setSetCount(sets);
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _resetSettingsToDefault() async {
    final selected = {
      'appearance': true,
      'profile': true,
      'repRange': true,
    };
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Reset settings to default?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Choose what to reset. This only affects local '
                  'app settings — your sheet data, exercises, and workout '
                  'days are untouched.'),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Appearance'),
                subtitle: const Text('Theme colors, display name, auto-rotate'),
                value: selected['appearance'],
                onChanged: (v) =>
                    setDialogState(() => selected['appearance'] = v ?? false),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Profile info'),
                subtitle: const Text('Height, training since, sex, birth date'),
                value: selected['profile'],
                onChanged: (v) =>
                    setDialogState(() => selected['profile'] = v ?? false),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Default rep range suggestion'),
                subtitle: const Text(
                  "Restores every exercise's suggested rep range/sets to "
                  'the default package, plus the fallback shown for '
                  'exercises with no history yet',
                ),
                value: selected['repRange'],
                onChanged: (v) =>
                    setDialogState(() => selected['repRange'] = v ?? false),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
              ),
              onPressed: selected.values.any((v) => v)
                  ? () => Navigator.of(context).pop(true)
                  : null,
              child: const Text('Reset'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;

    final settings = ref.read(appSettingsServiceProvider);
    if (selected['appearance'] == true) {
      await settings.resetAppearance();
      ref.invalidate(appColorsProvider);
    }
    if (selected['profile'] == true) {
      await settings.resetProfileInfo();
    }
    if (selected['repRange'] == true) {
      await settings.resetDefaultRepRange();
      ref.invalidate(workoutDefaultsProvider);
      await resetCuratedRepRangeAndSetCount(ref.read(exerciseDaoProvider));
      await ref.read(localExercisesProvider.notifier).refresh();
    }
    if (!mounted) return;
    setState(() {});
    showAppSnackBar(context, 'Settings reset.');
  }

  Future<void> _editBirthDate() async {
    final settings = ref.read(appSettingsServiceProvider);
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: settings.birthDate ?? DateTime(now.year - 25),
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: 'When were you born?',
    );
    if (picked == null || !mounted) return;
    await settings.setBirthDate(picked);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);
    final spreadsheetUrl = ref.watch(appSettingsServiceProvider).spreadsheetUrl;
    ref.watch(snapshotProvider); // rebuild this screen when a sync completes.
    final pendingItems = ref.watch(pendingSyncQueueProvider).getAll();
    final currentColors = ref.watch(appColorsProvider);
    final dayDefs = ref.watch(workoutDayDefsProvider);
    final temporaryDayIds = ref.watch(temporaryDayIdsProvider);
    final workoutPlans = ref.watch(workoutPlansProvider);
    final workoutDefaults = ref.watch(workoutDefaultsProvider);
    final autoThemeEnabled = ref
        .watch(appSettingsServiceProvider)
        .autoThemeRotationEnabled;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        top: false,
        child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          _SettingsSection(
            title: 'Account',
            children: [
              ListTile(
                title: const Text('Signed in as'),
                subtitle: Text(authState.account?.email ?? 'Not signed in'),
              ),
              ListTile(
                title: const Text('Switch account'),
                subtitle: const Text('Each account opens its own sheet'),
                leading: const Icon(Icons.manage_accounts_outlined),
                onTap: () => Navigator.of(context).push(
                  AppPageRoute(builder: (_) => const AccountsScreen()),
                ),
              ),
              ListTile(
                title: const Text('Spreadsheet'),
                subtitle: Text(spreadsheetUrl ?? 'Not set'),
              ),
              ListTile(
                title: Text(
                  spreadsheetUrl == null ? 'Connect a sheet' : 'Change sheet',
                ),
                leading: const Icon(Icons.swap_horiz),
                onTap: () async {
                  if (spreadsheetUrl != null) {
                    await ref.read(spreadsheetIdProvider.notifier).clear();
                  }
                  if (!context.mounted) return;
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const SheetUrlEntryScreen(),
                    ),
                  );
                },
              ),
              ListTile(
                title: const Text('Sign out'),
                leading: const Icon(Icons.logout),
                onTap: () async {
                  await ref.read(authStateProvider.notifier).signOut();
                },
              ),
            ],
          ),
          _SettingsSection(
            title: 'Profile',
            children: [
              ListTile(
                title: const Text('Height'),
                subtitle: Text(
                  ref.watch(appSettingsServiceProvider).heightCm == null
                      ? 'Not set — needed for BMI on the Stats tab'
                      : '${ref.watch(appSettingsServiceProvider).heightCm!.toStringAsFixed(0)} cm',
                ),
                leading: const Icon(Icons.straighten),
                onTap: _editHeight,
              ),
              Builder(
                builder: (context) {
                  final trainingStartDate = ref
                      .watch(appSettingsServiceProvider)
                      .trainingStartDate;
                  return ListTile(
                    title: const Text('Training since'),
                    subtitle: Text(
                      trainingStartDate == null
                          ? 'Not set — needed to show how long you\'ve '
                                'trained for on the Stats tab'
                          : _dateFormat.format(trainingStartDate),
                    ),
                    leading: const Icon(Icons.calendar_today_outlined),
                    onTap: _editTrainingStartDate,
                    trailing: trainingStartDate == null
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            tooltip: 'Clear',
                            onPressed: () async {
                              await ref
                                  .read(appSettingsServiceProvider)
                                  .setTrainingStartDate(null);
                              setState(() {});
                            },
                          ),
                  );
                },
              ),
              ListTile(
                title: const Text('Sex'),
                subtitle: Text(
                  switch (ref.watch(appSettingsServiceProvider).biologicalSex) {
                    null =>
                      'Not set — needed for the maintenance-calorie calculator',
                    BiologicalSex.male => 'Male',
                    BiologicalSex.female => 'Female',
                  },
                ),
                leading: const Icon(Icons.wc),
                onTap: _editSex,
              ),
              Builder(
                builder: (context) {
                  final birthDate = ref
                      .watch(appSettingsServiceProvider)
                      .birthDate;
                  return ListTile(
                    title: const Text('Birth date'),
                    subtitle: Text(
                      birthDate == null
                          ? 'Not set — needed for the maintenance-calorie '
                                'calculator'
                          : _dateFormat.format(birthDate),
                    ),
                    leading: const Icon(Icons.cake_outlined),
                    onTap: _editBirthDate,
                    trailing: birthDate == null
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            tooltip: 'Clear',
                            onPressed: () async {
                              await ref
                                  .read(appSettingsServiceProvider)
                                  .setBirthDate(null);
                              setState(() {});
                            },
                          ),
                  );
                },
              ),
            ],
          ),
          _SettingsSection(
            title: 'Sync',
            children: [
              if (spreadsheetUrl != null)
                ListTile(
                  title: const Text('Sync now'),
                  subtitle: Text(_syncLine(ref.watch(syncStatusProvider))),
                  leading: const Icon(Icons.sync),
                  trailing: _syncing
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : null,
                  onTap: _syncing ? null : _syncNow,
                ),
              ListTile(
                title: Text('Pending syncs: ${pendingItems.length}'),
                trailing: pendingItems.isEmpty
                    ? null
                    : TextButton(
                        onPressed: () => ref
                            .read(snapshotProvider.notifier)
                            .retryPendingSyncs(),
                        child: const Text('Retry now'),
                      ),
              ),
              for (final item in pendingItems)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.cloud_off, size: 18),
                  title: Text(item.payloadType.name),
                  subtitle: item.lastError == null
                      ? const Text('Not synced yet')
                      : Text(
                          'Retried ${item.retryCount}x — ${item.lastError}',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                ),
            ],
          ),
          _SettingsSection(
            title: 'Exercises',
            children: [
              ListTile(
                title: const Text('Default rep range & set count'),
                subtitle: Text(
                  '${workoutDefaults.repRangeLow}-${workoutDefaults.repRangeHigh} '
                  'reps, ${workoutDefaults.setCount} sets — used for any '
                  'exercise without its own override',
                ),
                leading: const Icon(Icons.tune),
                onTap: _editWorkoutDefaults,
              ),
              ListTile(
                title: const Text('Manage exercises'),
                subtitle: const Text(
                  'Edit any exercise\'s name, muscle, secondary muscles, or '
                  'unit — or delete it entirely.',
                ),
                leading: const Icon(Icons.fitness_center),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const ManageExercisesScreen(),
                  ),
                ),
              ),
              ListTile(
                title: const Text('Fill in missing exercise info'),
                subtitle: const Text(
                  'One-time: adds a unit (default kg) and/or muscle-group '
                  'entry in the Exercises tab for any exercise that\'s '
                  'missing one, without touching anything already set.',
                ),
                trailing: _backfilling
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : IconButton(
                        icon: const Icon(Icons.auto_fix_high),
                        tooltip: 'Fill in missing exercise info',
                        onPressed: _confirmBackfillExerciseInfo,
                      ),
              ),
            ],
          ),
          _SettingsSection(
            title: 'Appearance',
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final preset in kAppThemePresets)
                      _ThemeSwatch(
                        preset: preset,
                        selected: preset.colors == currentColors,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          ref
                              .read(appColorsProvider.notifier)
                              .applyPreset(preset.colors);
                        },
                      ),
                  ],
                ),
              ),
              SwitchListTile(
                title: const Text('Rotate theme automatically'),
                subtitle: const Text(
                  'Picks a random theme above once a day, on its own.',
                ),
                value: autoThemeEnabled,
                onChanged: (value) async {
                  await ref
                      .read(appSettingsServiceProvider)
                      .setAutoThemeRotationEnabled(value);
                  setState(() {});
                },
              ),
            ],
          ),
          _SettingsSection(
            title: 'Workout days',
            subtitle:
                'Backed up to your sheet\'s "WorkoutDays" tab. Push, Pull, '
                'and Legs start out seeded for you but are ordinary days you '
                'can rename, edit, or delete like any other — name your own '
                'anything you like and pick which muscles belong to it. Tap '
                'the hourglass to mark a day temporary (one you only do once '
                'in a while) — the widget\'s "Next" workout skips it. '
                'Tap the checklist to plan a day\'s exercises ahead.',
            children: [
              ReorderableListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                onReorder: (oldIndex, newIndex) {
                  HapticFeedback.lightImpact();
                  ref
                      .read(workoutDayDefsProvider.notifier)
                      .reorder(oldIndex, newIndex);
                },
                children: [
                  for (var i = 0; i < dayDefs.length; i++)
                    ListTile(
                      key: ValueKey(dayDefs[i].id),
                      dense: true,
                      leading: ReorderableDragStartListener(
                        index: i,
                        child: const Icon(Icons.drag_handle),
                      ),
                      title: Text(dayDefs[i].label),
                      subtitle: Text(
                        [
                          if (temporaryDayIds.contains(dayDefs[i].id))
                            'Temporary · skipped in Next',
                          if ((workoutPlans[dayDefs[i].id] ?? const []).isNotEmpty)
                            'Plan: ${workoutPlans[dayDefs[i].id]!.length} exercises',
                          dayDefs[i].muscleGroups
                              .map((g) => g.sheetHeader)
                              .join(', '),
                        ].join('\n'),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Plan this workout',
                            icon: const Icon(Icons.event_note_outlined),
                            onPressed: () => Navigator.of(context).push(
                              AppPageRoute(
                                builder: (_) =>
                                    PlannedWorkoutScreen(day: dayDefs[i]),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Temporary — skipped in Next',
                            icon: temporaryDayIds.contains(dayDefs[i].id)
                                ? Icon(
                                    Icons.hourglass_bottom,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                  )
                                : const Icon(Icons.hourglass_empty),
                            onPressed: () {
                              HapticFeedback.lightImpact();
                              ref
                                  .read(temporaryDayIdsProvider.notifier)
                                  .toggle(dayDefs[i].id);
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () async {
                              final result = await showAddWorkoutDayDialog(
                                context,
                                existing: dayDefs[i],
                              );
                              if (result == null) return;
                              HapticFeedback.lightImpact();
                              await ref
                                  .read(workoutDayDefsProvider.notifier)
                                  .updateCustomDay(
                                    dayDefs[i].id,
                                    result.label,
                                    result.muscleGroups,
                                  );
                            },
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () {
                              HapticFeedback.lightImpact();
                              ref
                                  .read(workoutDayDefsProvider.notifier)
                                  .removeCustomDay(dayDefs[i].id);
                            },
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Add workout day'),
                  onPressed: () async {
                    final result = await showAddWorkoutDayDialog(context);
                    if (result == null) return;
                    HapticFeedback.lightImpact();
                    await ref
                        .read(workoutDayDefsProvider.notifier)
                        .addCustomDay(result.label, result.muscleGroups);
                  },
                ),
              ),
            ],
          ),
          _SettingsSection(
            title: 'Reset',
            children: [
              ListTile(
                title: const Text('Reset settings to default'),
                subtitle: const Text(
                  'Pick which local app settings to reset — does not '
                  'touch your sheet data, exercises, or workout days',
                ),
                leading: const Icon(Icons.restore),
                onTap: _resetSettingsToDefault,
              ),
            ],
          ),
          _SettingsSection(
            title: 'About',
            children: [
              ListTile(
                title: const Text('How suggestions work'),
                subtitle: const Text(
                  'Plain-language explanation of the app\'s recommendation '
                  'and trend-detection logic',
                ),
                leading: const Icon(Icons.info_outline),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const AlgorithmsInfoScreen(),
                  ),
                ),
              ),
              ListTile(
                title: const Text("What's new"),
                subtitle: const Text(
                  'Current app version and past release notes',
                ),
                leading: const Icon(Icons.new_releases_outlined),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ChangelogScreen()),
                ),
              ),
            ],
          ),
        ],
        ),
      ),
    );
  }
}

/// Visually groups a related set of settings into a card with a header,
/// replacing what used to be one flat, undifferentiated `ListView`.
class _SettingsSection extends StatelessWidget {
  const _SettingsSection({
    required this.title,
    required this.children,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, subtitle == null ? 4 : 2),
            child: Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                subtitle!,
                style: theme.textTheme.bodySmall,
              ),
            ),
          ...children,
          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

class _ThemeSwatch extends StatelessWidget {
  const _ThemeSwatch({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final AppThemePreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 88,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? theme.colorScheme.primary : theme.dividerColor,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _dot(preset.colors.appBar),
                const SizedBox(width: 4),
                _dot(preset.colors.dashboardButtons),
                const SizedBox(width: 4),
                _dot(preset.colors.logWorkoutHero),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              preset.name,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dot(Color color) => Container(
    width: 18,
    height: 18,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.black26),
    ),
  );
}
