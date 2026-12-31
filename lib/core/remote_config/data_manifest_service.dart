import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'package:path_provider/path_provider.dart';

import '../../features/bus/domain/bus_timetable.dart';
import '../../features/exams/domain/exam_models.dart';
import '../../features/holidays/domain/holiday_models.dart';
import '../../features/shared/data/routine_catalog_service.dart';
import '../cache/sync_policy.dart';
import '../storage/app_preferences.dart';
import '../update/app_update_models.dart';
import '../utils/json_parse.dart';

@immutable
class DataFileEntry {
  const DataFileEntry({
    required this.path,
    required this.version,
    required this.sha256,
  });

  final String path;
  final int version;
  final String sha256;

  static DataFileEntry? tryFromJson(Map<String, dynamic> json) {
    final path = JsonParse.asString(json['path']).trim();
    final version = JsonParse.asInt(json['version']);
    final hash = JsonParse.asString(json['sha256']).trim().toLowerCase();
    if (path.isEmpty ||
        path.contains('..') ||
        !RegExp(r'^[a-zA-Z0-9_./-]+\.json$').hasMatch(path) ||
        path.startsWith('/') ||
        version <= 0 ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash)) {
      return null;
    }
    return DataFileEntry(path: path, version: version, sha256: hash);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'path': path,
    'version': version,
    'sha256': sha256,
  };
}

@immutable
class DataManifest {
  const DataManifest({
    required this.schemaVersion,
    required this.currentTermId,
    required this.minAppVersion,
    required this.files,
    required this.syncWindows,
    required this.updatedAt,
  });

  final int schemaVersion;
  final String currentTermId;
  final String minAppVersion;
  final Map<String, DataFileEntry> files;
  final List<SyncWindow> syncWindows;
  final String updatedAt;

  static DataManifest? tryFromJson(Map<String, dynamic> json) {
    final schemaVersion = JsonParse.asInt(json['schemaVersion']);
    if (schemaVersion != 1) return null;

    final currentTermId = JsonParse.asString(json['currentTermId']).trim();
    final minAppVersion = JsonParse.asString(
      json['minAppVersion'],
      fallback: '1.0.0',
    ).trim();
    final filesRaw = JsonParse.asMap(json['files']);
    final parsedFiles = <String, DataFileEntry>{};
    for (final key in DataManifestService.knownKeys) {
      final entry = DataFileEntry.tryFromJson(JsonParse.asMap(filesRaw[key]));
      if (entry != null) {
        parsedFiles[key] = entry;
      }
    }
    if (parsedFiles.length != DataManifestService.knownKeys.length ||
        !RegExp(r'^[a-z0-9_-]{3,24}$').hasMatch(currentTermId)) {
      return null;
    }

    final windows = JsonParse.asMapList(json['syncWindows'])
        .map(SyncWindow.tryFromJson)
        .whereType<SyncWindow>()
        .toList(growable: false);

    return DataManifest(
      schemaVersion: schemaVersion,
      currentTermId: currentTermId,
      minAppVersion: minAppVersion,
      files: parsedFiles,
      syncWindows: windows,
      updatedAt: JsonParse.asString(json['updatedAt']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'schemaVersion': schemaVersion,
    'currentTermId': currentTermId,
    'minAppVersion': minAppVersion,
    'files': files.map((k, v) => MapEntry(k, v.toJson())),
    'syncWindows': syncWindows.map((w) => w.toJson()).toList(growable: false),
    'updatedAt': updatedAt,
  };
}

class DataRefreshResult {
  const DataRefreshResult({
    required this.fetched,
    required this.updatedKeys,
    this.manifest,
    this.requiresAppUpdate = false,
  });

  final bool fetched;
  final Set<String> updatedKeys;
  final DataManifest? manifest;
  final bool requiresAppUpdate;
}

/// A release becomes visible only after every changed file passes verification.
/// The manifest is the atomic pointer to the active offline release.
class DataManifestService {
  DataManifestService({
    Dio? dio,
    this._prefs,
    Future<Directory> Function()? directoryProvider,
    DateTime Function()? clock,
  }) : _dio = dio ?? _createSecureDio(),
       _directoryProvider =
           directoryProvider ?? getApplicationDocumentsDirectory,
       _clock = clock ?? DateTime.now {
    if (dio != null) {
      _dio.interceptors.add(_DataHostAllowlistInterceptor());
    }
  }

  static const String baseUrl = 'https://amraust-data.pages.dev/';
  static const String allowedHost = 'amraust-data.pages.dev';
  static const Duration minRefreshInterval = Duration(minutes: 15);
  static const Duration requestTimeout = Duration(seconds: 15);

  static const String keyBus = 'bus';
  static const String keyRoutine = 'routine';
  static const String keyCalendar = 'calendar';
  static const String keyHolidays = 'holidays';
  static const List<String> knownKeys = <String>[
    keyRoutine,
    keyCalendar,
    keyHolidays,
    keyBus,
  ];

  final Dio _dio;
  final AppPreferences? _prefs;
  final Future<Directory> Function() _directoryProvider;
  final DateTime Function() _clock;

  static Dio _createSecureDio() {
    final dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        followRedirects: false,
        connectTimeout: requestTimeout,
        receiveTimeout: requestTimeout,
        sendTimeout: requestTimeout,
        headers: const <String, String>{
          'Accept': 'application/json, */*',
          'User-Agent': 'AUST-IUMS-Android/2.0',
        },
        validateStatus: (status) => status != null && status < 500,
      ),
    );
    dio.interceptors.add(_DataHostAllowlistInterceptor());
    return dio;
  }

