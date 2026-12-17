import 'package:flutter/material.dart';

int minutesFromTimeOfDay(TimeOfDay time) => time.hour * 60 + time.minute;

TimeOfDay timeOfDayFromMinutes(int minutes) {
  final normalized = ((minutes % 1440) + 1440) % 1440;
  return TimeOfDay(hour: normalized ~/ 60, minute: normalized % 60);
}

String formatMinutesOfDay(int minutes, {required bool use24hClock}) {
  final t = timeOfDayFromMinutes(minutes);
  final mm = t.minute.toString().padLeft(2, '0');
  if (use24hClock) {
    return '${t.hour.toString().padLeft(2, '0')}:$mm';
  }
  final period = t.hour >= 12 ? 'PM' : 'AM';
  final h12 = (t.hour % 12) == 0 ? 12 : (t.hour % 12);
  return '$h12:$mm $period';
}

/// Returns true when [localTime] falls inside `[quietStartMin, quietEndMin)`.
/// Supports overnight intervals such as 22:00 (1320) -> 07:00 (420).
bool isInQuietHours(DateTime localTime, int? quietStartMin, int? quietEndMin) {
  if (quietStartMin == null || quietEndMin == null) return false;
  if (quietStartMin == quietEndMin) return false;

  final minute = localTime.hour * 60 + localTime.minute;
  if (quietStartMin < quietEndMin) {
    return minute >= quietStartMin && minute < quietEndMin;
  }
  return minute >= quietStartMin || minute < quietEndMin;
}

/// Shifts a scheduled reminder out of quiet hours to [quietEndMin].
DateTime adjustForQuietHours(
  DateTime localFireTime,
  int? quietStartMin,
  int? quietEndMin,
) {
  if (!isInQuietHours(localFireTime, quietStartMin, quietEndMin)) {
    return localFireTime;
  }

  final endMin = quietEndMin!;
  final endHour = endMin ~/ 60;
  final endMinute = endMin % 60;
  final minute = localFireTime.hour * 60 + localFireTime.minute;

  final bool nextDay = quietStartMin! > endMin && minute >= quietStartMin;
  final targetDay = nextDay
      ? DateTime(localFireTime.year, localFireTime.month, localFireTime.day + 1)
      : DateTime(localFireTime.year, localFireTime.month, localFireTime.day);

  return DateTime(
    targetDay.year,
    targetDay.month,
    targetDay.day,
    endHour,
    endMinute,
  );
}

/// Deterministic positive 31-bit notification ID derived from a reminder UUID.
int stableNotificationId(String reminderId) {
  var hash = 0x811c9dc5;
  for (final unit in reminderId.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0x7fffffff;
  }
  return hash == 0 ? 1 : hash;
}
