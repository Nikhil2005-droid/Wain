import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wain/data/local/app_database.dart';
import 'package:wain/data/local/sync_fields.dart';
import 'package:wain/features/tasks/data/tasks_repository.dart';
import 'package:wain/features/tasks/domain/task_filter.dart';

void main() {
  late AppDatabase db;
  late TasksRepository repo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = TasksRepository(database: db);
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'TasksRepository creates goals, milestones, projects, tasks, and subtasks',
    () async {
      final goal = await repo.createGoal(
        userId: 'u1',
        accountMode: 'offlineOnly',
        title: 'Launch Wain',
      );
      final milestone = await repo.createMilestone(
        userId: 'u1',
        accountMode: 'offlineOnly',
        goalId: goal.id,
        title: 'Finish M3',
      );
      await repo.toggleMilestone(
        milestone: milestone,
        accountMode: 'offlineOnly',
      );

      final milestones = await repo.watchAllMilestones('u1').first;
      expect(milestones.single.isCompleted, isTrue);

      final project = await repo.createProject(
        userId: 'u1',
        accountMode: 'offlineOnly',
        name: 'Core App',
        goalId: goal.id,
      );

      final parent = await repo.createTask(
        userId: 'u1',
        accountMode: 'offlineOnly',
        title: 'Build task filters',
        priority: TaskPriority.high,
        projectId: project.id,
        tags: 'dart, flutter',
      );
      final child = await repo.createTask(
        userId: 'u1',
        accountMode: 'offlineOnly',
        title: 'Write unit tests',
        parentTaskId: parent.id,
      );

      await repo.toggleTaskDone(task: child, accountMode: 'offlineOnly');
      var tasks = await repo.watchTasks('u1').first;
      expect(tasks.length, 2);
      expect(tasks.firstWhere((t) => t.id == child.id).status, 'done');

      await repo.softDeleteProject(
        projectId: project.id,
        accountMode: 'offlineOnly',
      );
      tasks = await repo.watchTasks('u1').first;
      expect(tasks.firstWhere((t) => t.id == parent.id).projectId, isNull);

      await repo.softDeleteTask(taskId: parent.id, accountMode: 'offlineOnly');
      tasks = await repo.watchTasks('u1').first;
      expect(tasks, isEmpty);
    },
  );

  test(
    'filterAndSortTasks handles scopes, search across subtasks, and priority sort',
    () async {
      final nowLocal = DateTime(2026, 12, 16, 10, 0);
      final todayDue = DateTime(2026, 12, 16, 18, 0);
      final tomorrowDue = DateTime(2026, 12, 17, 12, 0);

      final tUrgent = await repo.createTask(
        userId: 'u1',
        accountMode: 'offlineOnly',
        title: 'Fix release bug',
        priority: TaskPriority.urgent,
        dueAt: tomorrowDue,
      );
      final tToday = await repo.createTask(
        userId: 'u1',
        accountMode: 'offlineOnly',
        title: 'Plan sprint',
        priority: TaskPriority.medium,
        dueAt: todayDue,
        tags: 'planning',
      );
      await repo.createTask(
        userId: 'u1',
        accountMode: 'offlineOnly',
        title: 'Check dependency versions',
        parentTaskId: tToday.id,
      );
      final tDone = await repo.createTask(
        userId: 'u1',
        accountMode: 'offlineOnly',
        title: 'Completed item',
        priority: TaskPriority.low,
      );
      await repo.toggleTaskDone(task: tDone, accountMode: 'offlineOnly');

      final all = await repo.watchTasks('u1').first;

      final openResult = filterAndSortTasks(
        allTasks: all,
        filter: const TaskFilterState(scope: TaskViewScope.all),
        nowLocal: nowLocal,
      );
      expect(openResult.topLevelTasks.map((t) => t.id), [
        tUrgent.id,
        tToday.id,
      ]);
      expect(openResult.subtasksByParent[tToday.id]?.length, 1);

      final todayResult = filterAndSortTasks(
        allTasks: all,
        filter: const TaskFilterState(scope: TaskViewScope.today),
        nowLocal: nowLocal,
      );
      expect(todayResult.topLevelTasks.map((t) => t.id), [tToday.id]);

      final searchBySubtask = filterAndSortTasks(
        allTasks: all,
        filter: const TaskFilterState(
          scope: TaskViewScope.all,
          searchQuery: 'dependency',
        ),
        nowLocal: nowLocal,
      );
      expect(searchBySubtask.topLevelTasks.map((t) => t.id), [tToday.id]);

      final completedResult = filterAndSortTasks(
        allTasks: all,
        filter: const TaskFilterState(scope: TaskViewScope.completed),
        nowLocal: nowLocal,
      );
      expect(completedResult.topLevelTasks.map((t) => t.id), [tDone.id]);
    },
  );

  test(
    'TasksRepository enforces one-level subtask nesting and atomic version increments',
    () async {
      final root = await repo.createTask(
        userId: 'u1',
        accountMode: 'cloudLinked',
        title: 'Root task',
      );
      final child = await repo.createTask(
        userId: 'u1',
        accountMode: 'cloudLinked',
        title: 'Child task',
        parentTaskId: root.id,
      );

      await expectLater(
        repo.createTask(
          userId: 'u1',
          accountMode: 'cloudLinked',
          title: 'Grandchild task',
          parentTaskId: child.id,
        ),
        throwsArgumentError,
      );

      await repo.updateTask(
        existing: root,
        accountMode: 'cloudLinked',
        title: 'Root v2',
        priority: TaskPriority.high,
      );
      await repo.updateTask(
        existing:
            root, // Stale v1 snapshot should still advance stored v2 -> v3.
        accountMode: 'cloudLinked',
        title: 'Root v3',
        priority: TaskPriority.urgent,
      );

      final latest = (await repo.watchTasks('u1').first).firstWhere(
        (t) => t.id == root.id,
      );
      expect(latest.title, 'Root v3');
      expect(latest.version, 3);
    },
  );
}
