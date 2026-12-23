import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// Safe wrapper around Android's native BiometricPrompt (fingerprint).
///
/// Always degrades gracefully when a device has no fingerprint hardware, no
/// enrolled fingerprints, or when running in tests.
class BiometricAuthService {
  BiometricAuthService({
    LocalAuthentication? auth,
    this.overrideBiometricAvailable,
    this.overrideAuthResult,
    this._fingerprintHardwareChecker,
  }) : _auth = auth ?? LocalAuthentication();

  static const MethodChannel _securityChannel =
      MethodChannel('edu.aust.unofficial.aust_iums/security');

  final LocalAuthentication _auth;
  final bool? overrideBiometricAvailable;
  final bool? overrideAuthResult;
  final Future<bool?> Function()? _fingerprintHardwareChecker;

  Future<bool?> _checkAndroidFingerprintHardware() async {
    final checker = _fingerprintHardwareChecker;
    if (checker != null) {
      try {
        return await checker();
      } catch (_) {
        return null;
      }
    }
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }
    try {
      return await _securityChannel.invokeMethod<bool>('hasFingerprintHardware');
    } catch (_) {
      return null;
    }
  }

  /// Returns `true` only when the phone actually has fingerprint hardware AND
  /// the user has enrolled biometrics in device settings.
  Future<bool> hasEnrolledBiometrics() async {
    if (overrideBiometricAvailable != null) return overrideBiometricAvailable!;
    if (kIsWeb) return false;
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final hasFingerprintHardware = await _checkAndroidFingerprintHardware();
        if (hasFingerprintHardware == false) return false;
      }

      final supported = await _auth.isDeviceSupported();
      final canCheck = await _auth.canCheckBiometrics;
      if (!supported || !canCheck) return false;

      final enrolled = await _auth.getAvailableBiometrics();
      if (enrolled.isEmpty) return false;

      if (defaultTargetPlatform == TargetPlatform.android) {
        return true;
      }
      return enrolled.contains(BiometricType.fingerprint);
    } catch (_) {
      return false;
    }
  }

  /// Triggers Android's native fingerprint / biometric prompt.
  Future<bool> authenticate({
    String reason = 'Verify your fingerprint to view your CGPA & Results',
  }) async {
    if (overrideAuthResult != null) return overrideAuthResult!;
    if (kIsWeb) return false;
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
          useErrorDialogs: true,
        ),
      );
    } catch (_) {
      return false;
    }
  }
}
