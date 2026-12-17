import '../../../data/local/app_database.dart';

/// Represents a scheduled activity positioned into an overlap-aware lane.
class PositionedActivityBlock {
  const PositionedActivityBlock({
    required this.activity,
    required this.laneIndex,
    required this.laneCount,
    required this.hasOverlap,
  });

  final ScheduledActivity activity;
  final int laneIndex;
  final int laneCount;
  final bool hasOverlap;
}

/// Computes side-by-side lane positions for overlapping planner blocks on a day.
List<PositionedActivityBlock> layoutOverlappingBlocks(
  List<ScheduledActivity> dayActivities,
) {
  if (dayActivities.isEmpty) return const [];

  final sorted = [...dayActivities]
    ..sort((a, b) {
      final s = a.plannedStart.compareTo(b.plannedStart);
      if (s != 0) return s;
      return a.plannedEnd.compareTo(b.plannedEnd);
    });

  // Partition into connected overlap clusters so non-overlapping blocks keep full width.
  final clusters = <List<ScheduledActivity>>[];
  var currentCluster = <ScheduledActivity>[];
  var clusterMaxEnd = -1;

  for (final item in sorted) {
    if (currentCluster.isEmpty) {
      currentCluster.add(item);
      clusterMaxEnd = item.plannedEnd;
    } else if (item.plannedStart < clusterMaxEnd) {
      currentCluster.add(item);
      if (item.plannedEnd > clusterMaxEnd) {
        clusterMaxEnd = item.plannedEnd;
      }
    } else {
      clusters.add(currentCluster);
      currentCluster = [item];
      clusterMaxEnd = item.plannedEnd;
    }
  }
  if (currentCluster.isNotEmpty) {
    clusters.add(currentCluster);
  }

  final positioned = <PositionedActivityBlock>[];
  for (final cluster in clusters) {
    final laneEnds = <int>[];
    final laneAssignments = <int>[];

    for (final item in cluster) {
      var assigned = -1;
      for (var i = 0; i < laneEnds.length; i++) {
        if (laneEnds[i] <= item.plannedStart) {
          assigned = i;
          laneEnds[i] = item.plannedEnd;
          break;
        }
      }
      if (assigned == -1) {
        assigned = laneEnds.length;
        laneEnds.add(item.plannedEnd);
      }
      laneAssignments.add(assigned);
    }

    final laneCount = laneEnds.length;
    final hasOverlap = laneCount > 1;
    for (var i = 0; i < cluster.length; i++) {
      positioned.add(
        PositionedActivityBlock(
          activity: cluster[i],
          laneIndex: laneAssignments[i],
          laneCount: laneCount,
          hasOverlap: hasOverlap,
        ),
      );
    }
  }

  return positioned;
}

/// Returns true when a planned block has ended in the past without completion.
bool isActivityMissed(ScheduledActivity activity, DateTime nowUtc) {
  if (activity.deletedAt != null) return false;
  if (activity.status == 'completed' || activity.status == 'cancelled') {
    return false;
  }
  if (activity.status == 'missed') return true;
  return activity.plannedEnd < nowUtc.millisecondsSinceEpoch;
}

/// Returns local midnight-to-midnight bounds converted to UTC epoch ms.
({int startUtcMs, int endUtcMs}) localDayBoundsUtcMs(DateTime localDate) {
  final start = DateTime(localDate.year, localDate.month, localDate.day);
  final end = start.add(const Duration(days: 1));
  return (
    startUtcMs: start.toUtc().millisecondsSinceEpoch,
    endUtcMs: end.toUtc().millisecondsSinceEpoch,
  );
}

/// Formats a DateTime into local `h:mm a` or `HH:mm` based on `use24hClock`.
String formatClockTime(DateTime localTime, {required bool use24hClock}) {
  final minute = localTime.minute.toString().padLeft(2, '0');
  if (use24hClock) {
    final hour = localTime.hour.toString().padLeft(2, '0');
    return '$hour:$minute';
  }
  final period = localTime.hour >= 12 ? 'PM' : 'AM';
  final rawHour = localTime.hour % 12;
  final hour12 = rawHour == 0 ? 12 : rawHour;
  return '$hour12:$minute $period';
}
