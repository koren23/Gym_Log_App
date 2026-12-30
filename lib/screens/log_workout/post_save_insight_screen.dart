import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/analysis_result.dart';
import '../../models/history_entry.dart';
import '../../models/workout_day_def.dart';
import '../../models/workout_visit.dart';
import '../../providers/analysis_providers.dart';
import '../../providers/local_history_providers.dart';
import '../../providers/settings_providers.dart';
import '../../providers/sheet_data_providers.dart';
import '../../models/planned_exercise.dart';
import '../../services/analysis/app_rating.dart';
import '../../services/analysis/stats_engine.dart';
import '../../services/analysis/xp_engine.dart';
import '../../widgets/insight_summary.dart';
import '../../widgets/muscle_targets_expander.dart';
import '../../widgets/star_rating_display.dart';
import '../root/main_shell.dart';

/// Shown right after a workout is published: a short, skimmable summary
/// (not full paragraphs) of what's trending up and what's stuck, so it's
/// quick to read standing in the gym.
class PostSaveInsightScreen extends ConsumerWidget {
  const PostSaveInsightScreen({super.key, required this.visit});

  final WorkoutVisit visit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final visits = ref.watch(localVisitsProvider).value;
    final exercises = ref.watch(allKnownExercisesProvider);

    final workoutDays = ref.watch(workoutDayDefsProvider);
    WorkoutDayDef? day;
    if (visit.workoutDayId != null) {
      for (final d in workoutDays) {
        if (d.id == visit.workoutDayId) {
          day = d;
          break;
        }
      }
    }

    final findings = visits == null
        ? const <AnalysisFinding>[]
        : analyzeExercises(
            visits: visits,
            exercises: exercises,
            exerciseNames: visit.entries.map((e) => e.exercise.name).toList(),
            bodyWeightEntries: ref.watch(bodyWeightEntriesProvider),
            settings: ref.watch(appSettingsServiceProvider),
            day: day,
          );

    WorkoutXpBreakdown? xpBreakdown;
    AppRating? appRating;
    if (visits != null) {
      final realEntries = buildHistoryEntries(visits)
          .where((e) => !e.isSynthetic)
          .toList();
      HistoryEntry? thisEntry;
      for (final entry in realEntries) {
        if (entry.metaRow.visitId == visit.visitId) {
          thisEntry = entry;
          break;
        }
      }
      if (thisEntry != null) {
        final dayId = visit.workoutDayId;
        final followed = dayId != null &&
            ref.watch(planEnabledDayIdsProvider).contains(dayId);
        final plan = followed
            ? (ref.watch(workoutPlansProvider)[dayId] ??
                  const <PlannedExercise>[])
            : const <PlannedExercise>[];
        final byName = {
          for (final e in exercises) e.name.toLowerCase(): e.muscleGroup,
        };
        appRating = computeAppRating(
          visit: thisEntry,
          realEntries: realEntries,
          prHistory: prsByExercise(realEntries),
          plan: plan,
          groupOf: (name) => byName[name.toLowerCase()],
        );
        final allVisitDates = buildHistoryEntries(visits)
            .map((e) => e.date)
            .toList();
        xpBreakdown = computeWorkoutXp(
          visit: thisEntry,
          realEntries: realEntries,
          prHistory: prsByExercise(realEntries),
          allVisitDates: allVisitDates,
        );
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Workout logged')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  children: [
                    Text(
                      'Nice work — ${visit.entries.length} exercise${visit.entries.length == 1 ? '' : 's'} logged 💪',
                      style: theme.textTheme.titleMedium,
                    ),
                    MuscleTargetsExpander(
                      exerciseNames: [
                        for (final e in visit.entries) e.exercise.name,
                      ],
                      initiallyExpanded: true,
                    ),
                    if (visit.rating != null && appRating != null) ...[
                      const SizedBox(height: 12),
                      _RatingsCard(mine: visit.rating!, app: appRating),
                    ],
                    if (xpBreakdown != null) ...[
                      const SizedBox(height: 12),
                      _XpEarnedCard(breakdown: xpBreakdown),
                    ],
                    const SizedBox(height: 16),
                    InsightSummaryList(findings: findings),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () => Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const MainShell()),
                  (route) => false,
                ),
                child: const Text('Done'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// This workout's XP total, broken into the components that earned it —
/// shown only when any bonus fired, so a plain workout doesn't get a
/// cluttered all-zero breakdown.
class _XpEarnedCard extends StatelessWidget {
  const _XpEarnedCard({required this.breakdown});

  final WorkoutXpBreakdown breakdown;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = <(String, int)>[
      ('Workout', breakdown.base),
      if (breakdown.prBonus > 0) ('New PR', breakdown.prBonus),
      if (breakdown.streakBonus > 0) ('Streak kept', breakdown.streakBonus),
      if (breakdown.improvementBonus > 0) ('Improving', breakdown.improvementBonus),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.bolt, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  '+${breakdown.total} XP',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final (label, amount) in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(label, style: theme.textTheme.bodyMedium),
                    Text('+$amount', style: theme.textTheme.bodyMedium),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Your rating, the app's rating and the overall (their average).
class _RatingsCard extends StatelessWidget {
  const _RatingsCard({required this.mine, required this.app});

  final double mine;
  final AppRating app;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget row(String label, double? stars, {bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: bold
                  ? theme.textTheme.titleMedium
                  : theme.textTheme.bodyLarge,
            ),
          ),
          if (stars == null)
            Text('—', style: theme.textTheme.bodyLarge)
          else ...[
            StarRatingDisplay(value: stars),
            const SizedBox(width: 8),
            Text(
              stars.toStringAsFixed(1),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: bold ? FontWeight.bold : null,
              ),
            ),
          ],
        ],
      ),
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            row('My rating', mine),
            row('App rating', app.stars),
            const Divider(),
            row('Overall', overallRating(mine, app), bold: true),
            const SizedBox(height: 4),
            Text(
              app.reasonLine,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
