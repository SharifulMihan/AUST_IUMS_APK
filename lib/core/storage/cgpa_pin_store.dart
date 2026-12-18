import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Stores each student's 4-digit CGPA privacy PIN and optional biometric
/// preference securely in Android Keystore-backed encrypted local storage.
///
/// - Never synced to any cloud service.
/// - Keyed per student ID so multiple accounts never conflict.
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

  final FlutterSecureStorage _storage;
  final bool _useMemoryOnly;
  final Map<String, String> _memoryFallback = <String, String>{};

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

  Future<bool> hasPin(String studentId) async {
    final stored = await _readRaw(_pinKeyFor(studentId));
    return stored != null && isValidPin(stored);
  }

  Future<void> savePin(String studentId, String pin) async {
    if (!isValidPin(pin)) {
      throw ArgumentError('CGPA PIN must be exactly 4 digits.');
    }
    await _writeRaw(_pinKeyFor(studentId), pin);
  }

  Future<bool> verifyPin(String studentId, String pin) async {
    if (!isValidPin(pin)) return false;
    final stored = await _readRaw(_pinKeyFor(studentId));
    if (stored == null) return false;
    return stored == pin;
  }

  Future<bool> isBiometricEnabled(String studentId) async {
    return (await _readRaw(_bioKeyFor(studentId))) == 'true';
  }

  Future<void> setBiometricEnabled(String studentId, bool enabled) async {
    await _writeRaw(_bioKeyFor(studentId), enabled ? 'true' : 'false');
  }
}
