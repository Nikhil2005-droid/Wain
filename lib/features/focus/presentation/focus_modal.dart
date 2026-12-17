import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/wain_tokens.dart';
import '../../../core/widgets/wain_surface.dart';
import '../../../data/local/app_database.dart';
import '../../account/presentation/account_controller.dart';
import '../../tasks/presentation/tasks_controller.dart';
import '../domain/focus_logic.dart';
import 'focus_controller.dart';

/// Opens Wain's Focus Mode dialog with live timer, presets, and session history.
Future<void> showFocusModeDialog(
  BuildContext context, {
  Task? initialTask,
  Habit? initialHabit,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) =>
        _FocusModeDialog(initialTask: initialTask, initialHabit: initialHabit),
  );
}

class _FocusModeDialog extends ConsumerStatefulWidget {
  const _FocusModeDialog({this.initialTask, this.initialHabit});

  final Task? initialTask;
  final Habit? initialHabit;

  @override
  ConsumerState<_FocusModeDialog> createState() => _FocusModeDialogState();
}

class _FocusModeDialogState extends ConsumerState<_FocusModeDialog> {
  final _titleController = TextEditingController();
  final _customMinutesController = TextEditingController(text: '25');
  String _mode = 'pomodoro';
  int _presetMinutes = 25;
  String? _selectedTaskId;
  String? _selectedHabitId;

