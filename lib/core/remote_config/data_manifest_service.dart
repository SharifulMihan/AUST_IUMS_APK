import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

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
    final minAppVersion =
        JsonParse.asString(json['minAppVersion'], fallback: '1.0.0').trim();
    final filesRaw = JsonParse.asMap(json['files']);
    final parsedFiles = <String, DataFileEntry>{};
    for (final key in DataManifestService.knownKeys) {
      final entry = DataFileEntry.tryFromJson(JsonParse.asMap(filesRaw[key]));
      if (entry != null) {
        parsedFiles[key] = entry;
      }
    }
    if (parsedFiles.isEmpty) return null;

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

/// Fetches, verifies (SHA-256 + schema parse), caches, and resolves owner-published
/// static datasets (routines, academic calendar, holidays) from GitHub Pages.
///
/// Resolution order: **downloaded cache → bundled asset fallback → empty state**.
class DataManifestService {
  DataManifestService({
    Dio? dio,
    this._prefs,
    Future<Directory> Function()? directoryProvider,
    AssetBundle? bundle,
    DateTime Function()? clock,
  })  : _dio = dio ?? _createSecureDio(),
        _directoryProvider = directoryProvider ?? getApplicationDocumentsDirectory,
        _bundle = bundle ?? rootBundle,
        _clock = clock ?? DateTime.now {
    if (dio != null) {
      _dio.interceptors.add(_DataHostAllowlistInterceptor());
    }
  }

  static const String baseUrl = 'https://sharifulmihan.github.io/aust-iums-data/';
  static const String allowedHost = 'sharifulmihan.github.io';
  static const Duration minRefreshInterval = Duration(hours: 6);
  static const Duration requestTimeout = Duration(seconds: 5);

  static const String keyRoutine = 'routine';
  static const String keyCalendar = 'calendar';
  static const String keyHolidays = 'holidays';
  static const List<String> knownKeys = <String>[
    keyRoutine,
    keyCalendar,
    keyHolidays,
  ];

  static const String calendarFallbackAsset =
      'assets/data/calendar_fallback.json';
  static const String holidaysFallbackAsset =
      'assets/data/holidays_fallback.json';

  final Dio _dio;
  final AppPreferences? _prefs;
  final Future<Directory> Function() _directoryProvider;
  final AssetBundle _bundle;
  final DateTime Function() _clock;

  static Dio _createSecureDio() {
    final dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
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

  Future<DataManifest?> readCachedManifest() async {
    try {
      final file = await _fileFor('manifest.json');
      if (!file.existsSync()) return null;
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map) return null;
      return DataManifest.tryFromJson(
        decoded.map((k, v) => MapEntry(k.toString(), v)),
      );
    } catch (_) {
      return null;
    }
  }

  Future<String?> readCachedJson(String key) async {
    if (!knownKeys.contains(key)) return null;
    try {
      final file = await _fileFor('$key.json');
      if (!file.existsSync()) return null;
      final content = file.readAsStringSync();
      return content.trim().isEmpty ? null : content;
    } catch (_) {
      return null;
    }
  }

  bool _needsRetry = false;

  /// Checks `manifest.json` (at most once per 6h unless [force] is true),
  /// downloads any dataset whose `version` increased, verifies SHA-256,
  /// validates JSON parsing before committing to disk, and checks `minAppVersion`.
  Future<DataRefreshResult> refresh({
    bool force = false,
    String? currentAppVersion,
  }) async {
    final cachedManifest = await readCachedManifest();
    final now = _clock().toUtc();

    if (!force && _prefs != null) {
      final lastFetch = _prefs.lastManifestFetchAt;
      if (lastFetch != null &&
          now.difference(lastFetch.toUtc()) < minRefreshInterval) {
        return DataRefreshResult(
          fetched: false,
          updatedKeys: const <String>{},
          manifest: cachedManifest,
          requiresAppUpdate: _isBelowMinVersion(
            currentAppVersion,
            cachedManifest?.minAppVersion,
          ),
        );
      }
    }

    final bypassCache = force || _needsRetry;
    DataManifest? remoteManifest;
    try {
      final response = await _dio.get<String>(
        'manifest.json',
        queryParameters: bypassCache
            ? <String, dynamic>{'t': now.millisecondsSinceEpoch}
            : null,
        options: Options(
          responseType: ResponseType.plain,
          headers: bypassCache ? const {'Cache-Control': 'no-cache'} : null,
        ),
      );
      if (response.statusCode != 200 || response.data == null) {
        return DataRefreshResult(
          fetched: false,
          updatedKeys: const <String>{},
          manifest: cachedManifest,
        );
      }
      final decoded = jsonDecode(response.data!);
      if (decoded is Map) {
        remoteManifest = DataManifest.tryFromJson(
          decoded.map((k, v) => MapEntry(k.toString(), v)),
        );
      }
    } catch (_) {
      return DataRefreshResult(
        fetched: false,
        updatedKeys: const <String>{},
        manifest: cachedManifest,
      );
    }

    if (remoteManifest == null) {
      return DataRefreshResult(
        fetched: false,
        updatedKeys: const <String>{},
        manifest: cachedManifest,
      );
    }

    var allDownloadsSucceeded = true;
    final updatedKeys = <String>{};
    final persistedEntries = <String, DataFileEntry>{
      ...?cachedManifest?.files,
    };

    final dir = await _storageDir();
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }

