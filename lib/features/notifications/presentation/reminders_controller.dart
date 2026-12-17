import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/local/app_database.dart';
import '../../../data/local/database_provider.dart';
import '../../account/presentation/account_controller.dart';
import '../data/notification_service.dart';
import '../data/reminders_repository.dart';

final notificationPlatformAdapterProvider =
    Provider<NotificationPlatformAdapter>((ref) {
      return LocalNotificationAdapter();
    });

final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService(ref.watch(notificationPlatformAdapterProvider));
});

final remindersRepositoryProvider = Provider<RemindersRepository>((ref) {
  return RemindersRepository(
    database: ref.watch(appDatabaseProvider),
    notificationService: ref.watch(notificationServiceProvider),
  );
});

final remindersStreamProvider = StreamProvider<List<Reminder>>((ref) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) return const Stream.empty();
  return ref.watch(remindersRepositoryProvider).watchReminders(userId);
});
