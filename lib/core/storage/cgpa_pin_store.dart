import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Thrown when a CGPA PIN cannot be persisted to durable device storage.
class CgpaPinPersistenceException implements Exception {
  const CgpaPinPersistenceException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Stores each student's 4-digit CGPA privacy PIN (salted iterated SHA-256),
/// optional biometric preference, and brute-force lockout state durably across
/// app restarts — including on low-end Android devices with unreliable
/// Keystore / `EncryptedSharedPreferences`.
///
/// Storage design:
/// - Writes durably to app-private [SharedPreferences] (synchronous
///   `Editor.commit()` on Android) and mirrors to [FlutterSecureStorage].
/// - Only salted, 10,000-round SHA-256 `v2:` hashes (never plaintext PINs) are
///   ever mirrored to [SharedPreferences].
/// - Read-back verifies persistence on save and throws
///   [CgpaPinPersistenceException] instead of faking success in volatile RAM.
/// - Reads self-heal existing v1.0.0 Keystore-only hashed records into
///   [SharedPreferences] and transparently migrate legacy `'default'` records
///   once a real student ID resolves.
/// - Never synced to any cloud service (`allowBackup=false`,
///   `fullBackupContent=false`, and `data_extraction_rules.xml`).
class CgpaPinStore {
  CgpaPinStore({
    FlutterSecureStorage? storage,
    this._prefs,
    Future<SharedPreferences> Function()? prefsLoader,
    bool useMemoryFallbackForTest = false,
  })  : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            ),
        _prefsLoader = prefsLoader ?? SharedPreferences.getInstance,
        _useMemoryOnly = useMemoryFallbackForTest;

  static const String defaultAccountKey = 'default';
  static const String _keyPrefix = 'cgpa_pin_v1_';
  static const String _bioKeyPrefix = 'cgpa_bio_v1_';
  static const String _lockoutKeyPrefix = 'cgpa_lockout_v1_';
  static const String _hashPrefix = 'v2:';
  static const String _clearedSentinel = '__cleared__';
  static const int _hashRounds = 10000;
  static const int maxAttemptsBeforeLockout = 5;
  static const int _maxLockoutSeconds = 300;

  static final RegExp _saltHexPattern = RegExp(r'^[0-9a-f]{32}$');
  static final RegExp _digestHexPattern = RegExp(r'^[0-9a-f]{64}$');

  final FlutterSecureStorage _storage;
  SharedPreferences? _prefs;
  final Future<SharedPreferences> Function() _prefsLoader;
  final bool _useMemoryOnly;
  final Map<String, String> _memoryFallback = <String, String>{};
  final Map<String, int> _failedAttempts = <String, int>{};
  final Map<String, DateTime> _lockoutUntil = <String, DateTime>{};
  final Map<String, ({Stopwatch stopwatch, Duration initial})>
      _monotonicLockouts = <String, ({Stopwatch stopwatch, Duration initial})>{};
  final Set<String> _hydratedLockoutKeys = <String>{};
  final Random _secureRandom = Random.secure();

  static String _sanitize(String studentId) {
    final lower = studentId.trim().toLowerCase();
    if (lower.isEmpty ||
        lower == 'n/a' ||
        lower == 'na' ||
        lower == 'null' ||
        lower == 'unknown') {
      return defaultAccountKey;
    }
    final safe = lower.replaceAll(RegExp(r'[^a-z0-9_-]'), '_');
    return safe.isEmpty ? defaultAccountKey : safe;
  }

  static String _pinKeyFor(String studentId) =>
      '$_keyPrefix${_sanitize(studentId)}';

  static String _bioKeyFor(String studentId) =>
      '$_bioKeyPrefix${_sanitize(studentId)}';

  static String _lockoutKeyForSanitized(String sanitizedKey) =>
      '$_lockoutKeyPrefix$sanitizedKey';

  static bool isValidPin(String pin) => RegExp(r'^\d{4}$').hasMatch(pin);