  Future<Directory> _storageDir() async {
    final root = await _directoryProvider();
    return Directory('${root.path}${Platform.pathSeparator}remote_data');
  }

  Future<File> _fileFor(String name) async {
    final dir = await _storageDir();
    return File('${dir.path}${Platform.pathSeparator}$name');
  }

  Future<DataManifest?>? _manifestRead;

  Future<DataManifest?> readCachedManifest() =>
      _manifestRead ??= _readManifest().whenComplete(() => _manifestRead = null);

  /// Quiz routing only needs the term. It can start before the rest of the
  /// release finishes downloading and validating.
  Future<String?> loadPublishedTermId() async =>
      (await readCachedManifest() ?? await _fetchManifest(bypassCache: false))
          ?.currentTermId;

  final _manifestFetches = <bool, Future<DataManifest?>>{};

  Future<DataManifest?> _fetchManifest({required bool bypassCache}) =>
      _manifestFetches.putIfAbsent(
        bypassCache,
        () => _downloadManifest(bypassCache: bypassCache)
            .whenComplete(() {
              _manifestFetches.remove(bypassCache);
            }),
      );

  Future<DataManifest?> _downloadManifest({required bool bypassCache}) async {
    try {
      final response = await _dio.get<String>(
        'manifest.json',
        queryParameters: bypassCache
            ? <String, dynamic>{'t': _clock().millisecondsSinceEpoch}
            : null,
        options: Options(
          responseType: ResponseType.plain,
          headers: bypassCache ? const {'Cache-Control': 'no-cache'} : null,
        ),
      );
      if (response.statusCode != 200 || response.data == null) return null;
      final decoded = jsonDecode(response.data!);
      return decoded is Map<String, dynamic>
          ? DataManifest.tryFromJson(decoded)
          : null;
    } catch (_) {
      return null;
    }
  }

  Future<DataManifest?> _readManifest() async {
    try {
      final file = await _fileFor('manifest.json');
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return null;
      return DataManifest.tryFromJson(
        decoded.map((k, v) => MapEntry(k.toString(), v)),
      );
    } catch (_) {
      return null;
    }
  }

  (String, RoutineCatalog)? _verifiedRoutine;

  Future<RoutineCatalog?> loadRoutineCatalog() async {
    final entry = (await readCachedManifest())?.files[keyRoutine];
    if (entry == null) return null;
    final ready = _verifiedRoutine;
    if (ready != null && ready.$1 == entry.sha256) return ready.$2;
    final file = await _fileFor('$keyRoutine-${entry.sha256}.json');
    if (!await file.exists()) return null;
    // File I/O is asynchronous. Move hashing and thousands of JSON records
    // off the UI isolate so the intro can keep drawing frames.
    return compute(_decodeRoutine, (await file.readAsBytes(), entry.sha256));
  }

  static RoutineCatalog? _decodeRoutine((List<int>, String) input) {
    final (bytes, expected) = input;
    if (sha256.convert(bytes).toString() != expected) return null;
    final text = utf8.decode(bytes);
    final catalog = RoutineCatalog.fromJsonString(text);
    if (catalog.departments.isEmpty ||
        catalog.departments.any(
          (d) =>
              d.code.isEmpty ||
              d.semesters.isEmpty ||
              d.semesters.any(
                (s) =>
                    s.sections.isEmpty ||
                    s.sections.values.any(
                      (slots) => slots.any(
                        (x) =>
                            x.dayIndex < 0 ||
                            x.dayIndex > 6 ||
                            x.startMinutes < 0 ||
                            x.endMinutes > 1440 ||
                            x.endMinutes <= x.startMinutes,
                      ),
                    ),
              ),
        )) {
      return null;
    }
    return catalog;
  }

