# Wain development status

Assessment date: 2026-12-27. Scope: application behavior, persistence, Supabase and release/update infrastructure. UI/UX redesign is outside this work.

## Current phase

**M9 implementation is present; M10 release readiness and real-device acceptance are in progress.** This is a functional application with a substantial automated suite, rather than a screen prototype. It should not yet be called production-complete or fully self-updating.

| Area | Evidence and status |
|---|---|
| M1 foundation | Flutter/Riverpod/router and Drift database implemented; database and widget coverage exists |
| M2 local account | Onboarding, preferences, local PIN and JSON backup/restore implemented and tested |
| M3 tasks/projects/goals | Repository CRUD, subtasks, filtering and widget flows covered |
| M4 planner | Scheduling, overlap layout, rescheduling and linked task completion covered |
| M5 habits | Check-ins, frequencies, pauses, streaks and deletion covered |
| M6 focus | Timestamp-based sessions, pause/resume, completion and linked planner activity covered |
| M7 analytics | Calculation reconciliation plus Today/Analytics widget flows covered |
| M8 reminders | Quiet-hours and scheduling logic covered; native delivery still needs a physical-device test |
| M9 Supabase | Auth/sync implementation and in-memory multi-device tests exist; live endpoint smoke checks pass; real authenticated two-device acceptance remains |
| M10 releases | Shorebird runtime and Android release/patch workflows implemented; account registration, signing configuration and first actual Shorebird baseline remain |

The baseline before changes passed **38 Flutter tests** and `flutter analyze` reported no issues.

## Verification results for this change

