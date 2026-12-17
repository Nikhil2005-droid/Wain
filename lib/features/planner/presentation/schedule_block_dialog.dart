import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/wain_tokens.dart';
import '../../../core/widgets/wain_surface.dart';
import '../../../data/local/app_database.dart';
import '../../account/presentation/account_controller.dart';
import '../domain/planner_logic.dart';
import 'planner_controller.dart';

const List<String> _blockColorHexes = [
  '#4F46E5',
  '#0EA5E9',
  '#10B981',
  '#F59E0B',
  '#EC4899',
];

/// Opens a dialog to create or edit a [ScheduledActivity], optionally linked to a [Task] or [Habit].
Future<void> showScheduleBlockDialog(
  BuildContext context,
  WidgetRef ref, {
  ScheduledActivity? existing,
  Task? linkedTask,
  Habit? linkedHabit,
  DateTime? initialDate,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ScheduleBlockDialog(
      existing: existing,
      linkedTask: linkedTask,
      linkedHabit: linkedHabit,
      initialDate: initialDate,
    ),
  );
}

class _ScheduleBlockDialog extends ConsumerStatefulWidget {
  const _ScheduleBlockDialog({
    this.existing,
    this.linkedTask,
    this.linkedHabit,
    this.initialDate,
  });

  final ScheduledActivity? existing;
  final Task? linkedTask;
  final Habit? linkedHabit;
  final DateTime? initialDate;

  @override
  ConsumerState<_ScheduleBlockDialog> createState() =>
      _ScheduleBlockDialogState();
}

