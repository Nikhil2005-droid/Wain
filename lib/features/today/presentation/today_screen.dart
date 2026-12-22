import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/wain_destination.dart';
import '../../../app/theme/wain_tokens.dart';
import '../../../core/widgets/wain_surface.dart';
import '../../../data/local/app_database.dart';
import '../../../data/local/sync_fields.dart';
import '../../account/presentation/account_controller.dart';
import '../../analytics/presentation/analytics_controller.dart';
import '../../focus/domain/focus_logic.dart';
import '../../focus/presentation/focus_modal.dart';
import '../../habits/domain/habit_logic.dart';
import '../../habits/presentation/habits_controller.dart';
import '../../notifications/presentation/reminders_controller.dart';
import '../../planner/domain/planner_logic.dart';
import '../../planner/presentation/planner_controller.dart';
import '../../planner/presentation/schedule_block_dialog.dart';
import '../../tasks/presentation/task_editor_dialog.dart';
import '../../tasks/presentation/tasks_controller.dart';
import '../../updates/presentation/update_banner.dart';

class _DailyCheckInPromptDismissed extends Notifier<bool> {
  @override
  bool build() => false;

  void dismiss() => state = true;
}

final _dailyCheckInPromptDismissedProvider =
    NotifierProvider<_DailyCheckInPromptDismissed, bool>(
      _DailyCheckInPromptDismissed.new,
    );

