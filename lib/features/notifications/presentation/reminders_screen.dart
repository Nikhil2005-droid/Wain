import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/wain_tokens.dart';
import '../../../core/widgets/wain_surface.dart';
import '../../../data/local/app_database.dart';
import '../../account/presentation/account_controller.dart';
import '../../planner/domain/planner_logic.dart';
import '../domain/reminder_logic.dart';
import 'reminders_controller.dart';

class RemindersScreen extends ConsumerWidget {
  const RemindersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.wainColors;
    final account = ref.watch(accountControllerProvider).value?.account;
    final prefs = account?.preferences;
    final use24h = prefs?.use24hClock ?? false;
    final quietStart = prefs?.quietHoursStart;
    final quietEnd = prefs?.quietHoursEnd;
    final remindersAsync = ref.watch(remindersStreamProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Reminders & Quiet Hours')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(WainSpacing.xl),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                WainPageHeader(
                  title: 'Reminders & Quiet Hours',
                  subtitle:
                      'Schedule local reminders for tasks, habits, planner blocks, or daily reviews.',
                  trailing: FilledButton.icon(
                    key: const Key('new_reminder_button'),
                    onPressed: account == null
                        ? null
                        : () => showDialog<void>(
                            context: context,
                            builder: (_) => const _ReminderEditorDialog(),
                          ),
                    icon: const Icon(Icons.add_alert_outlined, size: 18),
                    label: const Text('New Reminder'),
                  ),
                ),
                const SizedBox(height: WainSpacing.lg),
                WainCard(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Quiet Hours',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              quietStart != null && quietEnd != null
                                  ? 'Active ${formatMinutesOfDay(quietStart, use24hClock: use24h)} – ${formatMinutesOfDay(quietEnd, use24hClock: use24h)}. Reminders inside this window shift to end time.'
                                  : 'Off · Notifications fire at their exact scheduled time.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: WainSpacing.sm),
                      if (quietStart != null && quietEnd != null)
                        TextButton(
                          onPressed: () async {
                            await ref
                                .read(accountControllerProvider.notifier)
                                .updatePreferences(clearQuietHours: true);
                            if (account != null) {
                              await ref
                                  .read(remindersRepositoryProvider)
                                  .rescheduleAllEnabled(
                                    userId: account.profile.id,
                                    accountMode: account.profile.accountMode,
                                  );
                            }
                          },
                          child: const Text('Disable'),
                        ),
                      OutlinedButton(
                        key: const Key('configure_quiet_hours_button'),
                        onPressed: account == null
                            ? null
                            : () => _pickQuietHours(
                                context,
                                ref,
                                quietStart,
                                quietEnd,
                              ),
                        child: Text(quietStart == null ? 'Enable' : 'Change'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: WainSpacing.md),
                remindersAsync.when(
                  data: (reminders) {
                    if (reminders.isEmpty) {
                      return WainCard(
                        child: Column(
                          children: [
                            Icon(
                              Icons.notifications_none_outlined,
                              size: 32,
                              color: colors.textMuted,
                            ),
                            const SizedBox(height: WainSpacing.xs),
                            Text(
                              'No reminders scheduled',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: WainSpacing.xxs),
                            Text(
                              'Add a daily planning prompt or task/habit reminder above.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      );
                    }

                    return Column(
                      children: [
                        for (final reminder in reminders) ...[
                          _ReminderCard(
                            reminder: reminder,
                            use24h: use24h,
                            accountMode:
                                account?.profile.accountMode ?? 'offlineOnly',
                            quietStart: quietStart,
                            quietEnd: quietEnd,
                          ),
                          const SizedBox(height: WainSpacing.xs),
                        ],
                      ],
                    );
                  },
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (err, _) =>
                      WainCard(child: Text('Error loading reminders: $err')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pickQuietHours(
    BuildContext context,
    WidgetRef ref,
    int? initialStart,
    int? initialEnd,
  ) async {
    final startPicked = await showTimePicker(
      context: context,
      helpText: 'Quiet hours start',
      initialTime: timeOfDayFromMinutes(initialStart ?? 22 * 60),
    );
    if (startPicked == null || !context.mounted) return;

    final endPicked = await showTimePicker(
      context: context,
      helpText: 'Quiet hours end',
      initialTime: timeOfDayFromMinutes(initialEnd ?? 7 * 60),
    );
    if (endPicked == null) return;

    final startMinutes = minutesFromTimeOfDay(startPicked);
    final endMinutes = minutesFromTimeOfDay(endPicked);
    await ref
        .read(accountControllerProvider.notifier)
        .updatePreferences(
          quietHoursStart: startMinutes,
          quietHoursEnd: endMinutes,
        );
    final account = ref.read(accountControllerProvider).value?.account;
    if (account != null) {
      await ref
          .read(remindersRepositoryProvider)
          .rescheduleAllEnabled(
            userId: account.profile.id,
            accountMode: account.profile.accountMode,
            quietHoursStart: startMinutes,
            quietHoursEnd: endMinutes,
          );
    }
  }
}

class _ReminderCard extends ConsumerWidget {
  const _ReminderCard({
    required this.reminder,
    required this.use24h,
    required this.accountMode,
    required this.quietStart,
    required this.quietEnd,
  });

  final Reminder reminder;
  final bool use24h;
  final String accountMode;
  final int? quietStart;
  final int? quietEnd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final localTime = DateTime.fromMillisecondsSinceEpoch(
      reminder.remindAt,
      isUtc: true,
    ).toLocal();

    return WainCard(
      padding: const EdgeInsets.symmetric(
        horizontal: WainSpacing.sm,
        vertical: WainSpacing.xs,
      ),
      child: Row(
        children: [
          Switch.adaptive(
            value: reminder.isEnabled,
            onChanged: (_) => ref
                .read(remindersRepositoryProvider)
                .toggleReminder(
                  reminder: reminder,
                  accountMode: accountMode,
                  quietHoursStart: quietStart,
                  quietHoursEnd: quietEnd,
                ),
          ),
          const SizedBox(width: WainSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  reminder.title,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                ),
                Text(
                  '${formatClockTime(localTime, use24hClock: use24h)} · ${reminder.repeatRule == 'daily' ? 'Daily' : 'Once'} · ${_typeLabel(reminder.targetType)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Delete reminder',
            onPressed: () => ref
                .read(remindersRepositoryProvider)
                .softDeleteReminder(
                  reminderId: reminder.id,
                  accountMode: accountMode,
                ),
            icon: const Icon(Icons.delete_outline, size: 18),
          ),
        ],
      ),
    );
  }

  String _typeLabel(String type) => switch (type) {
    'activity' => 'Planner',
    'habit' => 'Habit',
    'dailyPlan' => 'Daily Plan',
    'dailyReview' => 'Daily Review',
    _ => 'Task',
  };
}

class _ReminderEditorDialog extends ConsumerStatefulWidget {
  const _ReminderEditorDialog();

  @override
  ConsumerState<_ReminderEditorDialog> createState() =>
      _ReminderEditorDialogState();
}

class _ReminderEditorDialogState extends ConsumerState<_ReminderEditorDialog> {
  final _titleController = TextEditingController();
  String _targetType = 'dailyPlan';
  String _repeatRule = 'daily';
  TimeOfDay _time = const TimeOfDay(hour: 9, minute: 0);
  String? _error;

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(accountControllerProvider).value?.account;
    final use24h = account?.preferences.use24hClock ?? false;
    final now = DateTime.now();
    var fireLocal = DateTime(
      now.year,
      now.month,
      now.day,
      _time.hour,
      _time.minute,
    );
    if (!fireLocal.isAfter(now)) {
      fireLocal = fireLocal.add(const Duration(days: 1));
    }

    return AlertDialog(
      title: const Text('New Reminder'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('reminder_title_field'),
              controller: _titleController,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Reminder title',
                hintText: 'Plan your day in Wain',
              ),
            ),
            const SizedBox(height: WainSpacing.sm),
            DropdownButtonFormField<String>(
              initialValue: _targetType,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Category'),
              items: const [
                DropdownMenuItem(
                  value: 'dailyPlan',
                  child: Text('Daily Planning'),
                ),
                DropdownMenuItem(
                  value: 'dailyReview',
                  child: Text('Daily Review'),
                ),
                DropdownMenuItem(value: 'task', child: Text('Task')),
                DropdownMenuItem(value: 'habit', child: Text('Habit')),
                DropdownMenuItem(value: 'activity', child: Text('Planner')),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _targetType = v);
              },
            ),
            const SizedBox(height: WainSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: _time,
                      );
                      if (picked != null) setState(() => _time = picked);
                    },
                    child: Text(
                      'Time: ${formatClockTime(fireLocal, use24hClock: use24h)}',
                    ),
                  ),
                ),
                const SizedBox(width: WainSpacing.xs),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _repeatRule,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Repeat'),
                    items: const [
                      DropdownMenuItem(value: 'daily', child: Text('Daily')),
                      DropdownMenuItem(value: 'none', child: Text('Once')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _repeatRule = v);
                    },
                  ),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: WainSpacing.xs),
              Text(
                _error!,
                style: TextStyle(
                  color: context.wainColors.danger,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('save_reminder_button'),
          onPressed: () async {
            if (account == null) return;
            if (_titleController.text.trim().isEmpty) {
              setState(() => _error = 'Reminder title is required.');
              return;
            }
            await ref
                .read(remindersRepositoryProvider)
                .createReminder(
                  userId: account.profile.id,
                  accountMode: account.profile.accountMode,
                  title: _titleController.text,
                  targetType: _targetType,
                  remindAtLocal: fireLocal,
                  repeatRule: _repeatRule,
                  quietHoursStart: account.preferences.quietHoursStart,
                  quietHoursEnd: account.preferences.quietHoursEnd,
                );
            if (context.mounted) Navigator.of(context).pop();
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
