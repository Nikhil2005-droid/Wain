import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/wain_shell.dart';
import '../../features/account/presentation/account_controller.dart';
import '../../features/account/presentation/onboarding_screen.dart';
import '../../features/account/presentation/pin_lock_screen.dart';
import '../../features/account/presentation/splash_screen.dart';
import '../../features/analytics/presentation/analytics_screen.dart';
import '../../features/habits/presentation/habits_screen.dart';
import '../../features/notifications/presentation/reminders_screen.dart';
import '../../features/planner/presentation/planner_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/tasks/presentation/tasks_screen.dart';
import '../../features/today/presentation/today_screen.dart';
import 'wain_destination.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

class _RouterRefreshNotifier extends ChangeNotifier {
  void trigger() => notifyListeners();
}

/// Builds Wain's router with account-gate redirects and stateful 5-tab preservation.
GoRouter createWainRouter(Ref ref) {
  final refreshNotifier = _RouterRefreshNotifier();
  ref.listen<AsyncValue<AccountSessionState>>(
    accountControllerProvider,
    (_, _) => refreshNotifier.trigger(),
  );
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/splash',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final sessionAsync = ref.read(accountControllerProvider);
      final location = state.matchedLocation;

      if ((sessionAsync.isLoading || sessionAsync.hasError) &&
          !sessionAsync.hasValue) {
        return location == '/splash' ? null : '/splash';
      }

      final session = sessionAsync.value;
      if (session == null ||
          session.status == AccountGateStatus.needsOnboarding) {
        return location == '/onboarding' ? null : '/onboarding';
      }

      if (session.status == AccountGateStatus.locked) {
        return location == '/lock' ? null : '/lock';
      }

      if (location == '/splash' ||
          location == '/onboarding' ||
          location == '/lock') {
        return WainDestination.today.path;
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/lock',
        builder: (context, state) => const PinLockScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return WainShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: WainDestination.today.path,
                builder: (context, state) => const TodayScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: WainDestination.analytics.path,
                builder: (context, state) => const AnalyticsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: WainDestination.planner.path,
                builder: (context, state) => const PlannerScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: WainDestination.tasks.path,
                builder: (context, state) => const TasksScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: WainDestination.habits.path,
                builder: (context, state) => const HabitsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/settings',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/reminders',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const RemindersScreen(),
      ),
    ],
  );
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final router = createWainRouter(ref);
  ref.onDispose(router.dispose);
  return router;
});
