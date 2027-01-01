import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/security/biometric_auth_service.dart';
import '../../../core/storage/cgpa_pin_store.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';

/// Shows a privacy-first setup / unlock flow for CGPA & Results.
///
/// - New users always set and confirm a 4-digit PIN first. Only after the PIN
///   is saved — and only on devices with actual fingerprint hardware and
///   enrolled biometrics — does the app offer to enable fingerprint unlock.
/// - Returning users always see the 4-digit PIN entry keypad, with a
///   fingerprint key in the bottom-left slot beside `0` when supported and
///   enabled on the device.
/// - When an online PIN is restored without local consent, successful PIN
///   verification lets the user opt in to fingerprint unlock again.
BuildContext? _activeCgpaPinHostContext;
int _activeCgpaPinToken = 0;

Future<bool> showCgpaPinModal({
  required BuildContext context,
  required CgpaPinStore store,
  required BiometricAuthService biometrics,
  required String studentId,
  String? demoPinHint,
  Future<void> Function()? onForgotPinReset,
}) async {
  if (_activeCgpaPinHostContext != null && _activeCgpaPinHostContext!.mounted) {
    return false;
  }
  final token = ++_activeCgpaPinToken;
  _activeCgpaPinHostContext = context;
  try {
    final hasExistingPin = await store.hasPin(studentId);
    final hasBiometrics = await biometrics.hasEnrolledBiometrics();
    final biometricEnabled = await store.isBiometricEnabled(studentId);

    if (!context.mounted) return false;

    final isTablet = context.isTablet;
    final semantic = context.semantic;
    final isDark = context.isDarkMode;
    var pinCreatedInSession = false;

    Future<bool?> showFlow() {
      final flow = AmraustPinFlowView(
        store: store,
        biometrics: biometrics,
        studentId: studentId,
        hasBiometrics: hasBiometrics,
        hasExistingPin: hasExistingPin,
        biometricEnabled: biometricEnabled,
        embeddedInPage: false,
        onDarkSurface: isDark,
        onPinCreated: () => pinCreatedInSession = true,
        onUnlocked: (ctx) => Navigator.of(ctx).pop(true),
        demoPinHint: demoPinHint,
        onForgotPinReset: onForgotPinReset,
      );

      if (isTablet) {
        return showDialog<bool>(
          context: context,
          barrierDismissible: true,
          barrierColor: Colors.black.withValues(alpha: 0.45),
          builder: (dialogCtx) => Dialog(
            backgroundColor: semantic.surface,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 24,
              vertical: 24,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AmraustRadii.dialog),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 660),
              child: Stack(
                children: [
                  SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(32, 48, 32, 32),
                    child: flow,
                  ),
                  Positioned(
                    right: 12,
                    top: 12,
                    child: Semantics(
                      button: true,
                      label: 'Close',
                      child: InkWell(
                        onTap: () => Navigator.of(dialogCtx).maybePop(false),
                        customBorder: const CircleBorder(),
                        child: SizedBox(
                          width: AmraustSizes.touchMin,
                          height: AmraustSizes.touchMin,
                          child: Center(
                            child: AmraustIcon(
                              'close',
                              size: AmraustSizes.icon,
                              color: semantic.inkMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }

      return showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: semantic.surface,
        barrierColor: semantic.scrim.withValues(alpha: isDark ? 0.72 : 0.65),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AmraustRadii.sheetTop),
          ),
        ),
        builder: (sheetCtx) => SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AmraustSpacing.pageSide,
              0,
              AmraustSpacing.pageSide,
              20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.of(sheetCtx).maybePop(false),
                  child: SizedBox(
                    height: 36,
                    child: Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: semantic.inkMuted,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                ),
                flow,
              ],
            ),
          ),
        ),
      );
    }

    final result = await showFlow();
    return (result ?? false) || pinCreatedInSession;
  } on CgpaPinPersistenceException catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
    return false;
  } finally {
    if (_activeCgpaPinToken == token) {
      _activeCgpaPinHostContext = null;
    }
  }
}

