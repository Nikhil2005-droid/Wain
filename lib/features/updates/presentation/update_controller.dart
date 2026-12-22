import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../sync/presentation/sync_controller.dart';
import '../data/app_update_repository.dart';
import '../domain/app_update_info.dart';

final appUpdateSourceProvider = Provider<AppUpdateSource>((ref) {
  final config = ref.watch(supabaseConfigProvider);
  return SupabaseAppUpdateSource(isConfigured: config.isConfigured);
});

final appVersionProvider = FutureProvider<String>((ref) async {
  try {
    final info = await PackageInfo.fromPlatform();
    if (info.version.trim().isNotEmpty) return info.version.trim();
  } catch (_) {}
  return '1.0.0';
});

final appUpdateResultProvider = FutureProvider<AppUpdateResult?>((ref) async {
  final source = ref.watch(appUpdateSourceProvider);
  final currentVersion = await ref.watch(appVersionProvider.future);
  final release = await source.fetchLatestRelease(currentUpdatePlatformKey());
  if (release == null || release.downloadUrl.trim().isEmpty) return null;
  return evaluateAppUpdate(currentVersion: currentVersion, release: release);
});

class DismissedUpdateVersionNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void dismiss(String version) => state = version;
}

final dismissedUpdateVersionProvider =
    NotifierProvider<DismissedUpdateVersionNotifier, String?>(
      DismissedUpdateVersionNotifier.new,
    );
