import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/muscle_groups.dart';
import '../../core/utils/text.dart';
import '../../models/exercise.dart';
import '../../models/exercise_unit.dart';
import '../../models/planned_exercise.dart';
import '../../models/workout_day_def.dart';
import '../../providers/analysis_providers.dart';
import '../../providers/settings_providers.dart';
import '../../providers/sheet_data_providers.dart';
import '../../widgets/muscle_targets_expander.dart';

/// Where you pre-plan a workout day: which exercises, how many sets, a rep
/// range (not exact reps) and an optional target weight. With "Follow my
/// plan" switched on in the Log workout page, "Suggested next" walks this
/// list in order.
class PlannedWorkoutScreen extends ConsumerWidget {
  const PlannedWorkoutScreen({super.key, required this.day});

  final WorkoutDayDef day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(workoutPlansProvider)[day.id] ?? const [];
    final exercises = ref.watch(allKnownExercisesProvider);
    final byName = {for (final e in exercises) e.name: e};
    final notifier = ref.read(workoutPlansProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: Text('Plan: ${day.label}')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Add exercise'),
        onPressed: () => _addExercise(context, ref, plan, exercises),
      ),
      body: plan.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Nothing planned yet.\nAdd the exercises you want to do, '
                  'with sets and a rep range. Then switch on "Follow my '
                  'plan" in Log workout.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ReorderableListView(
              header: MuscleTargetsExpander(
                exerciseNames: [for (final p in plan) p.name],
              ),
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
              buildDefaultDragHandles: false,
              onReorder: (oldIndex, newIndex) {
                HapticFeedback.lightImpact();
                notifier.reorder(day.id, oldIndex, newIndex);
              },
              children: [
                for (var i = 0; i < plan.length; i++)
                  _PlanRow(
                    key: ValueKey('plan_${day.id}_${plan[i].name}'),
                    index: i,
                    entry: plan[i],
                    exercise: byName[plan[i].name],
                    onChanged: (updated) =>
                        notifier.replaceAt(day.id, i, updated),
                    onRemove: () {
                      HapticFeedback.lightImpact();
                      notifier.removeAt(day.id, i);
                    },
                  ),
              ],
            ),
    );
  }

  Future<void> _addExercise(
    BuildContext context,
    WidgetRef ref,
    List<PlannedExercise> plan,
    List<Exercise> exercises,
  ) async {
    final planned = {for (final p in plan) p.name};
    final candidates = [
      for (final e in exercises)
        if (!planned.contains(e.name) &&
            e.muscleGroupKnown &&
            !e.muscleGroup.legacy)
          e,
    ];
    final picked = await showModalBottomSheet<List<Exercise>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ExercisePicker(
        candidates: candidates,
        dayGroups: [
          for (final g in day.muscleGroups)
            if (!g.legacy) g,
        ],
      ),
    );
    if (picked == null || picked.isEmpty) return;
    final defaults = ref.read(workoutDefaultsProvider);
    HapticFeedback.lightImpact();
    await ref.read(workoutPlansProvider.notifier).addAll(day.id, [
      for (final e in picked)
        PlannedExercise(
          name: e.name,
          sets: resolveSetCount(exercise: e, defaults: defaults),
          repLow: e.repRangeLow ?? defaults.repRangeLow,
          repHigh: e.repRangeHigh ?? defaults.repRangeHigh,
        ),
    ]);
  }
}

/// Pick several exercises at once. Grouped by muscle, showing only this
/// workout day's muscles; tap a muscle chip to narrow to it, search to
/// narrow by name, and switch on "Show other muscles" to go beyond the day.
class _ExercisePicker extends StatefulWidget {
  const _ExercisePicker({required this.candidates, required this.dayGroups});

  final List<Exercise> candidates;
  final List<MuscleGroup> dayGroups;

  @override
  State<_ExercisePicker> createState() => _ExercisePickerState();
}

class _ExercisePickerState extends State<_ExercisePicker> {
  String _query = '';
  MuscleGroup? _onlyGroup;
  bool _showOthers = false;
  final List<Exercise> _selected = [];

  bool _matches(Exercise e) =>
      _query.isEmpty || e.name.toLowerCase().contains(_query.toLowerCase());

  List<Exercise> _forGroup(MuscleGroup g) => [
    for (final e in widget.candidates)
      if (e.muscleGroup == g && _matches(e)) e,
  ]..sort((a, b) => a.name.compareTo(b.name));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dayGroups = widget.dayGroups;
    final otherGroups = <MuscleGroup>[
      for (final g in {for (final e in widget.candidates) e.muscleGroup})
        if (!dayGroups.contains(g)) g,
    ]..sort((a, b) => a.sheetHeader.compareTo(b.sheetHeader));

