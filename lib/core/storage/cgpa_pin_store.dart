import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../network/cgpa_pin_api.dart';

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
/// - Existing account-scoped records sync without asking for the PIN.
/// - Local verification remains available when the online service is unreachable.
/// - Android backup exclusions protect local verifiers and biometric consent.
class CgpaPinStore {
  CgpaPinStore({
    FlutterSecureStorage? storage,
    this._prefs,
    Future<SharedPreferences> Function()? prefsLoader,
    bool useMemoryFallbackForTest = false,
    this.onlineRequest,
  })  : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            ),
        _prefsLoader = prefsLoader ?? SharedPreferences.getInstance,
        _useMemoryOnly = useMemoryFallbackForTest;

  final CgpaPinRequest? onlineRequest;
  final Map<String, String> _verifiedRevisions = {};
  final Map<String, Future<void>> _pendingMigrations = {};
  final Set<String> _migrationResolved = {};
  final Map<String, String> _legacySalts = {};

  bool get usesOnlinePin => onlineRequest != null;

  Future<({int status, Map<String, dynamic> data})> _remote(
    String studentId,
    String operation, [
    Map<String, String> fields = const {},
  ]) async {
    if (_sanitize(studentId) == defaultAccountKey) {
      throw const CgpaPinPersistenceException(
        'Could not check your saved PIN. Connect to IUMS and try again.',
      );
    }
    try {
      final result = await onlineRequest!(
        studentId,
        operation,
        fields,
      ).timeout(const Duration(seconds: 20));
      if (result.status < 500) return result;
    } catch (_) {}
    throw const CgpaPinPersistenceException(
      'CGPA PIN service is unavailable. Check your connection and try again.',
    );
  }

  Future<({bool exists, String? revision})> _status(String studentId) async {
    final result = await _remote(studentId, 'status');
    if (result.status != 200 || result.data['exists'] is! bool) {
      throw const CgpaPinPersistenceException(
        'Could not check your saved PIN. Connect to IUMS and try again.',
      );
    }
    final revision = result.data['revision'] as String?;
    _rememberLegacySalt(studentId, result.data);
    return (exists: result.data['exists'] == true, revision: revision);
  }

  void _rememberLegacySalt(String studentId, Map<String, dynamic> data) {
    final salt = data['legacySalt'];
    if (salt is String && _saltHexPattern.hasMatch(salt)) {
      _legacySalts[_sanitize(studentId)] = salt;
    } else {
      _legacySalts.remove(_sanitize(studentId));
    }
  }

  Future<({int status, Map<String, dynamic> data})> _sendPinProof(
    String studentId,
    String operation,
    String pin, {
    String? nextPin,
  }) async {
    Future<({int status, Map<String, dynamic> data})> send() {
      final salt = _legacySalts[_sanitize(studentId)];
      return _remote(studentId, operation, {
        'next': ?nextPin,
        if (salt == null) 'pin': pin,
        if (salt != null) ...{
          'legacySalt': salt,
          'legacyDigest': _computeHash(salt, pin),
        },
      });
    }

    final result = await send();
    if (result.status != 409 || result.data['proofChanged'] != true) return result;
    _rememberLegacySalt(studentId, result.data);
    return send();
  }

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
      _monotonicLockouts =
      <String, ({Stopwatch stopwatch, Duration initial})>{};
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

  static String _revisionKeyFor(String studentId) =>
      'cgpa_cloud_revision_${_sanitize(studentId)}';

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
    final saltBytes = List<int>.generate(16, (_) => _secureRandom.nextInt(256));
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

    if (onlineRequest == null && sanitizedId != defaultAccountKey) {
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
        final migratedReadBack = await _readRaw(
          pinKey,
          mirrorToPrefsIfValidHashOnly: true,
        );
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
        _lockoutUntil[sanitizedKey] = DateTime.fromMillisecondsSinceEpoch(
          untilMs,
        );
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
    final stored = await _readPinRecordWithMigration(studentId);
    if (stored != null) {
      unawaited(syncExistingPin(studentId));
      return true;
    }
    if (!usesOnlinePin) return false;
    return (await _status(studentId)).exists;
  }

  Future<void> syncExistingPin(String studentId) {
    final id = studentId.trim().toLowerCase();
    // The exact local account must own the PIN before it can be uploaded.
    if (!usesOnlinePin ||
        id == defaultAccountKey ||
        id != _sanitize(id) ||
        _migrationResolved.contains(id)) {
      return Future<void>.value();
    }
    return _pendingMigrations.putIfAbsent(
      id,
      () => _migrateLocalPin(id).whenComplete(() {
        _pendingMigrations.remove(id);
      }),
    );
  }

  Future<void> _migrateLocalPin(String studentId) async {
    if (await _localRevision(studentId) != null) {
      _migrationResolved.add(studentId);
      return;
    }
    final stored = await _readPinRecordWithMigration(studentId);
    if (stored == null) return;
    try {
      final record = _isValidHashedRecord(stored) ? stored : _hashPin(stored);
      final parts = record.split(':');
      final result = await _remote(studentId, 'migrate', {
        'legacySalt': parts[1],
        'legacyDigest': parts[2],
      });
      final revision = result.data['revision'];
      if (result.status == 200 && revision is String) {
        if (await _readPinRecordWithMigration(studentId) != stored) return;
        if (!_isValidHashedRecord(stored)) {
          await _writeRaw(_pinKeyFor(studentId), record);
        }
        await _rememberLocalRevision(studentId, revision);
        _rememberLegacySalt(studentId, {'legacySalt': parts[1]});
        _migrationResolved.add(studentId);
      } else if (result.status == 409 && revision is String) {
        // A cloud PIN or an intentional reset already exists.
        _migrationResolved.add(studentId);
        _rememberLegacySalt(studentId, result.data);
        if (result.data['exists'] == false &&
            await _readPinRecordWithMigration(studentId) == stored) {
          await clearPin(studentId);
        }
      }
    } on CgpaPinPersistenceException {
      // Keep the device record usable and retry on the next check.
    }
  }

  Future<String?> _localRevision(String studentId) => _readRaw(
        _revisionKeyFor(studentId),
        mirrorToPrefsIfValidHashOnly: false,
      );

  Future<void> _rememberLocalRevision(String studentId, String revision) =>
      _writeRaw(_revisionKeyFor(studentId), revision, requireDurable: false);

  Future<void> _cacheVerifiedPin(
      String studentId, String pin, String revision) async {
    if (await _localRevision(studentId) != revision ||
        await _readPinRecordWithMigration(studentId) == null) {
      final verifier = _hashPin(pin);
      await _writeRaw(_pinKeyFor(studentId), verifier, requireDurable: false);
      if (await _readPinRecordWithMigration(studentId) == verifier) {
        await _rememberLocalRevision(studentId, revision);
      }
    }
    await _resetAttempts(studentId);
  }

  Future<void> savePin(
    String studentId,
    String pin, {
    String? currentPin,
  }) async {
    if (!isValidPin(pin)) {
      throw ArgumentError('CGPA PIN must be exactly 4 digits.');
    }
    if (usesOnlinePin) {
      if (currentPin != null) await syncExistingPin(studentId);
      final result = currentPin == null
          ? await _remote(studentId, 'create', {'pin': pin})
          : await _sendPinProof(studentId, 'change', currentPin, nextPin: pin);
      _checkMutation(studentId, result);
      _legacySalts.remove(_sanitize(studentId));
      await _cacheVerifiedPin(
          studentId, pin, result.data['revision'] as String);
      return;
    }
    if (currentPin != null && !await _verifyLocalPin(studentId, currentPin)) {
      throw const CgpaPinPersistenceException('Current PIN is incorrect.');
    }
    await _writeRaw(_pinKeyFor(studentId), _hashPin(pin));
    await _resetAttempts(studentId);
  }

  Future<bool> verifyPin(String studentId, String pin, {DateTime? now}) async {
    if (!usesOnlinePin) {
      return _verifyLocalPin(studentId, pin, now: now);
    }
    if (!isValidPin(pin)) return false;
    await _resolvePrefs();
    if (remainingLockout(studentId, now: now) > Duration.zero) return false;
    final local = await _readPinRecordWithMigration(studentId);
    if (local != null &&
        !_migrationResolved.contains(_sanitize(studentId)) &&
        await _localRevision(studentId) == null) {
      unawaited(syncExistingPin(studentId));
      return _verifyLocalPin(studentId, pin, now: now);
    }
    final request = _sendPinProof(studentId, 'verify', pin);
    final ({int status, Map<String, dynamic> data}) result;
    try {
      result = local == null
          ? await request
          : await request.timeout(const Duration(seconds: 2));
    } on TimeoutException {
      return _verifyLocalPin(studentId, pin, now: now);
    } on CgpaPinPersistenceException {
      if (local != null) return _verifyLocalPin(studentId, pin, now: now);
      rethrow;
    }
    if (result.status == 401 ||
        result.status == 403 ||
        (result.status == 404 && result.data['code'] != 'pin_missing')) {
      if (local != null) return _verifyLocalPin(studentId, pin, now: now);
    }
    if (result.status == 404 && result.data['code'] == 'pin_missing') {
      if (result.data['revision'] is String) await clearPin(studentId);
      throw const CgpaPinPersistenceException(
        'Your cloud PIN was reset. Reopen the CGPA lock to continue.',
      );
    }
    _rememberLockout(studentId, result.data);
    if (result.status == 422 || result.status == 429) {
      final revision = await _localRevision(studentId);
      if (revision != null &&
          result.data['revision'] is String &&
          result.data['revision'] != revision) {
        await clearPin(studentId);
      }
      return false;
    }
    _checkMutation(studentId, result);
    await _cacheVerifiedPin(studentId, pin, result.data['revision'] as String);
    return true;
  }

  void _rememberLockout(String studentId, Map<String, dynamic> data) {
    final until = data['lockedUntil'];
    if (until is int) {
      _lockoutUntil[_sanitize(studentId)] = DateTime.fromMillisecondsSinceEpoch(
        until,
      );
    }
  }

  void _checkMutation(
    String studentId,
    ({int status, Map<String, dynamic> data}) result,
  ) {
    if (result.status == 200 && result.data['revision'] is String) {
      _verifiedRevisions[_sanitize(studentId)] =
          result.data['revision'] as String;
      return;
    }
    throw CgpaPinPersistenceException(switch (result.status) {
      409 => 'A PIN already exists. Reopen the CGPA lock and enter your PIN.',
      422 => 'Current PIN is incorrect.',
      429 => 'Too many attempts. Try again later.',
      _ =>
        'Could not update your CGPA PIN. Check your IUMS session and try again.',
    });
  }

  Future<void> resetOnlinePin(String studentId, String password) async {
    final result = await _remote(studentId, 'reset', {'password': password});
    if (result.status == 403) {
      throw const CgpaPinPersistenceException(
        'IUMS could not confirm your password. Check your account and try again.',
      );
    }
    _checkMutation(studentId, result);
    _verifiedRevisions.remove(_sanitize(studentId));
  }

  Future<bool> _verifyLocalPin(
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
    await _deleteRaw(_revisionKeyFor(studentId));
    await _resetAttempts(studentId);
  }

  Future<String?> _readBiometricConsent(String studentId) => _readRaw(
        _bioKeyFor(studentId),
        mirrorToPrefsIfValidHashOnly: false,
      );

  /// A restored online PIN can outlive the local fingerprint preference.
  Future<bool> isBiometricConsentMissing(String studentId) async =>
      usesOnlinePin && await _readBiometricConsent(studentId) == null;

  Future<bool> isBiometricEnabled(String studentId) async {
    final consent = await _readBiometricConsent(studentId);
    if (!usesOnlinePin) return consent == 'true';
    if (consent == null ||
        (consent != 'true' && !consent.startsWith('revision:'))) {
      return false;
    }
    final local = await _readPinRecordWithMigration(studentId);
    final revision = await _localRevision(studentId);
    final acceptedRevision =
        consent == 'true' ? revision : consent.substring(9);
    if (acceptedRevision == null &&
        !_migrationResolved.contains(_sanitize(studentId))) {
      return local != null;
    }
    final canUseLocally =
        local != null && (consent == 'true' || acceptedRevision == revision);
    try {
      final status =
          await _status(studentId).timeout(const Duration(seconds: 2));
      return status.exists && status.revision == acceptedRevision;
    } on TimeoutException {
      return canUseLocally;
    } on CgpaPinPersistenceException {
      return canUseLocally;
    }
  }

  Future<void> setBiometricEnabled(String studentId, bool enabled) async {
    final revision = _verifiedRevisions[_sanitize(studentId)];
    if (usesOnlinePin &&
        enabled &&
        revision == null &&
        await _readPinRecordWithMigration(studentId) == null) {
      throw const CgpaPinPersistenceException(
        'Unlock CGPA with your PIN before enabling fingerprint.',
      );
    }
    try {
      await _writeRaw(
        _bioKeyFor(studentId),
        enabled ? (revision != null ? 'revision:$revision' : 'true') : 'false',
      );
    } on CgpaPinPersistenceException {
      throw const CgpaPinPersistenceException(
        'Could not save your fingerprint preference. Please try again.',
      );
    }
  }
}

