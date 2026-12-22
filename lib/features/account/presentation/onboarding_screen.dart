import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/wain_tokens.dart';
import '../../../core/services/workspace_backup_service.dart';
import '../../../core/widgets/wain_surface.dart';
import '../../../data/remote/cloud_sync_remote.dart';
import '../../notifications/presentation/reminders_controller.dart';
import '../../sync/presentation/sync_controller.dart';
import '../data/pin_service.dart';
import 'account_controller.dart';

enum _DailyCheckInChoice { off, morning, evening, both }

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _pinController = TextEditingController();

  int _step = 0;
  bool _useCloudSync = false;
  bool _isCloudSignUp = true;
  bool _enablePin = false;
  ThemeMode _themeMode = ThemeMode.system;
  bool _use24hClock = false;
  int _weekStartDay = DateTime.monday;
  _DailyCheckInChoice _checkInChoice = _DailyCheckInChoice.morning;
  bool _submitting = false;
  String? _errorText;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  void _goToStepTwo() {
    final isCloudConfigured = ref.read(cloudSyncRemoteProvider).isConfigured;
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();

    if (!_useCloudSync || _isCloudSignUp) {
      if (name.isEmpty) {
        setState(() => _errorText = 'Please enter your name to continue.');
        return;
      }
    }

    if (_useCloudSync) {
      if (!isCloudConfigured) {
        setState(
          () => _errorText =
              'Cloud sync is not configured in this build. Continue offline and connect later from Settings.',
        );
        return;
      }
      if (email.isEmpty || !email.contains('@')) {
        setState(() => _errorText = 'Please enter a valid email address.');
        return;
      }
      if (_passwordController.text.length < 6) {
        setState(() => _errorText = 'Password must be at least 6 characters.');
        return;
      }
    } else if (_enablePin &&
        !PinService.isValidPinFormat(_pinController.text)) {
      setState(() => _errorText = 'PIN must be exactly 4 digits.');
      return;
    }

    setState(() {
      _errorText = null;
      _step = 1;
    });
  }

  Future<void> _scheduleDailyCheckIns({
    required String userId,
    required String accountMode,
  }) async {
    if (_checkInChoice == _DailyCheckInChoice.off) return;
    final repo = ref.read(remindersRepositoryProvider);
    final now = DateTime.now();

    Future<void> addDaily({
      required String title,
      required String targetType,
      required int hour,
      required int minute,
    }) async {
      var fire = DateTime(now.year, now.month, now.day, hour, minute);
      if (!fire.isAfter(now)) {
        fire = DateTime(now.year, now.month, now.day + 1, hour, minute);
      }
      await repo.createReminder(
        userId: userId,
        accountMode: accountMode,
        title: title,
        targetType: targetType,
        remindAtLocal: fire,
        repeatRule: 'daily',
      );
    }

    try {
      if (_checkInChoice == _DailyCheckInChoice.morning ||
          _checkInChoice == _DailyCheckInChoice.both) {
        await addDaily(
          title: 'Plan your day in Wain',
          targetType: 'dailyPlan',
          hour: 8,
          minute: 30,
        );
      }
      if (_checkInChoice == _DailyCheckInChoice.evening ||
          _checkInChoice == _DailyCheckInChoice.both) {
        await addDaily(
          title: 'Evening check-in: log habits & wrap up',
          targetType: 'dailyReview',
          hour: 21,
          minute: 0,
        );
      }
    } catch (_) {
      // Never block onboarding if OS notification channel is unavailable.
    }
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _errorText = null;
    });

    try {
      if (_useCloudSync) {
        await ref
            .read(syncControllerProvider.notifier)
            .signInAndInitializeFromOnboarding(
              email: _emailController.text.trim(),
              password: _passwordController.text,
              isSignUp: _isCloudSignUp,
              displayName: _nameController.text,
              themeMode: _themeMode,
              use24hClock: _use24hClock,
              weekStartDay: _weekStartDay,
            );
      } else {
        await ref
            .read(accountControllerProvider.notifier)
            .completeOnboarding(
              displayName: _nameController.text,
              email: _emailController.text,
              themeMode: _themeMode,
              use24hClock: _use24hClock,
              weekStartDay: _weekStartDay,
              pin: _enablePin ? _pinController.text : null,
            );
      }

      final account = ref.read(accountControllerProvider).value?.account;
      if (account != null) {
        await _scheduleDailyCheckIns(
          userId: account.profile.id,
          accountMode: account.profile.accountMode,
        );
      }
    } on CloudSyncException catch (e) {
      if (mounted) {
        setState(() => _errorText = e.message);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorText = 'Could not create workspace: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<void> _openRestoreDialog() {
    return showDialog<void>(
      context: context,
      builder: (_) => const _OnboardingRestoreDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.wainColors;
    final isCloudConfigured = ref.watch(cloudSyncRemoteProvider).isConfigured;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(WainSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: colors.accent,
                          borderRadius: BorderRadius.circular(WainRadii.sm),
                        ),
                        alignment: Alignment.center,
                        child: const Text(
                          'W',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: WainSpacing.xs),
                      Expanded(
                        child: Text(
                          'Welcome to Wain',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                      const SizedBox(width: WainSpacing.xs),
                      WainBadge(label: 'Step ${_step + 1} of 2'),
                    ],
                  ),
                  const SizedBox(height: WainSpacing.xs),
                  Text(
                    'Sign in to auto-sync across devices, or stay completely offline and link your account anytime from Settings.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: WainSpacing.lg),
                  WainCard(
                    child: _step == 0
                        ? _buildStepOne(context, colors, isCloudConfigured)
                        : _buildStepTwo(context, colors),
                  ),
                  if (_errorText != null) ...[
                    const SizedBox(height: WainSpacing.sm),
                    Text(
                      _errorText!,
                      style: TextStyle(color: colors.danger, fontSize: 13),
                    ),
                  ],
                  const SizedBox(height: WainSpacing.md),
                  TextButton(
                    onPressed: _submitting ? null : _openRestoreDialog,
                    child: const Text('Restore from JSON backup'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStepOne(
    BuildContext context,
    WainColors colors,
    bool isCloudConfigured,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Your account & sync choice',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: WainSpacing.sm),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(
              value: false,
              icon: Icon(Icons.offline_pin_outlined, size: 16),
              label: Text('Offline'),
            ),
            ButtonSegment(
              value: true,
              icon: Icon(Icons.cloud_outlined, size: 16),
              label: Text('Sign in & Sync'),
            ),
          ],
          selected: {_useCloudSync},
          onSelectionChanged: (s) => setState(() {
            _useCloudSync = s.first;
            _errorText = null;
          }),
        ),
        const SizedBox(height: WainSpacing.sm),
        Container(
          padding: const EdgeInsets.all(WainSpacing.sm),
          decoration: BoxDecoration(
            color: colors.surfaceSubtle,
            borderRadius: BorderRadius.circular(WainRadii.sm),
            border: Border.all(color: colors.border),
          ),
          child: Text(
            _useCloudSync
                ? (isCloudConfigured
                      ? 'Your tasks, planner, habits, and focus sessions will sync automatically with Wain Cloud across devices.'
                      : 'Cloud sync is unavailable in this build (missing Supabase keys). Choose Offline to start now.')
                : 'No sign-in required. Everything stays privately on this device—you can sign in and sync your data anytime from Settings → Cloud Sync.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        const SizedBox(height: WainSpacing.md),
        if (!_useCloudSync || _isCloudSignUp) ...[
          TextField(
            key: const Key('onboarding_name_field'),
            controller: _nameController,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Display name',
              hintText: 'How Wain greets you',
            ),
          ),
          const SizedBox(height: WainSpacing.sm),
        ],
        TextField(
          key: const Key('onboarding_email_field'),
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          textInputAction: _useCloudSync
              ? TextInputAction.next
              : TextInputAction.done,
          decoration: InputDecoration(
            labelText: _useCloudSync ? 'Email' : 'Email (optional)',
            hintText: _useCloudSync
                ? 'you@example.com'
                : 'Saved locally for future cloud sync',
          ),
        ),
        if (_useCloudSync) ...[
          const SizedBox(height: WainSpacing.sm),
          TextField(
            key: const Key('onboarding_password_field'),
            controller: _passwordController,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Password (6+ characters)',
            ),
          ),
          const SizedBox(height: WainSpacing.xxs),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() {
                _isCloudSignUp = !_isCloudSignUp;
                _errorText = null;
              }),
              child: Text(
                _isCloudSignUp
                    ? 'Already have a Wain Cloud account? Sign in'
                    : 'New to Wain Cloud? Create an account',
              ),
            ),
          ),
        ] else ...[
          const SizedBox(height: WainSpacing.sm),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Enable 4-digit local PIN lock'),
            subtitle: Text(
              'Optional privacy lock on this device.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            value: _enablePin,
            onChanged: (value) => setState(() {
              _enablePin = value;
              _errorText = null;
            }),
          ),
          if (_enablePin) ...[
            const SizedBox(height: WainSpacing.xs),
            TextField(
              key: const Key('onboarding_pin_field'),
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
          ],
        ],
        const SizedBox(height: WainSpacing.lg),
        FilledButton(
          key: const Key('onboarding_next_button'),
          onPressed: _goToStepTwo,
          child: const Text('Continue'),
        ),
      ],
    );
  }

  Widget _buildStepTwo(BuildContext context, WainColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Routine & daily check-in',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: WainSpacing.sm),
        Text('Theme', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: WainSpacing.xxs),
        SegmentedButton<ThemeMode>(
          segments: const [
            ButtonSegment(value: ThemeMode.system, label: Text('System')),
            ButtonSegment(value: ThemeMode.light, label: Text('Light')),
            ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
          ],
          selected: {_themeMode},
          onSelectionChanged: (s) => setState(() => _themeMode = s.first),
        ),
        const SizedBox(height: WainSpacing.sm),
        Text('Clock format', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: WainSpacing.xxs),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('12-hour')),
            ButtonSegment(value: true, label: Text('24-hour')),
          ],
          selected: {_use24hClock},
          onSelectionChanged: (s) => setState(() => _use24hClock = s.first),
        ),
        const SizedBox(height: WainSpacing.sm),
        Text('Week starts on', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: WainSpacing.xxs),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: DateTime.monday, label: Text('Mon')),
            ButtonSegment(value: DateTime.sunday, label: Text('Sun')),
            ButtonSegment(value: DateTime.saturday, label: Text('Sat')),
          ],
          selected: {_weekStartDay},
          onSelectionChanged: (s) => setState(() => _weekStartDay = s.first),
        ),
        const SizedBox(height: WainSpacing.sm),
        Text(
          'Daily check-in notification',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: WainSpacing.xxs),
        Wrap(
          spacing: WainSpacing.xs,
          runSpacing: WainSpacing.xxs,
          children: [
            ChoiceChip(
              label: const Text('Morning 8:30 AM'),
              selected: _checkInChoice == _DailyCheckInChoice.morning,
              onSelected: (_) =>
                  setState(() => _checkInChoice = _DailyCheckInChoice.morning),
            ),
            ChoiceChip(
              label: const Text('Evening 9:00 PM'),
              selected: _checkInChoice == _DailyCheckInChoice.evening,
              onSelected: (_) =>
                  setState(() => _checkInChoice = _DailyCheckInChoice.evening),
            ),
            ChoiceChip(
              label: const Text('Both'),
              selected: _checkInChoice == _DailyCheckInChoice.both,
              onSelected: (_) =>
                  setState(() => _checkInChoice = _DailyCheckInChoice.both),
            ),
            ChoiceChip(
              label: const Text('Off'),
              selected: _checkInChoice == _DailyCheckInChoice.off,
              onSelected: (_) =>
                  setState(() => _checkInChoice = _DailyCheckInChoice.off),
            ),
          ],
        ),
        const SizedBox(height: WainSpacing.lg),
        Row(
          children: [
            OutlinedButton(
              onPressed: _submitting ? null : () => setState(() => _step = 0),
              child: const Text('Back'),
            ),
            const SizedBox(width: WainSpacing.sm),
            Expanded(
              child: FilledButton(
                key: const Key('onboarding_finish_button'),
                onPressed: _submitting ? null : _submit,
                child: _submitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        _useCloudSync
                            ? (_isCloudSignUp
                                  ? 'Create & Start Wain'
                                  : 'Sign In & Start Wain')
                            : 'Start Wain',
                      ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _OnboardingRestoreDialog extends ConsumerStatefulWidget {
  const _OnboardingRestoreDialog();

  @override
  ConsumerState<_OnboardingRestoreDialog> createState() =>
      _OnboardingRestoreDialogState();
}

class _OnboardingRestoreDialogState
    extends ConsumerState<_OnboardingRestoreDialog> {
  final _controller = TextEditingController();
  String? _dialogError;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Restore from JSON Backup'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Paste a previously exported Wain JSON backup below.'),
            const SizedBox(height: WainSpacing.sm),
            TextField(
              controller: _controller,
              maxLines: 7,
              decoration: const InputDecoration(
                hintText: '{"app": "wain", ...}',
              ),
            ),
            if (_dialogError != null) ...[
              const SizedBox(height: WainSpacing.xs),
              Text(
                _dialogError!,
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
            try {
              await ref
                  .read(accountControllerProvider.notifier)
                  .importBackup(_controller.text);
              if (context.mounted) Navigator.of(context).pop();
            } on BackupFormatException catch (e) {
              setState(() => _dialogError = e.message);
            } catch (e) {
              setState(() => _dialogError = '$e');
            }
          },
          child: const Text('Restore'),
        ),
      ],
    );
  }
}
