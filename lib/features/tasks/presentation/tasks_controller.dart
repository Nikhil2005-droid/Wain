import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/local/app_database.dart';
import '../../../data/local/database_provider.dart';
import '../../account/presentation/account_controller.dart';
import '../data/tasks_repository.dart';
import '../domain/task_filter.dart';

final tasksRepositoryProvider = Provider<TasksRepository>((ref) {
  return TasksRepository(database: ref.watch(appDatabaseProvider));
});

final categoriesStreamProvider = StreamProvider<List<Category>>((ref) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) return const Stream.empty();
  return ref.watch(tasksRepositoryProvider).watchCategories(userId);
});

final projectsStreamProvider = StreamProvider<List<Project>>((ref) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) return const Stream.empty();
  return ref.watch(tasksRepositoryProvider).watchProjects(userId);
});

final goalsStreamProvider = StreamProvider<List<Goal>>((ref) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) return const Stream.empty();
  return ref.watch(tasksRepositoryProvider).watchGoals(userId);
});

final milestonesStreamProvider = StreamProvider<List<Milestone>>((ref) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) return const Stream.empty();
  return ref.watch(tasksRepositoryProvider).watchAllMilestones(userId);
});

final tasksStreamProvider = StreamProvider<List<Task>>((ref) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) return const Stream.empty();
  return ref.watch(tasksRepositoryProvider).watchTasks(userId);
});

class TaskFilterController extends Notifier<TaskFilterState> {
  @override
  TaskFilterState build() => const TaskFilterState();

  void setScope(TaskViewScope scope) {
    state = state.copyWith(scope: scope);
  }

  void setSortOrder(TaskSortOrder order) {
    state = state.copyWith(sortOrder: order);
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void setProjectFilter(String? projectId) {
    state = state.copyWith(projectId: projectId);
  }

  void setPriorityFilter(int? priority) {
    state = state.copyWith(priorityFilter: priority);
  }

  void resetFilters() {
    state = const TaskFilterState();
  }
}

final taskFilterProvider =
    NotifierProvider<TaskFilterController, TaskFilterState>(
      TaskFilterController.new,
    );

/// Computes filtered top-level tasks and subtask groupings reactively.
final filteredTasksProvider = Provider<AsyncValue<FilteredTasksResult>>((ref) {
  final tasksAsync = ref.watch(tasksStreamProvider);
  final filter = ref.watch(taskFilterProvider);
  return tasksAsync.whenData(
    (tasks) => filterAndSortTasks(
      allTasks: tasks,
      filter: filter,
      nowLocal: DateTime.now(),
    ),
  );
});
