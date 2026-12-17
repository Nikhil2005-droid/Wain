import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'router/app_router.dart';
import 'theme/theme_controller.dart';
import 'theme/wain_theme.dart';

/// Root widget for Wain.
class WainApp extends ConsumerWidget {
  const WainApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
