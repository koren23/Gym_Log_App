import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/constants/muscle_groups.dart';
import 'package:gym_tracker/models/exercise.dart';
import 'package:gym_tracker/services/analysis/muscle_targets.dart';
import 'package:gym_tracker/widgets/muscle_map.dart';

void main() {
  test('own muscle is primary, listed extras secondary, primary wins', () {
    final t = muscleTargets([
      const Exercise(
        name: 'Bench',
        muscleGroup: MuscleGroup.upperChest,
        secondaryMuscleGroups: [MuscleGroup.triceps, MuscleGroup.frontDelt],
      ),
      const Exercise(name: 'Dips', muscleGroup: MuscleGroup.triceps),
    ]);
    expect(t.primary, {MuscleGroup.upperChest, MuscleGroup.triceps});
    expect(t.secondary, {MuscleGroup.frontDelt});
  });

  test('legacy or unknown muscles are not drawn', () {
    final t = muscleTargets([
      const Exercise(name: 'Old', muscleGroup: MuscleGroup.legacyChest),
      const Exercise(
        name: 'Unknown',
        muscleGroup: MuscleGroup.lats,
        muscleGroupKnown: false,
      ),
    ]);
    expect(t.primary, isEmpty);
  });

  test('colours: primary beats secondary', () {
    final c = targetColors(
      primary: [MuscleGroup.lats],
      secondary: [MuscleGroup.lats, MuscleGroup.biceps],
    );
    expect(c[MuscleGroup.lats], kMusclePrimary);
    expect(c[MuscleGroup.biceps], kMuscleSecondary);
  });

  test('level colours', () {
    expect(muscleLevelColor(0), kLevelNone);
    expect(muscleLevelColor(0.3), kLevelLow);
    expect(muscleLevelColor(0.7), kLevelNear);
    expect(muscleLevelColor(1.2), kLevelGood);
  });

  testWidgets('the map and panel draw without errors', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: WorkoutTargetPanel(
              primary: [MuscleGroup.upperChest, MuscleGroup.lats],
              secondary: [MuscleGroup.biceps],
            ),
          ),
        ),
      ),
    );
    expect(find.byType(MuscleMap), findsOneWidget);
    expect(find.text('Primary muscles'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
