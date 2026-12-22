import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/theme_controller.dart';
import '../../../app/theme/wain_tokens.dart';
import '../../../core/services/workspace_backup_service.dart';
import '../../../core/widgets/wain_surface.dart';
import '../../../data/local/database_provider.dart';
import '../../account/data/pin_service.dart';
import '../../account/presentation/account_controller.dart';
import '../../sync/presentation/cloud_sync_card.dart';
import '../../updates/data/app_update_repository.dart';
import '../../updates/presentation/update_controller.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.wainColors;
    final themeMode = ref.watch(themeModeProvider);
    final dbHealth = ref.watch(databaseHealthProvider);
    final session = ref.watch(accountControllerProvider).value;
    final account = session?.account;
    final profile = account?.profile;
    final prefs = account?.preferences;

    return Scaffold(
      appBar: AppBar(title: const Text('Account & Settings')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(WainSpacing.xl),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const WainPageHeader(
                  title: 'Account & Settings',
                  subtitle:
                      'Manage your local profile, routine defaults, PIN lock, and JSON backups.',
                ),
                const SizedBox(height: WainSpacing.lg),
                WainCard(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    profile?.displayName ?? 'Local Account',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: WainSpacing.xs),
                                WainBadge(
                                  label: profile?.accountMode == 'cloudLinked'
                                      ? 'Cloud Linked'
                                      : 'Offline-Only',
                                  color: colors.accent,
                                ),
                              ],
                            ),
                            const SizedBox(height: WainSpacing.xxs),
                            Text(
                              profile?.email ??
                                  'No email set · Sign in below anytime to sync across devices',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: WainSpacing.md),
                      OutlinedButton(
                        key: const Key('edit_profile_button'),
                        onPressed: profile == null
                            ? null
                            : () => _showEditProfileDialog(
                                context,
                                ref,
                                profile.displayName,
                                profile.email,
                              ),
                        child: const Text('Edit'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: WainSpacing.md),
                WainCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Appearance & Routine',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: WainSpacing.md),
                      Text(
                        'Theme',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: WainSpacing.xs),
                      SegmentedButton<ThemeMode>(
                        segments: const [
                          ButtonSegment(
                            value: ThemeMode.system,
                            icon: Icon(
                              Icons.brightness_auto_outlined,
                              size: 16,
                            ),
                            label: Text('System'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.light,
                            icon: Icon(Icons.light_mode_outlined, size: 16),
                            label: Text('Light'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.dark,
                            icon: Icon(Icons.dark_mode_outlined, size: 16),
                            label: Text('Dark'),
                          ),
                        ],
                        selected: {themeMode},
                        onSelectionChanged: (selection) {
                          _savePreference(
                            context,
                            ref,
                            themeMode: selection.first,
                          );
                        },
                      ),
                      const SizedBox(height: WainSpacing.md),
                      Text(
                        'Clock format',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: WainSpacing.xs),
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(value: false, label: Text('12-hour')),
                          ButtonSegment(value: true, label: Text('24-hour')),
                        ],
                        selected: {prefs?.use24hClock ?? false},
                        onSelectionChanged: (selection) {
                          _savePreference(
                            context,
                            ref,
                            use24hClock: selection.first,
                          );
                        },
                      ),
                      const SizedBox(height: WainSpacing.md),
                      Text(
                        'Week starts on',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: WainSpacing.xs),
                      SegmentedButton<int>(
                        segments: const [
                          ButtonSegment(
                            value: DateTime.monday,
                            label: Text('Mon'),
                          ),
                          ButtonSegment(
                            value: DateTime.sunday,
                            label: Text('Sun'),
                          ),
                          ButtonSegment(
                            value: DateTime.saturday,
                            label: Text('Sat'),
                          ),
                        ],
                        selected: {prefs?.weekStartDay ?? DateTime.monday},
                        onSelectionChanged: (selection) {
                          _savePreference(
                            context,
                            ref,
                            weekStartDay: selection.first,
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: WainSpacing.md),
                WainCard(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Local PIN Lock',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: WainSpacing.xxs),
                            Text(
                              (profile?.pinEnabled ?? false)
                                  ? '4-digit local PIN protection is enabled.'
                                  : 'Require a 4-digit PIN when opening Wain.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: WainSpacing.md),
                      if (profile?.pinEnabled ?? false) ...[
                        TextButton(
                          onPressed: () => _showSetPinDialog(context, ref),
                          child: const Text('Change'),
                        ),
                        const SizedBox(width: WainSpacing.xs),
                        OutlinedButton(
                          key: const Key('disable_pin_button'),
                          onPressed: () async {
                            await ref
                                .read(accountControllerProvider.notifier)
                                .disablePin();
                          },
                          child: const Text('Disable'),
                        ),
                      ] else
                        OutlinedButton(
                          key: const Key('enable_pin_button'),
                          onPressed: profile == null
                              ? null
                              : () => _showSetPinDialog(context, ref),
                          child: const Text('Set PIN'),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: WainSpacing.md),
                WainCard(
                  onTap: () => context.push('/reminders'),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Reminders & Quiet Hours',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: WainSpacing.xxs),
                            Text(
                              'Configure task/habit reminders and notification quiet hours.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                ),
                const SizedBox(height: WainSpacing.md),
                const CloudSyncCard(),
                const SizedBox(height: WainSpacing.md),
                WainCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Local Workspace & JSON Backup',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                const SizedBox(height: WainSpacing.xxs),
                                Text(
                                  'Offline-first Drift/SQLite storage with portable JSON export and restore.',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: WainSpacing.md),
                          dbHealth.when(
                            data: (ok) => WainBadge(
                              label: ok ? 'SQLite Ready' : 'Unavailable',
                              color: ok ? colors.success : colors.danger,
                              icon: ok
                                  ? Icons.check_circle_outline
                                  : Icons.error_outline,
                            ),
                            loading: () =>
                                const WainBadge(label: 'Checking...'),
                            error: (_, _) => WainBadge(
                              label: 'DB Error',
                              color: colors.danger,
                              icon: Icons.error_outline,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: WainSpacing.md),
                      Wrap(
                        spacing: WainSpacing.sm,
                        runSpacing: WainSpacing.xs,
                        children: [
                          OutlinedButton.icon(
                            key: const Key('export_json_button'),
                            onPressed: profile == null
                                ? null
                                : () => _showExportDialog(context, ref),
                            icon: const Icon(Icons.upload_outlined, size: 18),
                            label: const Text('Export JSON'),
                          ),
                          OutlinedButton.icon(
                            key: const Key('import_json_button'),
                            onPressed: () => _showImportDialog(context, ref),
                            icon: const Icon(Icons.download_outlined, size: 18),
                            label: const Text('Import JSON'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: WainSpacing.md),
                _AboutUpdatesCard(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _savePreference(
    BuildContext context,
    WidgetRef ref, {
    ThemeMode? themeMode,
    bool? use24hClock,
    int? weekStartDay,
  }) async {
    try {
      await ref
          .read(accountControllerProvider.notifier)
          .updatePreferences(
            themeMode: themeMode,
            use24hClock: use24hClock,
            weekStartDay: weekStartDay,
          );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not save setting: $e')));
      }
    }
  }

  Future<void> _showEditProfileDialog(
    BuildContext context,
    WidgetRef ref,
    String initialName,
    String? initialEmail,
  ) {
    return showDialog<void>(
      context: context,
      builder: (_) => _EditProfileDialog(
        initialName: initialName,
        initialEmail: initialEmail,
      ),
    );
  }

  Future<void> _showSetPinDialog(BuildContext context, WidgetRef ref) {
    return showDialog<void>(
      context: context,
      builder: (_) => const _SetPinDialog(),
    );
  }

  Future<void> _showExportDialog(BuildContext context, WidgetRef ref) async {
    final json = await ref
        .read(accountControllerProvider.notifier)
        .exportBackup();
    if (!context.mounted) return;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Workspace JSON Backup'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: SelectableText(
              json,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: json));
              if (dialogContext.mounted) {
                Navigator.of(dialogContext).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Backup JSON copied.')),
                );
              }
            },
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Copy JSON'),
          ),
        ],
      ),
    );
  }

  Future<void> _showImportDialog(BuildContext context, WidgetRef ref) {
    return showDialog<void>(
      context: context,
      builder: (_) => const _ImportBackupDialog(),
    );
  }
}

class _AboutUpdatesCard extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final versionAsync = ref.watch(appVersionProvider);
    final updateAsync = ref.watch(appUpdateResultProvider);
    final version = versionAsync.value ?? '1.0.0';
    final update = updateAsync.value;
    final hasUpdate = update?.hasUpdate ?? false;

    return WainCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Wain v$version',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: WainSpacing.xxs),
                Text(
                  hasUpdate
                      ? 'Version ${update!.release.latestVersion} is available.'
                      : 'Up to date (checked via Supabase releases).',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: WainSpacing.sm),
          if (hasUpdate)
            FilledButton.tonalIcon(
              onPressed: () =>
                  launchUpdateDownloadUrl(update!.release.downloadUrl),
              icon: const Icon(Icons.download_outlined, size: 16),
              label: const Text('Update'),
            )
          else
            OutlinedButton(
              onPressed: () async {
                ref.invalidate(appUpdateResultProvider);
                final latest = await ref.read(appUpdateResultProvider.future);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      latest != null && latest.hasUpdate
                          ? 'Update v${latest.release.latestVersion} available!'
                          : 'You are on the latest version (v$version).',
                    ),
                  ),
                );
              },
              child: const Text('Check Updates'),
            ),
        ],
      ),
    );
  }
}

