import '../../../data/local/app_database.dart';

enum TaskViewScope { all, today, upcoming, inbox, completed }

enum TaskSortOrder { priority, dueDate, recent }

/// Filter parameters for Wain's Tasks view.
class TaskFilterState {
  const TaskFilterState({
    this.scope = TaskViewScope.all,
    this.sortOrder = TaskSortOrder.priority,
    this.searchQuery = '',
    this.projectId,
    this.priorityFilter,
  });

  final TaskViewScope scope;
  final TaskSortOrder sortOrder;
  final String searchQuery;
  final String? projectId;
  final int? priorityFilter;

  TaskFilterState copyWith({
    TaskViewScope? scope,
    TaskSortOrder? sortOrder,
    String? searchQuery,
    Object? projectId = _sentinel,
    Object? priorityFilter = _sentinel,
  }) {
    return TaskFilterState(
      scope: scope ?? this.scope,
      sortOrder: sortOrder ?? this.sortOrder,
      searchQuery: searchQuery ?? this.searchQuery,
      projectId: identical(projectId, _sentinel)
          ? this.projectId
          : projectId as String?,
      priorityFilter: identical(priorityFilter, _sentinel)
          ? this.priorityFilter
          : priorityFilter as int?,
    );
  }
}

const Object _sentinel = Object();

/// Filters top-level tasks and builds a `parentTaskId -> subtasks` lookup map.
class FilteredTasksResult {
  const FilteredTasksResult({
    required this.topLevelTasks,
    required this.subtasksByParent,
  });

  final List<Task> topLevelTasks;
  final Map<String, List<Task>> subtasksByParent;
}

FilteredTasksResult filterAndSortTasks({
  required List<Task> allTasks,
  required TaskFilterState filter,
  required DateTime nowLocal,
}) {
  final subtasksByParent = <String, List<Task>>{};
  final topLevel = <Task>[];

  for (final task in allTasks) {
    if (task.deletedAt != null) continue;
    final parentId = task.parentTaskId;
    if (parentId != null && parentId.isNotEmpty) {
      subtasksByParent.putIfAbsent(parentId, () => []).add(task);
    } else {
      topLevel.add(task);
    }
  }

  for (final subs in subtasksByParent.values) {
    subs.sort((a, b) => a.createdAt.compareTo(b.createdAt));
  }

  final startOfToday = DateTime(nowLocal.year, nowLocal.month, nowLocal.day);
  final endOfToday = startOfToday.add(const Duration(days: 1));
  final query = filter.searchQuery.trim().toLowerCase();

  final filtered = topLevel.where((task) {
    final isDone = task.status == 'done';

    switch (filter.scope) {
      case TaskViewScope.all:
        if (isDone) return false;
      case TaskViewScope.completed:
        if (!isDone) return false;
      case TaskViewScope.inbox:
        if (isDone || task.projectId != null) return false;
      case TaskViewScope.today:
        if (isDone || task.dueAt == null) return false;
        final dueLocal = DateTime.fromMillisecondsSinceEpoch(
          task.dueAt!,
          isUtc: true,
        ).toLocal();
        if (!dueLocal.isBefore(endOfToday)) return false;
      case TaskViewScope.upcoming:
        if (isDone || task.dueAt == null) return false;
        final dueLocal = DateTime.fromMillisecondsSinceEpoch(
          task.dueAt!,
          isUtc: true,
        ).toLocal();
        if (dueLocal.isBefore(endOfToday)) return false;
    }

    if (filter.projectId != null && task.projectId != filter.projectId) {
      return false;
    }

    if (filter.priorityFilter != null &&
        task.priority != filter.priorityFilter) {
      return false;
    }

    if (query.isNotEmpty) {
      final matchesSelf =
          task.title.toLowerCase().contains(query) ||
          (task.notes?.toLowerCase().contains(query) ?? false) ||
          task.tags.toLowerCase().contains(query);
      final matchesSubtask = (subtasksByParent[task.id] ?? const []).any(
        (sub) => sub.title.toLowerCase().contains(query),
      );
      if (!matchesSelf && !matchesSubtask) return false;
    }

    return true;
  }).toList();

  filtered.sort((a, b) {
    switch (filter.sortOrder) {
      case TaskSortOrder.priority:
        final p = a.priority.compareTo(b.priority);
        if (p != 0) return p;
        return _compareDueNullable(a.dueAt, b.dueAt);
      case TaskSortOrder.dueDate:
        final d = _compareDueNullable(a.dueAt, b.dueAt);
        if (d != 0) return d;
        return a.priority.compareTo(b.priority);
      case TaskSortOrder.recent:
        return b.updatedAt.compareTo(a.updatedAt);
    }
  });

  return FilteredTasksResult(
    topLevelTasks: filtered,
    subtasksByParent: subtasksByParent,
  );
}

int _compareDueNullable(int? a, int? b) {
  if (a == null && b == null) return 0;
  if (a == null) return 1;
  if (b == null) return -1;
  return a.compareTo(b);
}
