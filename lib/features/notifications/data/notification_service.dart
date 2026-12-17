import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../domain/reminder_logic.dart';

/// Platform abstraction for local notification scheduling (mockable in tests).
abstract interface class NotificationPlatformAdapter {
  Future<bool> initialize();
  Future<bool> requestPermissions();
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime fireAtLocal,
    required bool repeatDaily,
  });
  Future<void> cancel(int id);
}

/// Real `flutter_local_notifications` adapter with timezone init and graceful
/// fallbacks on platforms without native scheduling support.
class LocalNotificationAdapter implements NotificationPlatformAdapter {
  LocalNotificationAdapter([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  @override
  Future<bool> initialize() async {
    if (_initialized) return true;
    try {
      tz_data.initializeTimeZones();
      try {
        final localTz = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(localTz.identifier));
      } catch (_) {
        // Keep default timezone location if platform channel is unavailable.
      }
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
        macOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
        linux: LinuxInitializationSettings(defaultActionName: 'Open Wain'),
        windows: WindowsInitializationSettings(
          appName: 'Wain',
          appUserModelId: 'com.wain.app',
          guid: '8d9b4f21-7a5a-4f1e-9a4b-6f8b3c2c0e11',
        ),
        web: WebInitializationSettings(),
      );
      await _plugin.initialize(settings: settings);
      _initialized = true;
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> requestPermissions() async {
    await initialize();
    if (kIsWeb) return false;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        return await android?.requestNotificationsPermission() ?? true;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final ios = _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        return await ios?.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime fireAtLocal,
    required bool repeatDaily,
  }) async {
    final ready = await initialize();
    if (!ready) return;

    try {
      final tzTime = tz.TZDateTime.from(fireAtLocal, tz.local);
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'wain_reminders',
          'Wain Reminders',
          channelDescription: 'Scheduled task, habit, and planner reminders.',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
        iOS: DarwinNotificationDetails(),
      );

      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: tzTime,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: repeatDaily ? DateTimeComponents.time : null,
      );
    } catch (_) {
      // Gracefully skip on platforms/environments without background scheduler.
    }
  }

  @override
  Future<void> cancel(int id) async {
    final ready = await initialize();
    if (!ready) return;
    try {
      await _plugin.cancel(id: id);
    } catch (_) {}
  }
}

/// Deterministic in-memory adapter used in unit and widget tests.
class InMemoryNotificationAdapter implements NotificationPlatformAdapter {
  final Map<
    int,
    ({String title, String body, DateTime fireAtLocal, bool repeatDaily})
  >
  scheduled = {};
  bool permissionGranted = true;

  @override
  Future<bool> initialize() async => true;

  @override
  Future<bool> requestPermissions() async => permissionGranted;

  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime fireAtLocal,
    required bool repeatDaily,
  }) async {
    scheduled[id] = (
      title: title,
      body: body,
      fireAtLocal: fireAtLocal,
      repeatDaily: repeatDaily,
    );
  }

  @override
  Future<void> cancel(int id) async {
    scheduled.remove(id);
  }
}

/// Coordinates quiet-hours-aware local notification scheduling.
class NotificationService {
  NotificationService(this._adapter);

  final NotificationPlatformAdapter _adapter;

  Future<bool> requestPermissions() => _adapter.requestPermissions();

  Future<DateTime> scheduleReminder({
    required String reminderId,
    required String title,
    required String targetType,
    required DateTime fireAtLocal,
    required bool repeatDaily,
    int? quietHoursStart,
    int? quietHoursEnd,
  }) async {
    final adjusted = adjustForQuietHours(
      fireAtLocal,
      quietHoursStart,
      quietHoursEnd,
    );
    final id = stableNotificationId(reminderId);
    await _adapter.schedule(
      id: id,
      title: title,
      body: _bodyForTargetType(targetType),
      fireAtLocal: adjusted,
      repeatDaily: repeatDaily,
    );
    return adjusted;
  }

  Future<void> cancelReminder(String reminderId) {
    return _adapter.cancel(stableNotificationId(reminderId));
  }

  String _bodyForTargetType(String targetType) => switch (targetType) {
    'activity' => 'Scheduled time block in Wain Planner',
    'habit' => 'Time for your daily habit check-in',
    'dailyPlan' => 'Take 2 minutes to plan your day in Wain',
    'dailyReview' => 'Review your progress and adjust tomorrow',
    _ => 'Reminder from Wain Tasks',
  };
}