  Future<String?> readCachedJson(String key) async {
    if (!knownKeys.contains(key)) return null;
    try {
      final entry = (await readCachedManifest())?.files[key];
      if (entry == null) return null;
      final file = await _fileFor('$key-${entry.sha256}.json');
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      final hash = bytes.length > 64 * 1024 ? await compute(_hash, bytes) : _hash(bytes);
      if (hash != entry.sha256) return null;
      return utf8.decode(bytes);
    } catch (_) {
      return null;
    }
  }

  bool _needsRetry = false;

  Future<DataRefreshResult>? _pending;
  Future<DataRefreshResult> refresh({
    bool force = false,
    String? currentAppVersion,
  }) {
    return _pending ??= _refresh(
      force,
      currentAppVersion,
    ).whenComplete(() => _pending = null);
  }

  Future<DataRefreshResult> _refresh(
    bool force,
    String? currentAppVersion,
  ) async {
    final cachedManifest = await readCachedManifest();
    final now = _clock().toUtc();

    if (!force && _prefs != null && cachedManifest != null && !_needsRetry) {
      final lastFetch = _prefs.lastManifestFetchAt;
      if (lastFetch != null &&
          now.difference(lastFetch.toUtc()) < minRefreshInterval) {
        return DataRefreshResult(
          fetched: false,
          updatedKeys: const <String>{},
          manifest: cachedManifest,
          requiresAppUpdate: _isBelowMinVersion(
            currentAppVersion,
            cachedManifest.minAppVersion,
          ),
        );
      }
    }

    final bypassCache = force || _needsRetry;
    final remoteManifest = await _fetchManifest(bypassCache: bypassCache);
    if (remoteManifest == null) {
      return DataRefreshResult(
        fetched: false,
        updatedKeys: const <String>{},
        manifest: cachedManifest,
      );
    }

    final updatedKeys = <String>{};
    try {
      final dir = await _storageDir();
      await dir.create(recursive: true);
      for (final key in knownKeys) {
        final entry = remoteManifest.files[key]!;
        final old = cachedManifest?.files[key];
        if (old != null &&
            (entry.version < old.version ||
                (entry.version == old.version && entry.sha256 != old.sha256))) {
          throw const FormatException('Invalid release version');
        }
        final file = await _fileFor('$key-${entry.sha256}.json');
        if (old?.sha256 == entry.sha256 &&
            await file.exists() &&
            await _matchesHash(file, entry.sha256)) {
          continue;
        }
        final bytes = await _downloadVerifyAndValidate(
          key,
          entry,
          bypassCache: bypassCache,
        );
        if (bytes == null) throw const FormatException('Invalid schedule');
        await _writeAtomically(file, bytes);
        updatedKeys.add(key);
      }
      final active = await readCachedManifest();
      if (active?.updatedAt != cachedManifest?.updatedAt) {
        // Another isolate completed a refresh while we were downloading.
        _needsRetry = true;
        return DataRefreshResult(
          fetched: true,
          updatedKeys: knownKeys.toSet(),
          manifest: active,
        );
      }
      await _writeAtomically(
        await _fileFor('manifest.json'),
        utf8.encode(jsonEncode(remoteManifest.toJson())),
      );
    } on Exception {
      _needsRetry = true;
      await _prefs?.setLastManifestFetchAt(null);
      return DataRefreshResult(
        fetched: true,
        updatedKeys: const {},
        manifest: cachedManifest,
      );
    }
    _needsRetry = false;
    await _prefs?.setLastManifestFetchAt(now);
    if (updatedKeys.isNotEmpty) {
      await _pruneOldDownloads();
    }
    return DataRefreshResult(
      fetched: true,
      updatedKeys: updatedKeys,
      manifest: remoteManifest,
      requiresAppUpdate: _isBelowMinVersion(
        currentAppVersion,
        remoteManifest.minAppVersion,
      ),
    );
  }

