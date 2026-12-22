import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/wain_tokens.dart';
import '../../../core/widgets/wain_surface.dart';
import '../data/app_update_repository.dart';
import '../domain/app_update_info.dart';
import 'update_controller.dart';

/// Displays a calm update banner on Today when a newer release exists in Supabase.
class AppUpdateBanner extends ConsumerWidget {
  const AppUpdateBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final updateAsync = ref.watch(appUpdateResultProvider);
    final dismissed = ref.watch(dismissedUpdateVersionProvider);
    final result = updateAsync.value;
    if (result == null || !result.hasUpdate) {
      return const SizedBox.shrink();
    }
    if (result.status == AppUpdateStatus.optionalUpdate &&
        dismissed == result.release.latestVersion) {
      return const SizedBox.shrink();
    }

    final colors = context.wainColors;
    final isForced = result.status == AppUpdateStatus.forceUpdate;
    final notes = result.release.releaseNotes?.trim();

    return Padding(
      padding: const EdgeInsets.only(bottom: WainSpacing.md),
      child: WainCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isForced
                      ? Icons.system_update_outlined
                      : Icons.new_releases_outlined,
                  size: 18,
                  color: isForced ? colors.warning : colors.accent,
                ),
                const SizedBox(width: WainSpacing.xs),
                Expanded(
                  child: Text(
                    isForced
                        ? 'Update required: Wain v${result.release.latestVersion}'
                        : 'Wain v${result.release.latestVersion} is available',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (!isForced)
                  IconButton(
                    tooltip: 'Dismiss update notice',
                    onPressed: () => ref
                        .read(dismissedUpdateVersionProvider.notifier)
                        .dismiss(result.release.latestVersion),
                    icon: const Icon(Icons.close, size: 16),
                  ),
              ],
            ),
            Text(
              notes != null && notes.isNotEmpty
                  ? notes
                  : 'You are on v${result.currentVersion}. Download the latest release to keep Wain up to date.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: WainSpacing.xs),
            FilledButton.tonalIcon(
              key: const Key('app_update_download_button'),
              onPressed: () async {
                final opened = await launchUpdateDownloadUrl(
                  result.release.downloadUrl,
                );
                if (!opened && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Could not open download link.'),
                    ),
                  );
                }
              },
              icon: const Icon(Icons.download_outlined, size: 16),
              label: const Text('Update Now'),
            ),
          ],
        ),
      ),
    );
  }
}
