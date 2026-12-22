import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/sync/presentation/sync_controller.dart';
import 'router/app_router.dart';
import 'theme/theme_controller.dart';
import 'theme/wain_theme.dart';

/// Root widget for Wain with lifecycle-aware automatic cloud sync.
class WainApp extends ConsumerStatefulWidget {
  const WainApp({super.key});

  @override
  ConsumerState<WainApp> createState() => _WainAppState();
}

class _WainAppState extends ConsumerState<WainApp> {
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onStateChange: (state) {
        if (mounted) {
          ref
              .read(syncControllerProvider.notifier)
              .onAppLifecycleChanged(state);
        }
      },
    );
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: 'Wain',
      debugShowCheckedModeBanner: false,
      theme: WainTheme.light(),
      darkTheme: WainTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
