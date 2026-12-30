import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/analysis/tile_trend.dart';
import '../../core/app_page_route.dart';
import '../../core/constants/muscle_groups.dart';
import '../../core/utils/exercise_value_format.dart';
import '../../core/utils/iso_week.dart';
import '../../core/utils/text.dart';
import '../../models/analysis_result.dart';
import '../../models/exercise.dart';
import '../../models/exercise_note.dart';
import '../../models/exercise_unit.dart';
import '../../models/history_entry.dart';
import '../../models/planned_exercise.dart';
import '../../models/set_feedback.dart';
import '../../models/workout_day_def.dart';
import '../../models/workout_visit.dart';
import '../../models/year_sheet_data.dart';
import '../../providers/analysis_providers.dart';
import '../../providers/local_history_providers.dart';
import '../../providers/rest_timer_provider.dart';
import '../../providers/settings_providers.dart';
import '../../providers/sheet_data_providers.dart';
import '../../widgets/app_snack_bar.dart';
import '../../widgets/exercise_tile.dart';
import '../history/edit_visit_screen.dart';
import '../../widgets/muscle_targets_expander.dart';
import '../plan/planned_workout_screen.dart';
import 'add_new_exercise_dialog.dart';
import 'last_workout_insight_screen.dart';
import 'rating_screen.dart';

/// Which day the screen opens on. A draft with real work in it keeps its
/// own day, so an unfinished workout is never changed. A draft that is only
/// "a day was tapped" doesn't count — otherwise one stray tap on a day would
/// override the widget's "Next" workout forever. With no [initialDay] (opened
/// from inside the app) the draft's day is used, as always.
WorkoutDayDef? resolveStartDay({
  required WorkoutDayDef? draftDay,
  required bool draftHasWork,
  required WorkoutDayDef? initialDay,
}) {
  if (draftHasWork) return draftDay ?? initialDay;
  return initialDay ?? draftDay;
}

/// The next exercise to suggest from [usualOrder]: the first one that isn't
/// ticked yet and whose muscle group no ticked exercise has covered (so a
/// substitute still "counts"), else the first one that isn't ticked. Ticked
/// means ticked: with or without data, an exercise already in "Workout so
/// far" is never suggested again. Null when nothing is left.
String? suggestNextExercise({
  required List<String> usualOrder,
  required Iterable<String> ticked,
  required MuscleGroup? Function(String name) groupOf,
}) {
  final tickedSet = ticked.toSet();
  final covered = <MuscleGroup>{
    for (final name in tickedSet) ?groupOf(name),
  };
  final remaining = [
    for (final name in usualOrder)
      if (!tickedSet.contains(name)) name,
  ];
  for (final name in remaining) {
    final group = groupOf(name);
    if (group == null || !covered.contains(group)) return name;
  }
  return remaining.isEmpty ? null : remaining.first;
}

class LogWorkoutScreen extends ConsumerStatefulWidget {
  const LogWorkoutScreen({super.key, this.initialDay});

  /// Preselected day (e.g. the widget's "Next" workout), unless a restored
  /// draft has real work in it — see [resolveStartDay].
  final WorkoutDayDef? initialDay;

  @override
  ConsumerState<LogWorkoutScreen> createState() => _LogWorkoutScreenState();
}

class _LogWorkoutScreenState extends ConsumerState<LogWorkoutScreen> {
  WorkoutDayDef? _selectedDay;
  DateTime _selectedDate = DateTime.now();
  final Map<String, ExerciseDraft> _drafts = {};

  /// Checked/selected exercise names, in the order they should end up in
  /// the visit — normally the order they were checked in, but draggable
  /// (via the "Workout so far" summary) once an exercise is complete.
  final List<String> _checked = [];
  final List<Exercise> _addedExercises = [];
  final _noteController = TextEditingController();
  final _searchController = TextEditingController();
  String _searchQuery = '';

  /// Muscle categories the user has explicitly expanded in the exercise
  /// picker — kept independent of each other (no accordion coupling), and
  /// separate from the force-open-while-searching behavior in
  /// [_buildMuscleSections].
  final Set<String> _expandedMuscles = {};

  /// The exercise currently shown in "Suggested next". Ticking it moves it
  /// to "Workout so far" and a new suggestion takes its place (see
  /// [_buildMuscleSection]'s tick handler, which opens its editor there).
  String? _pinnedSuggestionName;

  /// Which checked exercises currently count as "complete" for *display*
  /// purposes (the "Workout so far" summary and "Suggested next" pinning).
  /// Deliberately refreshed only on field blur/toggle, not on every
  /// keystroke — see [_handleFieldBlur]. Publish-time validation in
  /// [_continue] always reads [ExerciseDraft.isComplete] live via
  /// `draft.toEntry()`, never this snapshot, so this is purely
  /// presentational and can't mask an incomplete exercise at publish time.
  final Set<String> _completedSnapshot = {};

  /// Exercises whose set editor is open in "Workout so far".
  final Set<String> _expandedInSummary = {};

  Timer? _saveDraftDebounce;

  @override
  void initState() {
    super.initState();
    _restoreDraft();
    final draftDay = _selectedDay;
    _selectedDay = resolveStartDay(
      draftDay: draftDay,
      draftHasWork: _draftHasWork,
      initialDay: widget.initialDay,
    );
    // A stale day-only draft (e.g. Arms) gets replaced by the widget's day.
    if (_selectedDay != draftDay) _saveDraft();
    _refreshCompletionSnapshot();
  }

  void _refreshCompletionSnapshot() {
    _completedSnapshot
      ..clear()
      ..addAll(ExerciseDraft.completedNamesFrom(_checked, _drafts));
  }

  /// The one point where completing the last field of an exercise is
  /// allowed to restructure the screen — deferring that off the completing
  /// keystroke itself is what removes the keyboard flicker/scroll jump.
  void _handleFieldBlur() {
    _saveDraftDebounce?.cancel();
    _saveDraftDebounce = null;
    setState(_refreshCompletionSnapshot);
    _saveDraft();
  }

  /// Coalesces the draft autosave across a burst of keystrokes instead of a
  /// full JSON-encode + SharedPreferences write on every character.
  void _scheduleSaveDraft() {
    _saveDraftDebounce?.cancel();
    _saveDraftDebounce = Timer(const Duration(milliseconds: 400), () {
      _saveDraftDebounce = null;
      _saveDraft();
    });
  }

  /// Whether the (restored) draft holds actual work — not just a chosen day.
  bool get _draftHasWork =>
      _checked.isNotEmpty ||
      _addedExercises.isNotEmpty ||
      _drafts.isNotEmpty ||
      _noteController.text.trim().isNotEmpty;

