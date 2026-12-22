import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/wain_tokens.dart';
import '../../../core/widgets/wain_surface.dart';
import '../../../data/remote/cloud_sync_remote.dart';
import '../../account/presentation/account_controller.dart';
import 'sync_controller.dart';

/// Settings card managing Offline-Only mode vs. Supabase multi-device Cloud Sync.
class CloudSyncCard extends ConsumerWidget {
  const CloudSyncCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.wainColors;
    final syncState = ref.watch(syncControllerProvider);
    final profile = ref
        .watch(accountControllerProvider)
        .value
        ?.account
        ?.profile;
    final isLinked = syncState.isCloudLinked;

    return WainCard(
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
                      'Cloud Sync (Supabase)',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: WainSpacing.xxs),
                    Text(
                      isLinked
                          ? 'Auto-sync active for ${profile?.email ?? 'cloud account'} (on changes, resume, and close).'
                          : 'Running in Offline-Only mode. Sign in anytime to auto-sync across devices.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: WainSpacing.md),
              WainBadge(
                label: syncState.badgeLabel,
                color: syncState.lastError != null
                    ? colors.danger
                    : (isLinked ? colors.success : colors.textSecondary),
              ),
            ],
          ),
          if (syncState.lastSyncedAtUtcMs != null) ...[
            const SizedBox(height: WainSpacing.xs),
            Text(
              'Last synced: ${DateTime.fromMillisecondsSinceEpoch(syncState.lastSyncedAtUtcMs!, isUtc: true).toLocal()}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (syncState.lastError != null) ...[
            const SizedBox(height: WainSpacing.xs),
            Text(
              syncState.lastError!,
              style: TextStyle(color: colors.danger, fontSize: 12),
            ),
          ],
          if (!syncState.isConfigured && !isLinked) ...[
            const SizedBox(height: WainSpacing.xs),
            Text(
              'Tip: pass SUPABASE_URL and SUPABASE_ANON_KEY via --dart-define to enable live sync.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: WainSpacing.md),
          Wrap(
            spacing: WainSpacing.sm,
            runSpacing: WainSpacing.xs,
            children: [
              if (!isLinked)
                FilledButton.tonalIcon(
                  key: const Key('connect_cloud_sync_button'),
                  onPressed:
                      (!syncState.isConfigured ||
                          syncState.isSyncing ||
                          profile == null)
                      ? null
                      : () => showDialog<void>(
                          context: context,
                          builder: (_) => const _CloudAuthDialog(),
                        ),
                  icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                  label: const Text('Connect Cloud Sync'),
                )
              else ...[
                FilledButton.tonalIcon(
                  key: const Key('sync_now_button'),
                  onPressed: syncState.isSyncing
                      ? null
                      : () =>
                            ref.read(syncControllerProvider.notifier).syncNow(),
                  icon: const Icon(Icons.sync, size: 18),
                  label: Text(syncState.isSyncing ? 'Syncing...' : 'Sync Now'),
                ),
                OutlinedButton(
                  key: const Key('disconnect_cloud_sync_button'),
                  onPressed: syncState.isSyncing
                      ? null
                      : () => ref
                            .read(syncControllerProvider.notifier)
                            .switchToOfflineOnly(),
                  child: const Text('Use Offline-Only'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _CloudAuthDialog extends ConsumerStatefulWidget {
  const _CloudAuthDialog();

  @override
  ConsumerState<_CloudAuthDialog> createState() => _CloudAuthDialogState();
}

class _CloudAuthDialogState extends ConsumerState<_CloudAuthDialog> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isSignUp = false;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final existingEmail = ref
        .read(accountControllerProvider)
        .value
        ?.account
        ?.profile
        .email;
    if (existingEmail != null) {
      _emailController.text = existingEmail;
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isSignUp ? 'Create Cloud Account' : 'Sign In to Supabase'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Your existing offline tasks, planner blocks, habits, and focus sessions will be linked safely.',
            ),
            const SizedBox(height: WainSpacing.sm),
            TextField(
              key: const Key('cloud_email_field'),
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            const SizedBox(height: WainSpacing.sm),
            TextField(
              key: const Key('cloud_password_field'),
              controller: _passwordController,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password'),
            ),
            const SizedBox(height: WainSpacing.xs),
            TextButton(
              onPressed: _submitting
                  ? null
                  : () => setState(() {
                      _isSignUp = !_isSignUp;
                      _error = null;
                    }),
              child: Text(
                _isSignUp
                    ? 'Already have a cloud account? Sign in'
                    : 'New to Wain Cloud? Create account',
              ),
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(
                  color: context.wainColors.danger,
                  fontSize: 12,
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('cloud_submit_button'),
          onPressed: _submitting
              ? null
              : () async {
                  if (_emailController.text.trim().isEmpty ||
                      _passwordController.text.length < 6) {
                    setState(
                      () =>
                          _error = 'Enter a valid email and 6+ char password.',
                    );
                    return;
                  }
                  setState(() {
                    _submitting = true;
                    _error = null;
                  });
                  try {
                    await ref
                        .read(syncControllerProvider.notifier)
                        .connectWithEmail(
                          email: _emailController.text,
                          password: _passwordController.text,
                          isSignUp: _isSignUp,
                        );
                    if (context.mounted) Navigator.of(context).pop();
                  } on CloudSyncException catch (e) {
                    if (mounted) {
                      setState(() {
                        _submitting = false;
                        _error = e.message;
                      });
                    }
                  } catch (e) {
                    if (mounted) {
                      setState(() {
                        _submitting = false;
                        _error = '$e';
                      });
                    }
                  }
                },
          child: _submitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(_isSignUp ? 'Create & Sync' : 'Sign In & Sync'),
        ),
      ],
    );
  }
}