enum _CgpaSheetStage { setupPin, offerFingerprint, unlockPin }

/// Reusable Amraust PIN setup, fingerprint offer, and unlock view used inside
/// both [showCgpaPinModal] and the locked `ResultsScreen`.
class AmraustPinFlowView extends StatefulWidget {
  const AmraustPinFlowView({
    required this.store,
    required this.biometrics,
    required this.studentId,
    required this.hasBiometrics,
    required this.hasExistingPin,
    required this.biometricEnabled,
    required this.onUnlocked,
    super.key,
    this.embeddedInPage = false,
    this.onDarkSurface = false,
    this.demoPinHint,
    this.onPinCreated,
    this.onForgotPinReset,
  });

  final CgpaPinStore store;
  final BiometricAuthService biometrics;
  final String studentId;
  final bool hasBiometrics;
  final bool hasExistingPin;
  final bool biometricEnabled;
  final void Function(BuildContext context) onUnlocked;
  final bool embeddedInPage;
  final bool onDarkSurface;
  final String? demoPinHint;
  final VoidCallback? onPinCreated;
  final Future<void> Function()? onForgotPinReset;

  @override
  State<AmraustPinFlowView> createState() => _AmraustPinFlowViewState();
}

class _AmraustPinFlowViewState extends State<AmraustPinFlowView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shakeController;
  late _CgpaSheetStage _stage;

  String _entered = '';
  String? _firstSetupPin;
  String? _errorText;
  bool _busy = false;
  bool _biometricBusy = false;

  @override
  void initState() {
    super.initState();
    _stage = widget.hasExistingPin
        ? _CgpaSheetStage.unlockPin
        : _CgpaSheetStage.setupPin;
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
  }

  @override
  void didUpdateWidget(covariant AmraustPinFlowView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.studentId != widget.studentId ||
        oldWidget.hasExistingPin != widget.hasExistingPin) {
      _stage = widget.hasExistingPin
          ? _CgpaSheetStage.unlockPin
          : _CgpaSheetStage.setupPin;
      _entered = '';
      _firstSetupPin = null;
      _errorText = null;
    }
  }

  @override
  void dispose() {
    _shakeController.dispose();
    super.dispose();
  }

  void _offerFingerprint() {
    setState(() {
      _stage = _CgpaSheetStage.offerFingerprint;
      _entered = '';
      _errorText = null;
      _busy = false;
    });
  }

  Future<void> _enableFingerprint() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _biometricBusy = true;
      _errorText = null;
    });

    final ok = await widget.biometrics.authenticate(
      reason: 'Verify your fingerprint to enable faster CGPA unlock',
    );
    if (!mounted) return;

    var errorText =
        'Fingerprint verification did not complete. Try again or tap Not now.';
    if (ok) {
      try {
        await widget.store.setBiometricEnabled(widget.studentId, true);
        if (mounted) widget.onUnlocked(context);
        return;
      } on CgpaPinPersistenceException catch (error) {
        errorText = error.message;
      }
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _biometricBusy = false;
      _errorText = errorText;
    });
  }

  Future<void> _skipFingerprint() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _errorText = null;
    });
    try {
      await widget.store.setBiometricEnabled(widget.studentId, false);
    } catch (_) {}
    if (!mounted) return;
    widget.onUnlocked(context);
  }

  Future<void> _authenticateWithBiometric() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _biometricBusy = true;
      _errorText = null;
    });

    final ok = await widget.biometrics.authenticate();
    if (!mounted) return;

    if (ok) {
      try {
        if (widget.store.usesOnlinePin &&
            !await widget.store.isBiometricEnabled(widget.studentId)) {
          throw const CgpaPinPersistenceException(
            'Enter your current PIN to unlock CGPA.',
          );
        }
        if (mounted) widget.onUnlocked(context);
      } on CgpaPinPersistenceException catch (error) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _biometricBusy = false;
          _errorText = error.message;
        });
      }
    } else {
      setState(() {
        _busy = false;
        _biometricBusy = false;
        _errorText =
            'Fingerprint not recognized. Try again or enter your 4-digit PIN.';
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

  Future<void> _handleFourDigits(String pin) async {
    setState(() => _busy = true);
    final isSetupStage = _stage == _CgpaSheetStage.setupPin;

    try {
      if (isSetupStage) {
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
        widget.onPinCreated?.call();
        if (!mounted) return;

        if (widget.hasBiometrics && !widget.biometricEnabled) {
          _offerFingerprint();
        } else {
          widget.onUnlocked(context);
        }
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
        final shouldOffer = !widget.biometricEnabled &&
            await widget.store.isBiometricConsentMissing(widget.studentId) &&
            await widget.biometrics.hasEnrolledBiometrics();
        if (!mounted) return;
        if (shouldOffer) {
          _offerFingerprint();
        } else {
          widget.onUnlocked(context);
        }
      } else {
        final newLockout = widget.store.remainingLockout(widget.studentId);
        setState(() => _busy = false);
        if (newLockout > Duration.zero) {
          await _triggerError(
            'Too many attempts. Try again in ${newLockout.inSeconds + 1}s.',
          );
        } else {
          final hint = widget.demoPinHint;
          await _triggerError(
            hint != null && hint.isNotEmpty
                ? 'Incorrect PIN. Try $hint in guest mode.'
                : 'Incorrect 4-digit PIN. Try again.',
          );
        }
      }
    } on CgpaPinPersistenceException catch (error) {
      if (!mounted) return;
      setState(() {
        if (isSetupStage) {
          _firstSetupPin = null;
        }
        _busy = false;
      });
      await _triggerError(error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        if (isSetupStage) {
          _firstSetupPin = null;
        }
        _busy = false;
      });
      await _triggerError(
        isSetupStage
            ? 'Could not save PIN. Please try again.'
            : 'Could not verify PIN. Please try again.',
      );
    }
  }

  Future<void> _confirmForgotPinReset() async {
    final resetCallback = widget.onForgotPinReset;
    if (resetCallback == null || _busy) return;

    final online = widget.store.usesOnlinePin;
    var password = '';
    final confirmed = await showAmraustSheetOrDialog<bool>(
      context: context,
      title: 'Forgot your PIN?',
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            online
                ? 'Confirm your IUMS password to reset your PIN. The app sends it through the Amraust server to IUMS for this check.'
                : 'Resetting it signs you out. Sign in to IUMS again, then choose a new PIN.',
            style: AmraustText.body(color: ctx.semantic.inkMuted),
          ),
          if (online)
            TextField(
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(labelText: 'IUMS password'),
              onChanged: (value) => password = value,
            ),
          const SizedBox(height: 22),
          AmraustButton(
            label: 'Sign out and reset PIN',
            variant: AmraustButtonVariant.danger,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
          const SizedBox(height: 6),
          AmraustButton(
            label: 'Cancel',
            variant: AmraustButtonVariant.text,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (online) {
      setState(() => _busy = true);
      try {
        await widget.store.resetOnlinePin(widget.studentId, password);
      } on CgpaPinPersistenceException catch (error) {
        if (!mounted) return;
        setState(() => _busy = false);
        await _triggerError(error.message);
        return;
      }
      if (!mounted) return;
    }
    if (!widget.embeddedInPage) {
      Navigator.of(context).pop(false);
    }
    await resetCallback();
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final isTablet = context.isTablet;
    final tileBg = widget.onDarkSurface ? semantic.raisedTile : semantic.tint;
    final viewportHeight = MediaQuery.sizeOf(context).height;
    final keyHeight = viewportHeight < 680 ? 52.0 : 60.0;

    if (_stage == _CgpaSheetStage.offerFingerprint) {
      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            Center(
              child: Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  color: tileBg,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: AmraustIcon(
                  'fingerprint',
                  size: 46,
                  color: semantic.action,
                ),
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'Unlock faster with your fingerprint',
              style: AmraustText.sheetTitle(color: semantic.ink),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Use your fingerprint for future CGPA unlocks on this device.',
              style: AmraustText.body(color: semantic.inkMuted),
              textAlign: TextAlign.center,
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 14),
              Text(
                _errorText!,
                style: AmraustText.style(
                  size: 14.5,
                  weight: FontWeight.w600,
                  height: 1.35,
                  color: semantic.danger,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: 28),
            AmraustButton(
              label: _biometricBusy ? 'Verifying...' : 'Turn on fingerprint',
              variant: AmraustButtonVariant.primary,
              onPressed: _busy ? null : _enableFingerprint,
            ),
            const SizedBox(height: 8),
            AmraustButton(
              label: 'Not now',
              variant: AmraustButtonVariant.text,
              onPressed: _busy ? null : _skipFingerprint,
            ),
          ],
        ),
      );
    }

    final isSetupMode = _stage == _CgpaSheetStage.setupPin;
    final showFingerprintUnlock =
        !isSetupMode && widget.hasBiometrics && widget.biometricEnabled;
    final deviceWord = isTablet ? 'tablet' : 'phone';

    final String title;
    final String subtitle;
    String? helper;
    if (isSetupMode) {
      if (_firstSetupPin == null) {
        title = 'Choose a 4-digit PIN';
        subtitle =
            'It hides your CGPA and results when someone else is holding your $deviceWord.';
        helper = 'You will type it once more to confirm.';
      } else {
        title = 'Type your PIN again';
        subtitle = 'Enter the same 4 digits to confirm.';
      }
    } else {
      title = 'Enter your PIN to see your results';
      subtitle = '';
    }

    final dotsWidget = Semantics(
      label: '${_entered.length} of 4 digits entered',
      child: AnimatedBuilder(
        animation: _shakeController,
        builder: (_, child) {
          final offset = math.sin(_shakeController.value * math.pi * 4) *
              (1.0 - _shakeController.value) *
              10.0;
          return Transform.translate(offset: Offset(offset, 0), child: child);
        },
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 4; i++) ...[
              AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < _entered.length
                      ? (_errorText != null ? semantic.danger : semantic.action)
                      : Colors.transparent,
                  border: Border.all(
                    color:
                        _errorText != null ? semantic.danger : semantic.action,
                    width: 2,
                  ),
                ),
              ),
              if (i < 3) const SizedBox(width: 18),
            ],
          ],
        ),
      ),
    );

    final copyBlock = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (!isSetupMode) ...[
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(color: tileBg, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: AmraustIcon('lock', size: 32, color: semantic.action),
          ),
          const SizedBox(height: 14),
        ],
        Text(
          title,
          style: isSetupMode
              ? AmraustText.tabTitle(isTablet: isTablet, color: semantic.ink)
              : AmraustText.style(
                  size: 21,
                  weight: FontWeight.w600,
                  height: 1.25,
                  color: semantic.ink,
                ),
          textAlign: TextAlign.center,
        ),
        if (!isSetupMode &&
            widget.demoPinHint != null &&
            widget.demoPinHint!.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            key: const Key('cgpa_demo_pin_hint'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: semantic.highlight,
              borderRadius: BorderRadius.circular(AmraustRadii.pill),
            ),
            child: Text(
              'Guest mode PIN: ${widget.demoPinHint}',
              style: AmraustText.style(
                size: 14,
                weight: FontWeight.w700,
                height: 1.2,
                color: semantic.onHighlight,
                tabular: true,
              ),
            ),
          ),
        ],
        if (subtitle.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            subtitle,
            style: AmraustText.body(color: semantic.inkMuted),
            textAlign: TextAlign.center,
          ),
        ],
        const SizedBox(height: 24),
        dotsWidget,
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 22),
          child: Center(
            child: _errorText != null
                ? Text(
                    _errorText!,
                    style: AmraustText.style(
                      size: 14.5,
                      weight: FontWeight.w600,
                      height: 1.35,
                      color: semantic.danger,
                    ),
                    textAlign: TextAlign.center,
                  )
                : (helper != null
                    ? Text(
                        helper,
                        style: AmraustText.rowSubtitle(
                          color: semantic.inkMuted,
                        ),
                        textAlign: TextAlign.center,
                      )
                    : null),
          ),
        ),
        if (!isSetupMode && widget.onForgotPinReset != null) ...[
          const SizedBox(height: 6),
          AmraustButton(
            label: 'Forgot PIN?',
            variant: AmraustButtonVariant.text,
            expanded: false,
            onPressed: _busy ? null : _confirmForgotPinReset,
          ),
        ],
      ],
    );

    final keypadBlock = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _KeypadRow(
            keys: const ['1', '2', '3'],
            height: keyHeight,
            tileBg: tileBg,
            onDigit: _onDigitTap,
          ),
          const SizedBox(height: 10),
          _KeypadRow(
            keys: const ['4', '5', '6'],
            height: keyHeight,
            tileBg: tileBg,
            onDigit: _onDigitTap,
          ),
          const SizedBox(height: 10),
          _KeypadRow(
            keys: const ['7', '8', '9'],
            height: keyHeight,
            tileBg: tileBg,
            onDigit: _onDigitTap,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: showFingerprintUnlock
                    ? _FingerprintKeyButton(
                        height: keyHeight,
                        tileBg: tileBg,
                        busy: _biometricBusy,
                        onTap: _busy ? null : _authenticateWithBiometric,
                      )
                    : SizedBox(height: keyHeight),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _KeypadDigitButton(
                  digit: '0',
                  height: keyHeight,
                  tileBg: tileBg,
                  onTap: () => _onDigitTap('0'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _BackspaceKeyButton(
                  height: keyHeight,
                  onTap: _onBackspace,
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final useSplit = isTablet && constraints.maxWidth >= 560;
        if (useSplit) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 28),
                  child: copyBlock,
                ),
              ),
              keypadBlock,
            ],
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [copyBlock, const SizedBox(height: 16), keypadBlock],
        );
      },
    );
  }
}