class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.wainColors;
    final account = ref.watch(accountControllerProvider).value?.account;
    final displayName = account?.profile.displayName ?? 'there';
    final accountMode = account?.profile.accountMode ?? 'offlineOnly';
    final userId = account?.profile.id ?? '';
    final use24h = account?.preferences.use24hClock ?? false;

    final todaySummary = ref.watch(todayAnalyticsSummaryProvider);
    final allTasks = ref.watch(tasksStreamProvider).value ?? const <Task>[];
    final habits = ref.watch(habitsStreamProvider).value ?? const <Habit>[];
    final habitStats = ref.watch(habitStatsMapProvider);
    final allActivities =
        ref.watch(allActivitiesStreamProvider).value ??
        const <ScheduledActivity>[];
    final reminders = ref.watch(remindersStreamProvider);
    final promptDismissed = ref.watch(_dailyCheckInPromptDismissedProvider);
    final hasDailyCheckIn =
        reminders.value?.any(
          (r) =>
              r.isEnabled &&
              (r.targetType == 'dailyPlan' || r.targetType == 'dailyReview'),
        ) ??
        true;
    final showCheckInBanner =
        userId.isNotEmpty &&
        reminders.hasValue &&
        !hasDailyCheckIn &&
        !promptDismissed;

    final now = DateTime.now();
    final todayBounds = localDayBoundsUtcMs(now);
    final todayBlocks =
        allActivities
            .where(
              (a) =>
                  a.deletedAt == null &&
                  a.status != 'cancelled' &&
                  a.plannedEnd > todayBounds.startUtcMs &&
                  a.plannedStart < todayBounds.endUtcMs,
            )
            .toList()
          ..sort((a, b) => a.plannedStart.compareTo(b.plannedStart));

    final priorityTasks =
        allTasks
            .where(
              (t) =>
                  t.deletedAt == null &&
                  t.parentTaskId == null &&
                  t.status != 'done',
            )
            .toList()
          ..sort((a, b) {
            final p = a.priority.compareTo(b.priority);
            if (p != 0) return p;
            return a.createdAt.compareTo(b.createdAt);
          });

    final activeHabitsToday = habits
        .where((h) => !h.isPaused && isHabitScheduledOn(h, now))
        .toList();
    final habitsCompletedToday = activeHabitsToday
        .where((h) => habitStats[h.id]?.todayCompleted ?? false)
        .length;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(WainSpacing.xl),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1040),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  WainPageHeader(
                    title: '${_greetingForHour(now.hour)}, $displayName',
                    subtitle: 'Today · ${_formatDate(now)}',
                    trailing: Wrap(
                      spacing: WainSpacing.xs,
                      runSpacing: WainSpacing.xs,
                      children: [
                        OutlinedButton.icon(
                          key: const Key('today_quick_task_button'),
                          onPressed: () => showTaskEditorDialog(context, ref),
                          icon: const Icon(Icons.add_task, size: 16),
                          label: const Text('Task'),
                        ),
                        OutlinedButton.icon(
                          key: const Key('today_quick_block_button'),
                          onPressed: () => showScheduleBlockDialog(
                            context,
                            ref,
                            initialDate: now,
                          ),
                          icon: const Icon(
                            Icons.calendar_today_outlined,
                            size: 16,
                          ),
                          label: const Text('Block'),
                        ),
                        FilledButton.icon(
                          key: const Key('today_quick_focus_button'),
                          onPressed: () => showFocusModeDialog(context),
                          icon: const Icon(Icons.timer_outlined, size: 16),
                          label: const Text('Focus'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: WainSpacing.lg),
                  const AppUpdateBanner(),
                  if (showCheckInBanner) ...[
                    _buildDailyCheckInBanner(
                      context,
                      ref,
                      userId: userId,
                      accountMode: accountMode,
                      now: now,
                    ),
                    const SizedBox(height: WainSpacing.md),
                  ],
                  WainCard(
                    onTap: () => context.go(WainDestination.analytics.path),
                    child: Wrap(
                      spacing: WainSpacing.lg,
                      runSpacing: WainSpacing.sm,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        _TodayStatPill(
                          label: 'Tasks Done Today',
                          value: '${todaySummary.tasksCompleted}',
                          color: colors.accent,
                        ),
                        _TodayStatPill(
                          label: 'Habits Today',
                          value:
                              '$habitsCompletedToday/${activeHabitsToday.length}',
                          color: colors.success,
                        ),
                        _TodayStatPill(
                          label: 'Planned vs. Focus',
                          value:
                              '${todaySummary.plannedMinutes}m / ${formatDurationSummary(todaySummary.focusMinutes * 60)}',
                          color: colors.textPrimary,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: WainSpacing.md),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final isWide = constraints.maxWidth >= 760;
                      final scheduleCard = _buildScheduleCard(
                        context,
                        ref,
                        blocks: todayBlocks,
                        use24h: use24h,
                        accountMode: accountMode,
                      );
                      final tasksCard = _buildPriorityTasksCard(
                        context,
                        ref,
                        tasks: priorityTasks.take(5).toList(),
                        accountMode: accountMode,
                      );
                      final habitsCard = _buildTodayHabitsCard(
                        context,
                        ref,
                        habits: activeHabitsToday,
                        statsMap: habitStats,
                        userId: userId,
                        accountMode: accountMode,
                        today: now,
                      );

                      if (!isWide) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            scheduleCard,
                            const SizedBox(height: WainSpacing.md),
                            tasksCard,
                            const SizedBox(height: WainSpacing.md),
                            habitsCard,
                          ],
                        );
                      }

                      return Column(
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: scheduleCard),
                              const SizedBox(width: WainSpacing.md),
                              Expanded(child: tasksCard),
                            ],
                          ),
                          const SizedBox(height: WainSpacing.md),
                          habitsCard,
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildScheduleCard(
    BuildContext context,
    WidgetRef ref, {
    required List<ScheduledActivity> blocks,
    required bool use24h,
    required String accountMode,
  }) {
    final colors = context.wainColors;

    return WainCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Today\'s Schedule',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              TextButton(
                onPressed: () => context.go(WainDestination.planner.path),
                child: const Text('Planner'),
              ),
            ],
          ),
          const SizedBox(height: WainSpacing.xs),
          if (blocks.isEmpty)
            Text(
              'No blocks scheduled today. Add one to time-block your day.',
              style: Theme.of(context).textTheme.bodySmall,
            )
          else
            for (final block in blocks.take(5)) ...[
              Builder(
                builder: (context) {
                  final start = DateTime.fromMillisecondsSinceEpoch(
                    block.plannedStart,
                    isUtc: true,
                  ).toLocal();
                  final end = DateTime.fromMillisecondsSinceEpoch(
                    block.plannedEnd,
                    isUtc: true,
                  ).toLocal();
                  final done = block.status == 'completed';

                  return Row(
                    children: [
                      Checkbox(
                        value: done,
                        onChanged: (_) => ref
                            .read(plannerRepositoryProvider)
                            .setActivityStatus(
                              existing: block,
                              accountMode: accountMode,
                              status: done ? 'planned' : 'completed',
                              alsoCompleteLinkedTask: true,
                            ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              block.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    decoration: done
                                        ? TextDecoration.lineThrough
                                        : null,
                                    color: done
                                        ? colors.textMuted
                                        : colors.textPrimary,
                                  ),
                            ),
                            Text(
                              '${formatClockTime(start, use24hClock: use24h)} – ${formatClockTime(end, use24hClock: use24h)}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
        ],
      ),
    );
  }

  Widget _buildPriorityTasksCard(
    BuildContext context,
    WidgetRef ref, {
    required List<Task> tasks,
    required String accountMode,
  }) {
    return WainCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Priority Tasks',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              TextButton(
                onPressed: () => context.go(WainDestination.tasks.path),
                child: const Text('All Tasks'),
              ),
            ],
          ),
          const SizedBox(height: WainSpacing.xs),
          if (tasks.isEmpty)
            Text(
              'You\'re clear on open tasks.',
              style: Theme.of(context).textTheme.bodySmall,
            )
          else
            for (final task in tasks)
              Row(
                children: [
                  Checkbox(
                    value: task.status == 'done',
                    onChanged: (_) => ref
                        .read(tasksRepositoryProvider)
                        .toggleTaskDone(task: task, accountMode: accountMode),
                  ),
                  Expanded(
                    child: Text(
                      task.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                  WainBadge(label: TaskPriority.label(task.priority)),
                ],
              ),
        ],
      ),
    );
  }

  Widget _buildTodayHabitsCard(
    BuildContext context,
    WidgetRef ref, {
    required List<Habit> habits,
    required Map<String, HabitStats> statsMap,
    required String userId,
    required String accountMode,
    required DateTime today,
  }) {
    return WainCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Today\'s Habits',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              TextButton(
                onPressed: () => context.go(WainDestination.habits.path),
                child: const Text('All Habits'),
              ),
            ],
          ),
          const SizedBox(height: WainSpacing.xs),
          if (habits.isEmpty)
            Text(
              'No active habits scheduled for today.',
              style: Theme.of(context).textTheme.bodySmall,
            )
          else
            Wrap(
              spacing: WainSpacing.xs,
              runSpacing: WainSpacing.xs,
              children: [
                for (final habit in habits)
                  Builder(
                    builder: (context) {
                      final done = statsMap[habit.id]?.todayCompleted ?? false;
                      return FilterChip(
                        label: Text(habit.title),
                        selected: done,
                        onSelected: userId.isEmpty
                            ? null
                            : (_) {
                                final repo = ref.read(habitsRepositoryProvider);
                                if (done) {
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
                                    value: habit.targetValue,
                                    status: 'completed',
                                  );
                                }
                              },
                      );
                    },
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildDailyCheckInBanner(
    BuildContext context,
    WidgetRef ref, {
    required String userId,
    required String accountMode,
    required DateTime now,
  }) {
    final colors = context.wainColors;

    Future<void> enableCheckIn({
      required String title,
      required String targetType,
      required int hour,
      required int minute,
    }) async {
      var fire = DateTime(now.year, now.month, now.day, hour, minute);
      if (!fire.isAfter(now)) {
        fire = DateTime(now.year, now.month, now.day + 1, hour, minute);
      }
      await ref
          .read(remindersRepositoryProvider)
          .createReminder(
            userId: userId,
            accountMode: accountMode,
            title: title,
            targetType: targetType,
            remindAtLocal: fire,
            repeatRule: 'daily',
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Daily reminder set for $title.')),
        );
      }
    }

    return WainCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.notifications_active_outlined,
                size: 18,
                color: colors.accent,
              ),
              const SizedBox(width: WainSpacing.xs),
              Expanded(
                child: Text(
                  'Stay consistent with a daily check-in',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Dismiss',
                onPressed: () => ref
                    .read(_dailyCheckInPromptDismissedProvider.notifier)
                    .dismiss(),
                icon: const Icon(Icons.close, size: 16),
              ),
            ],
          ),
          Text(
            'Pick one gentle daily notification to plan your day or log habits.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: WainSpacing.xs),
          Wrap(
            spacing: WainSpacing.xs,
            runSpacing: WainSpacing.xs,
            children: [
              FilledButton.tonal(
                key: const Key('today_enable_morning_checkin'),
                onPressed: () => enableCheckIn(
                  title: 'Plan your day in Wain',
                  targetType: 'dailyPlan',
                  hour: 8,
                  minute: 30,
                ),
                child: const Text('Morning 8:30 AM'),
              ),
              FilledButton.tonal(
                onPressed: () => enableCheckIn(
                  title: 'Evening check-in: log habits & wrap up',
                  targetType: 'dailyReview',
                  hour: 21,
                  minute: 0,
                ),
                child: const Text('Evening 9:00 PM'),
              ),
              TextButton(
                onPressed: () => context.push('/reminders'),
                child: const Text('Customize'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _greetingForHour(int hour) {
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String _formatDate(DateTime d) {
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${weekdays[d.weekday - 1]}, ${months[d.month - 1]} ${d.day}';
  }
}

class _TodayStatPill extends StatelessWidget {
  const _TodayStatPill({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 2),
        Text(
          value,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
