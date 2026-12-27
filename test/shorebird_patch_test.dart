import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';
import 'package:wain/features/updates/data/shorebird_patch_service.dart';

class FakeUpdater implements ShorebirdUpdater {
  @override
  bool isAvailable = true;
  UpdateStatus status = UpdateStatus.upToDate;
  bool failCheck = false;
  bool failDownload = false;
  int downloads = 0;
  Completer<UpdateStatus>? pending;

  @override
  Future<UpdateStatus> checkForUpdate({UpdateTrack? track}) async {
    if (failCheck) throw StateError('offline');
    return pending == null ? status : pending!.future;
  }

  @override
  Future<void> update({UpdateTrack? track}) async {
    downloads++;
    if (failDownload) throw StateError('network interrupted');
  }

  @override
  Future<Patch?> readCurrentPatch() async => null;
  @override
  Future<Patch?> readNextPatch() async => null;
}

void main() {
  test('ordinary Flutter builds safely skip Shorebird', () async {
    final updater = FakeUpdater()..isAvailable = false;
    expect(
      await ShorebirdPatchService(updater: updater).checkAndDownload(),
      PatchUpdateOutcome.unavailable,
    );
    expect(updater.downloads, 0);
  });

  test('patches download once and wait for a cold restart', () async {
    final updater = FakeUpdater()..status = UpdateStatus.outdated;
    final service = ShorebirdPatchService(updater: updater);
    expect(await service.checkAndDownload(), PatchUpdateOutcome.downloaded);
    updater.status = UpdateStatus.restartRequired;
    expect(await service.checkAndDownload(), PatchUpdateOutcome.restartPending);
    expect(updater.downloads, 1);
    updater.status = UpdateStatus.upToDate;
    expect(await service.checkAndDownload(), PatchUpdateOutcome.current);
  });

  test('failed checks and downloads recover on the next attempt', () async {
    final updater = FakeUpdater()..failCheck = true;
    final service = ShorebirdPatchService(updater: updater);
    expect(await service.checkAndDownload(), PatchUpdateOutcome.failed);
    updater.failCheck = false;
    updater.status = UpdateStatus.outdated;
    updater.failDownload = true;
    expect(await service.checkAndDownload(), PatchUpdateOutcome.failed);
    updater.failDownload = false;
    expect(await service.checkAndDownload(), PatchUpdateOutcome.downloaded);
  });

  test(
    'concurrent lifecycle checks cannot download duplicate patches',
    () async {
      final updater = FakeUpdater()..pending = Completer<UpdateStatus>();
      final service = ShorebirdPatchService(updater: updater);
      final first = service.checkAndDownload();
      expect(await service.checkAndDownload(), PatchUpdateOutcome.busy);
      updater.pending!.complete(UpdateStatus.outdated);
      expect(await first, PatchUpdateOutcome.downloaded);
      expect(updater.downloads, 1);
    },
  );
}
