import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/wain_tokens.dart';
import '../../../core/services/workspace_backup_service.dart';
import '../../../core/widgets/wain_surface.dart';
import '../data/pin_service.dart';
import 'account_controller.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _pinController = TextEditingController();

  int _step = 0;
  bool _enablePin = false;
  ThemeMode _themeMode = ThemeMode.system;
  bool _use24hClock = false;
  int _weekStartDay = DateTime.monday;
  bool _submitting = false;
  String? _errorText;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  void _goToStepTwo() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorText = 'Please enter your name to continue.');
      return;
    }
    if (_enablePin && !PinService.isValidPinFormat(_pinController.text)) {
      setState(() => _errorText = 'PIN must be exactly 4 digits.');
      return;
    }
    setState(() {
      _errorText = null;
      _step = 1;
    });
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _errorText = null;
    });

    try {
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

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(WainSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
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
                    'Offline-first personal productivity workspace. Your data stays local until you choose to link cloud sync.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: WainSpacing.lg),
                  WainCard(
                    child: _step == 0
                        ? _buildStepOne(context, colors)
                        : _buildStepTwo(context),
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

  Widget _buildStepOne(BuildContext context, WainColors colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Create local account',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: WainSpacing.md),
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
        TextField(
          key: const Key('onboarding_email_field'),
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'Email (optional)',
            hintText: 'For future cloud sync linking',
          ),
        ),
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
        const SizedBox(height: WainSpacing.lg),
        FilledButton(
          key: const Key('onboarding_next_button'),
          onPressed: _goToStepTwo,
          child: const Text('Continue'),
        ),
      ],
    );
  }

  Widget _buildStepTwo(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Routine defaults',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: WainSpacing.md),
        Text('Theme', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: WainSpacing.xs),
        SegmentedButton<ThemeMode>(
          segments: const [
            ButtonSegment(value: ThemeMode.system, label: Text('System')),
            ButtonSegment(value: ThemeMode.light, label: Text('Light')),
            ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
          ],
          selected: {_themeMode},
          onSelectionChanged: (s) => setState(() => _themeMode = s.first),
        ),
        const SizedBox(height: WainSpacing.md),
        Text('Clock format', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: WainSpacing.xs),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('12-hour')),
            ButtonSegment(value: true, label: Text('24-hour')),
          ],
          selected: {_use24hClock},
          onSelectionChanged: (s) => setState(() => _use24hClock = s.first),
        ),
        const SizedBox(height: WainSpacing.md),
        Text('Week starts on', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: WainSpacing.xs),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: DateTime.monday, label: Text('Mon')),
            ButtonSegment(value: DateTime.sunday, label: Text('Sun')),
            ButtonSegment(value: DateTime.saturday, label: Text('Sat')),
          ],
          selected: {_weekStartDay},
          onSelectionChanged: (s) => setState(() => _weekStartDay = s.first),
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
                    : const Text('Start Wain'),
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
