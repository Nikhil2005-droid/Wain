import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/wain_tokens.dart';
import '../../../core/widgets/wain_surface.dart';
import '../data/pin_service.dart';
import 'account_controller.dart';

class PinLockScreen extends ConsumerStatefulWidget {
  const PinLockScreen({super.key});

  @override
  ConsumerState<PinLockScreen> createState() => _PinLockScreenState();
}

class _PinLockScreenState extends ConsumerState<PinLockScreen> {
  final _pinController = TextEditingController();
  bool _checking = false;
  String? _errorText;

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    final pin = _pinController.text;
    if (!PinService.isValidPinFormat(pin)) {
      setState(() => _errorText = 'Enter your 4-digit PIN.');
      return;
    }

    setState(() {
      _checking = true;
      _errorText = null;
    });

    try {
      final ok = await ref
          .read(accountControllerProvider.notifier)
          .unlockWithPin(pin);
      if (mounted && !ok) {
        setState(() {
          _checking = false;
          _errorText = 'Incorrect PIN. Please try again.';
          _pinController.clear();
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _checking = false;
          _errorText = 'Unable to verify PIN right now. Please try again.';
        });
      }
    } finally {
      if (mounted && _checking) {
        setState(() => _checking = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(accountControllerProvider).value?.account;
    final colors = context.wainColors;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(WainSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: WainCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.lock_outline,
                          color: colors.accent,
                          size: 22,
                        ),
                        const SizedBox(width: WainSpacing.xs),
                        Text(
                          'Unlock Wain',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ],
                    ),
                    const SizedBox(height: WainSpacing.xs),
                    Text(
                      account != null
                          ? 'Signed in locally as ${account.profile.displayName}.'
                          : 'Enter your 4-digit local PIN.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: WainSpacing.md),
                    TextField(
                      key: const Key('pin_lock_field'),
                      controller: _pinController,
                      obscureText: true,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      maxLength: 4,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onSubmitted: (_) => _unlock(),
                      decoration: const InputDecoration(
                        labelText: '4-digit PIN',
                        counterText: '',
                      ),
                    ),
                    if (_errorText != null) ...[
                      const SizedBox(height: WainSpacing.xs),
                      Text(
                        _errorText!,
                        style: TextStyle(color: colors.danger, fontSize: 12),
                      ),
                    ],
                    const SizedBox(height: WainSpacing.md),
                    FilledButton(
                      key: const Key('pin_unlock_button'),
                      onPressed: _checking ? null : _unlock,
                      child: _checking
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Unlock'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
