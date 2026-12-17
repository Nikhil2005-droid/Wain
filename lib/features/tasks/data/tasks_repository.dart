import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../data/local/app_database.dart';
import '../../../data/local/sync_fields.dart';

/// Local-first repository for M3: Categories, Goals, Milestones, Projects, and Tasks.
class TasksRepository {
  TasksRepository({required AppDatabase database, Uuid uuid = const Uuid()})
    : _db = database,
      _uuid = uuid;

  final AppDatabase _db;
  final Uuid _uuid;

  // ---------------------------------------------------------------------------
  // Categories
  // ---------------------------------------------------------------------------

  Stream<List<Category>> watchCategories(String userId) {
    return (_db.select(_db.categories)
          ..where((t) => t.userId.equals(userId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .watch();
  }

  Future<Category> createCategory({
    required String userId,
    required String accountMode,
    required String name,
    String colorHex = '#4F46E5',
    String iconKey = 'folder',
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Category name is required.');
    }

    final id = _uuid.v4();
    final now = SyncFields.nowUtcMs();
    await _db
        .into(_db.categories)
        .insert(
          CategoriesCompanion.insert(
            id: id,
            userId: userId,
            name: trimmed,
            colorHex: Value(colorHex),
            iconKey: Value(iconKey),
            createdAt: now,
            updatedAt: now,
            syncState: Value(SyncFields.upsertState(accountMode)),
          ),
        );

    return (_db.select(
      _db.categories,
    )..where((t) => t.id.equals(id))).getSingle();
  }

  Future<void> softDeleteCategory({
    required String categoryId,
    required String accountMode,
  }) async {
    final now = SyncFields.nowUtcMs();
    await _db.transaction(() async {
      final existing = await (_db.select(
        _db.categories,
      )..where((t) => t.id.equals(categoryId))).getSingleOrNull();
      if (existing == null) return;

      await (_db.update(
        _db.categories,
      )..where((t) => t.id.equals(categoryId))).write(
        CategoriesCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
          version: Value(existing.version + 1),
          syncState: Value(SyncFields.deleteState(accountMode)),
        ),
      );
    });
  }

  // ---------------------------------------------------------------------------
  // Goals & Milestones
  // ---------------------------------------------------------------------------

  Stream<List<Goal>> watchGoals(String userId) {
    return (_db.select(_db.goals)
          ..where((t) => t.userId.equals(userId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  Stream<List<Milestone>> watchAllMilestones(String userId) {
    return (_db.select(_db.milestones)
          ..where((t) => t.userId.equals(userId) & t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.createdAt),
          ]))
        .watch();
  }

  Future<Goal> createGoal({
    required String userId,
    required String accountMode,
    required String title,
    String? description,
    DateTime? targetDate,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(title, 'title', 'Goal title is required.');
    }

    final id = _uuid.v4();
    final now = SyncFields.nowUtcMs();
    await _db
        .into(_db.goals)
        .insert(
          GoalsCompanion.insert(
            id: id,
            userId: userId,
            title: trimmed,
            description: Value(_cleanOptional(description)),
            targetDate: Value(targetDate?.toUtc().millisecondsSinceEpoch),
            createdAt: now,
            updatedAt: now,
            syncState: Value(SyncFields.upsertState(accountMode)),
          ),
        );

    return (_db.select(_db.goals)..where((t) => t.id.equals(id))).getSingle();
  }

  Future<void> toggleGoalStatus({
    required Goal goal,
    required String accountMode,
  }) async {
    final now = SyncFields.nowUtcMs();
    await _db.transaction(() async {
      final fresh = await (_db.select(
        _db.goals,
      )..where((t) => t.id.equals(goal.id))).getSingleOrNull();
      if (fresh == null) return;

      final nextStatus = fresh.status == 'completed' ? 'active' : 'completed';
      await (_db.update(_db.goals)..where((t) => t.id.equals(goal.id))).write(
        GoalsCompanion(
          status: Value(nextStatus),
          updatedAt: Value(now),
          version: Value(fresh.version + 1),
          syncState: Value(SyncFields.upsertState(accountMode)),
        ),
      );
    });
  }

  Future<void> softDeleteGoal({
    required String goalId,
    required String accountMode,
  }) async {
    final now = SyncFields.nowUtcMs();
    await _db.transaction(() async {
      final goal = await (_db.select(
        _db.goals,
      )..where((t) => t.id.equals(goalId))).getSingleOrNull();
      if (goal == null) return;

      await (_db.update(_db.goals)..where((t) => t.id.equals(goalId))).write(
        GoalsCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
          version: Value(goal.version + 1),
          syncState: Value(SyncFields.deleteState(accountMode)),
        ),
      );

      final linkedMilestones = await (_db.select(
        _db.milestones,
      )..where((t) => t.goalId.equals(goalId) & t.deletedAt.isNull())).get();
      for (final milestone in linkedMilestones) {
        await (_db.update(
          _db.milestones,
        )..where((t) => t.id.equals(milestone.id))).write(
          MilestonesCompanion(
            deletedAt: Value(now),
            updatedAt: Value(now),
            version: Value(milestone.version + 1),
            syncState: Value(SyncFields.deleteState(accountMode)),
          ),
        );
      }
    });
  }

  Future<Milestone> createMilestone({
    required String userId,
    required String accountMode,
    required String goalId,
    required String title,
    DateTime? targetDate,
    int sortOrder = 0,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(title, 'title', 'Milestone title is required.');
    }

    final id = _uuid.v4();
    final now = SyncFields.nowUtcMs();
    await _db
        .into(_db.milestones)
        .insert(
          MilestonesCompanion.insert(
            id: id,
            userId: userId,
            goalId: goalId,
            title: trimmed,
            targetDate: Value(targetDate?.toUtc().millisecondsSinceEpoch),
            sortOrder: Value(sortOrder),
            createdAt: now,
            updatedAt: now,
            syncState: Value(SyncFields.upsertState(accountMode)),
          ),
        );

    return (_db.select(
      _db.milestones,
    )..where((t) => t.id.equals(id))).getSingle();
  }

  Future<void> toggleMilestone({
    required Milestone milestone,
    required String accountMode,
  }) async {
    final now = SyncFields.nowUtcMs();
    await _db.transaction(() async {
      final fresh = await (_db.select(
        _db.milestones,
      )..where((t) => t.id.equals(milestone.id))).getSingleOrNull();
      if (fresh == null) return;

      await (_db.update(
        _db.milestones,
      )..where((t) => t.id.equals(milestone.id))).write(
        MilestonesCompanion(
          isCompleted: Value(!fresh.isCompleted),
          updatedAt: Value(now),
          version: Value(fresh.version + 1),
          syncState: Value(SyncFields.upsertState(accountMode)),
        ),
      );
    });
  }

  Future<void> softDeleteMilestone({
    required String milestoneId,
    required String accountMode,
  }) async {
    final now = SyncFields.nowUtcMs();
    await _db.transaction(() async {
      final existing = await (_db.select(
        _db.milestones,
      )..where((t) => t.id.equals(milestoneId))).getSingleOrNull();
      if (existing == null) return;

      await (_db.update(
        _db.milestones,
      )..where((t) => t.id.equals(milestoneId))).write(
        MilestonesCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
          version: Value(existing.version + 1),
          syncState: Value(SyncFields.deleteState(accountMode)),
        ),
      );
    });
  }

  // ---------------------------------------------------------------------------
  // Projects
  // ---------------------------------------------------------------------------

  Stream<List<Project>> watchProjects(String userId) {
    return (_db.select(_db.projects)
          ..where((t) => t.userId.equals(userId) & t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.asc(t.isArchived),
            (t) => OrderingTerm.asc(t.name),
          ]))
        .watch();
  }

  Future<Project> createProject({
    required String userId,
    required String accountMode,
    required String name,
    String? goalId,
    String? categoryId,
    String colorHex = '#4F46E5',
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Project name is required.');
    }

    final id = _uuid.v4();
    final now = SyncFields.nowUtcMs();
    await _db
        .into(_db.projects)
        .insert(
          ProjectsCompanion.insert(
            id: id,
            userId: userId,
            goalId: Value(goalId),
            categoryId: Value(categoryId),
            name: trimmed,
            colorHex: Value(colorHex),
            createdAt: now,
            updatedAt: now,
            syncState: Value(SyncFields.upsertState(accountMode)),
          ),
        );

    return (_db.select(
      _db.projects,
    )..where((t) => t.id.equals(id))).getSingle();
  }

  Future<void> toggleArchiveProject({
    required Project project,
    required String accountMode,
  }) async {
    final now = SyncFields.nowUtcMs();
    await _db.transaction(() async {
      final fresh = await (_db.select(
        _db.projects,
      )..where((t) => t.id.equals(project.id))).getSingleOrNull();
      if (fresh == null) return;

      await (_db.update(
        _db.projects,
      )..where((t) => t.id.equals(project.id))).write(
        ProjectsCompanion(
          isArchived: Value(!fresh.isArchived),
          updatedAt: Value(now),
          version: Value(fresh.version + 1),
          syncState: Value(SyncFields.upsertState(accountMode)),
        ),
      );
    });
  }

  Future<void> softDeleteProject({
    required String projectId,
    required String accountMode,
  }) async {
    final now = SyncFields.nowUtcMs();
    await _db.transaction(() async {
      final existing = await (_db.select(
        _db.projects,
      )..where((t) => t.id.equals(projectId))).getSingleOrNull();
      if (existing == null) return;

      await (_db.update(
        _db.projects,
      )..where((t) => t.id.equals(projectId))).write(
        ProjectsCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
          version: Value(existing.version + 1),
          syncState: Value(SyncFields.deleteState(accountMode)),
        ),
      );

      final linkedTasks =
          await (_db.select(_db.tasks)..where(
                (t) => t.projectId.equals(projectId) & t.deletedAt.isNull(),
              ))
              .get();
      for (final task in linkedTasks) {
        await (_db.update(_db.tasks)..where((t) => t.id.equals(task.id))).write(
          TasksCompanion(
            projectId: const Value(null),
            updatedAt: Value(now),
            version: Value(task.version + 1),
            syncState: Value(SyncFields.upsertState(accountMode)),
          ),
        );
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Tasks & Subtasks
  // ---------------------------------------------------------------------------

  Stream<List<Task>> watchTasks(String userId) {
    return (_db.select(
      _db.tasks,
    )..where((t) => t.userId.equals(userId) & t.deletedAt.isNull())).watch();
  }

  Future<Task> createTask({
    required String userId,
    required String accountMode,
    required String title,
    String? notes,
    int priority = SyncTaskDefaults.defaultPriority,
    DateTime? dueAt,
    int? estimatedMinutes,
    String? projectId,
    String? parentTaskId,
    String? categoryId,
    String tags = '',
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(title, 'title', 'Task title is required.');
    }

    if (parentTaskId != null) {
      final parent = await (_db.select(
        _db.tasks,
      )..where((t) => t.id.equals(parentTaskId))).getSingleOrNull();
      if (parent == null || parent.deletedAt != null) {
        throw ArgumentError.value(
          parentTaskId,
          'parentTaskId',
          'Parent task does not exist.',
        );
      }
      if (parent.parentTaskId != null) {
        throw ArgumentError.value(
          parentTaskId,
          'parentTaskId',
          'Subtasks can only be nested one level deep.',
        );
      }
    }

    final id = _uuid.v4();
    final now = SyncFields.nowUtcMs();
    await _db
        .into(_db.tasks)
        .insert(
          TasksCompanion.insert(
            id: id,
            userId: userId,
            projectId: Value(projectId),
            parentTaskId: Value(parentTaskId),
            categoryId: Value(categoryId),
            title: trimmed,
            notes: Value(_cleanOptional(notes)),
            priority: Value(priority),
            dueAt: Value(dueAt?.toUtc().millisecondsSinceEpoch),
            estimatedMinutes: Value(estimatedMinutes),
            tags: Value(_normalizeTags(tags)),
            createdAt: now,
            updatedAt: now,
            syncState: Value(SyncFields.upsertState(accountMode)),
          ),
        );

    return (_db.select(_db.tasks)..where((t) => t.id.equals(id))).getSingle();
  }

  Future<void> updateTask({
    required Task existing,
    required String accountMode,
    required String title,
    String? notes,
    required int priority,
    DateTime? dueAt,
    bool clearDueAt = false,
    int? estimatedMinutes,
    bool clearEstimatedMinutes = false,
    String? projectId,
    bool clearProjectId = false,
    String? categoryId,
    bool clearCategoryId = false,
    String? tags,
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(title, 'title', 'Task title is required.');
    }

    final now = SyncFields.nowUtcMs();
    await _db.transaction(() async {
      final fresh = await (_db.select(
        _db.tasks,
      )..where((t) => t.id.equals(existing.id))).getSingleOrNull();
      if (fresh == null) return;

      await (_db.update(
        _db.tasks,
      )..where((t) => t.id.equals(existing.id))).write(
        TasksCompanion(
          title: Value(trimmed),
          notes: Value(_cleanOptional(notes)),
          priority: Value(priority),
          dueAt: clearDueAt
              ? const Value(null)
              : (dueAt != null
                    ? Value(dueAt.toUtc().millisecondsSinceEpoch)
                    : const Value.absent()),
          estimatedMinutes: clearEstimatedMinutes
              ? const Value(null)
              : (estimatedMinutes != null
                    ? Value(estimatedMinutes)
                    : const Value.absent()),
          projectId: clearProjectId
              ? const Value(null)
              : (projectId != null ? Value(projectId) : const Value.absent()),
          categoryId: clearCategoryId
              ? const Value(null)
              : (categoryId != null ? Value(categoryId) : const Value.absent()),
          tags: tags != null
              ? Value(_normalizeTags(tags))
              : const Value.absent(),
          updatedAt: Value(now),
          version: Value(fresh.version + 1),
          syncState: Value(SyncFields.upsertState(accountMode)),
        ),
      );
    });
  }

  Future<void> toggleTaskDone({
    required Task task,
    required String accountMode,
  }) async {
    final now = SyncFields.nowUtcMs();
    await _db.transaction(() async {
      final fresh = await (_db.select(
        _db.tasks,
      )..where((t) => t.id.equals(task.id))).getSingleOrNull();
      if (fresh == null) return;

      final becomingDone = fresh.status != 'done';
      await (_db.update(_db.tasks)..where((t) => t.id.equals(task.id))).write(
        TasksCompanion(
          status: Value(becomingDone ? 'done' : 'todo'),
          completedAt: Value(becomingDone ? now : null),
          updatedAt: Value(now),
          version: Value(fresh.version + 1),
          syncState: Value(SyncFields.upsertState(accountMode)),
        ),
      );
    });
  }

  Future<void> softDeleteTask({
    required String taskId,
    required String accountMode,
  }) async {
    final now = SyncFields.nowUtcMs();
    await _db.transaction(() async {
      final task = await (_db.select(
        _db.tasks,
      )..where((t) => t.id.equals(taskId))).getSingleOrNull();
      if (task == null) return;

      await (_db.update(_db.tasks)..where((t) => t.id.equals(taskId))).write(
        TasksCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
          version: Value(task.version + 1),
          syncState: Value(SyncFields.deleteState(accountMode)),
        ),
      );

      final subtasks =
          await (_db.select(_db.tasks)..where(
                (t) => t.parentTaskId.equals(taskId) & t.deletedAt.isNull(),
              ))
              .get();
      for (final sub in subtasks) {
        await (_db.update(_db.tasks)..where((t) => t.id.equals(sub.id))).write(
          TasksCompanion(
            deletedAt: Value(now),
            updatedAt: Value(now),
            version: Value(sub.version + 1),
            syncState: Value(SyncFields.deleteState(accountMode)),
          ),
        );
      }
    });
  }

  String? _cleanOptional(String? input) {
    final trimmed = input?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  String _normalizeTags(String raw) {
    return raw
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .join(', ');
  }
}

abstract final class SyncTaskDefaults {
  static const int defaultPriority = TaskPriority.medium;
}
