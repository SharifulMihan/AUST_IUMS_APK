import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import '../../features/shared/domain/models/payment_models.dart';
import '../../features/shared/domain/models/result_models.dart';
import '../../features/shared/domain/models/routine_models.dart';
import '../../features/shared/domain/models/student_profile.dart';
import '../utils/json_parse.dart';

/// A cached, versioned snapshot along with the timestamp it was last synced.
class CachedSnapshot<T> {
  const CachedSnapshot({
    required this.data,
    required this.syncedAt,
    required this.schemaVersion,
  });

  final T data;
  final DateTime syncedAt;
  final int schemaVersion;
}

/// Encrypted local snapshot cache for IUMS student data (`profile`, `results`,
/// `payments`, `routine`, and `profilePhoto`).
///
/// - Small JSON snapshots are stored in Android Keystore-backed
///   [FlutterSecureStorage] (`encryptedSharedPreferences: true`).
/// - Binary profile photos are stored in an authenticated encrypted file
///   (`HMAC-SHA256` keystream + Encrypt-then-MAC tag) inside app documents
///   using a 256-bit random key stored in [FlutterSecureStorage].
class SnapshotCache {
  SnapshotCache({
    FlutterSecureStorage? storage,
    Future<Directory> Function()? directoryProvider,
  })  : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            ),
        _directoryProvider = directoryProvider ?? getApplicationDocumentsDirectory;

  static const int currentSchemaVersion = 1;

  static const String _keyProfile = 'snapshot_profile_v1';
  static const String _keyResults = 'snapshot_results_v1';
  static const String _keyPayments = 'snapshot_payments_v1';
  static const String _keyRoutine = 'snapshot_routine_v1';
  static const String _keyPhotoKey = 'snapshot_photo_cipher_key_v1';
  static const String _keyLatestSyncedMs = 'snapshot_latest_synced_ms_v1';
  static const String _photoFileName = 'profile_photo_v1.enc';

  final FlutterSecureStorage _storage;
  final Future<Directory> Function() _directoryProvider;

  static String? _normalizeStudentId(String? studentId) {
    final clean = studentId?.trim() ?? '';
    final lower = clean.toLowerCase();
    if (clean.isEmpty ||
        lower == 'n/a' ||
        lower == 'na' ||
        lower == 'null' ||
        lower == 'unknown') {
      return null;
    }
    return clean;
  }

  // ── Profile ───────────────────────────────────────────────────────────────

  Future<CachedSnapshot<StudentProfile>?> readProfile({String? studentId}) =>
      _readEnvelope<StudentProfile>(
        _keyProfile,
        (raw) => StudentProfile.fromJson(JsonParse.asMap(raw)),
        studentId: studentId,
      );

  Future<void> writeProfile(
    StudentProfile profile, {
    DateTime? syncedAt,
    String? studentId,
  }) =>
      _writeEnvelope(
        _keyProfile,
        profile.toJson(),
        syncedAt: syncedAt,
        studentId: studentId ?? profile.id,
      );

  /// Returns the student ID embedded in the cached profile envelope, if any.
  Future<String?> readCachedStudentId() async {
    try {
      final raw = await _storage.read(key: _keyProfile);
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return _normalizeStudentId(JsonParse.asString(decoded['studentId']));
    } catch (_) {
      return null;
    }
  }

  // ── Results / CGPA ────────────────────────────────────────────────────────

  Future<CachedSnapshot<AcademicResults>?> readResults({String? studentId}) =>
      _readEnvelope<AcademicResults>(
        _keyResults,
        (raw) => AcademicResults.fromJson(JsonParse.asMap(raw)),
        studentId: studentId,
      );

  Future<void> writeResults(
    AcademicResults results, {
    DateTime? syncedAt,
    String? studentId,
  }) =>
      _writeEnvelope(
        _keyResults,
        results.toJson(),
        syncedAt: syncedAt,
        studentId: studentId,
      );

  // ── Payments ──────────────────────────────────────────────────────────────

  Future<CachedSnapshot<PaymentSummary>?> readPayments({String? studentId}) =>
      _readEnvelope<PaymentSummary>(
        _keyPayments,
        (raw) => PaymentSummary.fromJson(JsonParse.asMap(raw)),
        studentId: studentId,
      );

  Future<void> writePayments(
    PaymentSummary summary, {
    DateTime? syncedAt,
    String? studentId,
  }) =>
      _writeEnvelope(
        _keyPayments,
        summary.toJson(),
        syncedAt: syncedAt,
        studentId: studentId,
      );

  // ── Routine ───────────────────────────────────────────────────────────────

  Future<CachedSnapshot<List<RoutineClass>>?> readRoutine({String? studentId}) =>
      _readEnvelope<List<RoutineClass>>(
        _keyRoutine,
        (raw) => JsonParse.asMapList(raw)
            .map(RoutineClass.fromJson)
            .toList(growable: false),
        studentId: studentId,
      );

  Future<void> writeRoutine(
    List<RoutineClass> routine, {
    DateTime? syncedAt,
    String? studentId,
  }) =>
      _writeEnvelope(
        _keyRoutine,
        routine.map((r) => r.toJson()).toList(growable: false),
        syncedAt: syncedAt,
        studentId: studentId,
      );

  // ── Encrypted Profile Photo File ──────────────────────────────────────────

  Future<CachedSnapshot<Uint8List>?> readProfilePhoto(String studentId) async {
    try {
      final keyBytes = await _readExistingPhotoKey();
      if (keyBytes == null) return null;

      final file = await _photoFile();
      if (!await file.exists()) return null;

      final encrypted = await file.readAsBytes();
      final input = (encrypted, keyBytes, studentId);
      return encrypted.length >= 16384
          ? await compute(_decodePhoto, input)
          : _decodePhoto(input);
    } catch (_) {
      return null;
    }
  }

  static CachedSnapshot<Uint8List>? _decodePhoto(
    (Uint8List, Uint8List, String) input,
  ) {
    final (encrypted, keyBytes, studentId) = input;
    try {
      final plaintext = _decryptBytes(encrypted, keyBytes);
      if (plaintext == null) return null;

      final decoded = jsonDecode(utf8.decode(plaintext));
      if (decoded is! Map) return null;
      final map = decoded.map((k, v) => MapEntry(k.toString(), v));

      final schemaVersion = JsonParse.asInt(map['schemaVersion']);
      if (schemaVersion != currentSchemaVersion) return null;

      final storedStudentId = JsonParse.asString(map['studentId']);
      if (studentId.trim().isNotEmpty &&
          storedStudentId.isNotEmpty &&
          storedStudentId != studentId.trim()) {
        return null;
      }

      final syncedAt = DateTime.tryParse(JsonParse.asString(map['syncedAt']));
      final b64 = JsonParse.asString(map['data']);
      if (syncedAt == null || b64.isEmpty) return null;

      return CachedSnapshot<Uint8List>(
        data: base64Decode(b64),
        syncedAt: syncedAt,
        schemaVersion: schemaVersion,
      );
    } catch (_) {
      return null;
    }
  }

  static Uint8List _encodePhoto((Uint8List, Uint8List, String, DateTime) input) {
    final (bytes, keyBytes, studentId, now) = input;
    final envelope = jsonEncode(<String, dynamic>{
      'schemaVersion': currentSchemaVersion,
      'syncedAt': now.toIso8601String(),
      'studentId': studentId.trim(),
      'data': base64Encode(bytes),
    });
    return _encryptBytes(Uint8List.fromList(utf8.encode(envelope)), keyBytes);
  }

  Future<void> writeProfilePhoto(
    String studentId,
    Uint8List bytes, {
    DateTime? syncedAt,
  }) async {
    if (bytes.isEmpty) return;
    try {
      final now = (syncedAt ?? DateTime.now()).toUtc();
      final keyBytes = await _getOrCreatePhotoKey();
      final input = (bytes, keyBytes, studentId, now);
      final encrypted = bytes.length >= 16384
          ? await compute(_encodePhoto, input)
          : _encodePhoto(input);
      final file = await _photoFile();
      await file.parent.create(recursive: true);
      await file.writeAsBytes(encrypted, flush: true);
      await _recordLatestSyncedAt(now);
    } catch (_) {}
  }

  // ── Metadata & Cleanup ────────────────────────────────────────────────────

  Future<DateTime?> readLatestSyncedAt() async {
    try {
      final raw = await _storage.read(key: _keyLatestSyncedMs);
      final ms = int.tryParse(raw ?? '');
      if (ms != null && ms > 0) {
        return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
      }
    } catch (_) {}

    DateTime? newest;
    for (final key in const <String>[
      _keyProfile,
      _keyResults,
      _keyPayments,
      _keyRoutine,
    ]) {
      final dt = await _readEnvelopeTimestamp(key);
      if (dt != null && (newest == null || dt.isAfter(newest))) {
        newest = dt;
      }
    }
    return newest;
  }

  Future<void> clearAll() async {
    var hadPhotoKey = false;
    try {
      hadPhotoKey = (await _storage.read(key: _keyPhotoKey)) != null;
    } catch (_) {}

    for (final key in const <String>[
      _keyProfile,
      _keyResults,
      _keyPayments,
      _keyRoutine,
      _keyPhotoKey,
      _keyLatestSyncedMs,
    ]) {
      try {
        await _storage.delete(key: key);
      } catch (_) {}
    }
    if (hadPhotoKey) {
      try {
        final file = await _photoFile();
        if (file.existsSync()) {
          file.deleteSync();
        }
      } catch (_) {}
    }
  }

  Future<void> clearRoutine() async {
    try {
      await _storage.delete(key: _keyRoutine);
    } catch (_) {}
  }

  // ── Internal Envelope Helpers ─────────────────────────────────────────────

  Future<CachedSnapshot<T>?> _readEnvelope<T>(
    String key,
    T Function(dynamic rawData) decoder, {
    String? studentId,
  }) async {
    try {
      final raw = await _storage.read(key: key);
      if (raw == null || raw.trim().isEmpty) return null;

      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final map = decoded.map((k, v) => MapEntry(k.toString(), v));

      final schemaVersion = JsonParse.asInt(map['schemaVersion']);
      if (schemaVersion != currentSchemaVersion) return null;

      final expectedId = _normalizeStudentId(studentId);
      final storedId = _normalizeStudentId(JsonParse.asString(map['studentId']));
      if (expectedId != null && storedId != null && storedId != expectedId) {
        return null;
      }

      final syncedAt = DateTime.tryParse(JsonParse.asString(map['syncedAt']));
      if (syncedAt == null || !map.containsKey('data')) return null;

      return CachedSnapshot<T>(
        data: decoder(map['data']),
        syncedAt: syncedAt,
        schemaVersion: schemaVersion,
      );
    } catch (_) {
      return null;
    }
  }

  Future<DateTime?> _readEnvelopeTimestamp(String key) async {
    try {
      final raw = await _storage.read(key: key);
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return DateTime.tryParse(JsonParse.asString(decoded['syncedAt']));
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeEnvelope(
    String key,
    Object data, {
    DateTime? syncedAt,
    String? studentId,
  }) async {
    final now = (syncedAt ?? DateTime.now()).toUtc();
    final cleanStudentId = _normalizeStudentId(studentId);
    final encoded = jsonEncode(<String, dynamic>{
      'schemaVersion': currentSchemaVersion,
      'syncedAt': now.toIso8601String(),
      'studentId': ?cleanStudentId,
      'data': data,
    });
    await _storage.write(key: key, value: encoded);
    await _recordLatestSyncedAt(now);
  }

  Future<void> _recordLatestSyncedAt(DateTime at) async {
    try {
      final existingRaw = await _storage.read(key: _keyLatestSyncedMs);
      final existingMs = int.tryParse(existingRaw ?? '') ?? 0;
      final nextMs = at.millisecondsSinceEpoch;
      if (nextMs > existingMs) {
        await _storage.write(
          key: _keyLatestSyncedMs,
          value: nextMs.toString(),
        );
      }
    } catch (_) {}
  }

  // ── Internal Authenticated Stream Cipher (Encrypt-then-MAC) ───────────────

  Future<File> _photoFile() async {
    final dir = await _directoryProvider();
    return File('${dir.path}${Platform.pathSeparator}cache${Platform.pathSeparator}$_photoFileName');
  }

  Future<Uint8List?> _readExistingPhotoKey() async {
    final raw = await _storage.read(key: _keyPhotoKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final bytes = base64Decode(raw);
      return bytes.length == 32 ? bytes : null;
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List> _getOrCreatePhotoKey() async {
    final existing = await _readExistingPhotoKey();
    if (existing != null) return existing;

    final random = Random.secure();
    final key = Uint8List.fromList(
      List<int>.generate(32, (_) => random.nextInt(256)),
    );
    await _storage.write(key: _keyPhotoKey, value: base64Encode(key));
    return key;
  }

  static Uint8List _deriveSubkey(Uint8List masterKey, String purpose) {
    final digest = Hmac(sha256, masterKey).convert(utf8.encode(purpose));
    return Uint8List.fromList(digest.bytes);
  }

  static Uint8List _xorKeystream(
    Uint8List input,
    Uint8List encKey,
    Uint8List nonce,
  ) {
    final out = Uint8List(input.length);
    final hmac = Hmac(sha256, encKey);
    final blockInput = Uint8List(nonce.length + 4);
    blockInput.setRange(0, nonce.length, nonce);

    var offset = 0;
    var counter = 0;
    while (offset < input.length) {
      blockInput[nonce.length] = (counter >> 24) & 0xff;
      blockInput[nonce.length + 1] = (counter >> 16) & 0xff;
      blockInput[nonce.length + 2] = (counter >> 8) & 0xff;
      blockInput[nonce.length + 3] = counter & 0xff;

      final keystream = hmac.convert(blockInput).bytes;
      final chunk = min(keystream.length, input.length - offset);
      for (var i = 0; i < chunk; i++) {
        out[offset + i] = input[offset + i] ^ keystream[i];
      }
      offset += chunk;
      counter++;
    }
    return out;
  }

  /// Wire format: `[16-byte nonce][ciphertext][32-byte HMAC-SHA256 tag]`.
  static Uint8List _encryptBytes(Uint8List plaintext, Uint8List masterKey) {
    final random = Random.secure();
    final nonce = Uint8List.fromList(
      List<int>.generate(16, (_) => random.nextInt(256)),
    );
    final encKey = _deriveSubkey(masterKey, 'photo-enc-v1');
    final macKey = _deriveSubkey(masterKey, 'photo-mac-v1');

    final ciphertext = _xorKeystream(plaintext, encKey, nonce);
    final macPayload = Uint8List(nonce.length + ciphertext.length)
      ..setRange(0, nonce.length, nonce)
      ..setRange(nonce.length, nonce.length + ciphertext.length, ciphertext);
    final tag = Uint8List.fromList(Hmac(sha256, macKey).convert(macPayload).bytes);

    return Uint8List(macPayload.length + tag.length)
      ..setRange(0, macPayload.length, macPayload)
      ..setRange(macPayload.length, macPayload.length + tag.length, tag);
  }

  static Uint8List? _decryptBytes(Uint8List payload, Uint8List masterKey) {
    if (payload.length < 16 + 32) return null;
    final macPayloadLen = payload.length - 32;
    final nonce = payload.sublist(0, 16);
    final ciphertext = payload.sublist(16, macPayloadLen);
    final providedTag = payload.sublist(macPayloadLen);

    final encKey = _deriveSubkey(masterKey, 'photo-enc-v1');
    final macKey = _deriveSubkey(masterKey, 'photo-mac-v1');
    final expectedTag =
        Hmac(sha256, macKey).convert(payload.sublist(0, macPayloadLen)).bytes;

    if (expectedTag.length != providedTag.length) return null;
    var diff = 0;
    for (var i = 0; i < expectedTag.length; i++) {
      diff |= expectedTag[i] ^ providedTag[i];
    }
    if (diff != 0) return null;

    return _xorKeystream(ciphertext, encKey, nonce);
  }
}