class _ScheduleBlockDialogState extends ConsumerState<_ScheduleBlockDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _notesController;

  late DateTime _selectedDate;
  late TimeOfDay _startTime;
  late TimeOfDay _endTime;
  late String _colorHex;
  late String _recurrence;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    final linkedTask = widget.linkedTask;
    final linkedHabit = widget.linkedHabit;

    _titleController = TextEditingController(
      text: existing?.title ?? linkedTask?.title ?? linkedHabit?.title ?? '',
    );
    _notesController = TextEditingController(
      text: existing?.notes ?? linkedTask?.notes ?? linkedHabit?.notes ?? '',
    );

    final now = DateTime.now();
    final DateTime baseDate =
        widget.initialDate ??
        (existing != null
            ? DateTime.fromMillisecondsSinceEpoch(
                existing.plannedStart,
                isUtc: true,
              ).toLocal()
            : ref.read(plannerSelectedDateProvider));

    _selectedDate = DateTime(baseDate.year, baseDate.month, baseDate.day);
    _startTime = existing != null
        ? TimeOfDay.fromDateTime(
            DateTime.fromMillisecondsSinceEpoch(
              existing.plannedStart,
              isUtc: true,
            ).toLocal(),
          )
        : TimeOfDay(hour: (now.hour + 1).clamp(8, 20), minute: 0);

    final defaultMinutes = existing != null
        ? ((existing.plannedEnd - existing.plannedStart) ~/ 60000).clamp(
            15,
            480,
          )
        : (linkedTask?.estimatedMinutes ?? 60).clamp(15, 480);

    _endTime = _addMinutesToTime(_startTime, defaultMinutes);
    _colorHex =
        existing?.colorHex ?? linkedHabit?.colorHex ?? _blockColorHexes.first;
    _recurrence = existing?.recurrenceRule ?? 'none';
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final account = ref.read(accountControllerProvider).value?.account;
    if (account == null) return;

    final startDt = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      _startTime.hour,
      _startTime.minute,
    );
    final endDt = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      _endTime.hour,
      _endTime.minute,
    );

    if (_titleController.text.trim().isEmpty) {
      setState(() => _errorText = 'Title is required.');
      return;
    }
    if (!endDt.isAfter(startDt)) {
      setState(() => _errorText = 'End time must be after start time.');
      return;
    }

    final repo = ref.read(plannerRepositoryProvider);
    final recurrenceVal = _recurrence == 'none' ? null : _recurrence;
    final existing = widget.existing;
    final linkedTask = widget.linkedTask;

    if (existing != null) {
      await repo.updateActivity(
        existing: existing,
        accountMode: account.profile.accountMode,
        title: _titleController.text,
        plannedStartLocal: startDt,
        plannedEndLocal: endDt,
        notes: _notesController.text,
        colorHex: _colorHex,
        recurrenceRule: recurrenceVal,
      );
    } else {
      await repo.createActivity(
        userId: account.profile.id,
        accountMode: account.profile.accountMode,
        title: _titleController.text,
        plannedStartLocal: startDt,
        plannedEndLocal: endDt,
        taskId: linkedTask?.id,
        habitId: widget.linkedHabit?.id,
        categoryId: linkedTask?.categoryId ?? widget.linkedHabit?.categoryId,
        notes: _notesController.text,
        colorHex: _colorHex,
        recurrenceRule: recurrenceVal,
      );
    }

    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(accountControllerProvider).value?.account;
    final use24h = account?.preferences.use24hClock ?? false;

    final startDt = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      _startTime.hour,
      _startTime.minute,
    );
    final endDt = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      _endTime.hour,
      _endTime.minute,
    );

    return AlertDialog(
      title: Text(
        widget.existing != null
            ? 'Edit Time Block'
            : (widget.linkedTask != null
                  ? 'Schedule Task'
                  : (widget.linkedHabit != null
                        ? 'Schedule Habit'
                        : 'New Planner Block')),
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('block_title_field'),
                controller: _titleController,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              const SizedBox(height: WainSpacing.sm),
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _selectedDate,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null) {
                    setState(() => _selectedDate = picked);
                  }
                },
                icon: const Icon(Icons.calendar_today_outlined, size: 16),
                label: Text(
                  '${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}',
                ),
              ),
              const SizedBox(height: WainSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: _startTime,
                        );
                        if (picked != null) {
                          setState(() {
                            _startTime = picked;
                            final startTotal = picked.hour * 60 + picked.minute;
                            final endTotal =
                                _endTime.hour * 60 + _endTime.minute;
                            if (endTotal <= startTotal) {
                              _endTime = _addMinutesToTime(picked, 60);
                            }
                          });
                        }
                      },
                      child: Text(
                        'Start: ${formatClockTime(startDt, use24hClock: use24h)}',
                      ),
                    ),
                  ),
                  const SizedBox(width: WainSpacing.xs),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: _endTime,
                        );
                        if (picked != null) {
                          setState(() => _endTime = picked);
                        }
                      },
                      child: Text(
                        'End: ${formatClockTime(endDt, use24hClock: use24h)}',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: WainSpacing.xs),
              Wrap(
                spacing: WainSpacing.xs,
                children: [
                  for (final mins in [30, 45, 60, 90])
                    ActionChip(
                      label: Text('${mins}m'),
                      onPressed: () {
                        setState(() {
                          _endTime = _addMinutesToTime(_startTime, mins);
                        });
                      },
                    ),
                ],
              ),
              const SizedBox(height: WainSpacing.sm),
              DropdownButtonFormField<String>(
                initialValue: _recurrence,
                decoration: const InputDecoration(labelText: 'Repeat'),
                items: const [
                  DropdownMenuItem(value: 'none', child: Text('Once')),
                  DropdownMenuItem(value: 'daily', child: Text('Daily')),
                  DropdownMenuItem(value: 'weekdays', child: Text('Weekdays')),
                  DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _recurrence = v);
                },
              ),
              const SizedBox(height: WainSpacing.sm),
              WainColorPickerRow(
                hexOptions: _blockColorHexes,
                selectedHex: _colorHex,
                onSelected: (hex) => setState(() => _colorHex = hex),
              ),
              const SizedBox(height: WainSpacing.sm),
              TextField(
                controller: _notesController,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Notes'),
              ),
              if (_errorText != null) ...[
                const SizedBox(height: WainSpacing.xs),
                Text(
                  _errorText!,
                  style: TextStyle(
                    color: context.wainColors.danger,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('save_block_button'),
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}

TimeOfDay _addMinutesToTime(TimeOfDay time, int minutes) {
  final total = (time.hour * 60 + time.minute + minutes).clamp(0, 23 * 60 + 59);
  return TimeOfDay(hour: total ~/ 60, minute: total % 60);
}