/// In-memory CGPA PIN store for Guest/Demo mode with a visible preset PIN.
class DemoCgpaPinStore extends CgpaPinStore {
  DemoCgpaPinStore({String initialPin = '1234'})
      : _pin = initialPin,
        super(useMemoryFallbackForTest: true);

  String _pin;

  String get currentDemoPin => _pin;

  @override
  bool get usesOnlinePin => false;

  @override
  Future<bool> hasPin(String studentId) async => true;

  @override
  Future<bool> verifyPin(String studentId, String pin, {DateTime? now}) async =>
      CgpaPinStore.isValidPin(pin) && pin == _pin;

  @override
  Future<void> savePin(
    String studentId,
    String pin, {
    String? currentPin,
  }) async {
    if (!CgpaPinStore.isValidPin(pin)) {
      throw ArgumentError('CGPA PIN must be exactly 4 digits.');
    }
    if (currentPin != null && currentPin != _pin) {
      throw const CgpaPinPersistenceException('Current PIN is incorrect.');
    }
    _pin = pin;
  }

  @override
  Future<void> clearPin(String studentId) async {
    _pin = '1234';
  }

  @override
  Future<bool> isBiometricEnabled(String studentId) async => false;

  @override
  Future<void> setBiometricEnabled(String studentId, bool enabled) async {}

  @override
  Duration remainingLockout(String studentId, {DateTime? now}) => Duration.zero;
}
