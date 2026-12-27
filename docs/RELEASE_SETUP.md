# Supabase and Shorebird release setup

The local, ignored `.env.json` already connects Wain to Supabase. The owner confirmed on 2026-12-27 that Wain is not registered in Shorebird yet. Integration code is present; publishing requires the one-time account setup below.

## Register Wain

1. Create your account at https://console.shorebird.dev/ and install the CLI using the [official instructions](https://docs.shorebird.dev/getting-started/).
2. In this project, run `shorebird login`, then `shorebird init`. Let init replace the existing deliberately unset `app_id` when prompted. Keep `auto_update: false`: Wain's service checks at startup/resume without blocking the workspace.
3. Commit the generated real app ID in `shorebird.yaml`. App IDs are public. Keep tokens out of source control.
4. Create a CI token through Shorebird's console/CLI, following the current [GitHub integration guide](https://docs.shorebird.dev/code-push/ci/github/). These workflows use `SHOREBIRD_TOKEN` authentication.

## GitHub settings

Open **Wain → Settings → Secrets and variables → Actions**.

| Kind | Name | Value |
|---|---|---|
| Variable | `SHOREBIRD_APP_ID` | Real app ID from `shorebird init` |
| Variable | `SHOREBIRD_AUTO_PATCH` | `true`, after the first baseline is installed and tested |
| Secret | `SHOREBIRD_TOKEN` | Shorebird CI token |
| Secret | `SUPABASE_URL` | Project URL matching `.env.json` |
| Secret | `SUPABASE_ANON_KEY` | Public publishable/anon key; never a service-role or `sb_secret_` key |
| Secret | `ANDROID_KEYSTORE_BASE64` | Base64 of your persistent Android signing keystore |
| Secret | `ANDROID_STORE_PASSWORD` | Keystore password |
| Secret | `ANDROID_KEY_ALIAS` | Signing key alias |
| Secret | `ANDROID_KEY_PASSWORD` | Signing key password |

Use the same signing key for every release/patch and back it up securely. If Wain is already distributed, reuse its signing key: Android rejects an update signed with a different key. CI requires the persistent keystore; ordinary local Flutter builds retain debug signing for testing.

Build preparation writes `.env.json`, `android/key.properties` and a runner-local keystore without printing credentials. The Supabase public key is intentionally embedded in the app; row-level security controls data access.

## First patchable Android APK

Merge the reviewed `codex/backend-release-readiness` changes into `main` before activating this release/patch setup.

For an ordinary functional test before registration, **CI → build-android** produces the `wain-android-test` artifact after a successful run. It uses debug signing and includes Supabase only if the repository's Supabase secrets are configured. It is separate from the signed, patchable release described below.

1. Run the checks in [DEVELOPMENT_STATUS.md](DEVELOPMENT_STATUS.md).
2. Choose an unused `major.minor.patch+build` version in `pubspec.yaml`; Shorebird permits each version only once per platform.
3. Commit/push the changes and a tag matching the version, e.g. `v1.0.0` for `1.0.0+1`. Increment the version if that tag/release already exists.
4. **Release APK** checks out the tagged code, validates configuration and signing, runs formatting/analysis/tests, builds with Shorebird's Flutter 3.38.5, and attaches the actual APK to the GitHub release.
5. Install that exact APK on your device. An older ordinary `flutter build apk` installation cannot receive Shorebird patches. Export a JSON backup before switching installations/signing keys.

The manual **Release APK** action takes an existing tag and checks it out. It does not create/move tags. If publishing fails after Shorebird registers the baseline, retrieve its artifact rather than attempting to register the same version again.

## Automatic Dart patches

1. Set `SHOREBIRD_AUTO_PATCH=true` after testing the first baseline.
2. Keep `pubspec.yaml` at the exact installed version when preparing patches.
3. Push/merge Dart changes into `main`. After **CI** succeeds for that push, **Shorebird Patch** checks out that exact commit, verifies it and publishes to the stable track for that exact version, including the build number. It never guesses `latest`.
4. Open/resume Wain online, allow its background download to complete, then fully close and reopen it. Navigation/hot reload does not activate a patch. The app never forces a restart during your work.

Manual patching: **Actions → Shorebird Patch → Run workflow**, supplying an exact release version such as `1.0.0+1` on a ref whose pubspec matches it.

Native changes, native plugin changes, Flutter upgrades and new base versions require a new full release and installation. Do not bypass Shorebird's native-diff checks. The workflows cover Android. iOS requires a Mac, Apple signing and its own validated pipeline; web uses normal hosting/deployment.

## Full-version update metadata

Supabase `app_releases` powers the existing optional/mandatory download banner, separately from Dart patches. After distributing a new full APK, update the Android row's `latest_version`, release notes and download URL through Supabase. Raise `min_supported_version` only when older installs truly must stop being used. Do not embed a service-role key in the app for this administrative write.

## Supabase acceptance

Apply both existing migrations in order for a new project. The configured backend already serves all 13 expected tables.

```powershell
python tool/verify_backend.py
flutter run --dart-define-from-file=.env.json
```

Email confirmation is enabled: confirm the signup email, then sign in. The health script verifies reachability and no anonymous private rows at the time of the check. Test with two confirmed identities to establish authenticated account isolation and real cross-device behavior. Use test workspaces you control.

The verified local web output can be served for acceptance testing with `python -m http.server 8080 --bind 127.0.0.1 --directory build/web`, then opened at http://127.0.0.1:8080. Use a local HTTP server rather than opening `index.html` directly so SQLite workers and assets load correctly.
