import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/wain_tokens.dart';
import '../../../core/widgets/wain_surface.dart';
import '../../../data/local/app_database.dart';
import '../../account/presentation/account_controller.dart';
import '../../planner/presentation/schedule_block_dialog.dart';
import '../domain/habit_logic.dart';
import 'habit_editor_dialog.dart';
import 'habits_controller.dart';

class HabitsScreen extends ConsumerWidget {
  const HabitsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.wainColors;
    final habitsAsync = ref.watch(habitsStreamProvider);
    final statsMap = ref.watch(habitStatsMapProvider);

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(WainSpacing.xl),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  WainPageHeader(
                    title: 'Habits',
                    subtitle:
                        'Track daily routines, measurable targets, streaks, and 14-day consistency.',
                    trailing: FilledButton.icon(
                      key: const Key('new_habit_button'),
                      onPressed: () => showHabitEditorDialog(context, ref),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('New Habit'),
                    ),
                  ),
                  const SizedBox(height: WainSpacing.lg),
                  habitsAsync.when(
                    data: (habits) {
                      if (habits.isEmpty) {
                        return WainCard(
                          child: Column(
                            children: [
                              Icon(
                                Icons.track_changes_outlined,
                                size: 32,
                                color: colors.textMuted,
                              ),
                              const SizedBox(height: WainSpacing.xs),
                              Text(
                                'No habits yet',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: WainSpacing.xxs),
                              Text(
                                'Create a daily or weekly habit to start building consistency.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        );
                      }

                      return Column(
                        children: [
                          for (final habit in habits) ...[
                            _HabitCard(habit: habit, stats: statsMap[habit.id]),
                            const SizedBox(height: WainSpacing.sm),
                          ],
                        ],
                      );
                    },
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (err, _) =>
                        WainCard(child: Text('Error loading habits: $err')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HabitCard extends ConsumerWidget {
  const _HabitCard({required this.habit, required this.stats});

  final Habit habit;
  final HabitStats? stats;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.wainColors;
    final account = ref.watch(accountControllerProvider).value?.account;
    final userId = account?.profile.id ?? '';
    final accountMode = account?.profile.accountMode ?? 'offlineOnly';
    final accent = parseHexColor(habit.colorHex);
    final today = DateTime.now();

    final currentStats = stats;
    final todayCompleted = currentStats?.todayCompleted ?? false;
    final todaySkipped = currentStats?.todaySkipped ?? false;
    final todayValue = currentStats?.todayValue ?? 0;

    return WainCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: WainSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      habit.title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: habit.isPaused
                            ? colors.textMuted
                            : colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _subtitleText(todayValue),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (currentStats != null) ...[
                WainBadge(
                  label:
                      '${currentStats.currentStreak}${currentStats.streakUnitLabel} streak',
                  color: currentStats.currentStreak > 0
                      ? accent
                      : colors.textSecondary,
                ),
                const SizedBox(width: WainSpacing.xs),
                WainBadge(label: '${currentStats.consistencyPercent.round()}%'),
              ],
              if (habit.isPaused) ...[
                const SizedBox(width: WainSpacing.xs),
                WainBadge(label: 'Paused', color: colors.warning),
              ],
              PopupMenuButton<String>(
                iconSize: 18,
                onSelected: (action) async {
                  final repo = ref.read(habitsRepositoryProvider);
                  switch (action) {
                    case 'schedule':
                      await showScheduleBlockDialog(
                        context,
                        ref,
                        linkedHabit: habit,
                      );
                    case 'pause':
                      await repo.togglePauseHabit(
                        habit: habit,
                        accountMode: accountMode,
                      );
                    case 'edit':
                      await showHabitEditorDialog(
                        context,
                        ref,
                        existing: habit,
                      );
                    case 'delete':
                      await repo.softDeleteHabit(
                        habitId: habit.id,
                        accountMode: accountMode,
                      );
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'schedule',
                    child: Text('Schedule on Planner'),
                  ),
                  PopupMenuItem(
                    value: 'pause',
                    child: Text(
                      habit.isPaused ? 'Resume habit' : 'Pause habit',
                    ),
                  ),
                  const PopupMenuItem(value: 'edit', child: Text('Edit')),
                  const PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
          if (currentStats != null) ...[
            const SizedBox(height: WainSpacing.sm),
            Row(
              children: [
                for (final day in currentStats.recentDays)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1.5),
                      child: Tooltip(
                        message: day.dateKey,
                        child: Container(
                          height: 16,
                          decoration: BoxDecoration(
                            color: day.completed
                                ? accent
                                : (day.skipped
                                      ? colors.warning.withValues(alpha: 0.35)
                                      : (day.scheduled
                                            ? colors.surfaceSubtle
                                            : colors.background)),
                            borderRadius: BorderRadius.circular(3),
                            border: Border.all(color: colors.border),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: WainSpacing.sm),
          Wrap(
            spacing: WainSpacing.xs,
            runSpacing: WainSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (habit.targetType == 'binary')
                FilledButton.tonalIcon(
                  key: Key('habit_checkin_${habit.id}'),
                  onPressed: userId.isEmpty
                      ? null
                      : () {
                          final repo = ref.read(habitsRepositoryProvider);
                          if (todayCompleted) {
                            repo.removeCheckIn(
                              habitId: habit.id,
                              dateLocal: today,
                              accountMode: accountMode,
                            );
                          } else {
                            repo.upsertCheckIn(
                              userId: userId,
                              accountMode: accountMode,
                              habitId: habit.id,
                              dateLocal: today,
                              value: 1,
                              status: 'completed',
                            );
                          }
                        },
                  icon: Icon(
                    todayCompleted ? Icons.check_circle : Icons.circle_outlined,
                    size: 16,
                  ),
                  label: Text(todayCompleted ? 'Done Today' : 'Check In'),
                )
              else ...[
                FilledButton.tonal(
                  onPressed: userId.isEmpty
                      ? null
                      : () => ref
                            .read(habitsRepositoryProvider)
                            .upsertCheckIn(
                              userId: userId,
                              accountMode: accountMode,
                              habitId: habit.id,
                              dateLocal: today,
                              value: todayValue + 1,
                              status: 'completed',
                            ),
                  child: const Text('+1'),
                ),
                FilledButton.tonal(
                  onPressed: userId.isEmpty
                      ? null
                      : () => ref
                            .read(habitsRepositoryProvider)
                            .upsertCheckIn(
                              userId: userId,
                              accountMode: accountMode,
                              habitId: habit.id,
                              dateLocal: today,
                              value: habit.targetValue,
                              status: 'completed',
                            ),
                  child: Text('Complete (${habit.targetValue})'),
                ),
              ],
              OutlinedButton(
                onPressed: userId.isEmpty
                    ? null
                    : () {
                        final repo = ref.read(habitsRepositoryProvider);
                        if (todaySkipped) {
                          repo.removeCheckIn(
                            habitId: habit.id,
                            dateLocal: today,
                            accountMode: accountMode,
                          );
                        } else {
                          repo.upsertCheckIn(
                            userId: userId,
                            accountMode: accountMode,
                            habitId: habit.id,
                            dateLocal: today,
                            value: 0,
                            status: 'skipped',
                          );
                        }
                      },
                child: Text(todaySkipped ? 'Unskip' : 'Skip Today'),
              ),
              if (currentStats != null)
                Text(
                  'Best: ${currentStats.bestStreak}${currentStats.streakUnitLabel}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
        ],
      ),
    );
  }

  String _subtitleText(int todayValue) {
    final freq = switch (habit.frequencyType) {
      'weekdays' => 'Custom days',
      'timesPerWeek' => '${habit.timesPerWeek}x / week',
      _ => 'Daily',
    };
    if (habit.targetType == 'binary') return freq;
    final unit = habit.targetUnit.isEmpty ? '' : ' ${habit.targetUnit}';
    return '$freq · $todayValue/${habit.targetValue}$unit today';
  }
}