  static bool _isValidHashedRecord(String value) {
    if (!value.startsWith(_hashPrefix)) return false;
    final parts = value.split(':');
    return parts.length == 3 &&
        _saltHexPattern.hasMatch(parts[1]) &&
        _digestHexPattern.hasMatch(parts[2]);
  }

  static bool _isValidPinRecord(String value) =>
      _isValidHashedRecord(value) || isValidPin(value);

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

  Future<SharedPreferences?> _resolvePrefs() async {
    if (_prefs != null) return _prefs;
    if (_useMemoryOnly) return null;
    try {
      final loaded = await _prefsLoader();
      _prefs = loaded;
      return loaded;
    } catch (_) {
      return null;
    }
  }

  Future<String?> _readRaw(
    String key, {
    required bool mirrorToPrefsIfValidHashOnly,
  }) async {
    if (_useMemoryOnly) {
      final value = _memoryFallback[key];
      if (value == null || value == _clearedSentinel) return null;
      return value;
    }

    final prefs = await _resolvePrefs();
    if (prefs != null) {
      try {
        final value = prefs.getString(key);
        if (value == _clearedSentinel) return null;
        if (value != null && value.isNotEmpty) return value;
      } catch (_) {}
    }

    String? secureValue;
    try {
      secureValue = await _storage.read(key: key);
    } catch (_) {
      secureValue = null;
    }

    if (secureValue != null && secureValue.isNotEmpty) {
      final canMirror = prefs != null &&
          (!mirrorToPrefsIfValidHashOnly || _isValidHashedRecord(secureValue));
      if (canMirror) {
        try {
          await prefs.setString(key, secureValue);
        } catch (_) {}
      }
      return secureValue;
    }

    return null;
  }

  Future<void> _writeRaw(
    String key,
    String value, {
    bool writeToPrefs = true,
    bool requireDurable = true,
  }) async {
    if (_useMemoryOnly) {
      _memoryFallback[key] = value;
      return;
    }

    var persisted = false;
    if (writeToPrefs) {
      final prefs = await _resolvePrefs();
      if (prefs != null) {
        try {
          final ok = await prefs.setString(key, value);
          if (ok && prefs.getString(key) == value) {
            persisted = true;
          }
        } catch (_) {}
      }
    }

    try {
      await _storage.write(key: key, value: value);
      if (!persisted) {
        if ((await _storage.read(key: key)) == value) {
          persisted = true;
        }
      }
    } catch (_) {}

    if (requireDurable && !persisted) {
      throw const CgpaPinPersistenceException(
        'Could not save CGPA PIN to device storage. Please try again.',
      );
    }
  }

  Future<void> _deleteRaw(String key) async {
    if (_useMemoryOnly) {
      _memoryFallback.remove(key);
      return;
    }

    var secureDeleted = false;
    try {
      await _storage.delete(key: key);
      secureDeleted = true;
    } catch (_) {}

    final prefs = await _resolvePrefs();
    if (prefs != null) {
      try {
        if (secureDeleted) {
          await prefs.remove(key);
        } else {
          // Tombstone prevents a stale Keystore entry from resurrecting.
          await prefs.setString(key, _clearedSentinel);
        }
      } catch (_) {}
    }
  }

