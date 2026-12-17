import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/wain_tokens.dart';
import '../../../core/widgets/wain_surface.dart';
import '../../../data/local/app_database.dart';
import '../../account/presentation/account_controller.dart';
import '../domain/habit_logic.dart';
import 'habits_controller.dart';

const List<String> _habitColorHexes = [
  '#10B981',
  '#4F46E5',
  '#0EA5E9',
  '#F59E0B',
  '#EC4899',
];

Future<void> showHabitEditorDialog(
  BuildContext context,
  WidgetRef ref, {
  Habit? existing,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _HabitEditorDialog(existing: existing),
  );
}

class _HabitEditorDialog extends ConsumerStatefulWidget {
  const _HabitEditorDialog({this.existing});

  final Habit? existing;

  @override
  ConsumerState<_HabitEditorDialog> createState() => _HabitEditorDialogState();
}

class _HabitEditorDialogState extends ConsumerState<_HabitEditorDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _notesController;
  late final TextEditingController _targetValueController;
  late final TextEditingController _targetUnitController;

  late String _targetType;
  late String _frequencyType;
  late Set<int> _selectedDays;
  late int _timesPerWeek;
  late String _colorHex;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _titleController = TextEditingController(text: existing?.title ?? '');
    _notesController = TextEditingController(text: existing?.notes ?? '');
    _targetValueController = TextEditingController(
      text: (existing?.targetValue ?? 20).toString(),
    );
    _targetUnitController = TextEditingController(
      text: existing?.targetUnit ?? 'min',
    );

    _targetType = existing?.targetType ?? 'binary';
    _frequencyType = existing?.frequencyType ?? 'daily';
    _selectedDays = existing != null
        ? parseFrequencyDays(existing.frequencyDays)
        : {1, 2, 3, 4, 5};
    if (_selectedDays.isEmpty) {
      _selectedDays = {1, 2, 3, 4, 5};
    }
    _timesPerWeek = existing?.timesPerWeek ?? 3;
    _colorHex = existing?.colorHex ?? _habitColorHexes.first;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    _targetValueController.dispose();
    _targetUnitController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final account = ref.read(accountControllerProvider).value?.account;
    if (account == null) return;

    if (_titleController.text.trim().isEmpty) {
      setState(() => _error = 'Habit title is required.');
      return;
    }

    final parsedTarget = int.tryParse(_targetValueController.text.trim()) ?? 1;
    if (_targetType != 'binary' && parsedTarget < 1) {
      setState(() => _error = 'Target value must be at least 1.');
      return;
    }

    if (_frequencyType == 'weekdays' && _selectedDays.isEmpty) {
      setState(() => _error = 'Select at least one weekday.');
      return;
    }

    final sortedDays = _selectedDays.toList()..sort();
    final daysStr = sortedDays.join(',');
    final repo = ref.read(habitsRepositoryProvider);
    final existing = widget.existing;

    if (existing == null) {
      await repo.createHabit(
        userId: account.profile.id,
        accountMode: account.profile.accountMode,
        title: _titleController.text,
        notes: _notesController.text,
        colorHex: _colorHex,
        targetType: _targetType,
        targetValue: _targetType == 'binary' ? 1 : parsedTarget,
        targetUnit: _targetType == 'binary' ? '' : _targetUnitController.text,
        frequencyType: _frequencyType,
        frequencyDays: daysStr,
        timesPerWeek: _timesPerWeek,
      );
    } else {
      await repo.updateHabit(
        existing: existing,
        accountMode: account.profile.accountMode,
        title: _titleController.text,
        notes: _notesController.text,
        colorHex: _colorHex,
        targetType: _targetType,
        targetValue: _targetType == 'binary' ? 1 : parsedTarget,
        targetUnit: _targetType == 'binary' ? '' : _targetUnitController.text,
        frequencyType: _frequencyType,
        frequencyDays: daysStr,
        timesPerWeek: _timesPerWeek,
      );
    }

    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    const weekdayLabels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

    return AlertDialog(
      title: Text(widget.existing == null ? 'New Habit' : 'Edit Habit'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('habit_title_field'),
                controller: _titleController,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Habit title'),
              ),
              const SizedBox(height: WainSpacing.sm),
              DropdownButtonFormField<String>(
                initialValue: _targetType,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Tracking type'),
                items: const [
                  DropdownMenuItem(
                    value: 'binary',
                    child: Text('Check-in (Done / Not done)'),
                  ),
                  DropdownMenuItem(
                    value: 'count',
                    child: Text('Measurable Count (e.g. pages, reps)'),
                  ),
                  DropdownMenuItem(
                    value: 'duration',
                    child: Text('Measurable Duration (e.g. minutes)'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _targetType = v);
                },
              ),
              if (_targetType != 'binary') ...[
                const SizedBox(height: WainSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('habit_target_value_field'),
                        controller: _targetValueController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Daily target',
                        ),
                      ),
                    ),
                    const SizedBox(width: WainSpacing.sm),
                    Expanded(
                      child: TextField(
                        key: const Key('habit_target_unit_field'),
                        controller: _targetUnitController,
                        decoration: InputDecoration(
                          labelText: 'Unit',
                          hintText: _targetType == 'duration' ? 'min' : 'pages',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: WainSpacing.sm),
              DropdownButtonFormField<String>(
                initialValue: _frequencyType,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Schedule'),
                items: const [
                  DropdownMenuItem(value: 'daily', child: Text('Every day')),
                  DropdownMenuItem(
                    value: 'weekdays',
                    child: Text('Specific days of week'),
                  ),
                  DropdownMenuItem(
                    value: 'timesPerWeek',
                    child: Text('Times per week'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _frequencyType = v);
                },
              ),
              if (_frequencyType == 'weekdays') ...[
                const SizedBox(height: WainSpacing.xs),
                Wrap(
                  spacing: WainSpacing.xxs,
                  children: [
                    for (var day = 1; day <= 7; day++)
                      FilterChip(
                        label: Text(weekdayLabels[day - 1]),
                        selected: _selectedDays.contains(day),
                        onSelected: (selected) {
                          setState(() {
                            if (selected) {
                              _selectedDays.add(day);
                            } else {
                              _selectedDays.remove(day);
                            }
                          });
                        },
                      ),
                  ],
                ),
              ],
              if (_frequencyType == 'timesPerWeek') ...[
                const SizedBox(height: WainSpacing.xs),
                DropdownButtonFormField<int>(
                  initialValue: _timesPerWeek,
                  decoration: const InputDecoration(
                    labelText: 'Target per week',
                  ),
                  items: [
                    for (var n = 1; n <= 7; n++)
                      DropdownMenuItem(
                        value: n,
                        child: Text('$n times / week'),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _timesPerWeek = v);
                  },
                ),
              ],
              const SizedBox(height: WainSpacing.sm),
              WainColorPickerRow(
                hexOptions: _habitColorHexes,
                selectedHex: _colorHex,
                onSelected: (hex) => setState(() => _colorHex = hex),
              ),
              const SizedBox(height: WainSpacing.sm),
              TextField(
                controller: _notesController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                ),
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
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('save_habit_button'),
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