class _EditProfileDialog extends ConsumerStatefulWidget {
  const _EditProfileDialog({required this.initialName, this.initialEmail});

  final String initialName;
  final String? initialEmail;

  @override
  ConsumerState<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends ConsumerState<_EditProfileDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _emailController = TextEditingController(text: widget.initialEmail ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit Local Profile'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(labelText: 'Display name'),
            ),
            const SizedBox(height: WainSpacing.sm),
            TextField(
              controller: _emailController,
              decoration: const InputDecoration(labelText: 'Email (optional)'),
            ),
            if (_error != null) ...[
              const SizedBox(height: WainSpacing.xs),
              Text(
                _error!,
                style: TextStyle(
                  color: context.wainColors.danger,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () async {
            if (_nameController.text.trim().isEmpty) {
              setState(() => _error = 'Display name is required.');
              return;
            }
            await ref
                .read(accountControllerProvider.notifier)
                .updateProfile(
                  displayName: _nameController.text,
                  email: _emailController.text,
                );
            if (context.mounted) Navigator.of(context).pop();
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _SetPinDialog extends ConsumerStatefulWidget {
  const _SetPinDialog();

  @override
  ConsumerState<_SetPinDialog> createState() => _SetPinDialogState();
}

class _SetPinDialogState extends ConsumerState<_SetPinDialog> {
  final _pinController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Set 4-Digit PIN'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _pinController,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 4,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: '4-digit PIN',
                counterText: '',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: WainSpacing.xs),
              Text(
                _error!,
                style: TextStyle(
                  color: context.wainColors.danger,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () async {
            if (!PinService.isValidPinFormat(_pinController.text)) {
              setState(() => _error = 'PIN must be exactly 4 digits.');
              return;
            }
            await ref
                .read(accountControllerProvider.notifier)
                .enablePin(_pinController.text);
            if (context.mounted) Navigator.of(context).pop();
          },
          child: const Text('Save PIN'),
        ),
      ],
    );
  }
}

class _ImportBackupDialog extends ConsumerStatefulWidget {
  const _ImportBackupDialog();

  @override
  ConsumerState<_ImportBackupDialog> createState() =>
      _ImportBackupDialogState();
}

class _ImportBackupDialogState extends ConsumerState<_ImportBackupDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Import Workspace Backup'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Restoring a JSON backup replaces all current local workspace data (tasks, planner, habits, focus sessions, reminders, profile, and preferences).',
            ),
            const SizedBox(height: WainSpacing.sm),
            TextField(
              key: const Key('import_json_field'),
              controller: _controller,
              maxLines: 7,
              decoration: const InputDecoration(
                hintText: '{"app": "wain", ...}',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: WainSpacing.xs),
              Text(
                _error!,
                style: TextStyle(
                  color: context.wainColors.danger,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('confirm_import_button'),
          onPressed: () async {
            try {
              await ref
                  .read(accountControllerProvider.notifier)
                  .importBackup(_controller.text);
              if (context.mounted) {
                final messenger = ScaffoldMessenger.of(context);
                Navigator.of(context).pop();
                messenger.showSnackBar(
                  const SnackBar(content: Text('Backup restored.')),
                );
              }
            } on BackupFormatException catch (e) {
              setState(() => _error = e.message);
            } catch (e) {
              setState(() => _error = '$e');
            }
          },
          child: const Text('Restore'),
        ),
      ],
    );
  }
}
