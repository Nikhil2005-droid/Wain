import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wain/app/app.dart';
import 'package:wain/data/local/app_database.dart';
import 'package:wain/data/local/database_provider.dart';
import 'package:wain/data/remote/cloud_sync_remote.dart';
import 'package:wain/features/account/data/account_repository.dart';
import 'package:wain/features/account/data/pin_service.dart';
import 'package:wain/features/account/presentation/account_controller.dart';
import 'package:wain/features/notifications/data/notification_service.dart';
import 'package:wain/features/notifications/presentation/reminders_controller.dart';
import 'package:wain/features/sync/presentation/sync_controller.dart';

Widget _buildTestApp({
  required AppDatabase db,
  required KeyValueSecretStore secretStore,
  CloudSyncRemote? cloudRemote,
}) {
  return ProviderScope(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      secretStoreProvider.overrideWithValue(secretStore),
      notificationPlatformAdapterProvider.overrideWithValue(
        InMemoryNotificationAdapter(),
      ),
      if (cloudRemote != null)
        cloudSyncRemoteProvider.overrideWithValue(cloudRemote),
    ],
    child: const WainApp(),
  );
}

Future<void> _disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets(
    'first launch completes onboarding and renders 5 tabs in Today->Analytics->Planner->Tasks->Habits order',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final secretStore = InMemorySecretStore();

      await tester.pumpWidget(_buildTestApp(db: db, secretStore: secretStore));
      await tester.pumpAndSettle();

      expect(find.text('Welcome to Wain'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('onboarding_name_field')),
        'Nikhil',
      );
      await tester.tap(find.byKey(const Key('onboarding_next_button')));
      await tester.pumpAndSettle();

      final finishButton = find.byKey(const Key('onboarding_finish_button'));
      await tester.ensureVisible(finishButton);
      await tester.pumpAndSettle();
      await tester.tap(finishButton);
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      final destinations = tester
          .widgetList<NavigationDestination>(find.byType(NavigationDestination))
          .map((d) => d.label)
          .toList();
      expect(
        destinations,
        equals(['Today', 'Analytics', 'Planner', 'Tasks', 'Habits']),
      );

      await tester.tap(find.text('Analytics').last);
      await tester.pumpAndSettle();
      expect(find.text('Tasks Completed'), findsOneWidget);
      await _disposeApp(tester);
    },
  );

  testWidgets('PIN-protected local account gates entry until unlocked', (
    tester,
  ) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final secretStore = InMemorySecretStore();
    final repo = AccountRepository(
      database: db,
      pinService: PinService(secretStore),
    );
    await repo.createLocalAccount(
      displayName: 'Nikhil',
      themeMode: ThemeMode.system,
      use24hClock: false,
      weekStartDay: DateTime.monday,
      pin: '4242',
    );

    await tester.pumpWidget(_buildTestApp(db: db, secretStore: secretStore));
    await tester.pumpAndSettle();

    expect(find.text('Unlock Wain'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('pin_lock_field')), '0000');
    await tester.tap(find.byKey(const Key('pin_unlock_button')));
    await tester.pumpAndSettle();
    expect(find.text('Incorrect PIN. Please try again.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('pin_lock_field')), '4242');
    await tester.tap(find.byKey(const Key('pin_unlock_button')));
    await tester.pumpAndSettle();
    expect(find.text('Priority Tasks'), findsOneWidget);
    await _disposeApp(tester);
  });

  testWidgets(
    'desktop shell opens Settings, persists Dark theme, and exports JSON backup',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final secretStore = InMemorySecretStore();
      final repo = AccountRepository(
        database: db,
        pinService: PinService(secretStore),
      );
      await repo.createLocalAccount(
        displayName: 'Nikhil',
        themeMode: ThemeMode.system,
        use24hClock: false,
        weekStartDay: DateTime.monday,
      );

      await tester.pumpWidget(_buildTestApp(db: db, secretStore: secretStore));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Account & Settings'));
      await tester.pumpAndSettle();

      expect(find.text('Nikhil'), findsOneWidget);
      expect(find.text('Offline-Only'), findsOneWidget);
      expect(find.text('SQLite Ready'), findsOneWidget);

      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();

      final scaffoldContext = tester.element(find.byType(Scaffold).last);
      expect(Theme.of(scaffoldContext).brightness, Brightness.dark);

      final reloaded = await repo.loadActiveAccount();
      expect(reloaded?.preferences.themeMode, 'dark');

      final exportButton = find.byKey(const Key('export_json_button'));
      await tester.ensureVisible(exportButton);
      await tester.pumpAndSettle();
      await tester.tap(exportButton);
      await tester.pumpAndSettle();
      expect(find.text('Workspace JSON Backup'), findsOneWidget);
      expect(find.textContaining('"displayName": "Nikhil"'), findsOneWidget);
      await _disposeApp(tester);
    },
  );

  testWidgets(
    'Tasks and Planner tabs support creating tasks, goals, and time blocks',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final secretStore = InMemorySecretStore();
      final repo = AccountRepository(
        database: db,
        pinService: PinService(secretStore),
      );
      await repo.createLocalAccount(
        displayName: 'Nikhil',
        themeMode: ThemeMode.system,
        use24hClock: false,
        weekStartDay: DateTime.monday,
      );

      await tester.pumpWidget(_buildTestApp(db: db, secretStore: secretStore));
      await tester.pumpAndSettle();

      // Open Tasks tab and quick-add a task.
      await tester.tap(find.text('Tasks'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('quick_add_task_field')),
        'Review architecture',
      );
      await tester.tap(find.byKey(const Key('quick_add_task_submit')));
      await tester.pumpAndSettle();
      expect(find.text('Review architecture'), findsOneWidget);

      // Switch to Goals section and create a Goal.
      await tester.tap(find.text('Goals'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tasks_primary_add_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('goal_title_field')),
        'Ship Wain MVP',
      );
      await tester.tap(find.byKey(const Key('save_goal_button')));
      await tester.pumpAndSettle();
      expect(find.text('Ship Wain MVP'), findsOneWidget);

      // Open Planner tab, create a time block, and switch Week / Month views.
      await tester.tap(find.text('Planner'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('planner_new_block_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('block_title_field')),
        'Focus Block',
      );
      await tester.tap(find.byKey(const Key('save_block_button')));
      await tester.pumpAndSettle();
      expect(find.text('Focus Block'), findsOneWidget);

      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Focus Block'), findsWidgets);

      await tester.tap(find.text('Month'));
      await tester.pumpAndSettle();
      expect(find.text('Open Day'), findsOneWidget);

      // Flush Drift StreamQueryStore close timers before test teardown.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Habits tab and Focus Mode dialog create, track, and complete items',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final secretStore = InMemorySecretStore();
      final repo = AccountRepository(
        database: db,
        pinService: PinService(secretStore),
      );
      await repo.createLocalAccount(
        displayName: 'Nikhil',
        themeMode: ThemeMode.system,
        use24hClock: false,
        weekStartDay: DateTime.monday,
      );

      await tester.pumpWidget(_buildTestApp(db: db, secretStore: secretStore));
      await tester.pumpAndSettle();

      // Create and check in a habit.
      await tester.tap(find.text('Habits'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('new_habit_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('habit_title_field')),
        'Morning Run',
      );
      await tester.tap(find.byKey(const Key('save_habit_button')));
      await tester.pumpAndSettle();
      expect(find.text('Morning Run'), findsOneWidget);

      await tester.tap(find.text('Check In'));
      await tester.pumpAndSettle();
      expect(find.text('Done Today'), findsOneWidget);
      expect(find.text('1d streak'), findsOneWidget);

      // Open Focus Mode from sidebar, start and complete a session.
      await tester.tap(find.text('Focus Mode'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('focus_title_field')),
        'Deep Sprint',
      );
      await tester.tap(find.byKey(const Key('focus_start_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byKey(const Key('focus_live_clock')), findsOneWidget);

      await tester.tap(find.byKey(const Key('focus_complete_button')));
      await tester.pumpAndSettle();
      expect(find.text('Deep Sprint'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Today hub, Analytics charts, and Reminders screen work end-to-end',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final secretStore = InMemorySecretStore();
      final repo = AccountRepository(
        database: db,
        pinService: PinService(secretStore),
      );
      await repo.createLocalAccount(
        displayName: 'Nikhil',
        themeMode: ThemeMode.system,
        use24hClock: false,
        weekStartDay: DateTime.monday,
      );

      await tester.pumpWidget(_buildTestApp(db: db, secretStore: secretStore));
      await tester.pumpAndSettle();

      // Today dashboard shows personalized greeting and quick task action.
      expect(find.textContaining('Nikhil'), findsOneWidget);
      expect(find.text('Today\'s Schedule'), findsOneWidget);
      expect(find.text('Priority Tasks'), findsOneWidget);

      await tester.tap(find.byKey(const Key('today_quick_task_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('task_title_field')),
        'Write M7 summary',
      );
      await tester.tap(find.byKey(const Key('save_task_button')));
      await tester.pumpAndSettle();
      expect(find.text('Write M7 summary'), findsOneWidget);

      // Open Analytics tab and switch Daily / Monthly ranges.
      await tester.tap(find.text('Analytics'));
      await tester.pumpAndSettle();
      expect(find.text('Planned vs. Actual Minutes'), findsOneWidget);
      await tester.tap(find.text('Monthly'));
      await tester.pumpAndSettle();
      expect(find.text('Habit Consistency'), findsOneWidget);

      // Open Reminders from sidebar and create a reminder.
      await tester.tap(find.text('Reminders'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('new_reminder_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('reminder_title_field')),
        'Morning Plan',
      );
      await tester.tap(find.byKey(const Key('save_reminder_button')));
      await tester.pumpAndSettle();
      expect(find.text('Morning Plan'), findsOneWidget);

      await _disposeApp(tester);
    },
  );

  testWidgets(
    'Cloud Sync card links local account to Supabase remote and switches back to Offline-Only',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final secretStore = InMemorySecretStore();
      final remote = InMemoryCloudSyncRemote();
      final repo = AccountRepository(
        database: db,
        pinService: PinService(secretStore),
      );
      await repo.createLocalAccount(
        displayName: 'Nikhil',
        themeMode: ThemeMode.system,
        use24hClock: false,
        weekStartDay: DateTime.monday,
      );

      await tester.pumpWidget(
        _buildTestApp(db: db, secretStore: secretStore, cloudRemote: remote),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Account & Settings'));
      await tester.pumpAndSettle();

      final connectBtn = find.byKey(const Key('connect_cloud_sync_button'));
      await tester.ensureVisible(connectBtn);
      await tester.pumpAndSettle();
      await tester.tap(connectBtn);
      await tester.pumpAndSettle();

      // Switch to Sign Up mode inside dialog and connect.
      await tester.tap(find.text('New to Wain Cloud? Create account'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('cloud_email_field')),
        'nikhil@wain.app',
      );
      await tester.enterText(
        find.byKey(const Key('cloud_password_field')),
        'password123',
      );
      await tester.tap(find.byKey(const Key('cloud_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Cloud Linked'), findsOneWidget);
      expect(find.text('Synced'), findsOneWidget);

      await tester.tap(find.byKey(const Key('disconnect_cloud_sync_button')));
      await tester.pumpAndSettle();
      expect(find.text('Offline-Only'), findsOneWidget);

      await _disposeApp(tester);
    },
  );

  testWidgets(
    'Today screen passes accessibility tap-target and contrast guidelines in Light and Dark modes',
    (tester) async {
      final handle = tester.ensureSemantics();
      try {
        for (final mode in [ThemeMode.light, ThemeMode.dark]) {
          final db = AppDatabase.forTesting(NativeDatabase.memory());
          final secretStore = InMemorySecretStore();
          final repo = AccountRepository(
            database: db,
            pinService: PinService(secretStore),
          );
          await repo.createLocalAccount(
            displayName: 'Nikhil',
            themeMode: mode,
            use24hClock: false,
            weekStartDay: DateTime.monday,
          );

          await tester.pumpWidget(
            _buildTestApp(db: db, secretStore: secretStore),
          );
          await tester.pumpAndSettle();

          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));

          await _disposeApp(tester);
          await db.close();
        }
      } finally {
        handle.dispose();
      }
    },
  );
}
