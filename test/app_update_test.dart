import 'package:flutter_test/flutter_test.dart';
import 'package:wain/features/updates/domain/app_update_info.dart';

void main() {
  test(
    'compareSemver compares versions cleanly ignoring v prefix and build metadata',
    () {
      expect(compareSemver('1.0.0', '1.0.0'), 0);
      expect(compareSemver('1.0.0+5', 'v1.0.0'), 0);
      expect(compareSemver('1.0.0', '1.0.1'), -1);
      expect(compareSemver('1.0.9', '1.1.0'), -1);
      expect(compareSemver('2.0.0', '1.9.9'), 1);
      expect(compareSemver('invalid', '1.0.0'), 0);
    },
  );

  test(
    'evaluateAppUpdate distinguishes upToDate, optionalUpdate, and forceUpdate',
    () {
      const release = AppReleaseInfo(
        platform: 'android',
        latestVersion: '1.2.0',
        minSupportedVersion: '1.1.0',
        downloadUrl: 'https://github.com/Nikhil2005-droid/Wain/releases/latest',
        releaseNotes: 'Auto-sync & Apple UI',
      );

      expect(
        evaluateAppUpdate(currentVersion: '1.2.0', release: release).status,
        AppUpdateStatus.upToDate,
      );
      expect(
        evaluateAppUpdate(currentVersion: '1.1.0', release: release).status,
        AppUpdateStatus.optionalUpdate,
      );
      expect(
        evaluateAppUpdate(currentVersion: '1.0.9', release: release).status,
        AppUpdateStatus.forceUpdate,
      );
    },
  );
}
