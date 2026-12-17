import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/wain_tokens.dart';
import '../../../data/local/app_database.dart';
import '../../../data/local/sync_fields.dart';
import '../../account/presentation/account_controller.dart';
import 'tasks_controller.dart';

/// Opens a create/edit dialog for a [Task].
Future<void> showTaskEditorDialog(
  BuildContext context,
  WidgetRef ref, {
  Task? existing,
  String? defaultProjectId,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _TaskEditorDialog(
      existing: existing,
      defaultProjectId: defaultProjectId,
    ),
  );
}

class _TaskEditorDialog extends ConsumerStatefulWidget {
  const _TaskEditorDialog({this.existing, this.defaultProjectId});

  final Task? existing;
  final String? defaultProjectId;

  @override
  ConsumerState<_TaskEditorDialog> createState() => _TaskEditorDialogState();
}

class _TaskEditorDialogState extends ConsumerState<_TaskEditorDialog> {
  late final TextEditingController _titleController;
  late final TextEditingController _notesController;
  late final TextEditingController _tagsController;
  late final TextEditingController _estimateController;

  late int _priority;
  String? _selectedProjectId;
  DateTime? _dueDate;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _titleController = TextEditingController(text: existing?.title ?? '');
    _notesController = TextEditingController(text: existing?.notes ?? '');
    _tagsController = TextEditingController(text: existing?.tags ?? '');
    _estimateController = TextEditingController(
      text: existing?.estimatedMinutes?.toString() ?? '',
    );
    _priority = existing?.priority ?? TaskPriority.medium;
    _selectedProjectId = existing?.projectId ?? widget.defaultProjectId;
    _dueDate = existing?.dueAt != null
        ? DateTime.fromMillisecondsSinceEpoch(
            existing!.dueAt!,
            isUtc: true,
          ).toLocal()
        : null;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    _tagsController.dispose();
    _estimateController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final account = ref.read(accountControllerProvider).value?.account;
    if (account == null) return;

    if (_titleController.text.trim().isEmpty) {
      setState(() => _errorText = 'Task title is required.');
      return;
    }

    final parsedEstimate = int.tryParse(_estimateController.text.trim());
    final repo = ref.read(tasksRepositoryProvider);
    final existing = widget.existing;

    final projectsAsync = ref.read(projectsStreamProvider);
    final loadedProjects = projectsAsync.value ?? const <Project>[];
    final effectiveProjectId =
        !projectsAsync.hasValue ||
            loadedProjects.any((p) => p.id == _selectedProjectId)
        ? _selectedProjectId
        : null;

    if (existing == null) {
      await repo.createTask(
        userId: account.profile.id,
        accountMode: account.profile.accountMode,
        title: _titleController.text,
        notes: _notesController.text,
        priority: _priority,
        dueAt: _dueDate,
        estimatedMinutes: parsedEstimate,
        projectId: effectiveProjectId,
        tags: _tagsController.text,
      );
    } else {
      await repo.updateTask(
        existing: existing,
        accountMode: account.profile.accountMode,
        title: _titleController.text,
        notes: _notesController.text,
        priority: _priority,
        dueAt: _dueDate,
        clearDueAt: _dueDate == null,
        estimatedMinutes: parsedEstimate,
        clearEstimatedMinutes: parsedEstimate == null,
        projectId: effectiveProjectId,
        clearProjectId: effectiveProjectId == null,
        tags: _tagsController.text,
      );
    }

    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final projects =
        ref.watch(projectsStreamProvider).value ?? const <Project>[];

    return AlertDialog(
      title: Text(widget.existing == null ? 'New Task' : 'Edit Task'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('task_title_field'),
                controller: _titleController,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              const SizedBox(height: WainSpacing.sm),
              TextField(
                controller: _notesController,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Notes'),
              ),
              const SizedBox(height: WainSpacing.sm),
              DropdownButtonFormField<int>(
                initialValue: _priority,
                decoration: const InputDecoration(labelText: 'Priority'),
                items: const [
                  DropdownMenuItem(
                    value: TaskPriority.urgent,
                    child: Text('Urgent'),
                  ),
                  DropdownMenuItem(
                    value: TaskPriority.high,
                    child: Text('High'),
                  ),
                  DropdownMenuItem(
                    value: TaskPriority.medium,
                    child: Text('Medium'),
                  ),
                  DropdownMenuItem(value: TaskPriority.low, child: Text('Low')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _priority = v);
                },
              ),
              const SizedBox(height: WainSpacing.sm),
              DropdownButtonFormField<String?>(
                initialValue: projects.any((p) => p.id == _selectedProjectId)
                    ? _selectedProjectId
                    : null,
                decoration: const InputDecoration(labelText: 'Project'),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Inbox (No project)'),
                  ),
                  for (final project in projects)
                    DropdownMenuItem<String?>(
                      value: project.id,
                      child: Text(project.name),
                    ),
                ],
                onChanged: (v) => setState(() => _selectedProjectId = v),
              ),
              const SizedBox(height: WainSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final now = DateTime.now();
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _dueDate ?? now,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null) {
                          setState(() {
                            _dueDate = DateTime(
                              picked.year,
                              picked.month,
                              picked.day,
                              23,
                              59,
                            );
                          });
                        }
                      },
                      icon: const Icon(Icons.event_outlined, size: 16),
                      label: Text(
                        _dueDate == null
                            ? 'Set due date'
                            : 'Due ${_dueDate!.year}-${_dueDate!.month.toString().padLeft(2, '0')}-${_dueDate!.day.toString().padLeft(2, '0')}',
                      ),
                    ),
                  ),
                  if (_dueDate != null) ...[
                    const SizedBox(width: WainSpacing.xs),
                    IconButton(
                      tooltip: 'Clear due date',
                      onPressed: () => setState(() => _dueDate = null),
                      icon: const Icon(Icons.close, size: 18),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: WainSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _estimateController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Estimate (min)',
                        hintText: '30',
                      ),
                    ),
                  ),
                  const SizedBox(width: WainSpacing.sm),
                  Expanded(
                    child: TextField(
                      controller: _tagsController,
                      decoration: const InputDecoration(
                        labelText: 'Tags',
                        hintText: 'deep-work, study',
                      ),
                    ),
                  ),
                ],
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
          key: const Key('save_task_button'),
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
