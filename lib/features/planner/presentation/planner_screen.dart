import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/wain_tokens.dart';
import '../../../core/widgets/wain_surface.dart';
import '../../../data/local/app_database.dart';
import '../../account/presentation/account_controller.dart';
import '../../tasks/presentation/tasks_controller.dart';
import '../domain/planner_logic.dart';
import 'planner_controller.dart';
import 'schedule_block_dialog.dart';

class PlannerScreen extends ConsumerWidget {
  const PlannerScreen({super.key});

  static const double _hourHeight = 64;
  static const int _startHour = 6;
  static const int _endHour = 23;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedDate = ref.watch(plannerSelectedDateProvider);
    final viewMode = ref.watch(plannerViewModeProvider);
    final account = ref.watch(accountControllerProvider).value?.account;
    final use24h = account?.preferences.use24hClock ?? false;
    final weekStartDay = account?.preferences.weekStartDay ?? DateTime.monday;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(WainSpacing.xl),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  WainPageHeader(
                    title: 'Planner',
                    subtitle: _formatDateHeader(selectedDate),
                    trailing: FilledButton.icon(
                      key: const Key('planner_new_block_button'),
                      onPressed: () => showScheduleBlockDialog(
                        context,
                        ref,
                        initialDate: selectedDate,
                      ),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('New Block'),
                    ),
                  ),
                  const SizedBox(height: WainSpacing.md),
                  Wrap(
                    spacing: WainSpacing.sm,
                    runSpacing: WainSpacing.xs,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Previous',
                            onPressed: () => ref
                                .read(plannerSelectedDateProvider.notifier)
                                .stepByDays(
                                  viewMode == PlannerViewMode.week ? -7 : -1,
                                ),
                            icon: const Icon(Icons.chevron_left),
                          ),
                          OutlinedButton(
                            onPressed: () => ref
                                .read(plannerSelectedDateProvider.notifier)
                                .goToToday(),
                            child: const Text('Today'),
                          ),
                          IconButton(
                            tooltip: 'Next',
                            onPressed: () => ref
                                .read(plannerSelectedDateProvider.notifier)
                                .stepByDays(
                                  viewMode == PlannerViewMode.week ? 7 : 1,
                                ),
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                      ),
                      SegmentedButton<PlannerViewMode>(
                        segments: const [
                          ButtonSegment(
                            value: PlannerViewMode.day,
                            label: Text('Day'),
                          ),
                          ButtonSegment(
                            value: PlannerViewMode.week,
                            label: Text('Week'),
                          ),
                          ButtonSegment(
                            value: PlannerViewMode.month,
                            label: Text('Month'),
                          ),
                        ],
                        selected: {viewMode},
                        onSelectionChanged: (s) => ref
                            .read(plannerViewModeProvider.notifier)
                            .setMode(s.first),
                      ),
                    ],
                  ),
                  const SizedBox(height: WainSpacing.md),
                  Expanded(
                    child: switch (viewMode) {
                      PlannerViewMode.day => _buildDayView(
                        context,
                        ref,
                        selectedDate: selectedDate,
                        use24h: use24h,
                      ),
                      PlannerViewMode.week => _buildWeekView(
                        context,
                        ref,
                        selectedDate: selectedDate,
                        weekStartDay: weekStartDay,
                        use24h: use24h,
                      ),
                      PlannerViewMode.month => _buildMonthView(
                        context,
                        ref,
                        selectedDate: selectedDate,
                        weekStartDay: weekStartDay,
                        use24h: use24h,
                      ),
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

  Widget _buildDayView(
    BuildContext context,
    WidgetRef ref, {
    required DateTime selectedDate,
    required bool use24h,
  }) {
    final activitiesAsync = ref.watch(dayActivitiesStreamProvider);
    final scheduledTaskIds =
        (activitiesAsync.value ?? const <ScheduledActivity>[])
            .map((a) => a.taskId)
            .whereType<String>()
            .toSet();
    final allTasks = ref.watch(tasksStreamProvider).value ?? const <Task>[];
    final openTasks = allTasks
        .where(
          (t) =>
              t.deletedAt == null &&
              t.parentTaskId == null &&
              t.status != 'done' &&
              !scheduledTaskIds.contains(t.id),
        )
        .toList();
    final isWide = MediaQuery.sizeOf(context).width >= WainBreakpoints.desktop;

    final timeline = activitiesAsync.when(
      data: (activities) {
        final positioned = layoutOverlappingBlocks(activities);
        final totalHours = _endHour - _startHour + 1;
        final totalHeight = totalHours * _hourHeight;

        return WainCard(
          padding: const EdgeInsets.all(WainSpacing.sm),
          child: SingleChildScrollView(
            child: SizedBox(
              height: totalHeight,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  const gutterWidth = 64.0;
                  final trackWidth = (constraints.maxWidth - gutterWidth).clamp(
                    120.0,
                    2000.0,
                  );

                  return Stack(
                    children: [
                      for (var h = _startHour; h <= _endHour; h++)
                        Positioned(
                          top: (h - _startHour) * _hourHeight,
                          left: 0,
                          right: 0,
                          height: _hourHeight,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: gutterWidth,
                                child: Text(
                                  formatClockTime(
                                    DateTime(2026, 1, 1, h),
                                    use24hClock: use24h,
                                  ),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                              Expanded(
                                child: Divider(
                                  height: 1,
                                  color: context.wainColors.border,
                                ),
                              ),
                            ],
                          ),
                        ),
                      for (final block in positioned)
                        _buildPositionedBlock(
                          context,
                          ref,
                          block: block,
                          selectedDate: selectedDate,
                          gutterWidth: gutterWidth,
                          trackWidth: trackWidth,
                          use24h: use24h,
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => WainCard(child: Text('Error loading schedule: $err')),
    );

    if (!isWide) {
      return timeline;
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(flex: 3, child: timeline),
        const SizedBox(width: WainSpacing.md),
        SizedBox(
          width: 280,
          child: WainCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Unscheduled Tasks',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: WainSpacing.xs),
                Expanded(
                  child: openTasks.isEmpty
                      ? Center(
                          child: Text(
                            'All open tasks are handled.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        )
                      : ListView.separated(
                          itemCount: openTasks.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: WainSpacing.xs),
                          itemBuilder: (context, index) {
                            final task = openTasks[index];
                            return Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    task.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Schedule task',
                                  onPressed: () => showScheduleBlockDialog(
                                    context,
                                    ref,
                                    linkedTask: task,
                                    initialDate: selectedDate,
                                  ),
                                  icon: const Icon(
                                    Icons.add_circle_outline,
                                    size: 18,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPositionedBlock(
    BuildContext context,
    WidgetRef ref, {
    required PositionedActivityBlock block,
    required DateTime selectedDate,
    required double gutterWidth,
    required double trackWidth,
    required bool use24h,
  }) {
    final activity = block.activity;
    final colors = context.wainColors;
    final accountMode =
        ref
            .read(accountControllerProvider)
            .value
            ?.account
            ?.profile
            .accountMode ??
        'offlineOnly';

    final startLocal = DateTime.fromMillisecondsSinceEpoch(
      activity.plannedStart,
      isUtc: true,
    ).toLocal();
    final endLocal = DateTime.fromMillisecondsSinceEpoch(
      activity.plannedEnd,
      isUtc: true,
    ).toLocal();

    final dayStart = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
      _startHour,
    );
    final startMinutes = startLocal
        .difference(dayStart)
        .inMinutes
        .clamp(0, (_endHour - _startHour) * 60);
    final durationMinutes = endLocal
        .difference(startLocal)
        .inMinutes
        .clamp(25, 600);

    final top = (startMinutes / 60.0) * _hourHeight;
    final height = ((durationMinutes / 60.0) * _hourHeight).clamp(38.0, 800.0);
    final laneWidth = trackWidth / block.laneCount;
    final left = gutterWidth + (block.laneIndex * laneWidth);
    final isCompleted = activity.status == 'completed';
    final missed = isActivityMissed(activity, DateTime.now().toUtc());
    final accent = parseHexColor(activity.colorHex);

    return Positioned(
      top: top,
      left: left + 2,
      width: (laneWidth - 4).clamp(60.0, 2000.0),
      height: height,
      child: Material(
        color: colors.surfaceSubtle,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(WainRadii.sm),
          side: BorderSide(color: missed ? colors.warning : accent, width: 1.5),
        ),
        child: InkWell(
          onTap: () =>
              showScheduleBlockDialog(context, ref, existing: activity),
          borderRadius: BorderRadius.circular(WainRadii.sm),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: WainSpacing.xs,
              vertical: 4,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  value: isCompleted,
                  visualDensity: VisualDensity.compact,
                  onChanged: (_) => ref
                      .read(plannerRepositoryProvider)
                      .setActivityStatus(
                        existing: activity,
                        accountMode: accountMode,
                        status: isCompleted ? 'planned' : 'completed',
                        alsoCompleteLinkedTask: true,
                      ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        activity.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          decoration: isCompleted
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      Text(
                        '${formatClockTime(startLocal, use24hClock: use24h)} – ${formatClockTime(endLocal, use24hClock: use24h)}${block.hasOverlap ? ' · Overlap' : ''}${missed ? ' · Missed' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: missed ? colors.warning : colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  iconSize: 16,
                  onSelected: (choice) async {
                    final repo = ref.read(plannerRepositoryProvider);
                    if (choice == 'reschedule_1h') {
                      await repo.rescheduleActivity(
                        existing: activity,
                        accountMode: accountMode,
                        newStartLocal: startLocal.add(const Duration(hours: 1)),
                      );
                    } else if (choice == 'reschedule_tomorrow') {
                      await repo.rescheduleActivity(
                        existing: activity,
                        accountMode: accountMode,
                        newStartLocal: startLocal.add(const Duration(days: 1)),
                      );
                    } else if (choice == 'delete') {
                      await repo.softDeleteActivity(
                        activityId: activity.id,
                        accountMode: accountMode,
                      );
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'reschedule_1h',
                      child: Text('Move +1 hour'),
                    ),
                    PopupMenuItem(
                      value: 'reschedule_tomorrow',
                      child: Text('Move to tomorrow'),
                    ),
                    PopupMenuItem(value: 'delete', child: Text('Delete block')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWeekView(
    BuildContext context,
    WidgetRef ref, {
    required DateTime selectedDate,
    required int weekStartDay,
    required bool use24h,
  }) {
    final activitiesAsync = ref.watch(rangeActivitiesStreamProvider);
    final offset = (selectedDate.weekday - weekStartDay + 7) % 7;
    final weekStart = selectedDate.subtract(Duration(days: offset));

    return activitiesAsync.when(
      data: (activities) {
        return ListView.separated(
          itemCount: 7,
          separatorBuilder: (_, _) => const SizedBox(height: WainSpacing.xs),
          itemBuilder: (context, index) {
            final day = weekStart.add(Duration(days: index));
            final bounds = localDayBoundsUtcMs(day);
            final dayBlocks = activities
                .where(
                  (a) =>
                      a.plannedEnd > bounds.startUtcMs &&
                      a.plannedStart < bounds.endUtcMs,
                )
                .toList();

            return WainCard(
              onTap: () {
                ref.read(plannerSelectedDateProvider.notifier).selectDate(day);
                ref
                    .read(plannerViewModeProvider.notifier)
                    .setMode(PlannerViewMode.day);
              },
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 88,
                    child: Text(
                      _shortWeekdayDate(day),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  Expanded(
                    child: dayBlocks.isEmpty
                        ? Text(
                            'No blocks scheduled',
                            style: Theme.of(context).textTheme.bodySmall,
                          )
                        : Wrap(
                            spacing: WainSpacing.xs,
                            runSpacing: WainSpacing.xs,
                            children: [
                              for (final block in dayBlocks)
                                WainBadge(
                                  label:
                                      '${formatClockTime(DateTime.fromMillisecondsSinceEpoch(block.plannedStart, isUtc: true).toLocal(), use24hClock: use24h)} ${block.title}',
                                ),
                            ],
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => WainCard(child: Text('Error loading week: $err')),
    );
  }

  Widget _buildMonthView(
    BuildContext context,
    WidgetRef ref, {
    required DateTime selectedDate,
    required int weekStartDay,
    required bool use24h,
  }) {
    final colors = context.wainColors;
    final activitiesAsync = ref.watch(rangeActivitiesStreamProvider);
    final firstOfMonth = DateTime(selectedDate.year, selectedDate.month, 1);
    final leadingDays = (firstOfMonth.weekday - weekStartDay + 7) % 7;
    final gridStart = firstOfMonth.subtract(Duration(days: leadingDays));

    return activitiesAsync.when(
      data: (activities) {
        final selectedBounds = localDayBoundsUtcMs(selectedDate);
        final selectedBlocks = activities
            .where(
              (a) =>
                  a.plannedEnd > selectedBounds.startUtcMs &&
                  a.plannedStart < selectedBounds.endUtcMs,
            )
            .toList();

        return Column(
          children: [
            Expanded(
              child: GridView.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 4,
                  crossAxisSpacing: 4,
                  childAspectRatio: 1.3,
                ),
                itemCount: 42,
                itemBuilder: (context, index) {
                  final day = gridStart.add(Duration(days: index));
                  final bounds = localDayBoundsUtcMs(day);
                  final count = activities
                      .where(
                        (a) =>
                            a.plannedEnd > bounds.startUtcMs &&
                            a.plannedStart < bounds.endUtcMs,
                      )
                      .length;
                  final isSelected =
                      day.year == selectedDate.year &&
                      day.month == selectedDate.month &&
                      day.day == selectedDate.day;
                  final inMonth = day.month == selectedDate.month;

                  return WainCard(
                    padding: const EdgeInsets.all(6),
                    onTap: () => ref
                        .read(plannerSelectedDateProvider.notifier)
                        .selectDate(day),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${day.day}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: isSelected
                                ? colors.accent
                                : (inMonth
                                      ? colors.textPrimary
                                      : colors.textMuted),
                          ),
                        ),
                        if (count > 0) ...[
                          const Spacer(),
                          WainBadge(label: '$count'),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: WainSpacing.sm),
            WainCard(
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_formatDateHeader(selectedDate)} · ${selectedBlocks.length} block(s)',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                  TextButton(
                    onPressed: () => ref
                        .read(plannerViewModeProvider.notifier)
                        .setMode(PlannerViewMode.day),
                    child: const Text('Open Day'),
                  ),
                ],
              ),
            ),
          ],
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => WainCard(child: Text('Error loading month: $err')),
    );
  }

  String _formatDateHeader(DateTime date) {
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
    return '${weekdays[date.weekday - 1]}, ${months[date.month - 1]} ${date.day}, ${date.year}';
  }

  String _shortWeekdayDate(DateTime date) {
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return '${weekdays[date.weekday - 1]} ${date.month}/${date.day}';
  }
}
