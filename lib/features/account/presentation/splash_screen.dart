import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/wain_tokens.dart';
import 'account_controller.dart';

/// Minimal startup gate screen while local SQLite initializes.
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.wainColors;
    final sessionAsync = ref.watch(accountControllerProvider);
    final hasError = sessionAsync.hasError && !sessionAsync.hasValue;

    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: colors.accent,
                borderRadius: BorderRadius.circular(WainRadii.md),
              ),
              alignment: Alignment.center,
              child: const Text(
                'W',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: WainSpacing.md),
            if (hasError) ...[
              Text(
                'Could not load local workspace.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: WainSpacing.sm),
              FilledButton(
                onPressed: () => ref.invalidate(accountControllerProvider),
                child: const Text('Retry'),
              ),
            ] else
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: colors.accent,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
