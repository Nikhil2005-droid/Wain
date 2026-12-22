import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wain/data/local/app_database.dart';
import 'package:wain/features/notifications/data/notification_service.dart';
import 'package:wain/features/notifications/data/reminders_repository.dart';
import 'package:wain/features/notifications/domain/reminder_logic.dart';

void main() {
  test(
    'quiet hours detection and shifting work for daytime and overnight ranges',
    () {
      const startOvernight = 22 * 60; // 22:00
      const endOvernight = 7 * 60; // 07:00

      final lateNight = DateTime(2026, 12, 16, 23, 15);
      final earlyMorning = DateTime(2026, 12, 17, 5, 30);
      final daytime = DateTime(2026, 12, 16, 14, 0);

      expect(isInQuietHours(lateNight, startOvernight, endOvernight), isTrue);
      expect(
        isInQuietHours(earlyMorning, startOvernight, endOvernight),
        isTrue,
      );
      expect(isInQuietHours(daytime, startOvernight, endOvernight), isFalse);

      expect(
        adjustForQuietHours(lateNight, startOvernight, endOvernight),
        DateTime(2026, 12, 17, 7, 0),
      );
      expect(
        adjustForQuietHours(earlyMorning, startOvernight, endOvernight),
        DateTime(2026, 12, 17, 7, 0),
      );
      expect(
        adjustForQuietHours(daytime, startOvernight, endOvernight),
        daytime,
      );
    },
  );

  test(
    'RemindersRepository schedules, toggles, and cancels notifications via adapter',
    () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final adapter = InMemoryNotificationAdapter();
      final service = NotificationService(adapter);
      final repo = RemindersRepository(
        database: db,
        notificationService: service,
      );

      final reminder = await repo.createReminder(
        userId: 'u1',
        accountMode: 'offlineOnly',
        title: 'Evening review',
        targetType: 'dailyReview',
        remindAtLocal: DateTime(2026, 12, 16, 23, 0),
        repeatRule: 'daily',
        quietHoursStart: 22 * 60,
        quietHoursEnd: 7 * 60,
      );

      final notifId = stableNotificationId(reminder.id);
      expect(adapter.scheduled.containsKey(notifId), isTrue);
      expect(
        adapter.scheduled[notifId]!.fireAtLocal,
        DateTime(2026, 12, 17, 7, 0),
      );

      await repo.toggleReminder(reminder: reminder, accountMode: 'offlineOnly');
      expect(adapter.scheduled.containsKey(notifId), isFalse);

      await repo.softDeleteReminder(
        reminderId: reminder.id,
        accountMode: 'offlineOnly',
      );
      expect(await repo.watchReminders('u1').first, isEmpty);
    },
  );

  test(
    'RemindersRepository persists quiet-hours adjustment on re-enable and reschedule',
    () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final adapter = InMemoryNotificationAdapter();
      final repo = RemindersRepository(
        database: db,
        notificationService: NotificationService(adapter),
      );

      final now = DateTime.now();
      final futureBase = DateTime(now.year, now.month, now.day + 2, 23, 0);
      final expectedSevenAm = DateTime(
        futureBase.year,
        futureBase.month,
        futureBase.day + 1,
        7,
        0,
      );
      final expectedNineAm = DateTime(
        futureBase.year,
        futureBase.month,
        futureBase.day + 1,
        9,
        0,
      );

      var reminder = await repo.createReminder(
        userId: 'u1',
        accountMode: 'offlineOnly',
        title: 'Morning check',
        targetType: 'task',
        remindAtLocal: futureBase,
      );

      await repo.toggleReminder(reminder: reminder, accountMode: 'offlineOnly');
      reminder = (await repo.watchReminders('u1').first).single;
      expect(reminder.isEnabled, isFalse);

      await repo.toggleReminder(
        reminder: reminder,
        accountMode: 'offlineOnly',
        quietHoursStart: 22 * 60,
        quietHoursEnd: 7 * 60,
      );
      reminder = (await repo.watchReminders('u1').first).single;
      expect(reminder.isEnabled, isTrue);
      expect(
        DateTime.fromMillisecondsSinceEpoch(
          reminder.remindAt,
          isUtc: true,
        ).toLocal(),
        expectedSevenAm,
      );

      await repo.rescheduleAllEnabled(
        userId: 'u1',
        accountMode: 'offlineOnly',
        quietHoursStart: 6 * 60,
        quietHoursEnd: 9 * 60,
      );
      reminder = (await repo.watchReminders('u1').first).single;
      expect(
        DateTime.fromMillisecondsSinceEpoch(
          reminder.remindAt,
          isUtc: true,
        ).toLocal(),
        expectedNineAm,
      );
    },
  );
}