  void _restoreDraft() {
    final raw = ref.read(appSettingsServiceProvider).workoutDraftJson;
    if (raw == null) return;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      // A restored draft's exercises are reconstructed from this screen's
      // own minimal save shape (name/muscleGroup/unit only) — this map
      // backfills repRangeLow/repRangeHigh/setCount from the current local
      // DB record so a resumed workout keeps its suggested rep range/set
      // count for exercises that were already added before the app was
      // closed.
      final muscleByName = ref.read(exerciseMuscleByNameProvider);

      final dayId = json['day'] as String?;
      if (dayId != null) {
        // A manual search with a null fallback, not firstWhere/orElse —
        // a custom day referenced by an old draft may have since been
        // deleted in Settings, and that shouldn't discard the rest of an
        // otherwise-valid restored draft (note, checked exercises, etc).
        for (final d in ref.read(workoutDayDefsProvider)) {
          if (d.id == dayId) {
            _selectedDay = d;
            break;
          }
        }
      }

      final dateStr = json['date'] as String?;
      if (dateStr != null) {
        _selectedDate = DateTime.tryParse(dateStr) ?? DateTime.now();
      }

      _noteController.text = json['note'] as String? ?? '';

      _checked.addAll((json['checked'] as List?)?.cast<String>() ?? const []);

      for (final raw in (json['addedExercises'] as List?) ?? const []) {
        final m = raw as Map<String, dynamic>;
        final name = m['name'] as String;
        final group = MuscleGroup.values.firstWhere(
          (g) => g.name == m['muscleGroup'],
        );
        final looked = muscleByName[name.toLowerCase()];
        _addedExercises.add(
          Exercise(
            name: name,
            muscleGroup: group,
            repRangeLow: looked?.repRangeLow,
            repRangeHigh: looked?.repRangeHigh,
            setCount: looked?.setCount,
          ),
        );
      }

      // Hydrated eagerly (not lazily on first build) so every widget that
      // reads `_drafts` on the very first frame — e.g. the "Workout so
      // far" summary — already sees the restored data instead of an empty
      // map that only fills in once something else triggers a rebuild.
      final defaults = ref.read(workoutDefaultsProvider);
      final exercisesJson =
          json['exercises'] as Map<String, dynamic>? ?? const {};
      for (final entry in exercisesJson.entries) {
        final data = entry.value as Map<String, dynamic>;
        final group = MuscleGroup.values.firstWhere(
          (g) => g.name == data['muscleGroup'],
        );
        final unit = ExerciseUnit.values.firstWhere(
          (u) => u.name == data['unit'],
          orElse: () => ExerciseUnit.kg,
        );
        final looked = muscleByName[entry.key.toLowerCase()];
        final restoredExercise = Exercise(
          name: entry.key,
          muscleGroup: group,
          unit: unit,
          customUnitLabel: data['customUnitLabel'] as String?,
          repRangeLow: looked?.repRangeLow,
          repRangeHigh: looked?.repRangeHigh,
          setCount: looked?.setCount,
        );
        final draft = ExerciseDraft(
          restoredExercise,
          setCount: resolveSetCount(
            exercise: restoredExercise,
            defaults: defaults,
          ),
          repRangeLow: restoredExercise.repRangeLow ?? defaults.repRangeLow,
          repRangeHigh: restoredExercise.repRangeHigh ?? defaults.repRangeHigh,
        );
        draft.loadSets(
          weights: (data['setWeights'] as List)
              .map((w) => (w as num?)?.toDouble())
              .toList(),
          reps:
              (data['setReps'] as List?)
                  ?.map((r) => (r as num?)?.toInt())
                  .toList() ??
              List<int?>.filled(
                (data['setWeights'] as List).length,
                null,
                growable: true,
              ),
          approxReps: (data['setApproxReps'] as List?)?.cast<bool>(),
          setFeedback: (data['setFeedback'] as List?)
              ?.map((f) => setFeedbackFromJson(f as String?))
              .toList(),
          setNotes: (data['setNotes'] as List?)?.cast<String?>(),
        );
        draft.note = data['note'] as String?;
        _drafts[entry.key] = draft;
      }
    } catch (_) {
      // Corrupt/old-format draft — ignore and start fresh.
    }
  }

  Map<String, dynamic> _draftToJson() => {
    'day': _selectedDay?.id,
    'date': _selectedDate.toIso8601String(),
    'note': _noteController.text,
    'checked': _checked.toList(),
    'addedExercises': [
      for (final e in _addedExercises)
        {'name': e.name, 'muscleGroup': e.muscleGroup.name},
    ],
    'exercises': {
      for (final entry in _drafts.entries)
        entry.key: {
          'muscleGroup': entry.value.exercise.muscleGroup.name,
          'unit': entry.value.exercise.unit.name,
          'customUnitLabel': entry.value.exercise.customUnitLabel,
          'setWeights': entry.value.setWeights,
          'setReps': entry.value.setReps,
          'setApproxReps': entry.value.setApproxReps,
          'setFeedback': [for (final f in entry.value.setFeedback) f.name],
          'note': entry.value.note,
          'setNotes': entry.value.setNotes,
        },
    },
  };

  bool get _hasDraftContent =>
      _selectedDay != null ||
      _checked.isNotEmpty ||
      _noteController.text.trim().isNotEmpty ||
      _addedExercises.isNotEmpty;

  /// Persists (or, if the log is now empty, clears) the single draft.
  /// Called after every change so nothing is lost leaving this screen
  /// before publishing.
  void _saveDraft() {
    final service = ref.read(appSettingsServiceProvider);
    if (!_hasDraftContent) {
      service.clearWorkoutDraft();
    } else {
      service.setWorkoutDraft(jsonEncode(_draftToJson()));
    }
  }

  /// Drops [name] from "Workout so far" without touching the sheet — just
  /// unchecks it and discards its entered sets, mirroring
  /// `edit_visit_screen.dart`'s `_removeExercise`. The exercise itself isn't
  /// deleted (it stays available to check again below), only the current
  /// draft's progress on it is.
  void _removeFromCompleted(String name) {
    // Not disposed, so the snackbar's "Undo" can hand the exact same
    // draft — with everything the user
    // entered — back without losing anything.
    final removedDraft = _drafts[name];
    setState(() {
      _checked.remove(name);
      _drafts.remove(name);
      _refreshCompletionSnapshot();
    });
    _saveDraft();
    if (removedDraft == null) return;
    showAppSnackBar(
      context,
      'Removed $name from this workout',
      onUndo: () {
        setState(() {
          _checked.add(name);
          _drafts[name] = removedDraft;
          _refreshCompletionSnapshot();
        });
        _saveDraft();
      },
    );
  }

  Future<void> _confirmClear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear this log?'),
        content: const Text(
          "This discards everything you've entered so far. This cannot be undone.",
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
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    _saveDraftDebounce?.cancel();
    _saveDraftDebounce = null;
    setState(() {
      _selectedDay = null;
      _selectedDate = DateTime.now();
      for (final draft in _drafts.values) {
        draft.dispose();
      }
      _drafts.clear();
      _checked.clear();
      _addedExercises.clear();
      _pinnedSuggestionName = null;
      _completedSnapshot.clear();
      _expandedInSummary.clear();
      _noteController.clear();
      _searchController.clear();
      _searchQuery = '';
    });
    await ref.read(appSettingsServiceProvider).clearWorkoutDraft();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2015),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked == null) return;
    setState(() => _selectedDate = picked);
    _saveDraft();
  }

  void _selectDay(WorkoutDayDef d) {
    setState(() {
      _selectedDay = d;
      _pinnedSuggestionName = null;
    });
    _saveDraft();
  }

  /// Up to the last 2 visits for [day] (most-recent first) — the window
  /// "usual" patterns (starter exercise, what follows X, common exercises)
  /// are computed over. Kept deliberately short so the suggestion tracks
  /// your actual current order (what you did last time, or the time before)
  /// instead of being diluted/outvoted by an older order from further back.
  /// Works for any day (legacy-linked or a fully custom muscle set) via
  /// [historyEntryBelongsToDay].
  List<HistoryEntry> _recentVisitsFor(WorkoutDayDef day) {
    final visits = ref.read(localVisitsProvider).value;
    if (visits == null) return const [];
    final dayDefs = ref.read(workoutDayDefsProvider);
    return buildHistoryEntries(visits)
        .where((e) => historyEntryBelongsToDay(e, day, dayDefs))
        .take(2)
        .toList();
  }

  /// The most frequent name in [names]; ties broken by whichever occurs in
  /// the most recent of [recentVisitsMostRecentFirst].
  String? _modeOfNames(
    List<String> names,
    List<HistoryEntry> recentVisitsMostRecentFirst,
  ) {
    if (names.isEmpty) return null;
    final counts = <String, int>{};
    for (final n in names) {
      counts[n] = (counts[n] ?? 0) + 1;
    }
    final maxCount = counts.values.reduce((a, b) => a > b ? a : b);
    final candidates = counts.entries
        .where((e) => e.value == maxCount)
        .map((e) => e.key)
        .toSet();
    if (candidates.length == 1) return candidates.first;
    for (final visit in recentVisitsMostRecentFirst) {
      for (final name in visit.exerciseNames) {
        if (candidates.contains(name)) return name;
      }
    }
    return candidates.first;
  }

  /// Reconstructs the full "usual order" of exercises for [day] by chasing
  /// the modal successor chain (the same one-step logic [_modeOfNames]-based
  /// lookahead used to rely on) repeatedly instead of just once: starting
  /// from the modal starter exercise, repeatedly find what usually follows
  /// the current exercise, stopping on a repeat (cycle guard) or once no
  /// successor pattern exists. Returns an empty list if recent history has
  /// nothing usable.
  List<String> _usualOrderFor(
    WorkoutDayDef day,
    List<HistoryEntry> recentVisits,
  ) {
    if (recentVisits.isEmpty) return const [];
    final order = <String>[];
    final used = <String>{};

    final starters = [
      for (final v in recentVisits)
        if (v.exerciseNames.isNotEmpty) v.exerciseNames.first,
    ];
    String? current = _modeOfNames(starters, recentVisits);
    while (current != null && used.add(current)) {
      order.add(current);
      final successors = <String>[];
      for (final v in recentVisits) {
        final idx = v.exerciseNames.indexOf(current);
        if (idx != -1 && idx + 1 < v.exerciseNames.length) {
          successors.add(v.exerciseNames[idx + 1]);
        }
      }
      current = _modeOfNames(
        successors.where((n) => !used.contains(n)).toList(),
        recentVisits,
      );
    }
    return order;
  }

  /// The muscle group [name] trains — [Exercise.muscleGroup] is already
  /// the single authoritative source as of v3.0.0 (resolved once at sheet
  /// import time), so [muscleByName] only needs consulting for exercises
  /// outside [availableExercises] itself.
  MuscleGroup? _muscleGroupOf(
    String name,
    List<Exercise> availableExercises,
    Map<String, Exercise> muscleByName,
  ) {
    final exercise = _findByName(availableExercises, name);
    if (exercise == null) return null;
    return muscleByName[name.toLowerCase()]?.muscleGroup ??
        exercise.muscleGroup;
  }

  /// Tiered "what should I log next for [day]" recommendation:
  ///  1. Reconstruct the full usual order for the day, then walk it in
  ///     order for the first not-yet-checked exercise whose muscle group
  ///     hasn't already been covered this session by something else
  ///     (skips a muscle you already trained via a substitute, and — since
  ///     the walk is over the *full* order rather than "whatever follows
  ///     the last thing done" — correctly recommends whatever you skipped
  ///     if you did your usual exercises out of order).
  ///  2. If every remaining exercise in the usual order is already
  ///     muscle-covered, suggest the first remaining one anyway rather than
  ///     suggesting nothing.
  ///  3. If there's no usual order at all (or everything in it is already
  ///     checked off), fall back to the most commonly done not-yet-checked
  ///     exercise for this day.
  /// Returns null if recent history has nothing usable (caller falls back
  /// to the first not-yet-checked exercise in that case).
  String? _suggestedNextExerciseName(
    WorkoutDayDef day,
    List<Exercise> availableExercises,
    Map<String, Exercise> muscleByName,
  ) {
    final recentVisits = _recentVisitsFor(day);

    final usualOrder = _usualOrderFor(day, recentVisits);
    if (usualOrder.isNotEmpty) {
      final next = suggestNextExercise(
        usualOrder: usualOrder,
        ticked: _checked,
        groupOf: (name) =>
            _muscleGroupOf(name, availableExercises, muscleByName),
      );
      if (next != null) return next;
    }

    if (recentVisits.isEmpty) return null;
    final allNames = [
      for (final v in recentVisits) ...v.exerciseNames,
    ].where((n) => !_checked.contains(n)).toList();
    return _modeOfNames(allNames, recentVisits);
  }

  /// Last-resort fallback when recent history gives no usable pattern
  /// (brand new day, or everything it suggests is already ticked): the
  /// first not-yet-checked exercise, in the same muscle-then-name order
  /// the checklist itself renders in.
  String? _fallbackFirstUnchecked(
    List<Exercise> availableExercises,
    Map<String, Exercise> muscleByName,
  ) {
    final sorted = List<Exercise>.of(availableExercises)
      ..sort((a, b) {
        final ma =
            muscleByName[a.name.toLowerCase()]?.muscleGroup.sheetHeader ??
            a.muscleGroup.sheetHeader;
        final mb =
            muscleByName[b.name.toLowerCase()]?.muscleGroup.sheetHeader ??
            b.muscleGroup.sheetHeader;
        final cmp = ma.toLowerCase().compareTo(mb.toLowerCase());
        return cmp != 0 ? cmp : a.name.compareTo(b.name);
      });
    for (final e in sorted) {
      if (!_checked.contains(e.name)) return e.name;
    }
    return null;
  }

  Exercise? _findByName(List<Exercise> exercises, String name) {
    for (final e in exercises) {
      if (e.name == name) return e;
    }
    return null;
  }

  /// The name to show in "Suggested next" this build. Never a ticked
  /// exercise: once it's ticked it lives in "Workout so far", with or
  /// without data. Follows the user's plan while "Follow my plan" is on,
  /// the usual algorithm otherwise.
  String? _resolveSuggestion(
    WorkoutDayDef day,
    List<Exercise> availableExercises,
    Map<String, Exercise> muscleByName,
    List<Exercise> allExercises,
  ) {
    // The toggle picks one of two sources, never a mix: with "Follow my plan"
    // on, only the plan's next unticked exercise is suggested (nothing once
    // it is all ticked); with it off, the usual algorithm runs as always.
    final activePlan = _activePlan();
    final String? fresh;
    if (activePlan.isNotEmpty) {
      fresh = nextPlannedExercise(
        activePlan,
        _checked,
        knownNames: {for (final e in allExercises) e.name},
        // A swap (lat pulldown machine for lat pulldown) fills the slot of
        // the same muscle, so the suggestion moves on to the next open one.
        groupOf: (name) => _muscleGroupOf(name, allExercises, muscleByName),
      )?.name;
    } else {
      fresh =
          _suggestedNextExerciseName(day, availableExercises, muscleByName) ??
          _fallbackFirstUnchecked(availableExercises, muscleByName);
    }
    _pinnedSuggestionName = fresh;
    return fresh;
  }

  /// Reorders the "Workout so far" summary, which lists every checked
  /// exercise, so this is the order of [_checked] itself.
  void _reorderCompleted(int oldIndex, int newIndex) {
    final names = _summaryNames;
    if (newIndex > oldIndex) newIndex -= 1;
    final moved = names.removeAt(oldIndex);
    names.insert(newIndex, moved);
    setState(() {
      _checked
        ..removeWhere(names.contains)
        ..insertAll(0, names);
    });
    _saveDraft();
  }

  /// Every exercise being logged — finished or only just started.
  List<String> get _summaryNames =>
      _checked.where(_drafts.containsKey).toList();

  ExerciseDraft _draftFor(Exercise exercise) => _drafts.putIfAbsent(exercise.name, () {
    final defaults = ref.read(workoutDefaultsProvider);
    final plan = _plannedFor(exercise.name);
    final draft = ExerciseDraft(
      exercise,
      setCount:
          plan?.sets ?? resolveSetCount(exercise: exercise, defaults: defaults),
      repRangeLow: plan?.repLow ?? exercise.repRangeLow ?? defaults.repRangeLow,
      repRangeHigh:
          plan?.repHigh ?? exercise.repRangeHigh ?? defaults.repRangeHigh,
    );
    draft.plan = plan;
    _applyPendingSuggestionIfAny(exercise, draft);
    return draft;
  });

  /// The plan being followed for the selected day: empty unless the "Follow
  /// my plan" toggle is on for it.
  List<PlannedExercise> _activePlan() {
    final day = _selectedDay;
    if (day == null) return const [];
    if (!ref.read(planEnabledDayIdsProvider).contains(day.id)) return const [];
    return ref.read(workoutPlansProvider)[day.id] ?? const [];
  }

  PlannedExercise? _plannedFor(String name) {
    for (final p in _activePlan()) {
      if (p.name == name) return p;
    }
    return null;
  }

  /// Keeps every draft's plan line in step with the plan (edited, switched
  /// off, or switched on) without touching anything the user entered.
  void _syncDraftPlans() {
    final plan = _activePlan();
    for (final d in _drafts.values) {
      PlannedExercise? match;
      for (final p in plan) {
        if (p.name == d.exercise.name) {
          match = p;
          break;
        }
      }
      d.plan = match;
    }
  }

  /// Switching the plan on or off: exercises not ticked yet are rebuilt, so
  /// they pick up (or drop) the planned sets and rep range. Ticked ones keep
  /// everything the user already entered.
  void _onPlanToggled() {
    final stale = [
      for (final e in _drafts.entries)
        if (!_checked.contains(e.key)) e.value,
    ];
    setState(() {
      _drafts.removeWhere((name, _) => !_checked.contains(name));
      _pinnedSuggestionName = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final d in stale) {
        d.dispose();
      }
    });
  }

  /// Applies (and consumes) an accepted suggestion for [exercise] — see
  /// `PendingSuggestionsNotifier`/`SuggestionCard`. [SuggestionKind
  /// .changeExercise]/[SuggestionKind.changeWorkoutDay] are handled
  /// elsewhere ([_exercisesForDay], directly), not here.
  void _applyPendingSuggestionIfAny(Exercise exercise, ExerciseDraft draft) {
    final pending = ref.read(pendingSuggestionsProvider)[exercise.name];
    if (pending == null ||
        pending.kind == SuggestionKind.changeExercise ||
        pending.kind == SuggestionKind.changeWorkoutDay) {
      return;
    }
    draft.applyPendingSuggestion(pending);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(pendingSuggestionsProvider.notifier).consume(exercise.name);
    });
  }

  /// Defense in depth for the unit-round-trip bug: whenever an in-progress
  /// draft's `Exercise` disagrees with what the sheet currently says about
  /// its unit (e.g. a stale kg-default that survived an app-restart draft
  /// restore), the live sheet value always wins. Safe to call every build
  /// — `ExerciseDraft.exercise` is deliberately mutable for exactly this
  /// kind of in-place relabeling (see its doc comment).
  void _reconcileDraftUnitsWithSnapshot(List<Exercise> availableExercises) {
    for (final live in availableExercises) {
      final draft = _drafts[live.name];
      if (draft == null) continue;
      if (draft.exercise.unit != live.unit ||
          draft.exercise.customUnitLabel != live.customUnitLabel) {
        draft.exercise = live;
      }
    }
  }

  /// Per-set weights actually logged last time, e.g. `[50, 70, 80]` — falls
  /// back to the single pre-averaged value for a legacy visit logged before
  /// per-set tracking existed (empty `actualWeightsPerSet`).
  List<double> _previousWeightsFor(
    String exerciseName,
    List<MetaRow> visits,
  ) {
    return previousActualWeights(
      visits: visits,
      exerciseName: exerciseName,
    );
  }

  @override
  void dispose() {
    if (_saveDraftDebounce != null) {
      _saveDraftDebounce!.cancel();
      _saveDraft();
    }
    for (final draft in _drafts.values) {
      draft.dispose();
    }
    _noteController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final muscleByName = ref.watch(exerciseMuscleByNameProvider);
    final visits = ref.watch(localVisitsProvider).value;
    final exercises = ref.watch(allKnownExercisesProvider);
    final day = _selectedDay;
    final groups = day?.muscleGroups ?? const <MuscleGroup>[];
    final dayDefs = ref.watch(workoutDayDefsProvider);

    final selectedCount = _checked.length;

    final availableExercises = day == null
        ? const <Exercise>[]
        : _exercisesForDay(exercises, groups);
    _reconcileDraftUnitsWithSnapshot(availableExercises);
    // Watched so the page reacts to the toggle and to plan edits.
    ref.watch(planEnabledDayIdsProvider);
    ref.watch(workoutPlansProvider);
    _syncDraftPlans();
    final suggestedNextName = day == null
        ? null
        : _resolveSuggestion(day, availableExercises, muscleByName, exercises);
    final suggestedExercise = suggestedNextName == null
        ? null
        : _findByName(availableExercises, suggestedNextName) ??
              _findByName(exercises, suggestedNextName);
    final summaryNames = _summaryNames;

    // Computed once per build (not per tile) — the trend stripe on each
    // ExerciseTile. Reuses analyzeExercises, the same batch analysis entry
    // point the post-save/last-workout insight screens already use.
    final findings = visits == null
        ? const <AnalysisFinding>[]
        : analyzeExercises(
            visits: visits,
            exercises: exercises,
            exerciseNames: [for (final e in availableExercises) e.name],
            bodyWeightEntries: ref.watch(bodyWeightEntriesProvider),
          );
    final trendByName = <String, TileTrend>{
      for (final f in findings) f.subjectName: classifyTrend(f),
    };

    final restTimer = ref.watch(restTimerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Log workout')),
      floatingActionButton: FloatingActionButton.extended(
        icon: Icon(
          restTimer.isRunning
              ? Icons.stop
              : restTimer.hasResult
              ? Icons.refresh
              : Icons.timer_outlined,
        ),
        label: Text(
          restTimer.isRunning || restTimer.hasResult
              ? _formatRestTimer(restTimer.elapsed)
              : 'Rest timer',
        ),
        backgroundColor: restTimer.isRunning
            ? Theme.of(context).colorScheme.errorContainer
            : restTimer.hasResult
            ? Theme.of(context).colorScheme.secondaryContainer
            : null,
        foregroundColor: restTimer.isRunning
            ? Theme.of(context).colorScheme.onErrorContainer
            : restTimer.hasResult
            ? Theme.of(context).colorScheme.onSecondaryContainer
            : null,
        onPressed: () {
          final notifier = ref.read(restTimerProvider.notifier);
          if (restTimer.isRunning) {
            notifier.stop();
          } else if (restTimer.hasResult) {
            notifier.reset();
          } else {
            notifier.start();
          }
        },
      ),
      body: SafeArea(
        top: false,
        child: CustomScrollView(
        slivers: [
                SliverToBoxAdapter(
                  key: const ValueKey('sliver_day_chips'),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final d in dayDefs) ...[
                            SizedBox(
                              width: 84,
                              child: _DayChip(
                                day: d,
                                selected: day?.id == d.id,
                                onTap: () => _selectDay(d),
                              ),
                            ),
                            if (d != dayDefs.last) const SizedBox(width: 10),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                if (day != null && summaryNames.isNotEmpty)
                  SliverToBoxAdapter(
                    key: const ValueKey('sliver_completed_summary'),
                    child: _CompletedSummary(
                      names: summaryNames,
                      drafts: _drafts,
                      completed: _completedSnapshot,
                      expanded: _expandedInSummary,
                      onToggleExpanded: (name) => setState(() {
                        if (!_expandedInSummary.remove(name)) {
                          _expandedInSummary.add(name);
                        }
                      }),
                      previousFor: (name) => visits == null
                          ? null
                          : previousLoggedSets(
                              visits: visits,
                              exerciseName: name,
                            ),
                      onReorder: _reorderCompleted,
                      onChanged: () {
                        setState(() {});
                        _scheduleSaveDraft();
                      },
                      onFocusLost: _handleFieldBlur,
                      onRemove: _removeFromCompleted,
                    ),
                  ),
                if (day != null)
                  SliverToBoxAdapter(
                    key: const ValueKey('sliver_day_controls'),
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              icon: const Icon(Icons.calendar_today, size: 16),
                              label: Text(
                                DateUtils.isSameDay(
                                      _selectedDate,
                                      DateTime.now(),
                                    )
                                    ? 'Today'
                                    : '${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}',
                              ),
                              onPressed: _pickDate,
                            ),
                          ),
                        ),
                        MuscleTargetsExpander(
                          exerciseNames: _checked,
                          fallbackPrimary: day.muscleGroups,
                        ),
                        _PlanBar(day: day, onToggled: _onPlanToggled),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Row(
                            children: [
                              TextButton.icon(
                                icon: const Icon(Icons.add),
                                label: const Text('Add new exercise'),
                                onPressed: () async {
                                  final result = await showAddNewExerciseDialog(
                                    context,
                                    muscleGroupOptions: day.muscleGroups,
                                  );
                                  // This call site never passes `existing:`,
                                  // so the dialog can't return a delete here.
                                  final newExercise = result?.exercise;
                                  if (newExercise == null) return;
                                  setState(
                                    () => _addedExercises.add(newExercise),
                                  );
                                  _saveDraft();

                                  await ref
                                      .read(snapshotProvider.notifier)
                                      .addExercise(newExercise);
                                },
                              ),
                              const Spacer(),
                              TextButton.icon(
                                icon: const Icon(Icons.insights_outlined),
                                label: Text('Last ${day.label} day'),
                                onPressed: () => Navigator.of(context).push(
                                  AppPageRoute(
                                    builder: (_) =>
                                        LastWorkoutInsightScreen(day: day),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                          child: TextField(
                            controller: _noteController,
                            decoration: const InputDecoration(
                              labelText: 'Note (optional)',
                              hintText: 'e.g. felt tired, gym was crowded...',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (_) => _saveDraft(),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          child: TextField(
                            controller: _searchController,
                            decoration: InputDecoration(
                              labelText: 'Search exercises',
                              isDense: true,
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.search),
                              suffixIcon: _searchQuery.isEmpty
                                  ? null
                                  : IconButton(
                                      icon: const Icon(Icons.clear),
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() => _searchQuery = '');
                                      },
                                    ),
                            ),
                            onChanged: (v) => setState(
                              () => _searchQuery = v.trim().toLowerCase(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (day == null)
                  const SliverFillRemaining(
                    key: ValueKey('sliver_empty_state'),
                    child: Center(child: Text('Pick a day to start.')),
                  )
                else
                  SliverPadding(
                    key: const ValueKey('sliver_exercise_list'),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        if (suggestedExercise != null)
                          _buildMuscleSection(
                            context,
                            'Suggested next',
                            [suggestedExercise],
                            visits ?? const <MetaRow>[],
                            trendByName,
                            sectionKey: const ValueKey('section_suggested'),
                            collapsible: false,
                          ),
                        ..._buildMuscleSections(
                          context,
                          availableExercises,
                          muscleByName,
                          visits ?? const <MetaRow>[],
                          trendByName,
                          // Already shown above under "Suggested next" — don't
                          // also render it here, so the list's shape doesn't
                          // change out from under the user the moment a
                          // keystroke completes it and the suggestion moves on.
                          excludeName: suggestedExercise?.name,
                        ),
                      ]),
                    ),
                  ),
        ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Row(
            children: [
              OutlinedButton(
                onPressed: _hasDraftContent ? _confirmClear : null,
                child: const Text('Clear log'),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: selectedCount == 0 ? null : _continue,
                  child: Text('Publish log ($selectedCount)'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatRestTimer(Duration elapsed) {
    final minutes = elapsed.inMinutes.toString().padLeft(2, '0');
    final seconds = (elapsed.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  /// All of the selected day's exercises (every known exercise whose
  /// resolved [Exercise.muscleGroup] is one of [groups], plus whatever's
  /// been added this session but not yet persisted), not yet filtered by
  /// search. [Exercise.muscleGroup] is already the single authoritative
  /// muscle source as of v3.0.0 (resolved once at sheet import time), so
  /// this needs no separate "Exercises tab" bonus-inclusion pass anymore.
  List<Exercise> _exercisesForDay(
    List<Exercise> allExercises,
    List<MuscleGroup> groups,
  ) {
    final exercises = <Exercise>[
      for (final e in allExercises)
        if (e.muscleGroupKnown &&
            !e.muscleGroup.legacy &&
            groups.contains(e.muscleGroup))
          e,
    ];
    final existingNames = exercises.map((e) => e.name.toLowerCase()).toSet();
    for (final added in _addedExercises) {
      if (!groups.contains(added.muscleGroup)) continue;
      if (existingNames.contains(added.name.toLowerCase())) continue;
      exercises.add(added);
      existingNames.add(added.name.toLowerCase());
    }

    // A pending SuggestionKind.changeExercise swap: substitute the accepted
    // replacement in place of the original, so it's what actually shows up
    // to log next time this day is opened — rather than just a message the
    // user has to remember to act on themselves.
    final pending = ref.watch(pendingSuggestionsProvider);
    final consumedNames = <String>[];
    for (var i = 0; i < exercises.length; i++) {
      final suggestion = pending[exercises[i].name];
      if (suggestion == null ||
          suggestion.kind != SuggestionKind.changeExercise ||
          suggestion.replacementExercise == null) {
        continue;
      }
      final replacement = suggestion.replacementExercise!;
      final alreadyPresent = exercises.any(
        (e) => e.name.toLowerCase() == replacement.name.toLowerCase(),
      );
      if (!alreadyPresent) exercises[i] = replacement;
      consumedNames.add(suggestion.subjectExerciseName);
    }
    if (consumedNames.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        for (final name in consumedNames) {
          ref.read(pendingSuggestionsProvider.notifier).consume(name);
        }
        showAppSnackBar(
          context,
          'Swapped in a suggested exercise for this day.',
        );
      });
    }
    return exercises;
  }

  /// Groups [exercises] by muscle (from the "Exercises" reference tab when
  /// known — falling back to the broader matrix-tab [MuscleGroup] for
  /// exercises not yet listed there), sorted alphabetically by muscle
  /// name, and applies the current search filter.
  List<Widget> _buildMuscleSections(
    BuildContext context,
    List<Exercise> exercises,
    Map<String, Exercise> muscleByName,
    List<MetaRow> visits,
    Map<String, TileTrend> trendByName, {
    String? excludeName,
  }) {
    final searchActive = _searchQuery.isNotEmpty;
    final filtered = exercises.where(
      (e) =>
          (_searchQuery.isEmpty ||
              e.name.toLowerCase().contains(_searchQuery)) &&
          e.name != excludeName,
    );

    final byMuscle = <String, List<Exercise>>{};
    for (final exercise in filtered) {
      final muscle =
          muscleByName[exercise.name.toLowerCase()]?.muscleGroup.sheetHeader ??
          exercise.muscleGroup.sheetHeader;
      byMuscle.putIfAbsent(muscle, () => []).add(exercise);
    }
    final muscleNames = byMuscle.keys.toList()..sort();

    return [
      for (final muscle in muscleNames)
        _buildMuscleSection(
          context,
          muscle,
          byMuscle[muscle]!,
          visits,
          trendByName,
          // Keying on searchActive forces the tile to be recreated — and
          // thus re-seeded from `expanded` — the moment a search starts or
          // is cleared; ExpansionTile otherwise only reads
          // initiallyExpanded once per State lifetime, so toggling it
          // alone wouldn't force a match's category open.
          sectionKey: ValueKey('section_${muscle}_$searchActive'),
          expanded: searchActive || _expandedMuscles.contains(muscle),
          onExpansionChanged: (open) => setState(() {
            if (open) {
              _expandedMuscles.add(muscle);
            } else {
              _expandedMuscles.remove(muscle);
            }
          }),
        ),
    ];
  }

  Widget _buildMuscleSection(
    BuildContext context,
    String muscle,
    List<Exercise> exercises,
    List<MetaRow> visits,
    Map<String, TileTrend> trendByName, {
    Key? sectionKey,
    bool collapsible = true,
    bool expanded = false,
    ValueChanged<bool>? onExpansionChanged,
  }) {
    final header = Text(
      titleCase(muscle),
      style: Theme.of(
        context,
      ).textTheme.labelLarge?.copyWith(color: Theme.of(context).colorScheme.primary),
    );
    final tiles = [
      for (final exercise in exercises)
        ExerciseTile(
          // GlobalObjectKey (not ValueKey): when this exercise is pinned
          // as "Suggested next" and unpins itself mid-keystroke (see
          // _resolveSuggestion), it moves to a different Column next
          // build. A plain key can't follow an Element across parents, so
          // it gets disposed/reinflated, dropping focus and cutting off
          // the keystroke. Safe as a GlobalKey since _buildMuscleSections
          // already excludes the pinned exercise from the normal list.
          key: GlobalObjectKey(exercise.name),
          draft: _draftFor(exercise),
          previousWeights: _previousWeightsFor(exercise.name, visits),
          previous: previousLoggedSets(
            visits: visits,
            exerciseName: exercise.name,
          ),
          editorShownAbove:
              _expandedInSummary.contains(exercise.name) &&
              _checked.contains(exercise.name),
          trend: trendByName[exercise.name] ?? TileTrend.unknown,
          selected: _checked.contains(exercise.name),
          onToggle: (v) {
            if (v) HapticFeedback.selectionClick();
            setState(() {
              if (v) {
                if (!_checked.contains(exercise.name)) {
                  // Ticking the suggestion moves it to "Workout so far":
                  // open its set fields there so typing carries on.
                  if (exercise.name == _pinnedSuggestionName) {
                    _expandedInSummary.add(exercise.name);
                  }
                  _checked.add(exercise.name);
                }
              } else {
                _checked.remove(exercise.name);
                _expandedInSummary.remove(exercise.name);
              }
              _refreshCompletionSnapshot();
            });
            _saveDraft();
          },
          onChanged: () {
            setState(() {});
            _scheduleSaveDraft();
          },
          onFocusLost: _handleFieldBlur,
          allExerciseNames: ref
              .watch(allKnownExercisesProvider)
              .map((e) => e.name)
              .toList(),
          onMachineVariantChosen: (newExercise) =>
              _replaceExerciseWithMachineVariant(exercise, newExercise),
        ),
    ];

    if (!collapsible) {
      return Column(
        key: sectionKey,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 4),
            child: header,
          ),
          ...tiles,
        ],
      );
    }

    return ExpansionTile(
      key: sectionKey,
      initiallyExpanded: expanded,
      onExpansionChanged: onExpansionChanged,
      tilePadding: EdgeInsets.zero,
      childrenPadding: EdgeInsets.zero,
      title: header,
      children: tiles,
    );
  }

  /// Swaps [oldExercise] for a "different machine" variant [newExercise]
  /// (see `machine_label_dialog.dart`) — a logically distinct exercise, not
  /// a rename, so it gets a fresh draft (no carried-over entered sets) and
  /// is persisted via the same muscle/unit sheet-append path as the
  /// "Add new exercise" button uses for a brand-new name.
  Future<void> _replaceExerciseWithMachineVariant(
    Exercise oldExercise,
    Exercise newExercise,
  ) async {
    setState(() {
      final wasChecked = _checked.remove(oldExercise.name);
      _drafts.remove(oldExercise.name);
      _addedExercises.removeWhere((e) => e.name == oldExercise.name);
      _addedExercises.add(newExercise);
      if (wasChecked) _checked.add(newExercise.name);
    });
    _saveDraft();

    await ref.read(snapshotProvider.notifier).addExercise(newExercise);
  }

  /// The already-logged visit on [_selectedDate], if any — used to enforce
  /// one workout per calendar day rather than letting a second visit the
  /// same day quietly coexist (which is exactly what produced the
  /// cross-day contamination this app used to have).
  MetaRow? _existingVisitOnSelectedDate() {
    final snapshot = ref.read(snapshotProvider).value?.snapshot;
    final year = snapshot?.yearData[isoWeekYear(_selectedDate)];
    for (final m in year?.metaRows ?? const <MetaRow>[]) {
      if (DateUtils.isSameDay(m.date, _selectedDate)) return m;
    }
    return null;
  }

  Future<void> _showAlreadyLoggedDialog(MetaRow existing) async {
    final formattedDate =
        '${existing.date.year}-${existing.date.month.toString().padLeft(2, '0')}-'
        '${existing.date.day.toString().padLeft(2, '0')}';
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Already logged that day'),
        content: Text(
          "You've already logged a workout on $formattedDate. Log only "
          'one workout per day — edit that visit instead, or pick a '
          'different date.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              Navigator.of(context).push(
                AppPageRoute(
                  builder: (_) => EditVisitScreen(
                    metaRow: existing,
                    initialNote: existing.note,
                  ),
                ),
              );
            },
            child: const Text('Edit that visit'),
          ),
        ],
      ),
    );
  }

  void _continue() {
    final existingVisit = _existingVisitOnSelectedDate();
    if (existingVisit != null) {
      _showAlreadyLoggedDialog(existingVisit);
      return;
    }

    final entries = <ExerciseEntry>[];
    final exerciseNotes = <ExerciseNote>[];
    for (final name in _checked) {
      final draft = _drafts[name];
      final entry = draft?.toEntry();
      if (entry == null) {
        showAppSnackBar(
          context,
          'Fill in all set weights for $name.',
          isError: true,
        );
        return;
      }
      entries.add(entry);
    }
    if (entries.isEmpty) return;

    final date = _selectedDate;
    final note = _noteController.text.trim();
    final visitId = const Uuid().v4();
    for (final name in _checked) {
      final draft = _drafts[name];
      if (draft == null) continue;
      if (draft.note != null && draft.note!.isNotEmpty) {
        exerciseNotes.add(
          ExerciseNote(visitId: visitId, exerciseName: name, text: draft.note!),
        );
      }
      for (var i = 0; i < draft.setNotes.length; i++) {
        final text = draft.setNotes[i];
        if (text == null || text.isEmpty) continue;
        exerciseNotes.add(
          ExerciseNote(
            visitId: visitId,
            exerciseName: name,
            setIndex: i,
            text: text,
          ),
        );
      }
    }
    final visit = WorkoutVisit(
      visitId: visitId,
      date: date,
      isoWeek: isoWeekNumber(date),
      isoYear: isoWeekYear(date),
      entries: entries,
      note: note.isEmpty ? null : note,
      workoutDayId: _selectedDay?.id,
    );

    Navigator.of(context).push(
      AppPageRoute(
        builder: (_) => RatingScreen(visit: visit, notes: exerciseNotes),
      ),
    );
  }
}

/// "Workout so far": a live, reorderable summary of every exercise being
/// logged (finished or just started), shown at the top of the page so the final result is
/// visible without scrolling through the muscle-grouped checklist below.
/// "Follow my plan" toggle for the selected day (or a shortcut to plan it).
class _PlanBar extends ConsumerWidget {
  const _PlanBar({required this.day, required this.onToggled});

  final WorkoutDayDef day;
  final VoidCallback onToggled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(workoutPlansProvider)[day.id] ?? const [];
    final enabled = ref.watch(planEnabledDayIdsProvider).contains(day.id);
    void openPlan() => Navigator.of(
      context,
    ).push(AppPageRoute(builder: (_) => PlannedWorkoutScreen(day: day)));
    if (plan.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.event_note_outlined),
            label: Text('Plan ${day.label} workout'),
            onPressed: openPlan,
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: SwitchListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              title: const Text('Follow my plan'),
              subtitle: Text(
                '${plan.length} exercise${plan.length == 1 ? '' : 's'} planned',
              ),
              value: enabled,
              onChanged: (v) async {
                HapticFeedback.selectionClick();
                await ref
                    .read(planEnabledDayIdsProvider.notifier)
                    .setEnabled(day.id, v);
                onToggled();
              },
            ),
          ),
          IconButton(
            tooltip: 'Edit plan',
            icon: const Icon(Icons.edit_note),
            onPressed: openPlan,
          ),
        ],
      ),
    );
  }
}