    for (final key in knownKeys) {
      final remoteEntry = remoteManifest.files[key];
      if (remoteEntry == null) continue;

      final cachedEntry = cachedManifest?.files[key];
      if (cachedEntry != null && remoteEntry.version < cachedEntry.version) {
        allDownloadsSucceeded = false;
        continue;
      }
      final localFile = await _fileFor('$key.json');
      final needsDownload = force ||
          cachedEntry == null ||
          remoteEntry.version > cachedEntry.version ||
          remoteEntry.sha256 != cachedEntry.sha256 ||
          !localFile.existsSync();

      if (!needsDownload) continue;

      final downloaded = await _downloadVerifyAndValidate(
        key,
        remoteEntry,
        bypassCache: bypassCache,
      );
      if (downloaded == null) {
        allDownloadsSucceeded = false;
        continue;
      }
      try {
        await _writeAtomically(localFile, downloaded);
        persistedEntries[key] = remoteEntry;
        updatedKeys.add(key);
      } on FileSystemException {
        allDownloadsSucceeded = false;
      }
    }

    final metadata = allDownloadsSucceeded
        ? remoteManifest
        : cachedManifest ?? remoteManifest;
    final mergedManifest = DataManifest(
      schemaVersion: metadata.schemaVersion,
      currentTermId: metadata.currentTermId,
      minAppVersion: metadata.minAppVersion,
      files: persistedEntries,
      syncWindows: metadata.syncWindows,
      updatedAt: metadata.updatedAt,
    );

    try {
      final manifestFile = await _fileFor('manifest.json');
      await _writeAtomically(
        manifestFile,
        utf8.encode(jsonEncode(mergedManifest.toJson())),
      );
    } on FileSystemException {
      allDownloadsSucceeded = false;
    }

    _needsRetry = !allDownloadsSucceeded;
    if (allDownloadsSucceeded) {
      await _prefs?.setLastManifestFetchAt(now);
    } else {
      await _prefs?.setLastManifestFetchAt(null);
    }

    return DataRefreshResult(
      fetched: true,
      updatedKeys: updatedKeys,
      manifest: mergedManifest,
      requiresAppUpdate: _isBelowMinVersion(
        currentAppVersion,
        mergedManifest.minAppVersion,
      ),
    );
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

      // 1. Verify SHA-256 digest before parsing or storing.
      final actualHash = sha256.convert(bytes).toString().toLowerCase();
      if (actualHash != entry.sha256.toLowerCase()) {
        return null;
      }

      // 2. Parse & validate schema before writing to cache.
      final text = utf8.decode(bytes);
      switch (key) {
        case keyRoutine:
          final catalog = RoutineCatalog.fromJsonString(text);
          if (catalog.departments.isEmpty) return null;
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

  /// Resolution order: downloaded cache → bundled asset → empty state.
  Future<AcademicCalendar> loadAcademicCalendar() async {
    final cached = await readCachedJson(keyCalendar);
    if (cached != null) {
      try {
        return AcademicCalendar.fromJsonString(cached);
      } catch (_) {}
    }
    try {
      final bundled = await _bundle.loadString(calendarFallbackAsset);
      return AcademicCalendar.fromJsonString(bundled);
    } catch (_) {
      return AcademicCalendar.empty;
    }
  }

  /// Resolution order: downloaded cache → bundled asset → empty state.
  Future<HolidayCalendar> loadHolidayCalendar() async {
    final cached = await readCachedJson(keyHolidays);
    if (cached != null) {
      try {
        return HolidayCalendar.fromJsonString(cached);
      } catch (_) {}
    }
    try {
      final bundled = await _bundle.loadString(holidaysFallbackAsset);
      return HolidayCalendar.fromJsonString(bundled);
    } catch (_) {
      return HolidayCalendar.empty;
    }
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
          error: 'Blocked remote data request outside HTTPS ${DataManifestService.allowedHost}.',
        ),
      );
      return;
    }
    handler.next(options);
  }
}
