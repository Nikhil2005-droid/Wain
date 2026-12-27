import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';

enum PatchUpdateOutcome {
  unavailable,
  current,
  downloaded,
  restartPending,
  failed,
  busy,
}

/// Downloads Dart patches without blocking startup or restarting active work.
/// The Shorebird engine applies a downloaded patch on the next cold launch.
class ShorebirdPatchService {
  ShorebirdPatchService({ShorebirdUpdater? updater})
    : _updater = updater ?? ShorebirdUpdater();

  final ShorebirdUpdater _updater;
  bool _checking = false;

  Future<PatchUpdateOutcome> checkAndDownload() async {
    if (_checking) return PatchUpdateOutcome.busy;
    _checking = true;
    try {
      if (!_updater.isAvailable) return PatchUpdateOutcome.unavailable;
      final status = await _updater.checkForUpdate();
      if (status == UpdateStatus.unavailable) {
        return PatchUpdateOutcome.unavailable;
      }
      if (status == UpdateStatus.restartRequired) {
        return PatchUpdateOutcome.restartPending;
      }
      if (status != UpdateStatus.outdated) return PatchUpdateOutcome.current;
      await _updater.update();
      return PatchUpdateOutcome.downloaded;
    } catch (_) {
      // Offline/update failures must never block the local workspace.
      return PatchUpdateOutcome.failed;
    } finally {
      _checking = false;
    }
  }
}

final shorebirdPatchServiceProvider = Provider<ShorebirdPatchService>(
  (ref) => ShorebirdPatchService(),
);
