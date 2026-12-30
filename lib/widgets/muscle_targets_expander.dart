import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/muscle_groups.dart';
import '../providers/sheet_data_providers.dart';
import '../services/analysis/muscle_targets.dart';
import 'muscle_map.dart';

/// A collapsed "Muscles targeted" row that opens the body map for a
/// workout: primary muscles red, secondary yellow, the rest grey. The
/// exercises are looked up by [exerciseNames]; if none can be resolved the
/// map falls back to [fallbackPrimary] (e.g. the workout day's muscles).
class MuscleTargetsExpander extends ConsumerWidget {
  const MuscleTargetsExpander({
    super.key,
    required this.exerciseNames,
    this.fallbackPrimary = const [],
    this.fallbackCaption = "This workout's muscles",
    this.initiallyExpanded = false,
  });

  final Iterable<String> exerciseNames;
  final Iterable<MuscleGroup> fallbackPrimary;
  final String fallbackCaption;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(allKnownExercisesProvider);
    final byName = {for (final e in all) e.name.toLowerCase(): e};
    final resolved = [
      for (final n in exerciseNames)
        if (byName[n.toLowerCase()] != null) byName[n.toLowerCase()]!,
    ];
    final targets = muscleTargets(resolved);
    final fromExercises = targets.primary.isNotEmpty;
    if (!fromExercises && fallbackPrimary.isEmpty) return const SizedBox.shrink();

    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        initiallyExpanded: initiallyExpanded,
        tilePadding: const EdgeInsets.symmetric(horizontal: 8),
        childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        leading: const Icon(Icons.accessibility_new),
        title: const Text('Muscles targeted'),
        children: [
          WorkoutTargetPanel(
            primary: fromExercises ? targets.primary : fallbackPrimary,
            secondary: fromExercises ? targets.secondary : const [],
            caption: fromExercises ? null : fallbackCaption,
          ),
        ],
      ),
    );
  }
}
