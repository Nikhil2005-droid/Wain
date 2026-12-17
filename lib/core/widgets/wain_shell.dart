import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router/wain_destination.dart';
import '../../app/theme/wain_tokens.dart';
import '../../features/focus/presentation/focus_controller.dart';
import '../../features/focus/presentation/focus_modal.dart';
import '../../features/sync/presentation/sync_controller.dart';
import 'wain_surface.dart';

/// Adaptive app shell rendering a desktop sidebar, tablet rail, or mobile bar
/// while preserving Wain's exact 5-tab navigation order.
class WainShell extends ConsumerWidget {
  const WainShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  void _onSelectIndex(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final width = MediaQuery.sizeOf(context).width;
    final selectedIndex = navigationShell.currentIndex;
    final activeFocus = ref.watch(activeFocusSessionProvider).value;
    if (activeFocus?.status == 'running') {
      ref.watch(focusTickerProvider);
    }
    final focusDisplay = formatFocusDisplay(activeFocus);
    final syncBadgeLabel = ref.watch(
      syncControllerProvider.select((s) => s.badgeLabel),
    );

    if (width >= WainBreakpoints.desktop) {
      return Scaffold(
        body: Row(
          children: [
            _DesktopSidebar(
              selectedIndex: selectedIndex,
              focusDisplay: focusDisplay,
              isFocusPaused: activeFocus?.status == 'paused',
              syncBadgeLabel: syncBadgeLabel,
              onSelect: _onSelectIndex,
              onOpenFocus: () => showFocusModeDialog(context),
              onOpenReminders: () => context.push('/reminders'),
              onOpenSettings: () => context.push('/settings'),
            ),
            Expanded(child: navigationShell),
          ],
        ),
      );
    }

    if (width >= WainBreakpoints.tablet) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: selectedIndex,
              onDestinationSelected: _onSelectIndex,
              labelType: NavigationRailLabelType.all,
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: WainSpacing.sm),
                child: Column(
                  children: [
                    const _BrandMark(),
                    const SizedBox(height: WainSpacing.sm),
                    IconButton(
                      tooltip: focusDisplay != null
                          ? 'Focus ($focusDisplay)'
                          : 'Focus Mode',
                      onPressed: () => showFocusModeDialog(context),
                      icon: Icon(
                        Icons.timer_outlined,
                        color: focusDisplay != null
                            ? context.wainColors.accent
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
              trailing: Expanded(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: WainSpacing.md),
                    child: IconButton(
                      tooltip: 'Account & Settings',
                      onPressed: () => context.push('/settings'),
                      icon: const Icon(Icons.settings_outlined),
                    ),
                  ),
                ),
              ),
              destinations: [
                for (final dest in WainDestination.values)
                  NavigationRailDestination(
                    icon: Icon(dest.icon),
                    selectedIcon: Icon(dest.selectedIcon),
                    label: Text(dest.label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: navigationShell),
          ],
        ),
      );
    }

    final currentDest = WainDestination.values[selectedIndex];
    return Scaffold(
      appBar: AppBar(
        title: Text(currentDest.label),
        actions: [
          if (focusDisplay != null)
            Padding(
              padding: const EdgeInsets.only(right: WainSpacing.xs),
              child: ActionChip(
                avatar: const Icon(Icons.timer_outlined, size: 16),
                label: Text(focusDisplay),
                onPressed: () => showFocusModeDialog(context),
              ),
            )
          else
            IconButton(
              tooltip: 'Focus Mode',
              onPressed: () => showFocusModeDialog(context),
              icon: const Icon(Icons.timer_outlined),
            ),
          IconButton(
            tooltip: 'Reminders',
            onPressed: () => context.push('/reminders'),
            icon: const Icon(Icons.notifications_none_outlined),
          ),
          IconButton(
            tooltip: 'Account & Settings',
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: navigationShell,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: context.wainColors.border)),
        ),
        child: NavigationBar(
          selectedIndex: selectedIndex,
          onDestinationSelected: _onSelectIndex,
          destinations: [
            for (final dest in WainDestination.values)
              NavigationDestination(
                icon: Icon(dest.icon),
                selectedIcon: Icon(dest.selectedIcon),
                label: dest.label,
              ),
          ],
        ),
      ),
    );
  }
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.selectedIndex,
    required this.focusDisplay,
    required this.isFocusPaused,
    required this.syncBadgeLabel,
    required this.onSelect,
    required this.onOpenFocus,
    required this.onOpenReminders,
    required this.onOpenSettings,
  });

  final int selectedIndex;
  final String? focusDisplay;
  final bool isFocusPaused;
  final String syncBadgeLabel;
  final ValueChanged<int> onSelect;
  final VoidCallback onOpenFocus;
  final VoidCallback onOpenReminders;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final colors = context.wainColors;

    return Container(
      width: 240,
      decoration: BoxDecoration(
        color: colors.sidebar,
        border: Border(right: BorderSide(color: colors.border)),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(WainSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const _BrandMark(),
                  const SizedBox(width: WainSpacing.xs),
                  const Text(
                    'Wain',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const Spacer(),
                  WainBadge(label: syncBadgeLabel),
                ],
              ),
              const SizedBox(height: WainSpacing.lg),
              for (var i = 0; i < WainDestination.values.length; i++) ...[
                _SidebarItem(
                  icon: WainDestination.values[i].icon,
                  selectedIcon: WainDestination.values[i].selectedIcon,
                  label: WainDestination.values[i].label,
                  selected: i == selectedIndex,
                  onTap: () => onSelect(i),
                ),
                const SizedBox(height: WainSpacing.xxs),
              ],
              const Spacer(),
              WainCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: WainSpacing.sm,
                  vertical: WainSpacing.sm,
                ),
                onTap: onOpenFocus,
                child: Row(
                  children: [
                    Icon(
                      Icons.timer_outlined,
                      size: 18,
                      color: focusDisplay != null
                          ? colors.accent
                          : colors.textSecondary,
                    ),
                    const SizedBox(width: WainSpacing.xs),
                    Expanded(
                      child: Text(
                        focusDisplay != null
                            ? (isFocusPaused ? 'Paused' : 'Focusing')
                            : 'Focus Mode',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(width: WainSpacing.xs),
                    Text(
                      focusDisplay ?? 'Ready',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: focusDisplay != null
                            ? colors.accent
                            : colors.textSecondary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: WainSpacing.xs),
              _SidebarItem(
                icon: Icons.notifications_none_outlined,
                label: 'Reminders',
                onTap: onOpenReminders,
              ),
              _SidebarItem(
                icon: Icons.settings_outlined,
                label: 'Account & Settings',
                onTap: onOpenSettings,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selectedIcon,
    this.selected = false,
  });

  final IconData icon;
  final IconData? selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.wainColors;

    return Material(
      color: selected ? colors.accentSoft : Colors.transparent,
      borderRadius: BorderRadius.circular(WainRadii.sm),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(WainRadii.sm),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: WainSpacing.sm,
            vertical: WainSpacing.xs + 2,
          ),
          child: Row(
            children: [
              Icon(
                selected ? (selectedIcon ?? icon) : icon,
                size: 18,
                color: selected ? colors.accent : colors.textSecondary,
              ),
              const SizedBox(width: WainSpacing.sm),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? colors.textPrimary : colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    final colors = context.wainColors;

    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: colors.accent,
        borderRadius: BorderRadius.circular(WainRadii.sm),
      ),
      alignment: Alignment.center,
      child: const Text(
        'W',
        style: TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