  Future<String?> _readPinRecordWithMigration(String studentId) async {
    final sanitizedId = _sanitize(studentId);
    final pinKey = _pinKeyFor(sanitizedId);
    final stored = await _readRaw(pinKey, mirrorToPrefsIfValidHashOnly: true);
    if (stored != null && _isValidPinRecord(stored)) {
      return stored;
    }

    if (sanitizedId != defaultAccountKey) {
      final defaultPinKey = _pinKeyFor(defaultAccountKey);
      final fallbackStored = await _readRaw(
        defaultPinKey,
        mirrorToPrefsIfValidHashOnly: true,
      );
      if (fallbackStored != null && _isValidPinRecord(fallbackStored)) {
        final isHashed = _isValidHashedRecord(fallbackStored);
        await _writeRaw(
          pinKey,
          fallbackStored,
          writeToPrefs: isHashed,
          requireDurable: false,
        );

        final defaultBioKey = _bioKeyFor(defaultAccountKey);
        final studentBioKey = _bioKeyFor(sanitizedId);
        final defaultBio = await _readRaw(
          defaultBioKey,
          mirrorToPrefsIfValidHashOnly: false,
        );
        final studentBio = await _readRaw(
          studentBioKey,
          mirrorToPrefsIfValidHashOnly: false,
        );
        if (defaultBio == 'true' && studentBio == null) {
          await _writeRaw(studentBioKey, 'true', requireDurable: false);
        }

        // Remove default fallback only after confirming the migrated record
        // reads back under the real student ID so no PIN is ever lost.
        final migratedReadBack =
            await _readRaw(pinKey, mirrorToPrefsIfValidHashOnly: true);
        if (migratedReadBack == fallbackStored) {
          await _deleteRaw(defaultPinKey);
          await _deleteRaw(defaultBioKey);
        }
        return fallbackStored;
      }
    }

    return null;
  }

  void _hydrateLockoutFromPrefs(String sanitizedKey) {
    if (_useMemoryOnly ||
        _hydratedLockoutKeys.contains(sanitizedKey) ||
        _prefs == null) {
      return;
    }
    _hydratedLockoutKeys.add(sanitizedKey);
    try {
      final raw = _prefs!.getString(_lockoutKeyForSanitized(sanitizedKey));
      if (raw == null || raw.isEmpty) return;
      final parts = raw.split(':');
      if (parts.length != 2) return;
      final attempts = int.tryParse(parts[0]) ?? 0;
      final untilMs = int.tryParse(parts[1]) ?? 0;
      if (attempts > 0) {
        _failedAttempts[sanitizedKey] = attempts;
      }
      if (untilMs > 0) {
        _lockoutUntil[sanitizedKey] =
            DateTime.fromMillisecondsSinceEpoch(untilMs);
      }
    } catch (_) {}
  }

  @visibleForTesting
  Future<String?> debugReadRawPinRecord(String studentId) =>
      _readRaw(_pinKeyFor(studentId), mirrorToPrefsIfValidHashOnly: true);

  @visibleForTesting
  void debugExpireMonotonicLockout(String studentId) {
    _monotonicLockouts.remove(_sanitize(studentId));
  }

  @visibleForTesting
  Future<void> debugSeedLegacyPlaintextPin(String studentId, String pin) =>
      _writeRaw(
        _pinKeyFor(studentId),
        pin,
        writeToPrefs: false,
        requireDurable: false,
      );

  Duration remainingLockout(String studentId, {DateTime? now}) {
    final key = _sanitize(studentId);
    _hydrateLockoutFromPrefs(key);
    const maxLockout = Duration(seconds: _maxLockoutSeconds);

    Duration wallRemaining = Duration.zero;
    final until = _lockoutUntil[key];
    if (until != null) {
      final current = now ?? DateTime.now();
      final diff = until.difference(current);
      if (diff <= Duration.zero) {
        _lockoutUntil.remove(key);
      } else if (diff > maxLockout) {
        _lockoutUntil[key] = current.add(maxLockout);
        wallRemaining = maxLockout;
      } else {
        wallRemaining = diff;
      }
    }

    Duration monoRemaining = Duration.zero;
    final mono = _monotonicLockouts[key];
    if (mono != null) {
      final diff = mono.initial - mono.stopwatch.elapsed;
      if (diff <= Duration.zero) {
        _monotonicLockouts.remove(key);
      } else {
        monoRemaining = diff > maxLockout ? maxLockout : diff;
      }
    }

    return monoRemaining > wallRemaining ? monoRemaining : wallRemaining;
  }

  int failedAttempts(String studentId) {
    final key = _sanitize(studentId);
    _hydrateLockoutFromPrefs(key);
    return _failedAttempts[key] ?? 0;
  }