| Check | Observed result |
|---|---|
| Dart formatting | 74 files checked, zero changes required |
| Static analysis (`dart analyze`) | No issues found |
| Full Flutter suite after the final lifecycle fix | **47 tests passed** |
| Python release configuration suite | **3 tests passed** |
| Live backend verification | Auth settings, all 12 private-table anonymous reads and public release metadata passed |
| Workflow configuration | All three workflows and the composite action parsed successfully; pubspec and Shorebird YAML parsed |
| Web production build with local Supabase configuration | **Passed**, including the Wasm dry run; output is `build/web` |
| Clean-runner GitHub CI | **Passed** for the application commit `341e990`: [run 52110979990](https://github.com/Nikhil2005-droid/Wain/actions/runs/52110979990) |
| Local Android release APK | Attempted, stalled in Gradle/JAR class loading and stopped; no fresh APK verified |
| Signed iOS and actual Shorebird delivery | Not verified; account/platform prerequisites remain |

The native build stall is a verification blocker, not evidence of a successful APK build. Old APKs in `build/` are not artifacts from this change. GitHub's actual release/patch runs and repository secret configuration have not been verified.

CI also builds an ordinary Android test APK on a clean Ubuntu runner and uploads `wain-android-test`. It includes Supabase only when the repository's Supabase secrets are configured; fork checks compile offline. This test artifact is debug-signed and cannot receive Shorebird patches. A successful remote run must be observed before treating it as a verified APK.

The Supabase-configured web build is served on http://127.0.0.1:8080 during this work session. The index, application JavaScript, SQLite WASM and Drift worker all returned HTTP 200 with appropriate content types. This is an HTTP/assets smoke test, not an automated browser execution test. To restart it later, use the server command in [RELEASE_SETUP.md](RELEASE_SETUP.md).

## Changes made in this readiness pass

- Keep PIN protection device-local: never publish an enabled PIN flag that could lock a second device without its secure-store digest. Preserve the current device's PIN when pulling profile updates.
- Keep a locked session locked during background account refresh.
- Replay the timestamp cursor boundary to pick up records committed later within the same millisecond.
- Reject synchronization when the authenticated cloud identity does not match the workspace.
- Activate synchronization at startup, pull even without local changes and retry/poll every minute while the app process is running. This is not an operating-system background service.
- Reload local ownership after an interrupted first link so the migrated workspace stays accessible.
- Register Android scheduled-notification/reboot receivers and permission declarations; configure the iOS foreground notification delegate.
- Add Shorebird's runtime package, asynchronous startup/resume patch downloads and regression coverage. Patches apply only on a subsequent cold launch.
- Replace the ordinary GitHub APK build with a Shorebird baseline build. Add automatic stable-track patches after successful main-branch push CI, using the exact tested commit and exact base version.
- Add persistent Android signing support and fail CI publishing when required configuration is missing. Local test builds retain debug signing.
- Add read-only backend verification and release configuration tests; extend CI with a web build and release-tool tests.

## Live Supabase evidence

Using the existing local configuration, the auth settings endpoint and all 13 expected tables returned HTTP 200. Email/password auth is enabled, with email confirmation required. All 12 user-owned table requests returned an empty response for an anonymous caller; release metadata was publicly readable as intended. Credentials and records were not printed.

This verifies reachability/schema exposure and the anonymous-read observation. Empty reads alone cannot establish that RLS is correctly configured on populated data. No user signup, production data writes, schema changes or admin operations were performed. Real login, authenticated writes and isolation between two confirmed accounts still need acceptance testing.

The sync conflict policy uses client UTC timestamps. Same-millisecond cursor replays are covered, but arbitrary device clock skew and simultaneous writes between pull and push are not a proven transactional merge. Include these cases in multi-device testing before production release; database-side conflict enforcement and owner consistency of linked records need the deployed-schema audit. No server-side synchronization guarantee is claimed from the in-memory suite.

## Remaining release dependencies

1. The owner confirmed Wain is **not registered in Shorebird**. The committed `shorebird.yaml` deliberately has an unset app ID; ordinary Flutter testing works, but it is not a registered or patchable Shorebird release.
2. Register Wain and configure its real app ID, CI token, Supabase settings and persistent Android signing secrets using [RELEASE_SETUP.md](RELEASE_SETUP.md).
3. Publish/install the initial Shorebird APK, then enable `SHOREBIRD_AUTO_PATCH=true`. Existing ordinary APKs require a one-time installation of that baseline.
4. Test real Supabase sign-in, cross-device synchronization, account isolation, notifications and actual patch installation on devices you control.
5. iOS compilation/signing/notification delivery require macOS/Xcode and an Apple signing identity. No Windows runner project is present despite Windows appearing in some documentation; Windows is not verified or packaged here. Web reminder behavior does not establish native background notification support.
6. The Android application still uses its existing `com.example.wain` test identifier. Choose final Android/iOS store identifiers before store publication; changing an installed app's identity is a full-release decision, not an OTA patch.

Native/plugin changes and new base versions require a full release. Dart patches do not automatically install new native binaries. The existing Supabase full-version banner still requires updating `app_releases` when a new full app is distributed.

## Test the product against your intended use

Run with the existing Supabase configuration:

```powershell
flutter run --dart-define-from-file=.env.json
```

| Scenario | Acceptance result |
|---|---|
| Offline day | Create a project/goal, parent task/subtask, schedule, habit and focus session with networking disabled. Restart: all records remain |
| Daily execution | Finish a linked planner block: the task completes. Check a habit and finish focus: Today/Analytics reconcile with those records |
| Focus interruption | Start/pause/resume, background/reopen, then finish. Elapsed time and completed totals remain correct |
| Backup recovery | Export JSON before testing; restore into a separate browser profile/test workspace and compare records |
| Local privacy | Enable a PIN and relaunch: wrong PIN fails; background cloud refresh leaves the gate locked |
| Real cloud | Confirm the signup email, sign in, link the workspace and wait for no pending changes. Sign into the same account on a second device/browser profile: matching data arrives, with no inherited unusable PIN |
| Offline sync recovery | Edit on device A offline, edit a different record on B, reconnect A and wait for sync: both devices converge. Test deletion and conflicting edits too |
| Account isolation | Use a second confirmed test identity in a separate workspace; it must not read/write the first identity's data |
| Native reminders | Allow notifications, schedule a reminder, background/reboot the Android device and verify delivery and quiet-hours behavior. Inexact scheduling permits OS delivery delay |
| Shorebird | Install the first Shorebird APK, publish a tested Dart patch without changing its base version, open online to download, fully close/reopen and verify the patch and existing data |

These scenarios determine whether Wain supports the intended planning → action → consistency → progress loop. Automated checks cannot decide whether the workflow matches your personal motivation; capture mismatches in behavior separately from future visual redesign.

## Repeatable checks

```powershell
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
python -m unittest discover -s tool/tests -p "test_*.py"
python tool/verify_backend.py
flutter build apk --release --dart-define-from-file=.env.json
flutter build web --release --dart-define-from-file=.env.json
```

Run platform builds in sequence in the same checkout. A normal local APK is a functional test artifact; it does not prove Shorebird delivery.
