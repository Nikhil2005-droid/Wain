import 'package:flutter/material.dart';

/// Primary navigation destinations in Wain's confirmed order:
/// 1. Today -> 2. Analytics -> 3. Planner -> 4. Tasks -> 5. Habits.
enum WainDestination {
  today(
    path: '/today',
    label: 'Today',
    icon: Icons.wb_sunny_outlined,
    selectedIcon: Icons.wb_sunny_rounded,
  ),
  analytics(
    path: '/analytics',
    label: 'Analytics',
    icon: Icons.insights_outlined,
    selectedIcon: Icons.insights_rounded,
  ),
  planner(
    path: '/planner',
    label: 'Planner',
    icon: Icons.calendar_view_day_outlined,
    selectedIcon: Icons.calendar_view_day_rounded,
  ),
  tasks(
    path: '/tasks',
    label: 'Tasks',
    icon: Icons.check_circle_outline_rounded,
    selectedIcon: Icons.check_circle_rounded,
  ),
  habits(
    path: '/habits',
    label: 'Habits',
    icon: Icons.track_changes_outlined,
    selectedIcon: Icons.track_changes_rounded,
  );

  const WainDestination({
    required this.path,
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String path;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}