  Future<void> _resetAttempts(String studentId) async {
    final key = _sanitize(studentId);
    _hydratedLockoutKeys.add(key);
    _failedAttempts.remove(key);
    _lockoutUntil.remove(key);
    _monotonicLockouts.remove(key);
    if (_useMemoryOnly) return;
    final prefs = await _resolvePrefs();
    if (prefs != null) {
      try {
        await prefs.remove(_lockoutKeyForSanitized(key));
      } catch (_) {}
    }
  }

  Future<void> _recordFailure(String studentId, DateTime now) async {
    final key = _sanitize(studentId);
    _hydrateLockoutFromPrefs(key);
    final next = (_failedAttempts[key] ?? 0) + 1;
    _failedAttempts[key] = next;
    DateTime? until;
    if (next >= maxAttemptsBeforeLockout) {
      final over = (next - maxAttemptsBeforeLockout).clamp(0, 4);
      final seconds = min(_maxLockoutSeconds, 30 * (1 << over));
      final duration = Duration(seconds: seconds);
      until = now.add(duration);
      _lockoutUntil[key] = until;
      _monotonicLockouts[key] = (
        stopwatch: Stopwatch()..start(),
        initial: duration,
      );
    } else {
      until = _lockoutUntil[key];
    }
    if (_useMemoryOnly) return;
    final prefs = await _resolvePrefs();
    if (prefs != null) {
      try {
        final untilMs = until?.millisecondsSinceEpoch ?? 0;
        await prefs.setString(_lockoutKeyForSanitized(key), '$next:$untilMs');
      } catch (_) {}
    }
  }

  Future<bool> hasPin(String studentId) async {
    await _resolvePrefs();
    final stored = await _readPinRecordWithMigration(studentId);
    return stored != null && _isValidPinRecord(stored);
  }

  Future<void> savePin(String studentId, String pin) async {
    if (!isValidPin(pin)) {
      throw ArgumentError('CGPA PIN must be exactly 4 digits.');
    }
    await _writeRaw(_pinKeyFor(studentId), _hashPin(pin));
    await _resetAttempts(studentId);
  }

  Future<bool> verifyPin(
    String studentId,
    String pin, {
    DateTime? now,
  }) async {
    if (!isValidPin(pin)) return false;
    await _resolvePrefs();
    final current = now ?? DateTime.now();
    if (remainingLockout(studentId, now: current) > Duration.zero) {
      return false;
    }

    final stored = await _readPinRecordWithMigration(studentId);
    if (stored == null) return false;

    var matched = false;
    if (_isValidHashedRecord(stored)) {
      final parts = stored.split(':');
      final computed = _computeHash(parts[1], pin);
      matched = _constantTimeEquals(computed, parts[2]);
    } else if (isValidPin(stored)) {
      matched = _constantTimeEquals(stored, pin);
      if (matched) {
        // Migrate legacy plaintext PIN transparently on successful unlock.
        await _writeRaw(
          _pinKeyFor(studentId),
          _hashPin(pin),
          requireDurable: false,
        );
      }
    }

    if (matched) {
      await _resetAttempts(studentId);
      return true;
    }

    await _recordFailure(studentId, current);
    return false;
  }

  Future<void> clearPin(String studentId) async {
    await _deleteRaw(_pinKeyFor(studentId));
    await _deleteRaw(_bioKeyFor(studentId));
    await _resetAttempts(studentId);
  }

  Future<bool> isBiometricEnabled(String studentId) async {
    return (await _readRaw(
          _bioKeyFor(studentId),
          mirrorToPrefsIfValidHashOnly: false,
        )) ==
        'true';
  }

  Future<void> setBiometricEnabled(String studentId, bool enabled) async {
    await _writeRaw(
      _bioKeyFor(studentId),
      enabled ? 'true' : 'false',
      requireDurable: false,
    );
  }
}
