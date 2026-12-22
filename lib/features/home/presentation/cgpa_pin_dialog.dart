import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/security/biometric_auth_service.dart';
import '../../../core/storage/cgpa_pin_store.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/tokens/app_tokens.dart';

/// Shows a banking-grade privacy unlock / setup flow for CGPA & Results.
///
/// - If the device has enrolled fingerprint biometrics AND the student already
///   opted in, invokes Android's native BiometricPrompt immediately.
/// - On first-time setup on a fingerprint-capable phone, recommends Fingerprint
///   first with an instant option to set a 4-digit PIN instead.
/// - On phones without biometrics, uses the 4-digit PIN setup / unlock keypad.
BuildContext? _activeCgpaPinHostContext;
int _activeCgpaPinToken = 0;

Future<bool> showCgpaPinModal({
  required BuildContext context,
  required CgpaPinStore store,
  required BiometricAuthService biometrics,
  required String studentId,
  Future<void> Function()? onForgotPinReset,
}) async {
  if (_activeCgpaPinHostContext != null &&
      _activeCgpaPinHostContext!.mounted) {
    return false;
  }
  final token = ++_activeCgpaPinToken;
  _activeCgpaPinHostContext = context;
  try {
    final hasExistingPin = await store.hasPin(studentId);
    final hasBiometrics = await biometrics.hasEnrolledBiometrics();
    final biometricPreferred = await store.isBiometricEnabled(studentId);

    // Instant 1-touch native fingerprint unlock when already opted in
    if (hasBiometrics && biometricPreferred) {
      final authed = await biometrics.authenticate();
      if (authed) return true;
    }

    if (!context.mounted) return false;

    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLowest,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _CgpaPinSheet(
        store: store,
        biometrics: biometrics,
        studentId: studentId,
        hasBiometrics: hasBiometrics,
        hasExistingPin: hasExistingPin,
        onForgotPinReset: onForgotPinReset,
      ),
    );
    return result ?? false;
  } finally {
    if (_activeCgpaPinToken == token) {
      _activeCgpaPinHostContext = null;
    }
  }
}

class _CgpaPinSheet extends StatefulWidget {
  const _CgpaPinSheet({
    required this.store,
    required this.biometrics,
    required this.studentId,
    required this.hasBiometrics,
    required this.hasExistingPin,
    this.onForgotPinReset,
  });

  final CgpaPinStore store;
  final BiometricAuthService biometrics;
  final String studentId;
  final bool hasBiometrics;
  final bool hasExistingPin;
  final Future<void> Function()? onForgotPinReset;

  @override
  State<_CgpaPinSheet> createState() => _CgpaPinSheetState();
}

