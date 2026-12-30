import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Saved credential record kept exclusively in Android Keystore-backed storage.
class StoredCredentials {
  const StoredCredentials({
    required this.studentId,
    required this.password,
  });

  final String studentId;
  final String password;
}

/// Wraps [FlutterSecureStorage] for encrypted session tokens on device.
class SecureCredentialStore {
  SecureCredentialStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  static const String _keyStudentId = 'iums_student_id';
  static const String _keyPassword = 'iums_password';
  static const String _keyAccessToken = 'iums_access_token';
  static const String _keyRawTokenJson = 'iums_raw_token_json';

  final FlutterSecureStorage _storage;
  Future<void> _sessionTokenWrites = Future<void>.value();

  Future<void> _writeSessionToken(Future<void> Function() write) {
    final next = _sessionTokenWrites.then((_) => write());
    _sessionTokenWrites = next.catchError((Object _) {});
    return next;
  }

  Future<void> saveSessionToken({
    required String accessToken,
    String? rawTokenJson,
  }) => _writeSessionToken(() async {
    await _storage.write(key: _keyAccessToken, value: accessToken);
    if (rawTokenJson != null && rawTokenJson.isNotEmpty) {
      await _storage.write(key: _keyRawTokenJson, value: rawTokenJson);
    }
  });

  Future<String?> readAccessToken() async {
    final token = await _storage.read(key: _keyAccessToken);
    if (token == null || token.trim().isEmpty) return null;
    return token.trim();
  }

  Future<String?> readRawTokenJson() async {
    final raw = await _storage.read(key: _keyRawTokenJson);
    if (raw == null || raw.trim().isEmpty) return null;
    return raw;
  }

  Future<void> clearSessionToken() => _writeSessionToken(() async {
    await _storage.delete(key: _keyAccessToken);
    await _storage.delete(key: _keyRawTokenJson);
  });

  Future<void> saveCredentials({
    required String studentId,
    required String password,
  }) async {
    await _storage.write(key: _keyStudentId, value: studentId);
    await _storage.write(key: _keyPassword, value: password);
  }

  Future<StoredCredentials?> readCredentials() async {
    final studentId = await _storage.read(key: _keyStudentId);
    final password = await _storage.read(key: _keyPassword);
    if (studentId == null ||
        studentId.isEmpty ||
        password == null ||
        password.isEmpty) {
      return null;
    }
    return StoredCredentials(studentId: studentId, password: password);
  }

  Future<void> clearCredentials() async {
    await _storage.delete(key: _keyStudentId);
    await _storage.delete(key: _keyPassword);
  }

  Future<void> clearAll() async {
    await clearSessionToken();
    await clearCredentials();
  }
}