class _CompletedSummary extends StatelessWidget {
  const _CompletedSummary({
    required this.names,
    required this.drafts,
    required this.completed,
    required this.expanded,
    required this.onToggleExpanded,
    required this.previousFor,
    required this.onReorder,
    required this.onChanged,
    this.onFocusLost,
    this.onRemove,
  });

  final List<String> names;
  final Map<String, ExerciseDraft> drafts;
  final Set<String> completed;
  final Set<String> expanded;
  final void Function(String name) onToggleExpanded;
  final LoggedExerciseRepRange? Function(String name) previousFor;
  final void Function(int oldIndex, int newIndex) onReorder;
  final VoidCallback onChanged;
  final VoidCallback? onFocusLost;
  final void Function(String name)? onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 4),
            child: Text(
              'Workout so far — tap an exercise to edit',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            onReorder: onReorder,
            children: [
              for (var i = 0; i < names.length; i++)
                _CompletedRow(
                  key: ValueKey(names[i]),
                  index: i,
                  name: names[i],
                  draft: drafts[names[i]]!,
                  isComplete: completed.contains(names[i]),
                  expanded: expanded.contains(names[i]),
                  onToggleExpanded: () => onToggleExpanded(names[i]),
                  previous: expanded.contains(names[i])
                      ? previousFor(names[i])
                      : null,
                  onChanged: onChanged,
                  onFocusLost: onFocusLost,
                  onRemove: onRemove == null ? null : () => onRemove!(names[i]),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CompletedRow extends StatefulWidget {
  const _CompletedRow({
    super.key,
    required this.index,
    required this.name,
    required this.draft,
    required this.isComplete,
    required this.expanded,
    required this.onToggleExpanded,
    required this.previous,
    required this.onChanged,
    this.onFocusLost,
    this.onRemove,
  });

  final bool isComplete;
  final bool expanded;
  final VoidCallback onToggleExpanded;
  final LoggedExerciseRepRange? previous;

  final int index;
  final String name;
  final ExerciseDraft draft;
  final VoidCallback onChanged;
  final VoidCallback? onFocusLost;
  final VoidCallback? onRemove;

  @override
  State<_CompletedRow> createState() => _CompletedRowState();
}

class _CompletedRowState extends State<_CompletedRow> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final draft = widget.draft;
    final setsSummary = completedRowSetsSummary(draft);
    return Dismissible(
      key: ValueKey('dismiss-${widget.name}'),
      direction: widget.onRemove == null
          ? DismissDirection.none
          : DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        color: theme.colorScheme.errorContainer,
        child: Icon(
          Icons.delete_outline,
          color: theme.colorScheme.onErrorContainer,
        ),
      ),
      onDismissed: (_) => widget.onRemove!(),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: widget.onToggleExpanded,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    ReorderableDragStartListener(
                      index: widget.index,
                      child: Icon(
                        Icons.drag_handle,
                        size: 18,
                        color: theme.colorScheme.outline,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      widget.isComplete
                          ? Icons.check_circle
                          : Icons.edit_outlined,
                      size: 18,
                      color: widget.isComplete ? Colors.green : Colors.orange,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.name,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(setsSummary, style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                    Icon(
                      widget.expanded ? Icons.expand_less : Icons.expand_more,
                      size: 20,
                      color: theme.colorScheme.outline,
                    ),
                    if (widget.onRemove != null)
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline, size: 20),
                        tooltip: 'Remove from this workout',
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          widget.onRemove!();
                        },
                      ),
                  ],
                ),
              ),
            ),
            if (widget.expanded)
              Padding(
                padding: const EdgeInsets.only(left: 26, bottom: 8),
                child: SetsEditor(
                  previous: widget.previous,
                  draft: draft,
                  onChanged: widget.onChanged,
                  onFocusLost: widget.onFocusLost,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The "Workout so far" summary line for one exercise, e.g.
/// "50.0kg×8, 55.0kg×6". A set with nothing entered reads "–"; one with reps
/// but no weight yet reads "?×6".
String completedRowSetsSummary(ExerciseDraft draft) => [
  for (var i = 0; i < draft.setWeights.length; i++)
    if (draft.setWeights[i] == null && draft.setReps[i] == null)
      '–'
    else
      '${draft.setWeights[i] == null ? '?' : formatExerciseValue(draft.exercise.unit, draft.setWeights[i]!, customLabel: draft.exercise.customUnitLabel)}×'
          '${draft.setApproxReps[i] ? '~' : ''}${draft.repsFor(i)}',
].join(', ');

const Map<WorkoutDay, List<Color>> _kDayColors = {
  WorkoutDay.push: [Color(0xFFFF8A5B), Color(0xFFFF5E7E)],
  WorkoutDay.pull: [Color(0xFF4FACFE), Color(0xFF3E7BFA)],
  WorkoutDay.legs: [Color(0xFF6DD5A8), Color(0xFF3FB68A)],
};

const Map<WorkoutDay, IconData> _kDayIcons = {
  WorkoutDay.push: Icons.arrow_upward_rounded,
  WorkoutDay.pull: Icons.arrow_downward_rounded,
  WorkoutDay.legs: Icons.directions_walk_rounded,
};

const List<Color> _kFullBodyColors = [Color(0xFFB08347), Color(0xFFC99A5B)];

/// Colors for Full Body/custom days, which have no fixed entry in
/// [_kDayColors]: Full Body gets a fixed gold look, and a custom day gets a
/// deterministic hue derived from its id, so no extra color-picker UI is
/// needed when creating one.
List<Color> _colorsForDay(WorkoutDayDef d) {
  final legacy = d.legacyDay;
  if (legacy != null) return _kDayColors[legacy]!;
  if (d.isFullBody) return _kFullBodyColors;
  final hue = (d.id.hashCode % 360).abs().toDouble();
  return [
    HSLColor.fromAHSL(1, hue, 0.55, 0.55).toColor(),
    HSLColor.fromAHSL(1, hue, 0.55, 0.4).toColor(),
  ];
}

IconData _iconForDay(WorkoutDayDef d) {
  final legacy = d.legacyDay;
  if (legacy != null) return _kDayIcons[legacy]!;
  if (d.isFullBody) return Icons.all_inclusive;
  return Icons.fitness_center;
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.day,
    required this.selected,
    required this.onTap,
  });

  final WorkoutDayDef day;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = _colorsForDay(day);
    return Material(
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            gradient: selected
                ? LinearGradient(
                    colors: colors,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            color: selected
                ? null
                : Theme.of(context).colorScheme.surfaceContainerHighest,
          ),
          child: Column(
            children: [
              Icon(
                _iconForDay(day),
                color: selected
                    ? Colors.white
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 4),
              Text(
                day.label,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: selected
                      ? Colors.white
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
