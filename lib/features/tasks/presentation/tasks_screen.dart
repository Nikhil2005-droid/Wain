import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/wain_tokens.dart';
import '../../../core/widgets/wain_surface.dart';
import '../../../data/local/app_database.dart';
import '../../../data/local/sync_fields.dart';
import '../../account/presentation/account_controller.dart';
import '../../planner/presentation/schedule_block_dialog.dart';
import '../domain/task_filter.dart';
import 'task_editor_dialog.dart';
import 'tasks_controller.dart';

enum _TasksSection { tasks, projects, goals }

class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  _TasksSection _section = _TasksSection.tasks;
  final _quickAddController = TextEditingController();
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _quickAddController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _submitQuickTask() async {
    final title = _quickAddController.text.trim();
    if (title.isEmpty) return;

    final account = ref.read(accountControllerProvider).value?.account;
    if (account == null) return;

    final filter = ref.read(taskFilterProvider);
    await ref
        .read(tasksRepositoryProvider)
        .createTask(
          userId: account.profile.id,
          accountMode: account.profile.accountMode,
          title: title,
          projectId: filter.projectId,
        );
    _quickAddController.clear();
  }

  @override
  Widget build(BuildContext context) {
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
                    title: 'Tasks, Projects & Goals',
                    subtitle:
                        'Capture unscheduled work, break down goals, and schedule onto your Planner.',
                    trailing: FilledButton.icon(
                      key: const Key('tasks_primary_add_button'),
                      onPressed: () {
                        switch (_section) {
                          case _TasksSection.tasks:
                            showTaskEditorDialog(context, ref);
                          case _TasksSection.projects:
                            _showCreateProjectDialog(context, ref);
                          case _TasksSection.goals:
                            _showCreateGoalDialog(context, ref);
                        }
                      },
                      icon: const Icon(Icons.add, size: 18),
                      label: Text(switch (_section) {
                        _TasksSection.tasks => 'New Task',
                        _TasksSection.projects => 'New Project',
                        _TasksSection.goals => 'New Goal',
                      }),
                    ),
                  ),
                  const SizedBox(height: WainSpacing.md),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SegmentedButton<_TasksSection>(
                      segments: const [
                        ButtonSegment(
                          value: _TasksSection.tasks,
                          label: Text('Tasks'),
                          icon: Icon(Icons.check_circle_outline, size: 16),
                        ),
                        ButtonSegment(
                          value: _TasksSection.projects,
                          label: Text('Projects'),
                          icon: Icon(Icons.folder_outlined, size: 16),
                        ),
                        ButtonSegment(
                          value: _TasksSection.goals,
                          label: Text('Goals'),
                          icon: Icon(Icons.flag_outlined, size: 16),
                        ),
                      ],
                      selected: {_section},
                      onSelectionChanged: (s) =>
                          setState(() => _section = s.first),
                    ),
                  ),
                  const SizedBox(height: WainSpacing.lg),
                  switch (_section) {
                    _TasksSection.tasks => _buildTasksBody(context),
                    _TasksSection.projects => _buildProjectsBody(context),
                    _TasksSection.goals => _buildGoalsBody(context),
                  },
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTasksBody(BuildContext context) {
    final colors = context.wainColors;
    final filter = ref.watch(taskFilterProvider);
    final filteredAsync = ref.watch(filteredTasksProvider);
    final projects =
        ref.watch(projectsStreamProvider).value ?? const <Project>[];
    final projectById = {for (final p in projects) p.id: p};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WainCard(
          padding: const EdgeInsets.symmetric(
            horizontal: WainSpacing.sm,
            vertical: WainSpacing.xs,
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('quick_add_task_field'),
                  controller: _quickAddController,
                  onSubmitted: (_) => _submitQuickTask(),
                  decoration: const InputDecoration(
                    hintText: 'Quick add a task (Enter to save)...',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                  ),
                ),
              ),
              IconButton(
                key: const Key('quick_add_task_submit'),
                tooltip: 'Add task',
                onPressed: _submitQuickTask,
                icon: Icon(Icons.arrow_upward_rounded, color: colors.accent),
              ),
            ],
          ),
        ),
        const SizedBox(height: WainSpacing.md),
        Wrap(
          spacing: WainSpacing.xs,
          runSpacing: WainSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final scope in TaskViewScope.values)
              ChoiceChip(
                label: Text(_scopeLabel(scope)),
                selected: filter.scope == scope,
                onSelected: (_) =>
                    ref.read(taskFilterProvider.notifier).setScope(scope),
              ),
            if (filter.projectId != null)
              InputChip(
                key: const Key('clear_project_filter_chip'),
                label: Text(
                  'Project: ${projectById[filter.projectId]?.name ?? 'Selected'}',
                ),
                onDeleted: () => ref
                    .read(taskFilterProvider.notifier)
                    .setProjectFilter(null),
              ),
          ],
        ),
        const SizedBox(height: WainSpacing.sm),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('tasks_search_field'),
                controller: _searchController,
                onChanged: (q) =>
                    ref.read(taskFilterProvider.notifier).setSearchQuery(q),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search, size: 18),
                  hintText: 'Search tasks, notes, or tags...',
                  suffixIcon: filter.searchQuery.isNotEmpty
                      ? IconButton(
                          onPressed: () {
                            _searchController.clear();
                            ref
                                .read(taskFilterProvider.notifier)
                                .setSearchQuery('');
                          },
                          icon: const Icon(Icons.close, size: 16),
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(width: WainSpacing.sm),
            DropdownButton<int?>(
              value: filter.priorityFilter,
              hint: const Text('Priority'),
              underline: const SizedBox.shrink(),
              items: const [
                DropdownMenuItem<int?>(value: null, child: Text('All')),
                DropdownMenuItem(
                  value: TaskPriority.urgent,
                  child: Text('Urgent'),
                ),
                DropdownMenuItem(value: TaskPriority.high, child: Text('High')),
                DropdownMenuItem(
                  value: TaskPriority.medium,
                  child: Text('Medium'),
                ),
                DropdownMenuItem(value: TaskPriority.low, child: Text('Low')),
              ],
              onChanged: (value) => ref
                  .read(taskFilterProvider.notifier)
                  .setPriorityFilter(value),
            ),
          ],
        ),
        const SizedBox(height: WainSpacing.md),
        filteredAsync.when(
          data: (result) {
            if (result.topLevelTasks.isEmpty) {
              return WainCard(
                child: Column(
                  children: [
                    Icon(
                      Icons.check_circle_outline,
                      size: 32,
                      color: colors.textMuted,
                    ),
                    const SizedBox(height: WainSpacing.xs),
                    Text(
                      'No tasks match this view',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: WainSpacing.xxs),
                    Text(
                      'Use Quick Add above or adjust your filters.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (filter.projectId != null ||
                        filter.priorityFilter != null ||
                        filter.searchQuery.isNotEmpty ||
                        filter.scope != TaskViewScope.all) ...[
                      const SizedBox(height: WainSpacing.xs),
                      TextButton(
                        onPressed: () {
                          _searchController.clear();
                          ref.read(taskFilterProvider.notifier).resetFilters();
                        },
                        child: const Text('Clear filters'),
                      ),
                    ],
                  ],
                ),
              );
            }

            return Column(
              children: [
                for (final task in result.topLevelTasks) ...[
                  _TaskItemCard(
                    task: task,
                    subtasks: result.subtasksByParent[task.id] ?? const [],
                    project: task.projectId != null
                        ? projectById[task.projectId]
                        : null,
                  ),
                  const SizedBox(height: WainSpacing.xs),
                ],
              ],
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => WainCard(child: Text('Error loading tasks: $err')),
        ),
      ],
    );
  }

  Widget _buildProjectsBody(BuildContext context) {
    final colors = context.wainColors;
    final projectsAsync = ref.watch(projectsStreamProvider);
    final tasks = ref.watch(tasksStreamProvider).value ?? const <Task>[];
    final goals = ref.watch(goalsStreamProvider).value ?? const <Goal>[];
    final goalById = {for (final g in goals) g.id: g};
    final account = ref.watch(accountControllerProvider).value?.account;

    return projectsAsync.when(
      data: (projects) {
        if (projects.isEmpty) {
          return WainCard(
            child: Column(
              children: [
                Icon(Icons.folder_outlined, size: 32, color: colors.textMuted),
                const SizedBox(height: WainSpacing.xs),
                Text(
                  'No projects yet',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: WainSpacing.xxs),
                Text(
                  'Group related tasks and link them to your long-term goals.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          );
        }

        return Column(
          children: [
            for (final project in projects) ...[
              Builder(
                builder: (context) {
                  final projectTasks = tasks
                      .where(
                        (t) =>
                            t.deletedAt == null &&
                            t.parentTaskId == null &&
                            t.projectId == project.id,
                      )
                      .toList();
                  final doneCount = projectTasks
                      .where((t) => t.status == 'done')
                      .length;
                  final linkedGoal = project.goalId != null
                      ? goalById[project.goalId]
                      : null;

                  return WainCard(
                    onTap: () {
                      ref
                          .read(taskFilterProvider.notifier)
                          .setProjectFilter(project.id);
                      setState(() => _section = _TasksSection.tasks);
                    },
                    child: Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: parseHexColor(project.colorHex),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: WainSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                project.name,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${projectTasks.length - doneCount} open · $doneCount done${linkedGoal != null ? ' · Goal: ${linkedGoal.title}' : ''}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        if (project.isArchived)
                          const WainBadge(label: 'Archived'),
                        IconButton(
                          tooltip: project.isArchived ? 'Unarchive' : 'Archive',
                          onPressed: account == null
                              ? null
                              : () => ref
                                    .read(tasksRepositoryProvider)
                                    .toggleArchiveProject(
                                      project: project,
                                      accountMode: account.profile.accountMode,
                                    ),
                          icon: Icon(
                            project.isArchived
                                ? Icons.unarchive_outlined
                                : Icons.archive_outlined,
                            size: 18,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Delete project',
                          onPressed: account == null
                              ? null
                              : () => ref
                                    .read(tasksRepositoryProvider)
                                    .softDeleteProject(
                                      projectId: project.id,
                                      accountMode: account.profile.accountMode,
                                    ),
                          icon: const Icon(Icons.delete_outline, size: 18),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: WainSpacing.xs),
            ],
          ],
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => WainCard(child: Text('Error loading projects: $err')),
    );
  }

  Widget _buildGoalsBody(BuildContext context) {
    final colors = context.wainColors;
    final goalsAsync = ref.watch(goalsStreamProvider);
    final milestones =
        ref.watch(milestonesStreamProvider).value ?? const <Milestone>[];
    final account = ref.watch(accountControllerProvider).value?.account;

    return goalsAsync.when(
      data: (goals) {
        if (goals.isEmpty) {
          return WainCard(
            child: Column(
              children: [
                Icon(Icons.flag_outlined, size: 32, color: colors.textMuted),
                const SizedBox(height: WainSpacing.xs),
                Text(
                  'No goals yet',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: WainSpacing.xxs),
                Text(
                  'Define outcomes with measurable milestones.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          );
        }

        return Column(
          children: [
            for (final goal in goals) ...[
              _GoalCard(
                goal: goal,
                milestones: milestones
                    .where((m) => m.goalId == goal.id && m.deletedAt == null)
                    .toList(),
                accountMode: account?.profile.accountMode ?? 'offlineOnly',
                userId: account?.profile.id ?? '',
              ),
              const SizedBox(height: WainSpacing.sm),
            ],
          ],
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => WainCard(child: Text('Error loading goals: $err')),
    );
  }

  Future<void> _showCreateProjectDialog(BuildContext context, WidgetRef ref) {
    return showDialog<void>(
      context: context,
      builder: (_) => const _ProjectEditorDialog(),
    );
  }

  Future<void> _showCreateGoalDialog(BuildContext context, WidgetRef ref) {
    return showDialog<void>(
      context: context,
      builder: (_) => const _GoalEditorDialog(),
    );
  }

  String _scopeLabel(TaskViewScope scope) => switch (scope) {
    TaskViewScope.all => 'All Open',
    TaskViewScope.today => 'Today',
    TaskViewScope.upcoming => 'Upcoming',
    TaskViewScope.inbox => 'Inbox',
    TaskViewScope.completed => 'Completed',
  };
}

class _TaskItemCard extends ConsumerStatefulWidget {
  const _TaskItemCard({
    required this.task,
    required this.subtasks,
    this.project,
  });

  final Task task;
  final List<Task> subtasks;
  final Project? project;

  @override
  ConsumerState<_TaskItemCard> createState() => _TaskItemCardState();
}

class _TaskItemCardState extends ConsumerState<_TaskItemCard> {
  bool _expanded = false;
  final _subtaskController = TextEditingController();

  @override
  void dispose() {
    _subtaskController.dispose();
    super.dispose();
  }

  Future<void> _addSubtask() async {
    final text = _subtaskController.text.trim();
    if (text.isEmpty) return;
    final account = ref.read(accountControllerProvider).value?.account;
    if (account == null) return;

    await ref
        .read(tasksRepositoryProvider)
        .createTask(
          userId: account.profile.id,
          accountMode: account.profile.accountMode,
          title: text,
          parentTaskId: widget.task.id,
        );
    _subtaskController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.wainColors;
    final account = ref.watch(accountControllerProvider).value?.account;
    final accountMode = account?.profile.accountMode ?? 'offlineOnly';
    final isDone = widget.task.status == 'done';
    final doneSubtasks = widget.subtasks
        .where((s) => s.status == 'done')
        .length;

    return WainCard(
      padding: const EdgeInsets.symmetric(
        horizontal: WainSpacing.sm,
        vertical: WainSpacing.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Checkbox(
                value: isDone,
                onChanged: (_) => ref
                    .read(tasksRepositoryProvider)
                    .toggleTaskDone(
                      task: widget.task,
                      accountMode: accountMode,
                    ),
              ),
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _expanded = !_expanded),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.task.title,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                          decoration: isDone
                              ? TextDecoration.lineThrough
                              : TextDecoration.none,
                          color: isDone ? colors.textMuted : colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: WainSpacing.xs,
                        runSpacing: 2,
                        children: [
                          WainBadge(
                            label: TaskPriority.label(widget.task.priority),
                            color: _priorityColor(widget.task.priority, colors),
                          ),
                          if (widget.project != null)
                            WainBadge(label: widget.project!.name),
                          if (widget.subtasks.isNotEmpty)
                            WainBadge(
                              label:
                                  '$doneSubtasks/${widget.subtasks.length} sub',
                            ),
                          if (widget.task.estimatedMinutes != null)
                            WainBadge(
                              label: '${widget.task.estimatedMinutes}m',
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Schedule on Planner',
                onPressed: () => showScheduleBlockDialog(
                  context,
                  ref,
                  linkedTask: widget.task,
                ),
                icon: const Icon(Icons.calendar_today_outlined, size: 17),
              ),
              IconButton(
                tooltip: 'Edit task',
                onPressed: () =>
                    showTaskEditorDialog(context, ref, existing: widget.task),
                icon: const Icon(Icons.edit_outlined, size: 17),
              ),
              IconButton(
                tooltip: 'Delete task',
                onPressed: () => ref
                    .read(tasksRepositoryProvider)
                    .softDeleteTask(
                      taskId: widget.task.id,
                      accountMode: accountMode,
                    ),
                icon: const Icon(Icons.delete_outline, size: 17),
              ),
            ],
          ),
          if (_expanded) ...[
            if (widget.task.notes != null)
              Padding(
                padding: const EdgeInsets.only(
                  left: 44,
                  bottom: WainSpacing.xs,
                ),
                child: Text(
                  widget.task.notes!,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(left: 36),
              child: Column(
                children: [
                  for (final sub in widget.subtasks)
                    Row(
                      children: [
                        Checkbox(
                          value: sub.status == 'done',
                          onChanged: (_) => ref
                              .read(tasksRepositoryProvider)
                              .toggleTaskDone(
                                task: sub,
                                accountMode: accountMode,
                              ),
                        ),
                        Expanded(
                          child: Text(
                            sub.title,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  decoration: sub.status == 'done'
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, size: 15),
                          onPressed: () => ref
                              .read(tasksRepositoryProvider)
                              .softDeleteTask(
                                taskId: sub.id,
                                accountMode: accountMode,
                              ),
                        ),
                      ],
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _subtaskController,
                          onSubmitted: (_) => _addSubtask(),
                          decoration: const InputDecoration(
                            hintText: 'Add a subtask...',
                          ),
                        ),
                      ),
                      const SizedBox(width: WainSpacing.xs),
                      TextButton(
                        onPressed: _addSubtask,
                        child: const Text('Add'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Color _priorityColor(int priority, WainColors colors) => switch (priority) {
    TaskPriority.urgent => colors.danger,
    TaskPriority.high => colors.warning,
    TaskPriority.medium => colors.accent,
    _ => colors.textSecondary,
  };
}

class _GoalCard extends ConsumerStatefulWidget {
  const _GoalCard({
    required this.goal,
    required this.milestones,
    required this.accountMode,
    required this.userId,
  });

  final Goal goal;
  final List<Milestone> milestones;
  final String accountMode;
  final String userId;

  @override
  ConsumerState<_GoalCard> createState() => _GoalCardState();
}

class _GoalCardState extends ConsumerState<_GoalCard> {
  final _milestoneController = TextEditingController();

  @override
  void dispose() {
    _milestoneController.dispose();
    super.dispose();
  }

  Future<void> _addMilestone() async {
    final text = _milestoneController.text.trim();
    if (text.isEmpty || widget.userId.isEmpty) return;

    await ref
        .read(tasksRepositoryProvider)
        .createMilestone(
          userId: widget.userId,
          accountMode: widget.accountMode,
          goalId: widget.goal.id,
          title: text,
          sortOrder: widget.milestones.length,
        );
    _milestoneController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final completed = widget.milestones.where((m) => m.isCompleted).length;
    final total = widget.milestones.length;
    final progress = total == 0 ? 0.0 : completed / total;

    return WainCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.goal.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (widget.goal.description != null)
                      Text(
                        widget.goal.description!,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              WainBadge(
                label: total == 0
                    ? widget.goal.status
                    : '$completed/$total milestones',
              ),
              IconButton(
                tooltip: 'Delete goal',
                onPressed: () => ref
                    .read(tasksRepositoryProvider)
                    .softDeleteGoal(
                      goalId: widget.goal.id,
                      accountMode: widget.accountMode,
                    ),
                icon: const Icon(Icons.delete_outline, size: 18),
              ),
            ],
          ),
          if (total > 0) ...[
            const SizedBox(height: WainSpacing.xs),
            LinearProgressIndicator(value: progress),
          ],
          const SizedBox(height: WainSpacing.xs),
          for (final milestone in widget.milestones)
            Row(
              children: [
                Checkbox(
                  value: milestone.isCompleted,
                  onChanged: (_) => ref
                      .read(tasksRepositoryProvider)
                      .toggleMilestone(
                        milestone: milestone,
                        accountMode: widget.accountMode,
                      ),
                ),
                Expanded(
                  child: Text(
                    milestone.title,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      decoration: milestone.isCompleted
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                ),
              ],
            ),
          const SizedBox(height: WainSpacing.xs),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _milestoneController,
                  onSubmitted: (_) => _addMilestone(),
                  decoration: const InputDecoration(
                    hintText: 'Add milestone...',
                  ),
                ),
              ),
              const SizedBox(width: WainSpacing.xs),
              TextButton(onPressed: _addMilestone, child: const Text('Add')),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProjectEditorDialog extends ConsumerStatefulWidget {
  const _ProjectEditorDialog();

  @override
  ConsumerState<_ProjectEditorDialog> createState() =>
      _ProjectEditorDialogState();
}

class _ProjectEditorDialogState extends ConsumerState<_ProjectEditorDialog> {
  final _nameController = TextEditingController();
  String? _goalId;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final goals = ref.watch(goalsStreamProvider).value ?? const <Goal>[];

    return AlertDialog(
      title: const Text('New Project'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('project_name_field'),
              controller: _nameController,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Project name'),
            ),
            const SizedBox(height: WainSpacing.sm),
            DropdownButtonFormField<String?>(
              initialValue: _goalId,
              decoration: const InputDecoration(labelText: 'Linked Goal'),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('None'),
                ),
                for (final g in goals)
                  DropdownMenuItem<String?>(value: g.id, child: Text(g.title)),
              ],
              onChanged: (v) => setState(() => _goalId = v),
            ),
            if (_error != null) ...[
              const SizedBox(height: WainSpacing.xs),
              Text(_error!, style: TextStyle(color: context.wainColors.danger)),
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
          key: const Key('save_project_button'),
          onPressed: () async {
            final account = ref.read(accountControllerProvider).value?.account;
            if (account == null) return;
            if (_nameController.text.trim().isEmpty) {
              setState(() => _error = 'Project name is required.');
              return;
            }
            await ref
                .read(tasksRepositoryProvider)
                .createProject(
                  userId: account.profile.id,
                  accountMode: account.profile.accountMode,
                  name: _nameController.text,
                  goalId: _goalId,
                );
            if (context.mounted) Navigator.of(context).pop();
          },
          child: const Text('Create'),
        ),
      ],
    );
  }
}

class _GoalEditorDialog extends ConsumerStatefulWidget {
  const _GoalEditorDialog();

  @override
  ConsumerState<_GoalEditorDialog> createState() => _GoalEditorDialogState();
}

class _GoalEditorDialogState extends ConsumerState<_GoalEditorDialog> {
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New Goal'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('goal_title_field'),
              controller: _titleController,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Goal title'),
            ),
            const SizedBox(height: WainSpacing.sm),
            TextField(
              controller: _descController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: WainSpacing.xs),
              Text(_error!, style: TextStyle(color: context.wainColors.danger)),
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
          key: const Key('save_goal_button'),
          onPressed: () async {
            final account = ref.read(accountControllerProvider).value?.account;
            if (account == null) return;
            if (_titleController.text.trim().isEmpty) {
              setState(() => _error = 'Goal title is required.');
              return;
            }
            await ref
                .read(tasksRepositoryProvider)
                .createGoal(
                  userId: account.profile.id,
                  accountMode: account.profile.accountMode,
                  title: _titleController.text,
                  description: _descController.text,
                );
            if (context.mounted) Navigator.of(context).pop();
          },
          child: const Text('Create'),
        ),
      ],
    );
  }
}