  @override
  void initState() {
    super.initState();
    _selectedTaskId = widget.initialTask?.id;
    _selectedHabitId = widget.initialHabit?.id;
    if (widget.initialTask != null) {
      _titleController.text = widget.initialTask!.title;
    } else if (widget.initialHabit != null) {
      _titleController.text = widget.initialHabit!.title;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _customMinutesController.dispose();
    super.dispose();
  }

  Future<void> _startSession({String? taskIdOverride}) async {
    final account = ref.read(accountControllerProvider).value?.account;
    if (account == null) return;

    int? plannedSeconds;
    if (_mode == 'pomodoro') {
      plannedSeconds = _presetMinutes * 60;
    } else if (_mode == 'custom') {
      final mins = (int.tryParse(_customMinutesController.text.trim()) ?? 25)
          .clamp(1, 360);
      plannedSeconds = mins * 60;
    }

    await ref
        .read(focusRepositoryProvider)
        .startSession(
          userId: account.profile.id,
          accountMode: account.profile.accountMode,
          title: _titleController.text,
          mode: _mode,
          plannedSeconds: plannedSeconds,
          taskId: taskIdOverride,
          habitId: _selectedHabitId,
        );
    _titleController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.wainColors;
    final account = ref.watch(accountControllerProvider).value?.account;
    final accountMode = account?.profile.accountMode ?? 'offlineOnly';
    final active = ref.watch(activeFocusSessionProvider).value;
    if (active?.status == 'running') {
      ref.watch(focusTickerProvider);
    }
    final displayClock = formatFocusDisplay(active);
    final history =
        ref.watch(completedFocusSessionsProvider).value ??
        const <FocusSession>[];
    final tasksAsync = ref.watch(tasksStreamProvider);
    final openTasks = (tasksAsync.value ?? const <Task>[])
        .where((t) => t.deletedAt == null && t.status != 'done')
        .toList();
    final effectiveTaskId = !tasksAsync.hasValue
        ? _selectedTaskId
        : (openTasks.any((t) => t.id == _selectedTaskId)
              ? _selectedTaskId
              : null);

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.timer_outlined, size: 20),
          SizedBox(width: WainSpacing.xs),
          Text('Focus Mode'),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (active != null) ...[
                WainCard(
                  child: Column(
                    children: [
                      WainBadge(
                        label: active.status == 'paused'
                            ? 'Paused · ${active.mode}'
                            : 'Running · ${active.mode}',
                        color: active.status == 'paused'
                            ? colors.warning
                            : colors.accent,
                      ),
                      const SizedBox(height: WainSpacing.sm),
                      Text(
                        displayClock ?? '00:00',
                        key: const Key('focus_live_clock'),
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              fontSize: 40,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                      const SizedBox(height: WainSpacing.xs),
                      Text(
                        active.title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: WainSpacing.md),
                      Wrap(
                        spacing: WainSpacing.xs,
                        runSpacing: WainSpacing.xs,
                        alignment: WrapAlignment.center,
                        children: [
                          if (active.status == 'running')
                            OutlinedButton.icon(
                              key: const Key('focus_pause_button'),
                              onPressed: () => ref
                                  .read(focusRepositoryProvider)
                                  .pauseSession(
                                    session: active,
                                    accountMode: accountMode,
                                  ),
                              icon: const Icon(Icons.pause, size: 16),
                              label: const Text('Pause'),
                            )
                          else
                            FilledButton.icon(
                              key: const Key('focus_resume_button'),
                              onPressed: () => ref
                                  .read(focusRepositoryProvider)
                                  .resumeSession(
                                    session: active,
                                    accountMode: accountMode,
                                  ),
                              icon: const Icon(Icons.play_arrow, size: 16),
                              label: const Text('Resume'),
                            ),
                          FilledButton.icon(
                            key: const Key('focus_complete_button'),
                            onPressed: () => ref
                                .read(focusRepositoryProvider)
                                .completeSession(
                                  session: active,
                                  accountMode: accountMode,
                                ),
                            icon: const Icon(Icons.check, size: 16),
                            label: const Text('Complete'),
                          ),
                          TextButton(
                            key: const Key('focus_discard_button'),
                            onPressed: () => ref
                                .read(focusRepositoryProvider)
                                .discardSession(
                                  session: active,
                                  accountMode: accountMode,
                                ),
                            child: const Text('Discard'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ] else ...[
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'pomodoro', label: Text('Pomodoro')),
                    ButtonSegment(value: 'custom', label: Text('Custom')),
                    ButtonSegment(value: 'stopwatch', label: Text('Stopwatch')),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (s) => setState(() => _mode = s.first),
                ),
                const SizedBox(height: WainSpacing.sm),
                if (_mode == 'pomodoro')
                  Wrap(
                    spacing: WainSpacing.xs,
                    children: [
                      for (final mins in [25, 50])
                        ChoiceChip(
                          label: Text('${mins}m'),
                          selected: _presetMinutes == mins,
                          onSelected: (_) =>
                              setState(() => _presetMinutes = mins),
                        ),
                    ],
                  ),
                if (_mode == 'custom')
                  TextField(
                    controller: _customMinutesController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Minutes'),
                  ),
                const SizedBox(height: WainSpacing.sm),
                TextField(
                  key: const Key('focus_title_field'),
                  controller: _titleController,
                  decoration: const InputDecoration(
                    labelText: 'Session label',
                    hintText: 'Deep work, reading, coding...',
                  ),
                ),
                const SizedBox(height: WainSpacing.sm),
                DropdownButtonFormField<String?>(
                  initialValue: openTasks.any((t) => t.id == _selectedTaskId)
                      ? _selectedTaskId
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Link to Task (optional)',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('None (Standalone)'),
                    ),
                    for (final t in openTasks)
                      DropdownMenuItem<String?>(
                        value: t.id,
                        child: Text(t.title, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) {
                    setState(() {
                      _selectedTaskId = v;
                      if (v != null && _titleController.text.trim().isEmpty) {
                        final matched = openTasks
                            .where((t) => t.id == v)
                            .firstOrNull;
                        if (matched != null) {
                          _titleController.text = matched.title;
                        }
                      }
                    });
                  },
                ),
                const SizedBox(height: WainSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('focus_start_button'),
                        onPressed: () =>
                            _startSession(taskIdOverride: effectiveTaskId),
                        icon: const Icon(Icons.play_arrow, size: 18),
                        label: const Text('Start Focus'),
                      ),
                    ),
                    const SizedBox(width: WainSpacing.xs),
                    OutlinedButton(
                      key: const Key('focus_manual_button'),
                      onPressed: () => _showManualSessionDialog(context),
                      child: const Text('Log Past'),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: WainSpacing.lg),
              Text(
                'Recent Sessions',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: WainSpacing.xs),
              if (history.isEmpty)
                Text(
                  'No completed focus sessions yet.',
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else
                for (final item in history.take(5)) ...[
                  WainCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: WainSpacing.sm,
                      vertical: WainSpacing.xs,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.title,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              Text(
                                formatDurationSummary(
                                  computeElapsedSeconds(
                                    item,
                                    DateTime.now().toUtc(),
                                  ),
                                ),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Edit session',
                          onPressed: () =>
                              _showEditSessionDialog(context, item),
                          icon: const Icon(Icons.edit_outlined, size: 16),
                        ),
                        IconButton(
                          tooltip: 'Delete session',
                          onPressed: () => ref
                              .read(focusRepositoryProvider)
                              .softDeleteSession(
                                sessionId: item.id,
                                accountMode: accountMode,
                              ),
                          icon: const Icon(Icons.delete_outline, size: 16),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: WainSpacing.xs),
                ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Future<void> _showManualSessionDialog(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const _ManualSessionDialog(),
    );
  }

  Future<void> _showEditSessionDialog(
    BuildContext context,
    FocusSession session,
  ) {
    return showDialog<void>(
      context: context,
      builder: (_) => _ManualSessionDialog(existing: session),
    );
  }
}

class _ManualSessionDialog extends ConsumerStatefulWidget {
  const _ManualSessionDialog({this.existing});

  final FocusSession? existing;

  @override
  ConsumerState<_ManualSessionDialog> createState() =>
      _ManualSessionDialogState();
}

class _ManualSessionDialogState extends ConsumerState<_ManualSessionDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _minutesController;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _titleController = TextEditingController(
      text: existing?.title ?? 'Focus Session',
    );
    final mins = existing == null
        ? 25
        : (computeElapsedSeconds(existing, DateTime.now().toUtc()) / 60)
              .round()
              .clamp(1, 600);
    _minutesController = TextEditingController(text: mins.toString());
  }

  @override
  void dispose() {
    _titleController.dispose();
    _minutesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.existing == null ? 'Log Focus Session' : 'Edit Focus Session',
      ),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(labelText: 'Session label'),
            ),
            const SizedBox(height: WainSpacing.sm),
            TextField(
              controller: _minutesController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Duration (min)'),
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
          onPressed: () async {
            final account = ref.read(accountControllerProvider).value?.account;
            if (account == null) return;
            final mins = int.tryParse(_minutesController.text.trim());
            if (mins == null || mins < 1) {
              setState(() => _error = 'Enter at least 1 minute.');
              return;
            }
            final repo = ref.read(focusRepositoryProvider);
            if (widget.existing == null) {
              await repo.createManualSession(
                userId: account.profile.id,
                accountMode: account.profile.accountMode,
                title: _titleController.text,
                durationMinutes: mins,
              );
            } else {
              await repo.updateCompletedSession(
                existing: widget.existing!,
                accountMode: account.profile.accountMode,
                title: _titleController.text,
                durationMinutes: mins,
              );
            }
            if (context.mounted) Navigator.of(context).pop();
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