class _CgpaPinSheetState extends State<_CgpaPinSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shakeController;

  /// When phone has fingerprint enrolled and no PIN exists yet, show the
  /// Fingerprint Recommended chooser first unless the user picks PIN.
  late bool _showBiometricChooser;
  String _entered = '';
  String? _firstSetupPin;
  String? _errorText;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _showBiometricChooser = widget.hasBiometrics && !widget.hasExistingPin;
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
  }

  @override
  void dispose() {
    _shakeController.dispose();
    super.dispose();
  }

  Future<void> _authenticateWithBiometric() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _errorText = null;
    });

    final ok = await widget.biometrics.authenticate();
    if (!mounted) return;

    if (ok) {
      try {
        await widget.store.setBiometricEnabled(widget.studentId, true);
      } catch (_) {}
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _busy = false;
        _errorText = 'Fingerprint not recognized. Try again or use a 4-digit PIN.';
      });
    }
  }

  Future<void> _triggerError(String message) async {
    setState(() {
      _errorText = message;
      _entered = '';
    });
    _shakeController
      ..reset()
      ..forward();
  }

  Future<void> _onDigitTap(String digit) async {
    if (_busy || _entered.length >= 4) return;
    setState(() {
      _errorText = null;
      _entered += digit;
    });

    if (_entered.length == 4) {
      await _handleFourDigits(_entered);
    }
  }

  void _onBackspace() {
    if (_busy || _entered.isEmpty) return;
    setState(() {
      _errorText = null;
      _entered = _entered.substring(0, _entered.length - 1);
    });
  }

  void _onClear() {
    if (_busy) return;
    setState(() {
      _errorText = null;
      _entered = '';
    });
  }

  Future<void> _handleFourDigits(String pin) async {
    setState(() => _busy = true);

    try {
      if (!widget.hasExistingPin) {
        if (_firstSetupPin == null) {
          await Future<void>.delayed(const Duration(milliseconds: 120));
          if (!mounted) return;
          setState(() {
            _firstSetupPin = pin;
            _entered = '';
            _errorText = null;
            _busy = false;
          });
          return;
        }

        if (_firstSetupPin != pin) {
          setState(() {
            _firstSetupPin = null;
            _busy = false;
          });
          await _triggerError('PINs did not match. Please set your PIN again.');
          return;
        }

        await widget.store.savePin(widget.studentId, pin);
        if (!mounted) return;
        Navigator.of(context).pop(true);
        return;
      }

      final locked = widget.store.remainingLockout(widget.studentId);
      if (locked > Duration.zero) {
        setState(() => _busy = false);
        await _triggerError(
          'Too many attempts. Try again in ${locked.inSeconds + 1}s.',
        );
        return;
      }

      final ok = await widget.store.verifyPin(widget.studentId, pin);
      if (!mounted) return;
      if (ok) {
        Navigator.of(context).pop(true);
      } else {
        final newLockout = widget.store.remainingLockout(widget.studentId);
        setState(() => _busy = false);
        if (newLockout > Duration.zero) {
          await _triggerError(
            'Too many attempts. Try again in ${newLockout.inSeconds + 1}s.',
          );
        } else {
          await _triggerError('Incorrect 4-digit PIN. Try again.');
        }
      }
    } on CgpaPinPersistenceException catch (error) {
      if (!mounted) return;
      setState(() {
        if (!widget.hasExistingPin) {
          _firstSetupPin = null;
        }
        _busy = false;
      });
      await _triggerError(error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        if (!widget.hasExistingPin) {
          _firstSetupPin = null;
        }
        _busy = false;
      });
      await _triggerError(
        !widget.hasExistingPin
            ? 'Could not save PIN. Please try again.'
            : 'Could not verify PIN. Please try again.',
      );
    }
  }

  Future<void> _confirmForgotPinReset() async {
    final resetCallback = widget.onForgotPinReset;
    if (resetCallback == null || _busy) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset CGPA PIN?'),
        content: const Text(
          'For your privacy, resetting a forgotten PIN signs you out so you can verify your account again on the official IUMS portal.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Sign Out & Reset'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    Navigator.of(context).pop(false);
    await resetCallback();
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final primary = context.colors.primary;

    if (_showBiometricChooser) {
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.xs,
            AppSpacing.lg,
            AppSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: semantic.successContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.fingerprint_rounded,
                    color: primary,
                    size: 38,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: semantic.successContainer,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    'RECOMMENDED',
                    style: context.textTheme.labelSmall?.copyWith(
                      color: primary,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs + 2),
              Text(
                'Protect CGPA with Fingerprint',
                style: context.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                'Your phone supports biometric fingerprint lock. Use your fingerprint for fast, private access to CGPA & Results.',
                style: context.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              if (_errorText != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _errorText!,
                  style: context.textTheme.labelSmall?.copyWith(
                    color: semantic.danger,
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              FilledButton.icon(
                onPressed: _busy ? null : _authenticateWithBiometric,
                icon: const Icon(Icons.fingerprint_rounded),
                label: Text(_busy ? 'Verifying...' : 'Use Fingerprint'),
              ),
              const SizedBox(height: AppSpacing.xs + 2),
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _showBiometricChooser = false;
                          _errorText = null;
                        }),
                icon: const Icon(Icons.pin_outlined, size: 19),
                label: const Text('Use 4-Digit PIN Instead'),
              ),
            ],
          ),
        ),
      );
    }

    final isSetupMode = !widget.hasExistingPin;
    final String title;
    final String subtitle;
    if (isSetupMode) {
      if (_firstSetupPin == null) {
        title = 'Set 4-Digit CGPA PIN';
        subtitle = 'Keep your CGPA & Results private from anyone nearby.';
      } else {
        title = 'Confirm Your PIN';
        subtitle = 'Re-enter the same 4 digits to finish setup.';
      }
    } else {
      title = 'Unlock CGPA & Results';
      subtitle = 'Enter your 4-digit PIN to view your academic scores.';
    }

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.xs,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: semantic.successContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                isSetupMode
                    ? Icons.shield_outlined
                    : Icons.lock_outline_rounded,
                color: primary,
                size: 26,
              ),
            ),
            const SizedBox(height: AppSpacing.sm + 2),
            Text(
              title,
              style: context.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: context.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            if (widget.hasBiometrics) ...[
              const SizedBox(height: AppSpacing.sm),
              FilledButton.tonalIcon(
                onPressed: _busy ? null : _authenticateWithBiometric,
                icon: const Icon(Icons.fingerprint_rounded, size: 20),
                label: const Text('Use Fingerprint (Recommended)'),
              ),
            ],
            const SizedBox(height: AppSpacing.md),

            // 4 sculpted PIN indicator slots with shake animation on error
            AnimatedBuilder(
              animation: _shakeController,
              builder: (_, child) {
                final offset = math.sin(_shakeController.value * math.pi * 4) *
                    (1.0 - _shakeController.value) *
                    10.0;
                return Transform.translate(
                  offset: Offset(offset, 0),
                  child: child,
                );
              },
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: List<Widget>.generate(4, (i) {
                  final filled = i < _entered.length;
                  final isError = _errorText != null;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    width: 46,
                    height: 52,
                    decoration: BoxDecoration(
                      color: isError
                          ? semantic.dangerContainer.withValues(alpha: 0.45)
                          : (filled
                              ? semantic.successContainer.withValues(alpha: 0.55)
                              : semantic.subtleSurface),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isError
                            ? semantic.danger
                            : (filled ? primary : semantic.cardBorder),
                        width: filled || isError ? 1.8 : 1.1,
                      ),
                    ),
                    child: Center(
                      child: AnimatedScale(
                        scale: filled ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 140),
                        child: Container(
                          width: 13,
                          height: 13,
                          decoration: BoxDecoration(
                            color: primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),

            SizedBox(
              height: 30,
              child: Center(
                child: _errorText != null
                    ? Text(
                        _errorText!,
                        style: context.textTheme.labelSmall?.copyWith(
                          color: semantic.danger,
                          fontWeight: FontWeight.w700,
                        ),
                        textAlign: TextAlign.center,
                      )
                    : null,
              ),
            ),

            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 300),
              child: Column(
                children: [
                  _KeypadRow(keys: const ['1', '2', '3'], onDigit: _onDigitTap),
                  const SizedBox(height: 10),
                  _KeypadRow(keys: const ['4', '5', '6'], onDigit: _onDigitTap),
                  const SizedBox(height: 10),
                  _KeypadRow(keys: const ['7', '8', '9'], onDigit: _onDigitTap),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _KeypadActionButton(
                          label: 'Clear',
                          onTap: _onClear,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _KeypadDigitButton(
                          digit: '0',
                          onTap: () => _onDigitTap('0'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _KeypadActionButton(
                          icon: Icons.backspace_outlined,
                          tooltip: 'Backspace',
                          onTap: _onBackspace,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (!isSetupMode && widget.onForgotPinReset != null) ...[
              const SizedBox(height: AppSpacing.xs),
              TextButton(
                onPressed: _busy ? null : _confirmForgotPinReset,
                child: const Text('Forgot PIN?'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _KeypadRow extends StatelessWidget {
  const _KeypadRow({
    required this.keys,
    required this.onDigit,
  });

  final List<String> keys;
  final ValueChanged<String> onDigit;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < keys.length; i++) ...[
          Expanded(
            child: _KeypadDigitButton(
              digit: keys[i],
              onTap: () => onDigit(keys[i]),
            ),
          ),
          if (i < keys.length - 1) const SizedBox(width: 12),
        ],
      ],
    );
  }
}

class _KeypadDigitButton extends StatelessWidget {
  const _KeypadDigitButton({
    required this.digit,
    required this.onTap,
  });

  final String digit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return Material(
      color: semantic.subtleSurface,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 52,
          child: Center(
            child: Text(
              digit,
              style: context.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _KeypadActionButton extends StatelessWidget {
  const _KeypadActionButton({
    required this.onTap,
    this.label,
    this.icon,
    this.tooltip,
  });

  final VoidCallback onTap;
  final String? label;
  final IconData? icon;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final child = Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 52,
          child: Center(
            child: icon != null
                ? Icon(icon, size: 22, color: context.colors.primary)
                : Text(
                    label ?? '',
                    style: context.textTheme.labelLarge?.copyWith(
                      color: context.colors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
        ),
      ),
    );
    return tooltip != null ? Tooltip(message: tooltip!, child: child) : child;
  }
}
