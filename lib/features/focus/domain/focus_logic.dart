import '../../../data/local/app_database.dart';

/// Computes elapsed seconds accurately from UTC timestamps regardless of app backgrounding.
int computeElapsedSeconds(FocusSession session, DateTime nowUtc) {
  final int endMs;
  if ((session.status == 'completed' || session.status == 'discarded') &&
      session.endedAt != null) {
    endMs = session.endedAt!;
  } else if (session.status == 'paused' && session.pausedAt != null) {
    endMs = session.pausedAt!;
  } else {
    endMs = nowUtc.millisecondsSinceEpoch;
  }

  final grossSeconds = ((endMs - session.startedAt) ~/ 1000).clamp(0, 8640000);
  final netSeconds = grossSeconds - session.pausedSeconds;
  return netSeconds < 0 ? 0 : netSeconds;
}

/// Computes remaining seconds for countdown modes (`pomodoro`, `custom`), or `null` for stopwatch.
int? computeRemainingSeconds(FocusSession session, DateTime nowUtc) {
  final planned = session.plannedSeconds;
  if (planned == null) return null;
  final remaining = planned - computeElapsedSeconds(session, nowUtc);
  return remaining < 0 ? 0 : remaining;
}

String formatDurationMmSs(int totalSeconds) {
  final clamped = totalSeconds < 0 ? 0 : totalSeconds;
  final hours = clamped ~/ 3600;
  final minutes = (clamped % 3600) ~/ 60;
  final seconds = clamped % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = seconds.toString().padLeft(2, '0');
  if (hours > 0) {
    return '$hours:$mm:$ss';
  }
  return '$mm:$ss';
}

String formatDurationSummary(int totalSeconds) {
  final clamped = totalSeconds < 0 ? 0 : totalSeconds;
  if (clamped < 60) return '${clamped}s';
  final totalMinutes = clamped ~/ 60;
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;
  if (hours == 0) return '${minutes}m';
  if (minutes == 0) return '${hours}h';
  return '${hours}h ${minutes}m';
}