  // Allow time for concurrent readers and in-flight background updates.
  Future<void> _pruneOldDownloads() async {
    try {
      final active = await readCachedManifest();
      if (active == null) return;
      final cutoff = _clock().subtract(const Duration(days: 1));
      final pattern = RegExp(
        r'^(routine|bus|holidays|calendar)-([0-9a-f]{64})\.json$',
      );
      await for (final file in (await _storageDir()).list(followLinks: false)) {
        if (file is! File) continue;
        final match = pattern.firstMatch(file.uri.pathSegments.last);
        if (match != null &&
            active.files[match[1]]?.sha256 != match[2] &&
            (await file.lastModified()).isBefore(cutoff)) {
          await file.delete();
        }
      }
    } on FileSystemException {
      // Cache housekeeping is optional.
    }
  }

  static String _hash(List<int> bytes) => sha256.convert(bytes).toString();

  static Future<bool> _matchesHash(File file, String digest) async {
    final bytes = await file.readAsBytes();
    final actual = bytes.length > 64 * 1024
        ? await compute(_hash, bytes)
        : _hash(bytes);
    return actual == digest;
  }

  Future<void> _writeAtomically(File target, List<int> bytes) async {
    // Foreground and FCM isolates can refresh at the same time.
    final staging = await target.parent.createTemp('.staging-');
    final file = File('${staging.path}${Platform.pathSeparator}dataset');
    try {
      await file.writeAsBytes(bytes, flush: true);
      await file.rename(target.path);
    } finally {
      if (await file.exists()) await file.delete();
      await staging.delete();
    }
  }

  Future<List<int>?> _downloadVerifyAndValidate(
    String key,
    DataFileEntry entry, {
    required bool bypassCache,
  }) async {
    try {
      final res = await _dio.get<List<int>>(
        entry.path,
        queryParameters: bypassCache ? {'sha256': entry.sha256} : null,
        options: Options(
          responseType: ResponseType.bytes,
          headers: bypassCache ? const {'Cache-Control': 'no-cache'} : null,
        ),
      );
      final bytes = res.data;
      if (res.statusCode != 200 || bytes == null || bytes.isEmpty) {
        return null;
      }

      if (key == keyRoutine) {
        final catalog = await compute(_decodeRoutine, (bytes, entry.sha256));
        if (catalog == null) return null;
        // Reuse this parse only once the active manifest points to its digest.
        _verifiedRoutine = (entry.sha256, catalog);
        return bytes;
      }
      // 1. Verify SHA-256 digest before parsing or storing.
      final actualHash = sha256.convert(bytes).toString().toLowerCase();
      if (actualHash != entry.sha256.toLowerCase()) {
        return null;
      }

      // 2. Parse & validate schema before writing to cache.
      final text = utf8.decode(bytes);
      switch (key) {
        case keyBus:
          BusTimetable.decode(text);
        case keyCalendar:
          final calendar = AcademicCalendar.fromJsonString(text);
          if (calendar.events.isEmpty) return null;
        case keyHolidays:
          final holidays = HolidayCalendar.fromJsonString(text);
          if (holidays.holidays.isEmpty) return null;
      }

      return bytes;
    } catch (_) {
      return null;
    }
  }

  Future<AcademicCalendar> loadAcademicCalendar() async {
    try {
      return AcademicCalendar.fromJsonString(
        await readCachedJson(keyCalendar) ?? '',
      );
    } catch (_) {
      return AcademicCalendar.empty;
    }
  }

  Future<HolidayCalendar> loadHolidayCalendar() async {
    try {
      return HolidayCalendar.fromJsonString(
        await readCachedJson(keyHolidays) ?? '',
      );
    } catch (_) {
      return HolidayCalendar.empty;
    }
  }

  Future<BusTimetable> loadBusTimetable() async {
    final raw = await readCachedJson(keyBus);
    if (raw == null) {
      throw const FormatException('Connect to download the bus schedule.');
    }
    return BusTimetable.decode(raw);
  }

  static bool _isBelowMinVersion(String? currentRaw, String? minRaw) {
    if (currentRaw == null || minRaw == null) return false;
    final current = AppVersion.tryParse(currentRaw);
    final min = AppVersion.tryParse(minRaw);
    if (current == null || min == null) return false;
    return min.isNewerThan(current);
  }
}

class _DataHostAllowlistInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final uri = options.uri;
    if (uri.scheme != 'https' ||
        uri.host.toLowerCase() != DataManifestService.allowedHost) {
      handler.reject(
        DioException(
          requestOptions: options,
          error:
              'Blocked remote data request outside HTTPS ${DataManifestService.allowedHost}.',
        ),
      );
      return;
    }
    options.followRedirects = false;
    handler.next(options);
  }
}
