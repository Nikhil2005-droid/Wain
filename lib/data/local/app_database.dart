import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// Shared sync-ready columns required on every user-owned Wain record.
mixin SyncColumns on Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  TextColumn get syncState => text().withDefault(const Constant('localOnly'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Local user profile table, sync-ready for future Supabase account linking.
class UserProfiles extends Table {
  TextColumn get id => text()();
  TextColumn get displayName => text()();
  TextColumn get email => text().nullable()();
  TextColumn get avatarKey => text().withDefault(const Constant('default'))();
  TextColumn get accountMode =>
      text().withDefault(const Constant('offlineOnly'))();
  BoolColumn get pinEnabled => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  TextColumn get syncState => text().withDefault(const Constant('localOnly'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// User routine and UI preferences linked to a [UserProfiles] record.
class UserPreferences extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get themeMode => text().withDefault(const Constant('system'))();
  TextColumn get accentColorHex =>
      text().withDefault(const Constant('#4F46E5'))();
  BoolColumn get use24hClock => boolean().withDefault(const Constant(false))();
  IntColumn get weekStartDay =>
      integer().withDefault(const Constant(DateTime.monday))();
  IntColumn get quietHoursStart => integer().nullable()();
  IntColumn get quietHoursEnd => integer().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  TextColumn get syncState => text().withDefault(const Constant('localOnly'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// User-defined categories shared across tasks, projects, and planner blocks.
class Categories extends Table with SyncColumns {
  TextColumn get name => text()();
  TextColumn get colorHex => text().withDefault(const Constant('#4F46E5'))();
  TextColumn get iconKey => text().withDefault(const Constant('folder'))();
}

/// Long-term goals optionally linked to projects and milestones.
class Goals extends Table with SyncColumns {
  TextColumn get title => text()();
  TextColumn get description => text().nullable()();
  IntColumn get targetDate => integer().nullable()();
  TextColumn get status => text().withDefault(const Constant('active'))();
}

/// Trackable checkpoints within a [Goals] record.
class Milestones extends Table with SyncColumns {
  TextColumn get goalId => text()();
  TextColumn get title => text()();
  IntColumn get targetDate => integer().nullable()();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

/// Projects grouping related tasks and linking up to goals.
class Projects extends Table with SyncColumns {
  TextColumn get goalId => text().nullable()();
  TextColumn get categoryId => text().nullable()();
  TextColumn get name => text()();
  TextColumn get colorHex => text().withDefault(const Constant('#4F46E5'))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
}

/// Actionable tasks supporting subtasks (`parentTaskId`), priorities, and tags.
class Tasks extends Table with SyncColumns {
  TextColumn get projectId => text().nullable()();
  TextColumn get parentTaskId => text().nullable()();
  TextColumn get categoryId => text().nullable()();
  TextColumn get title => text()();
  TextColumn get notes => text().nullable()();
  IntColumn get priority => integer().withDefault(const Constant(2))();
  IntColumn get dueAt => integer().nullable()();
  IntColumn get estimatedMinutes => integer().nullable()();
  TextColumn get status => text().withDefault(const Constant('todo'))();
  IntColumn get completedAt => integer().nullable()();
  TextColumn get tags => text().withDefault(const Constant(''))();
}

/// Daily planner time blocks optionally linked to tasks or habits.
class ScheduledActivities extends Table with SyncColumns {
  TextColumn get taskId => text().nullable()();
  TextColumn get habitId => text().nullable()();
  TextColumn get categoryId => text().nullable()();
  TextColumn get title => text()();
  TextColumn get notes => text().nullable()();
  TextColumn get colorHex => text().withDefault(const Constant('#4F46E5'))();
  IntColumn get plannedStart => integer()();
  IntColumn get plannedEnd => integer()();
  IntColumn get actualStart => integer().nullable()();
  IntColumn get actualEnd => integer().nullable()();
  TextColumn get status => text().withDefault(const Constant('planned'))();
  TextColumn get recurrenceRule => text().nullable()();
}

/// Recurring habits supporting binary and measurable targets.
class Habits extends Table with SyncColumns {
  TextColumn get categoryId => text().nullable()();
  TextColumn get title => text()();
  TextColumn get notes => text().nullable()();
  TextColumn get colorHex => text().withDefault(const Constant('#10B981'))();
  TextColumn get targetType => text().withDefault(const Constant('binary'))();
  IntColumn get targetValue => integer().withDefault(const Constant(1))();
  TextColumn get targetUnit => text().withDefault(const Constant(''))();
  TextColumn get frequencyType => text().withDefault(const Constant('daily'))();
  TextColumn get frequencyDays =>
      text().withDefault(const Constant('1,2,3,4,5,6,7'))();
  IntColumn get timesPerWeek => integer().withDefault(const Constant(7))();
  BoolColumn get isPaused => boolean().withDefault(const Constant(false))();
}

/// Daily habit check-ins keyed by local `YYYY-MM-DD` date strings.
class HabitCheckIns extends Table with SyncColumns {
  TextColumn get habitId => text()();
  TextColumn get checkInDate => text()();
  IntColumn get value => integer().withDefault(const Constant(1))();
  TextColumn get status => text().withDefault(const Constant('completed'))();
  TextColumn get note => text().nullable()();
}

/// Timestamp-based focus sessions optionally linked to tasks, blocks, or habits.
class FocusSessions extends Table with SyncColumns {
  TextColumn get taskId => text().nullable()();
  TextColumn get activityId => text().nullable()();
  TextColumn get habitId => text().nullable()();
  TextColumn get title => text().withDefault(const Constant('Focus Session'))();
  TextColumn get mode => text().withDefault(const Constant('pomodoro'))();
  IntColumn get plannedSeconds => integer().nullable()();
  IntColumn get startedAt => integer()();
  IntColumn get pausedAt => integer().nullable()();
  IntColumn get endedAt => integer().nullable()();
  IntColumn get pausedSeconds => integer().withDefault(const Constant(0))();
  TextColumn get status => text().withDefault(const Constant('running'))();
  TextColumn get notes => text().nullable()();
}

/// Local notification reminders for activities, habits, tasks, or daily reviews.
class Reminders extends Table with SyncColumns {
  TextColumn get targetType => text().withDefault(const Constant('task'))();
  TextColumn get targetId => text().nullable()();
  TextColumn get title => text()();
  IntColumn get remindAt => integer()();
  TextColumn get repeatRule => text().withDefault(const Constant('none'))();
  BoolColumn get isEnabled => boolean().withDefault(const Constant(true))();
}

/// Outbox queue tracking failed or pending cloud sync operations and retry attempts.
class SyncOperations extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get operation => text()();
  TextColumn get payloadJson => text()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Key-value metadata for incremental cloud sync cursors (e.g., last_pulled_at).
class SyncMetadata extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@DriftDatabase(
  tables: [
    UserProfiles,
    UserPreferences,
    Categories,
    Goals,
    Milestones,
    Projects,
    Tasks,
    ScheduledActivities,
    Habits,
    HabitCheckIns,
    FocusSessions,
    Reminders,
    SyncOperations,
    SyncMetadata,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  /// Constructor for isolated in-memory unit and widget tests.
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.createTable(categories);
        await m.createTable(goals);
        await m.createTable(milestones);
        await m.createTable(projects);
        await m.createTable(tasks);
        await m.createTable(scheduledActivities);
      }
      if (from < 3) {
        await m.createTable(habits);
        await m.createTable(habitCheckIns);
        await m.createTable(focusSessions);
      }
      if (from < 4) {
        await m.addColumn(userPreferences, userPreferences.quietHoursStart);
        await m.addColumn(userPreferences, userPreferences.quietHoursEnd);
        await m.createTable(reminders);
      }
      if (from < 5) {
        await m.createTable(syncOperations);
        await m.createTable(syncMetadata);
      }
    },
  );

  static QueryExecutor _openConnection() {
    return driftDatabase(
      name: 'wain_db',
      web: DriftWebOptions(
        sqlite3Wasm: Uri.parse('sqlite3.wasm'),
        driftWorker: Uri.parse('drift_worker.js'),
      ),
    );
  }

  /// Verifies the local SQLite database responds to queries.
  Future<bool> healthCheck() async {
    final row = await customSelect('SELECT 1 AS ok').getSingle();
    return row.read<int>('ok') == 1;
  }
}
