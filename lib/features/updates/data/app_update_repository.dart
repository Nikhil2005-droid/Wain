import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../domain/app_update_info.dart';

/// Abstraction for fetching latest release metadata (mockable in tests).
abstract interface class AppUpdateSource {
  Future<AppReleaseInfo?> fetchLatestRelease(String platform);
}

class SupabaseAppUpdateSource implements AppUpdateSource {
  const SupabaseAppUpdateSource({required this.isConfigured});

  final bool isConfigured;

  @override
  Future<AppReleaseInfo?> fetchLatestRelease(String platform) async {
    if (!isConfigured) return null;
    try {
      final row = await Supabase.instance.client
          .from('app_releases')
          .select()
          .eq('platform', platform)
          .maybeSingle();
      if (row == null) return null;
      return AppReleaseInfo.fromMap(Map<String, dynamic>.from(row));
    } catch (_) {
      // Never block app usage if offline or before migration 0002 is applied.
      return null;
    }
  }
}

/// Maps the current runtime platform to the `app_releases.platform` key.
String currentUpdatePlatformKey() {
  if (kIsWeb) return 'web';
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => 'android',
    TargetPlatform.iOS => 'ios',
    TargetPlatform.windows => 'windows',
    _ => 'web',
  };
}

/// Launches only valid `https://` release URLs externally.
Future<bool> launchUpdateDownloadUrl(String rawUrl) async {
  final uri = Uri.tryParse(rawUrl.trim());
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
    return false;
  }
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
