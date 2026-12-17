import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/local/app_database.dart';
import '../../../data/local/database_provider.dart';
import '../../account/presentation/account_controller.dart';
import '../data/focus_repository.dart';
import '../domain/focus_logic.dart';

final focusRepositoryProvider = Provider<FocusRepository>((ref) {
  return FocusRepository(database: ref.watch(appDatabaseProvider));
});

final activeFocusSessionProvider = StreamProvider<FocusSession?>((ref) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) return const Stream.empty();
  return ref.watch(focusRepositoryProvider).watchActiveSession(userId);
});

final completedFocusSessionsProvider = StreamProvider<List<FocusSession>>((
  ref,
) {
  final userId = ref.watch(activeUserIdProvider);
  if (userId == null) return const Stream.empty();
  return ref.watch(focusRepositoryProvider).watchCompletedSessions(userId);
});

/// Emits periodic ticks; only watched while a focus session is actively running.
final focusTickerProvider = StreamProvider<int>((ref) {
  return Stream<int>.periodic(const Duration(seconds: 1), (tick) => tick);
});

/// Formats live timer label (`MM:SS` or `H:MM:SS`) for an active [FocusSession].
String? formatFocusDisplay(FocusSession? session) {
  if (session == null) return null;
  final nowUtc = DateTime.now().toUtc();
  final remaining = computeRemainingSeconds(session, nowUtc);
  if (remaining != null) {
    return formatDurationMmSs(remaining);
  }
  return formatDurationMmSs(computeElapsedSeconds(session, nowUtc));
}
