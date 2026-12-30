import '../../core/constants/muscle_groups.dart';
import '../../models/exercise.dart';

/// Which muscles a set of exercises works: every exercise's own muscle is
/// primary, and the extra muscles it lists are secondary (a muscle that is
/// primary for any exercise never shows as secondary).
({Set<MuscleGroup> primary, Set<MuscleGroup> secondary}) muscleTargets(
  Iterable<Exercise> exercises,
) {
  final primary = <MuscleGroup>{};
  final secondary = <MuscleGroup>{};
  for (final e in exercises) {
    if (e.muscleGroupKnown && !e.muscleGroup.legacy) primary.add(e.muscleGroup);
    for (final s in e.secondaryMuscleGroups) {
      if (!s.legacy) secondary.add(s);
    }
  }
  secondary.removeAll(primary);
  return (primary: primary, secondary: secondary);
}
