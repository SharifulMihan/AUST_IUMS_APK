import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';

/// Safe wrapper around Android's native BiometricPrompt (fingerprint / face).
///
/// Always degrades gracefully when a device has no biometric hardware, no
/// enrolled fingerprints, or when running in tests.
class BiometricAuthService {
  BiometricAuthService({
    LocalAuthentication? auth,
    this.overrideBiometricAvailable,
    this.overrideAuthResult,
  }) : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;
  final bool? overrideBiometricAvailable;
  final bool? overrideAuthResult;

  /// Returns `true` only when the phone supports biometrics AND the user has
  /// actually enrolled a fingerprint / biometric lock in Android Settings.
  Future<bool> hasEnrolledBiometrics() async {
    if (overrideBiometricAvailable != null) return overrideBiometricAvailable!;
    if (kIsWeb) return false;
    try {
      final supported = await _auth.isDeviceSupported();
      final canCheck = await _auth.canCheckBiometrics;
      if (!supported || !canCheck) return false;
      final enrolled = await _auth.getAvailableBiometrics();
      return enrolled.isNotEmpty;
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