class _KeypadRow extends StatelessWidget {
  const _KeypadRow({
    required this.keys,
    required this.height,
    required this.tileBg,
    required this.onDigit,
  });

  final List<String> keys;
  final double height;
  final Color tileBg;
  final ValueChanged<String> onDigit;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < keys.length; i++) ...[
          Expanded(
            child: _KeypadDigitButton(
              digit: keys[i],
              height: height,
              tileBg: tileBg,
              onTap: () => onDigit(keys[i]),
            ),
          ),
          if (i < keys.length - 1) const SizedBox(width: 10),
        ],
      ],
    );
  }
}

class _KeypadDigitButton extends StatelessWidget {
  const _KeypadDigitButton({
    required this.digit,
    required this.height,
    required this.tileBg,
    required this.onTap,
  });

  final String digit;
  final double height;
  final Color tileBg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final radius = BorderRadius.circular(20);
    return Material(
      color: tileBg,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: SizedBox(
          height: height,
          child: Center(
            child: Text(
              digit,
              style: AmraustText.style(
                size: 27,
                weight: FontWeight.w600,
                height: 1.0,
                color: semantic.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FingerprintKeyButton extends StatelessWidget {
  const _FingerprintKeyButton({
    required this.height,
    required this.tileBg,
    required this.busy,
    required this.onTap,
  });

  final double height;
  final Color tileBg;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final radius = BorderRadius.circular(20);
    return Tooltip(
      message: 'Use fingerprint',
      child: Semantics(
        button: true,
        label: 'Use fingerprint',
        child: Material(
          key: const Key('cgpa_fingerprint_unlock_button'),
          color: tileBg,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            child: SizedBox(
              height: height,
              child: Center(
                child: busy
                    ? SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: semantic.action,
                        ),
                      )
                    : AmraustIcon(
                        'fingerprint',
                        size: 30,
                        color: semantic.action,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BackspaceKeyButton extends StatelessWidget {
  const _BackspaceKeyButton({required this.height, required this.onTap});

  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final radius = BorderRadius.circular(20);
    return Tooltip(
      message: 'Delete',
      child: Semantics(
        button: true,
        label: 'Delete',
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            child: SizedBox(
              height: height,
              child: Center(
                child: AmraustIcon('backspace', size: 27, color: semantic.ink),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