    // Sections in the day's own muscle order, then (optionally) the rest.
    final sections = <MapEntry<MuscleGroup, List<Exercise>>>[];
    for (final g in [...dayGroups, if (_showOthers) ...otherGroups]) {
      if (_onlyGroup != null && g != _onlyGroup) continue;
      final items = _forGroup(g);
      if (items.isNotEmpty) sections.add(MapEntry(g, items));
    }
    final hiddenMatches = _showOthers
        ? 0
        : otherGroups.fold<int>(0, (n, g) => n + _forGroup(g).length);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.8,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: TextField(
                  decoration: const InputDecoration(
                    labelText: 'Search exercises',
                    isDense: true,
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) => setState(() => _query = v.trim()),
                ),
              ),
              if (dayGroups.length > 1)
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      for (final g in dayGroups)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: FilterChip(
                            label: Text(titleCase(g.sheetHeader)),
                            selected: _onlyGroup == g,
                            onSelected: (on) =>
                                setState(() => _onlyGroup = on ? g : null),
                          ),
                        ),
                    ],
                  ),
                ),
              Expanded(
                child: ListView(
                  children: [
                    for (final section in sections) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: Text(
                          titleCase(section.key.sheetHeader),
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                      for (final e in section.value)
                        CheckboxListTile(
                          dense: true,
                          title: Text(e.name),
                          value: _selected.contains(e),
                          onChanged: (on) => setState(() {
                            if (on == true) {
                              _selected.add(e);
                            } else {
                              _selected.remove(e);
                            }
                          }),
                        ),
                    ],
                    if (sections.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          hiddenMatches > 0
                              ? 'Nothing for this workout\'s muscles. '
                                    '$hiddenMatches match${hiddenMatches == 1 ? '' : 'es'} '
                                    'in other muscles: switch on "Show other '
                                    'muscles" below.'
                              : 'No exercises found.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                  ],
                ),
              ),
              SwitchListTile(
                dense: true,
                title: const Text('Show other muscles'),
                subtitle: const Text('Exercises outside this workout'),
                value: _showOthers,
                onChanged: otherGroups.isEmpty
                    ? null
                    : (v) => setState(() {
                        _showOthers = v;
                        if (!v &&
                            _onlyGroup != null &&
                            !dayGroups.contains(_onlyGroup)) {
                          _onlyGroup = null;
                        }
                      }),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _selected.isEmpty
                        ? null
                        : () => Navigator.of(context).pop(_selected),
                    child: Text(
                      _selected.isEmpty
                          ? 'Pick exercises to add'
                          : 'Add ${_selected.length} exercise${_selected.length == 1 ? '' : 's'}',
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlanRow extends StatefulWidget {
  const _PlanRow({
    super.key,
    required this.index,
    required this.entry,
    required this.exercise,
    required this.onChanged,
    required this.onRemove,
  });

  final int index;
  final PlannedExercise entry;

  /// Null when the exercise no longer exists (deleted since planning).
  final Exercise? exercise;
  final ValueChanged<PlannedExercise> onChanged;
  final VoidCallback onRemove;

  @override
  State<_PlanRow> createState() => _PlanRowState();
}

class _PlanRowState extends State<_PlanRow> {
  late final TextEditingController _weight = TextEditingController(
    text: _formatWeight(widget.entry.weight),
  );

  static String _formatWeight(double? w) {
    if (w == null) return '';
    return w == w.roundToDouble() ? '${w.toInt()}' : '$w';
  }

  @override
  void dispose() {
    _weight.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final unit = widget.exercise?.unit ?? ExerciseUnit.kg;
    final showReps = unit == ExerciseUnit.kg || unit == ExerciseUnit.bodyweight;
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ReorderableDragStartListener(
                  index: widget.index,
                  child: const Padding(
                    padding: EdgeInsets.all(8),
                    child: Icon(Icons.drag_handle),
                  ),
                ),
                Expanded(
                  child: Text(
                    entry.name,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Remove from plan',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: widget.onRemove,
                ),
              ],
            ),
            if (widget.exercise == null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                child: Text(
                  'This exercise no longer exists, so it is skipped.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(
                spacing: 20,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _Stepper(
                    label: 'Sets',
                    value: entry.sets,
                    min: 1,
                    max: 12,
                    onChanged: (v) => widget.onChanged(entry.copyWith(sets: v)),
                  ),
                  if (showReps) ...[
                    _Stepper(
                      label: 'Min reps',
                      value: entry.repLow,
                      min: 1,
                      max: 50,
                      onChanged: (v) => widget.onChanged(
                        entry.copyWith(
                          repLow: v,
                          repHigh: v > entry.repHigh ? v : entry.repHigh,
                        ),
                      ),
                    ),
                    _Stepper(
                      label: 'Max reps',
                      value: entry.repHigh,
                      min: 1,
                      max: 50,
                      onChanged: (v) => widget.onChanged(
                        entry.copyWith(
                          repHigh: v,
                          repLow: v < entry.repLow ? v : entry.repLow,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: TextField(
                controller: _weight,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText:
                      'Target weight (optional, '
                      '${unit.labelSuffix(customLabel: widget.exercise?.customUnitLabel)})',
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (text) {
                  final value = double.tryParse(text.trim());
                  widget.onChanged(
                    value == null
                        ? entry.withoutWeight()
                        : entry.copyWith(weight: value),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$label ', style: Theme.of(context).textTheme.bodyMedium),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: 'Less $label',
          icon: const Icon(Icons.remove_circle_outline),
          onPressed: value <= min ? null : () => onChanged(value - 1),
        ),
        SizedBox(
          width: 24,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: 'More $label',
          icon: const Icon(Icons.add_circle_outline),
          onPressed: value >= max ? null : () => onChanged(value + 1),
        ),
      ],
    );
  }
}
