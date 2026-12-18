import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Stores each student's 4-digit CGPA privacy PIN (salted iterated SHA-256)
/// and optional biometric preference securely in Android Keystore-backed
/// encrypted local storage, with brute-force lockout protection.
///
/// - Never synced to any cloud service.
/// - Keyed per student ID so multiple accounts never conflict.
/// - Transparently upgrades legacy plaintext 4-digit PINs on next successful unlock.
/// - Deleted automatically when the app is uninstalled (`allowBackup=false`).
class CgpaPinStore {
  CgpaPinStore({
    FlutterSecureStorage? storage,
    bool useMemoryFallbackForTest = false,
  })  : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            ),
        _useMemoryOnly = useMemoryFallbackForTest;

  static const String _keyPrefix = 'cgpa_pin_v1_';
  static const String _bioKeyPrefix = 'cgpa_bio_v1_';
  static const String _hashPrefix = 'v2:';
  static const int _hashRounds = 10000;
  static const int maxAttemptsBeforeLockout = 5;

  final FlutterSecureStorage _storage;
  final bool _useMemoryOnly;
  final Map<String, String> _memoryFallback = <String, String>{};
  final Map<String, int> _failedAttempts = <String, int>{};
  final Map<String, DateTime> _lockoutUntil = <String, DateTime>{};
  final Random _secureRandom = Random.secure();

  static String _sanitize(String studentId) {
    final safe = studentId
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]'), '_');
    return safe.isEmpty ? 'default' : safe;
  }

  static String _pinKeyFor(String studentId) =>
      '$_keyPrefix${_sanitize(studentId)}';

  static String _bioKeyFor(String studentId) =>
      '$_bioKeyPrefix${_sanitize(studentId)}';

  static bool isValidPin(String pin) => RegExp(r'^\d{4}$').hasMatch(pin);

  String _bytesToHex(List<int> bytes) {
    final sb = StringBuffer();
    for (final b in bytes) {
      sb.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }

  String _computeHash(String saltHex, String pin) {
    List<int> digest = utf8.encode('$saltHex:$pin');
    for (var i = 0; i < _hashRounds; i++) {
      digest = sha256.convert(digest).bytes;
    }
    return _bytesToHex(digest);
  }

  String _hashPin(String pin) {
    final saltBytes =
        List<int>.generate(16, (_) => _secureRandom.nextInt(256));
    final saltHex = _bytesToHex(saltBytes);
    final digestHex = _computeHash(saltHex, pin);
    return '$_hashPrefix$saltHex:$digestHex';
  }

  static bool _constantTimeEquals(String a, String b) {
    final len = a.length > b.length ? a.length : b.length;
    var diff = a.length ^ b.length;
    for (var i = 0; i < len; i++) {
      final ca = i < a.length ? a.codeUnitAt(i) : 0;
      final cb = i < b.length ? b.codeUnitAt(i) : 0;
      diff |= ca ^ cb;
    }
    return diff == 0;
  }

  Future<String?> _readRaw(String key) async {
    if (_useMemoryOnly) return _memoryFallback[key];
    try {
      return await _storage.read(key: key);
    } catch (_) {
      return _memoryFallback[key];
    }
  }

  Future<void> _writeRaw(String key, String value) async {
    _memoryFallback[key] = value;
    if (_useMemoryOnly) return;
    try {
      await _storage.write(key: key, value: value);
    } catch (_) {
      // Keep memory fallback when running outside Android platform channels.
    }
  }

  Future<void> _deleteRaw(String key) async {
    _memoryFallback.remove(key);
    if (_useMemoryOnly) return;
    try {
      await _storage.delete(key: key);
    } catch (_) {}
  }

  @visibleForTesting
  Future<String?> debugReadRawPinRecord(String studentId) =>
      _readRaw(_pinKeyFor(studentId));

  @visibleForTesting
  Future<void> debugSeedLegacyPlaintextPin(String studentId, String pin) =>
      _writeRaw(_pinKeyFor(studentId), pin);

  Duration remainingLockout(String studentId, {DateTime? now}) {
    final key = _sanitize(studentId);
    final until = _lockoutUntil[key];
    if (until == null) return Duration.zero;
    final current = now ?? DateTime.now();
    final diff = until.difference(current);
    if (diff <= Duration.zero) {
      _lockoutUntil.remove(key);
      return Duration.zero;
    }
    return diff;
  }

  int failedAttempts(String studentId) =>
      _failedAttempts[_sanitize(studentId)] ?? 0;

  void _resetAttempts(String studentId) {
    final key = _sanitize(studentId);
    _failedAttempts.remove(key);
    _lockoutUntil.remove(key);
  }

  void _recordFailure(String studentId, DateTime now) {
    final key = _sanitize(studentId);
    final next = (_failedAttempts[key] ?? 0) + 1;
    _failedAttempts[key] = next;
    if (next >= maxAttemptsBeforeLockout) {
      final over = (next - maxAttemptsBeforeLockout).clamp(0, 4);
      final seconds = min(300, 30 * (1 << over));
      _lockoutUntil[key] = now.add(Duration(seconds: seconds));
    }
  }

  Future<bool> hasPin(String studentId) async {
    final stored = await _readRaw(_pinKeyFor(studentId));
    if (stored == null) return false;
    return stored.startsWith(_hashPrefix) || isValidPin(stored);
  }

  Future<void> savePin(String studentId, String pin) async {
    if (!isValidPin(pin)) {
      throw ArgumentError('CGPA PIN must be exactly 4 digits.');
    }
    await _writeRaw(_pinKeyFor(studentId), _hashPin(pin));
    _resetAttempts(studentId);
  }

  Future<bool> verifyPin(
    String studentId,
    String pin, {
    DateTime? now,
  }) async {
    if (!isValidPin(pin)) return false;
    final current = now ?? DateTime.now();
    if (remainingLockout(studentId, now: current) > Duration.zero) {
      return false;
    }

    final stored = await _readRaw(_pinKeyFor(studentId));
    if (stored == null) return false;

    var matched = false;
    if (stored.startsWith(_hashPrefix)) {
      final parts = stored.split(':');
      if (parts.length == 3) {
        final computed = _computeHash(parts[1], pin);
        matched = _constantTimeEquals(computed, parts[2]);
      }
    } else if (isValidPin(stored)) {
      matched = _constantTimeEquals(stored, pin);
      if (matched) {
        // Migrate legacy plaintext PIN transparently on successful unlock.
        await _writeRaw(_pinKeyFor(studentId), _hashPin(pin));
      }
    }

    if (matched) {
      _resetAttempts(studentId);
      return true;
    }

    _recordFailure(studentId, current);
    return false;
  }

  Future<void> clearPin(String studentId) async {
    await _deleteRaw(_pinKeyFor(studentId));
    _resetAttempts(studentId);
  }

  Future<bool> isBiometricEnabled(String studentId) async {
    return (await _readRaw(_bioKeyFor(studentId))) == 'true';
  }

  Future<void> setBiometricEnabled(String studentId, bool enabled) async {
    await _writeRaw(_bioKeyFor(studentId), enabled ? 'true' : 'false');
  }
}
