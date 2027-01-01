import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import '../storage/app_preferences.dart';
import 'app_update_models.dart';
import 'app_update_platform.dart';

/// Safe, constant-memory GitHub Releases self-updater for Android.
///
/// - Enforces HTTPS + GitHub host allowlist on every redirect hop.
/// - Auto-selects the best matching CPU ABI APK (`arm64-v8a`, `armeabi-v7a`,
///   `x86_64`, `x86`) or a universal APK.
/// - Streams directly to app-private `cacheDir/apk_updates/*.apk.part`,
///   verifying ZIP/APK magic bytes, exact file size, and SHA-256 checksum
///   (from GitHub asset `digest` or release notes) before atomic rename.
class AppUpdateService {
  AppUpdateService({
    AppUpdatePlatform? platform,
    this._prefs,
    Dio? dio,
    this._minApkBytes = defaultMinApkBytes,
    this._allowLoopbackForTest = false,
    this._checkRequestTimeout = defaultCheckRequestTimeout,
    this._checkTotalTimeout = defaultCheckTotalTimeout,
  })  : _platform = platform ?? const MethodChannelAppUpdatePlatform(),
        _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 60),
                sendTimeout: const Duration(seconds: 15),
              ),
            );

  static const String repoOwner = 'SharifulMihan';
  static const String repoName = 'amraust';
  static const String legacyRepoName = 'AUST_IUMS_APK';
  static const List<String> repoCandidates = <String>[
    repoName,
    legacyRepoName,
  ];
  static const String latestReleaseApiUrl =
      'https://api.github.com/repos/$repoOwner/$repoName/releases/latest';
  static const String legacyReleaseApiUrl =
      'https://api.github.com/repos/$repoOwner/$legacyRepoName/releases/latest';
  static const String latestReleaseManifestUrl =
      'https://raw.githubusercontent.com/$repoOwner/$repoName/main/releases/latest.json';
  static const String legacyReleaseManifestUrl =
      'https://raw.githubusercontent.com/$repoOwner/$legacyRepoName/main/releases/latest.json';
  static const List<String> releaseManifestUrls = <String>[
    latestReleaseManifestUrl,
    legacyReleaseManifestUrl,
  ];
  static const List<String> releaseApiUrls = <String>[
    latestReleaseApiUrl,
    legacyReleaseApiUrl,
  ];
  static const String defaultReleasePageUrl =
      'https://github.com/$repoOwner/$repoName/releases/latest';

  static const Duration autoCheckInterval = Duration(minutes: 5);
  static const Duration snoozeDuration = Duration(hours: 24);
  static const Duration defaultCheckRequestTimeout = Duration(seconds: 5);
  static const Duration defaultCheckTotalTimeout = Duration(seconds: 12);
  static const int defaultMinApkBytes = 512 * 1024;
  static const int maxApkBytes = 250 * 1024 * 1024;
  static const int _maxRedirects = 5;

  static const Set<String> _trustedExactHosts = <String>{
    'github.com',
    'api.github.com',
    'objects.githubusercontent.com',
    'release-assets.githubusercontent.com',
    'github-releases.githubusercontent.com',
    'raw.githubusercontent.com',
  };

  static const List<String> _knownAbis = <String>[
    'arm64-v8a',
    'armeabi-v7a',
    'x86_64',
    'x86',
  ];

  final AppUpdatePlatform _platform;
  final AppPreferences? _prefs;
  final Dio _dio;
  final int _minApkBytes;
  final bool _allowLoopbackForTest;
  final Duration _checkRequestTimeout;
  final Duration _checkTotalTimeout;

  bool get isSupportedPlatform => _platform.isSupported;

  static bool isTrustedGitHubDownloadUri(Uri uri) {
    if (uri.scheme != 'https') return false;
    final host = uri.host.toLowerCase();
    return _trustedExactHosts.contains(host) ||
        host.endsWith('.githubusercontent.com');
  }

  bool _isAllowedDownloadUri(Uri uri) {
    if (isTrustedGitHubDownloadUri(uri)) return true;
    if (_allowLoopbackForTest &&
        uri.scheme == 'http' &&
        (uri.host == '127.0.0.1' || uri.host == 'localhost')) {
      return true;
    }
    return false;
  }

  static String? parseSha256Digest(String? raw) {
    if (raw == null) return null;
    final clean = raw.trim().toLowerCase();
    if (clean.isEmpty) return null;
    final stripped =
        clean.startsWith('sha256:') ? clean.substring('sha256:'.length).trim() : clean;
    if (RegExp(r'^[0-9a-f]{64}$').hasMatch(stripped)) {
      return stripped;
    }
    return null;
  }

  /// Extracts `<sha256>  <filename.apk>` and `<filename.apk>: <sha256>` lines
  /// from GitHub release notes.
  static Map<String, String> parseReleaseNotesChecksums(String body) {
    final map = <String, String>{};
    if (body.trim().isEmpty) return map;

    final hashFirst = RegExp(
      r'([0-9a-fA-F]{64})\s+\*?([^\s`"]+\.apk)\b',
    );
    for (final match in hashFirst.allMatches(body)) {
      final hash = match.group(1)!.toLowerCase();
      final name = _baseFileName(match.group(2)!).toLowerCase();
      map[name] = hash;
    }

    final fileFirst = RegExp(
      r'([^\s`:"]+\.apk)\s*[:=]\s*(?:sha256:)?([0-9a-fA-F]{64})\b',
      caseSensitive: false,
    );
    for (final match in fileFirst.allMatches(body)) {
      final name = _baseFileName(match.group(1)!).toLowerCase();
      final hash = match.group(2)!.toLowerCase();
      map.putIfAbsent(name, () => hash);
    }
    return map;
  }

  static String _baseFileName(String path) {
    final normalized = path.replaceAll('\\', '/');
    final idx = normalized.lastIndexOf('/');
    return idx >= 0 ? normalized.substring(idx + 1) : normalized;
  }

  static String? _abiTokenInFilename(String name) {
    final lower = name.toLowerCase();
    for (final abi in _knownAbis) {
      if (lower.contains(abi)) return abi;
    }
    return null;
  }

  static ReleaseAsset? selectBestApkAsset(
    List<ReleaseAsset> assets,
    List<String> supportedAbis, {
    bool allowLoopbackForTest = false,
  }) {
    final eligible = assets.where((asset) {
      if (!asset.name.toLowerCase().endsWith('.apk')) return false;
      final uri = Uri.tryParse(asset.downloadUrl);
      if (uri == null) return false;
      if (isTrustedGitHubDownloadUri(uri)) return true;
      return allowLoopbackForTest &&
          uri.scheme == 'http' &&
          (uri.host == '127.0.0.1' || uri.host == 'localhost');
    }).toList(growable: false);

    if (eligible.isEmpty) return null;

    final normalizedSupported =
        supportedAbis.map((e) => e.trim().toLowerCase()).where((e) => e.isNotEmpty);

    // 1. Prefer the highest-priority ABI supported by this device.
    for (final abi in normalizedSupported) {
      for (final asset in eligible) {
        if (_abiTokenInFilename(asset.name) == abi) {
          return ReleaseAsset(
            name: asset.name,
            downloadUrl: asset.downloadUrl,
            sizeBytes: asset.sizeBytes,
            sha256Hex: asset.sha256Hex,
            matchedAbi: abi,
          );
        }
      }
    }

    // 2. Fallback to a universal APK (no ABI token in filename).
    for (final asset in eligible) {
      if (_abiTokenInFilename(asset.name) == null) {
        return ReleaseAsset(
          name: asset.name,
          downloadUrl: asset.downloadUrl,
          sizeBytes: asset.sizeBytes,
          sha256Hex: asset.sha256Hex,
          matchedAbi: 'universal',
        );
      }
    }

    return null;
  }

  static AppUpdateInfo? parseLatestReleaseJson(
    Map<String, dynamic> json, {
    required AppVersion currentVersion,
    required List<String> supportedAbis,
    bool allowLoopbackForTest = false,
  }) {
    if (json['draft'] == true || json['prerelease'] == true) return null;

    final rawTag = json['tag_name']?.toString().trim() ?? '';
    final rawName = json['name']?.toString().trim() ?? '';
    final remoteVersion =
        AppVersion.tryParse(rawTag) ?? AppVersion.tryParse(rawName);
    if (remoteVersion == null || !remoteVersion.isNewerThan(currentVersion)) {
      return null;
    }

    final body = json['body']?.toString().trim() ?? '';
    final bodyChecksums = parseReleaseNotesChecksums(body);
    final rawAssets = json['assets'];
    if (rawAssets is! List) return null;

    final candidates = <ReleaseAsset>[];
    for (final entry in rawAssets) {
      if (entry is! Map) continue;
      final name = entry['name']?.toString().trim() ?? '';
      final url = entry['browser_download_url']?.toString().trim() ?? '';
      if (name.isEmpty || url.isEmpty) continue;
      final size = (entry['size'] as num?)?.toInt() ?? 0;
      final digest = parseSha256Digest(entry['digest']?.toString()) ??
          bodyChecksums[name.toLowerCase()];
      candidates.add(
        ReleaseAsset(
          name: name,
          downloadUrl: url,
          sizeBytes: size,
          sha256Hex: digest,
        ),
      );
    }

    final bestAsset = selectBestApkAsset(
      candidates,
      supportedAbis,
      allowLoopbackForTest: allowLoopbackForTest,
    );
    if (bestAsset == null) return null;

    final rawHtmlUrl = json['html_url']?.toString().trim() ?? '';
    final parsedHtml = Uri.tryParse(rawHtmlUrl);
    final releasePageUrl =
        (parsedHtml != null && isTrustedGitHubDownloadUri(parsedHtml))
            ? parsedHtml.toString()
            : defaultReleasePageUrl;

    final publishedAtRaw = json['published_at']?.toString().trim();
    final publishedAt =
        publishedAtRaw != null ? DateTime.tryParse(publishedAtRaw) : null;

    return AppUpdateInfo(
      tagName: rawTag.isNotEmpty ? rawTag : remoteVersion.displayLabel,
      version: remoteVersion,
      currentVersion: currentVersion,
      title: rawName.isNotEmpty ? rawName : 'amraust ${remoteVersion.displayLabel}',
      releaseNotes: body.isNotEmpty
          ? body
          : 'Bug fixes and performance improvements.',
      publishedAt: publishedAt,
      releasePageUrl: releasePageUrl,
      asset: bestAsset,
    );
  }

  bool _isTagSnoozed(String tagName, DateTime currentTime) {
    final snoozedTag = _prefs?.snoozedUpdateTag;
    final snoozedAt = _prefs?.snoozedUpdateAt;
    return snoozedTag == tagName &&
        snoozedAt != null &&
        currentTime.isAfter(snoozedAt) &&
        currentTime.difference(snoozedAt) < snoozeDuration;
  }

  Future<AppUpdateCheckResult> _readCachedUpdate(
    AppUpdateEnvironment env,
    DateTime currentTime, {
    bool ignoreSnooze = false,
  }) async {
    final cachedRaw = _prefs?.cachedUpdateJson;
    if (cachedRaw == null) {
      return AppUpdateCheckResult.upToDate(currentVersion: env.appVersion);
    }

    final jsonMap = _decodeJsonMap(cachedRaw);
    final update = jsonMap != null
        ? parseLatestReleaseJson(
            jsonMap,
            currentVersion: env.appVersion,
            supportedAbis: env.supportedAbis,
            allowLoopbackForTest: _allowLoopbackForTest,
          )
        : null;
    if (update == null) {
      await _prefs?.clearCachedUpdateJson();
      return AppUpdateCheckResult.upToDate(currentVersion: env.appVersion);
    }

    return AppUpdateCheckResult.updateAvailable(
      update: update,
      currentVersion: env.appVersion,
      isSnoozed: !ignoreSnooze && _isTagSnoozed(update.tagName, currentTime),
    );
  }

  /// Reads the last cached release manifest and validates it against the
  /// currently installed version so the update dot/banner shows immediately.
  Future<AppUpdateCheckResult> getCachedUpdate({DateTime? now}) async {
    if (!_platform.isSupported) {
      return const AppUpdateCheckResult.unsupportedPlatform();
    }

    AppUpdateEnvironment env;
    try {
      env = await _platform.getEnvironment();
    } catch (_) {
      return const AppUpdateCheckResult.error(
        'Could not read installed app version.',
      );
    }

    return _readCachedUpdate(env, now ?? DateTime.now());
  }

  Future<void> _safePref(Future<void>? future) async {
    if (future == null) return;
    try {
      await future;
    } catch (_) {}
  }

  Future<Response<dynamic>> _getMetadataWithTimeout(
    String url, {
    required Map<String, String> headers,
    required Duration timeout,
  }) {
    final cancelToken = CancelToken();
    return _dio
        .get<dynamic>(
          url,
          cancelToken: cancelToken,
          options: Options(
            headers: headers,
            receiveTimeout: timeout,
            sendTimeout: timeout,
            validateStatus: (status) => status != null && status < 500,
          ),
        )
        .timeout(
          timeout,
          onTimeout: () {
            cancelToken.cancel('Update check timed out');
            throw TimeoutException('Update check timed out', timeout);
          },
        );
  }

  bool _isTimeoutError(Object error) {
    if (error is TimeoutException) return true;
    return error is DioException &&
        (error.type == DioExceptionType.connectionTimeout ||
            error.type == DioExceptionType.sendTimeout ||
            error.type == DioExceptionType.receiveTimeout);
  }

  bool _isConnectionOrTimeoutError(Object error) {
    if (_isTimeoutError(error)) return true;
    return error is DioException &&
        error.type == DioExceptionType.connectionError;
  }

  Future<AppUpdateCheckResult> checkForUpdate({
    bool force = false,
    bool bypassCooldown = false,
    DateTime? now,
  }) async {
    if (!_platform.isSupported) {
      return const AppUpdateCheckResult.unsupportedPlatform();
    }

    AppUpdateEnvironment env;
    try {
      env = await _platform.getEnvironment();
    } catch (_) {
      return const AppUpdateCheckResult.error(
        'Could not read installed app version.',
      );
    }

    final currentTime = now ?? DateTime.now();
    if (!force && !bypassCooldown) {
      final lastCheck = _prefs?.lastUpdateCheckAt;
      if (lastCheck != null &&
          currentTime.difference(lastCheck) < autoCheckInterval &&
          currentTime.isAfter(lastCheck)) {
        return _readCachedUpdate(env, currentTime);
      }
    }

    Future<AppUpdateCheckResult> persistAndBuildResult(
      Map<String, dynamic> jsonMap,
    ) async {
      final update = parseLatestReleaseJson(
        jsonMap,
        currentVersion: env.appVersion,
        supportedAbis: env.supportedAbis,
        allowLoopbackForTest: _allowLoopbackForTest,
      );
      if (update == null) {
        await _safePref(_prefs?.clearCachedUpdateJson());
        return AppUpdateCheckResult.upToDate(currentVersion: env.appVersion);
      }

      await _safePref(_prefs?.setCachedUpdateJson(jsonEncode(jsonMap)));
      final isSnoozed = !force && _isTagSnoozed(update.tagName, currentTime);

      return AppUpdateCheckResult.updateAvailable(
        update: update,
        currentVersion: env.appVersion,
        isSnoozed: isSnoozed,
      );
    }

    final bustCache = force || bypassCooldown;
    final cacheBuster = currentTime.millisecondsSinceEpoch ~/ 1000;
    var manifestSaidUpToDate = false;
    final stopwatch = Stopwatch()..start();
    final unreachableHosts = <String>{};
    var timedOut = false;
    var sawTimeout = false;

    // Tier 1 (Primary): Fastly CDN-backed static manifests (no API rate limits).
    // Checks the renamed `amraust` repo first, then falls back to the legacy
    // `AUST_IUMS_APK` repo during the Option A transition window.
    for (final baseManifestUrl in releaseManifestUrls) {
      final host = Uri.parse(baseManifestUrl).host;
      if (unreachableHosts.contains(host)) continue;

      final remaining = _checkTotalTimeout - stopwatch.elapsed;
      if (remaining <= Duration.zero) {
        timedOut = true;
        break;
      }
      final requestTimeout =
          remaining < _checkRequestTimeout ? remaining : _checkRequestTimeout;

      try {
        final manifestUrl =
            bustCache ? '$baseManifestUrl?t=$cacheBuster' : baseManifestUrl;
        final manifestResponse = await _getMetadataWithTimeout(
          manifestUrl,
          headers: <String, String>{
            'Accept': 'application/json, text/plain, */*',
            'User-Agent': 'amraust-Android/${env.versionName}',
            if (bustCache) 'Cache-Control': 'no-cache',
          },
          timeout: requestTimeout,
        );
        if ((manifestResponse.statusCode ?? 0) == 200) {
          final jsonMap = _decodeJsonMap(manifestResponse.data);
          if (jsonMap != null) {
            final update = parseLatestReleaseJson(
              jsonMap,
              currentVersion: env.appVersion,
              supportedAbis: env.supportedAbis,
              allowLoopbackForTest: _allowLoopbackForTest,
            );
            if (update != null || !force) {
              await _safePref(_prefs?.setLastUpdateCheckAt(currentTime));
              return await persistAndBuildResult(jsonMap);
            }
            // When force-checking and CDN manifest reports up-to-date, continue
            // checking fallback manifest / GitHub Releases API in case a new
            // release was published before releases/latest.json updated.
            manifestSaidUpToDate = true;
          }
        }
      } on TimeoutException {
        unreachableHosts.add(host);
        sawTimeout = true;
      } on DioException catch (error) {
        if (_isConnectionOrTimeoutError(error)) {
          unreachableHosts.add(host);
        }
        if (_isTimeoutError(error)) {
          sawTimeout = true;
        }
        // Try next manifest candidate or fall through to Tier 2 GitHub API.
      } catch (error) {
        if (_isConnectionOrTimeoutError(error)) {
          unreachableHosts.add(host);
        }
        if (_isTimeoutError(error)) {
          sawTimeout = true;
        }
        // Try next manifest candidate or fall through to Tier 2 GitHub API.
      }
    }

    // Tier 2 (Fallback): Official GitHub Releases REST API (`amraust`, then legacy).
    var sawNotFound = false;
    AppUpdateCheckResult? lastErrorResult;
    for (final apiUrl in releaseApiUrls) {
      final host = Uri.parse(apiUrl).host;
      if (unreachableHosts.contains(host)) continue;

      final remaining = _checkTotalTimeout - stopwatch.elapsed;
      if (remaining <= Duration.zero) {
        timedOut = true;
        break;
      }
      final requestTimeout =
          remaining < _checkRequestTimeout ? remaining : _checkRequestTimeout;

      try {
        final response = await _getMetadataWithTimeout(
          apiUrl,
          headers: <String, String>{
            'Accept': 'application/vnd.github+json',
            'X-GitHub-Api-Version': '2022-11-28',
            'User-Agent': 'amraust-Android/${env.versionName}',
          },
          timeout: requestTimeout,
        );

        final status = response.statusCode ?? 0;
        if (status == 404) {
          sawNotFound = true;
          continue;
        }
        if (status == 403 || status == 429) {
          lastErrorResult = AppUpdateCheckResult.error(
            'Update server is busy right now. Please try again later.',
            currentVersion: env.appVersion,
          );
          continue;
        }
        if (status != 200) {
          lastErrorResult ??= AppUpdateCheckResult.error(
            'Could not check for updates (HTTP $status).',
            currentVersion: env.appVersion,
          );
          continue;
        }

        final jsonMap = _decodeJsonMap(response.data);
        if (jsonMap == null) {
          lastErrorResult ??= AppUpdateCheckResult.error(
            'Unexpected response from update server.',
            currentVersion: env.appVersion,
          );
          continue;
        }
        await _safePref(_prefs?.setLastUpdateCheckAt(currentTime));
        return await persistAndBuildResult(jsonMap);
      } on TimeoutException {
        unreachableHosts.add(host);
        sawTimeout = true;
      } on DioException catch (error) {
        if (_isConnectionOrTimeoutError(error)) {
          unreachableHosts.add(host);
        }
        if (_isTimeoutError(error)) {
          sawTimeout = true;
        } else {
          lastErrorResult ??= AppUpdateCheckResult.error(
            'Could not reach GitHub. Check your internet connection and try again.',
            currentVersion: env.appVersion,
          );
        }
      } catch (error) {
        if (_isConnectionOrTimeoutError(error)) {
          unreachableHosts.add(host);
        }
        if (_isTimeoutError(error)) {
          sawTimeout = true;
        } else {
          lastErrorResult ??= AppUpdateCheckResult.error(
            'Could not check for updates. Please try again.',
            currentVersion: env.appVersion,
          );
        }
      }
    }

    if (manifestSaidUpToDate || (sawNotFound && lastErrorResult == null)) {
      await _safePref(_prefs?.clearCachedUpdateJson());
      await _safePref(_prefs?.setLastUpdateCheckAt(currentTime));
      return AppUpdateCheckResult.upToDate(currentVersion: env.appVersion);
    }
    if (lastErrorResult != null) {
      return lastErrorResult;
    }
    if (timedOut || sawTimeout) {
      return AppUpdateCheckResult.error(
        'Update check timed out. Check your internet connection and try again.',
        currentVersion: env.appVersion,
      );
    }
    return AppUpdateCheckResult.error(
      'Could not check for updates. Please try again.',
      currentVersion: env.appVersion,
    );
  }

  /// Decodes either a pre-parsed Map or a raw JSON String (raw.githubusercontent.com
  /// serves `.json` with `Content-Type: text/plain; charset=utf-8`).
  static Map<String, dynamic>? _decodeJsonMap(dynamic payload) {
    if (payload is Map) {
      return payload.map((k, v) => MapEntry(k.toString(), v));
    }
    if (payload is String) {
      final trimmed = payload.trim();
      if (trimmed.isEmpty) return null;
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map) {
          return decoded.map((k, v) => MapEntry(k.toString(), v));
        }
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  Future<String> downloadAndVerifyUpdate(
    AppUpdateInfo update, {
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final env = await _platform.getEnvironment();
    if (env.updatesDir.trim().isEmpty) {
      throw const AppUpdateException('Update cache directory is unavailable.');
    }

    final initialUri = Uri.tryParse(update.asset.downloadUrl);
    if (initialUri == null || !_isAllowedDownloadUri(initialUri)) {
      throw const AppUpdateException(
        'Blocked untrusted update download address.',
      );
    }

    final updatesDir = Directory(env.updatesDir);
    if (!await updatesDir.exists()) {
      await updatesDir.create(recursive: true);
    }

    final safeTag = _sanitizeFilenamePart(update.tagName);
    final safeAbi = _sanitizeFilenamePart(update.asset.matchedAbi ?? 'apk');
    final targetPath = '${updatesDir.path}/aust_iums_${safeTag}_$safeAbi.apk';
    final partPath = '$targetPath.part';
    final targetFile = File(targetPath);
    final partFile = File(partPath);

    // Reuse an already-downloaded APK if it passes integrity checks.
    if (await _verifyExistingApk(
      targetFile,
      expectedSize: update.asset.sizeBytes,
      expectedSha256: update.asset.sha256Hex,
    )) {
      final length = await targetFile.length();
      onProgress?.call(length, length);
      return targetFile.path;
    }

    if (await partFile.exists()) {
      await partFile.delete();
    }

    IOSink? sink;
    var sinkClosed = false;
    try {
      final response = await _getStreamFollowingSafeRedirects(
        initialUri,
        versionName: env.versionName,
        cancelToken: cancelToken,
      );

      final contentLengthHeader = response.headers.value(Headers.contentLengthHeader);
      final declaredLength = int.tryParse(contentLengthHeader ?? '') ?? -1;
      if (declaredLength > maxApkBytes) {
        await _drainStream(response.data?.stream);
        throw const AppUpdateException('Update file exceeds the allowed size.');
      }

      final totalExpected =
          update.asset.sizeBytes > 0 ? update.asset.sizeBytes : declaredLength;
      final bodyStream = response.data?.stream;
      if (bodyStream == null) {
        throw const AppUpdateException('Empty response from update server.');
      }

      sink = partFile.openWrite(mode: FileMode.writeOnly);
      final digestOutput = _SingleDigestSink();
      final hashInput = sha256.startChunkedConversion(digestOutput);

      var received = 0;
      final headerBytes = <int>[];

      await for (final chunk in bodyStream) {
        if (cancelToken?.isCancelled ?? false) {
          throw DioException.requestCancelled(
            requestOptions: response.requestOptions,
            reason: 'Download cancelled by user.',
          );
        }

        if (headerBytes.length < 4) {
          final needed = 4 - headerBytes.length;
          headerBytes.addAll(chunk.take(needed));
          if (headerBytes.length == 4 && !_hasZipHeader(headerBytes)) {
            throw const AppUpdateException(
              'Downloaded file is not a valid Android APK package.',
            );
          }
        }

        received += chunk.length;
        if (received > maxApkBytes) {
          throw const AppUpdateException('Update file exceeds the allowed size.');
        }

        sink.add(chunk);
        hashInput.add(chunk);
        onProgress?.call(received, totalExpected > 0 ? totalExpected : -1);
      }

      await sink.flush();
      await sink.close();
      sinkClosed = true;
      hashInput.close();

      if (!_hasZipHeader(headerBytes)) {
        throw const AppUpdateException(
          'Downloaded file is not a valid Android APK package.',
        );
      }

      if (received < _minApkBytes) {
        throw const AppUpdateException('Downloaded update file is incomplete.');
      }

      if (update.asset.sizeBytes > 0 && received != update.asset.sizeBytes) {
        throw const AppUpdateException('Incomplete download. Please retry.');
      }

      final expectedSha = update.asset.sha256Hex?.trim().toLowerCase();
      if (expectedSha == null || expectedSha.isEmpty) {
        throw const AppUpdateException(
          'Update integrity digest is missing. Cannot verify package.',
        );
      }
      final actualSha = digestOutput.value?.toString().toLowerCase();
      if (actualSha != expectedSha) {
        throw const AppUpdateException(
          'Update integrity check failed (SHA-256 mismatch).',
        );
      }

      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      await partFile.rename(targetFile.path);
      return targetFile.path;
    } on DioException catch (error) {
      if (CancelToken.isCancel(error)) {
        rethrow;
      }
      throw const AppUpdateException(
        'Download failed. Check your connection and try again.',
      );
    } on AppUpdateException {
      rethrow;
    } catch (_) {
      throw const AppUpdateException(
        'Could not download the update. Please try again.',
      );
    } finally {
      if (sink != null && !sinkClosed) {
        try {
          await sink.close();
        } catch (_) {}
      }
      if (await partFile.exists()) {
        try {
          await partFile.delete();
        } catch (_) {}
      }
    }
  }

  Future<Response<ResponseBody>> _getStreamFollowingSafeRedirects(
    Uri initialUri, {
    required String versionName,
    CancelToken? cancelToken,
  }) async {
    var currentUri = initialUri;
    for (var hop = 0; hop <= _maxRedirects; hop++) {
      if (!_isAllowedDownloadUri(currentUri)) {
        throw const AppUpdateException(
          'Blocked redirect to an untrusted host.',
        );
      }

      final response = await _dio.getUri<ResponseBody>(
        currentUri,
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          followRedirects: false,
          headers: <String, String>{
            'Accept': 'application/vnd.android.package-archive, */*',
            'User-Agent': 'amraust-Android/$versionName',
          },
          validateStatus: (status) => status != null && status < 400,
        ),
      );

      final status = response.statusCode ?? 0;
      if (status == 200) {
        return response;
      }

      if (status == 301 || status == 302 || status == 303 || status == 307 || status == 308) {
        final location = response.headers.value('location')?.trim();
        await _drainStream(response.data?.stream);
        if (location == null || location.isEmpty) {
          throw const AppUpdateException('Invalid redirect from update server.');
        }
        final nextUri = currentUri.resolve(location);
        if (!_isAllowedDownloadUri(nextUri)) {
          throw const AppUpdateException(
            'Blocked redirect to an untrusted host.',
          );
        }
        currentUri = nextUri;
        continue;
      }

      await _drainStream(response.data?.stream);
      throw AppUpdateException('Could not download update (HTTP $status).');
    }

    throw const AppUpdateException('Too many redirects while downloading update.');
  }

  Future<void> _drainStream(Stream<List<int>>? stream) async {
    if (stream == null) return;
    try {
      await stream.drain<void>();
    } catch (_) {}
  }

  Future<bool> _verifyExistingApk(
    File file, {
    required int expectedSize,
    required String? expectedSha256,
  }) async {
    try {
      if (!await file.exists()) return false;
      final length = await file.length();
      if (length < _minApkBytes) return false;
      if (expectedSize > 0 && length != expectedSize) return false;

      final header = <int>[];
      final digestOutput = _SingleDigestSink();
      final hashInput =
          expectedSha256 != null ? sha256.startChunkedConversion(digestOutput) : null;

      await for (final chunk in file.openRead()) {
        if (header.length < 4) {
          header.addAll(chunk.take(4 - header.length));
        }
        if (hashInput != null) {
          hashInput.add(chunk);
        } else if (header.length == 4) {
          break;
        }
      }

      if (!_hasZipHeader(header)) return false;
      if (hashInput != null) {
        hashInput.close();
        final actual = digestOutput.value?.toString().toLowerCase();
        if (actual != expectedSha256) return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  static bool _hasZipHeader(List<int> bytes) {
    return bytes.length >= 4 &&
        bytes[0] == 0x50 &&
        bytes[1] == 0x4B &&
        bytes[2] == 0x03 &&
        bytes[3] == 0x04;
  }

  static String _sanitizeFilenamePart(String value) {
    final cleaned = value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9._-]'), '_');
    return cleaned.isEmpty ? 'update' : cleaned;
  }

  Future<bool> canRequestPackageInstalls() =>
      _platform.canRequestPackageInstalls();

  Future<bool> openUnknownAppSourcesSettings() =>
      _platform.openUnknownAppSourcesSettings();

  Future<ApkInstallResult> installDownloadedApk(String filePath) =>
      _platform.installApk(filePath);

  Future<void> snoozeUpdate(String tagName, {DateTime? now}) async {
    await _prefs?.snoozeUpdateTag(tagName, now ?? DateTime.now());
  }

  Future<void> cleanupOldApks() => _platform.cleanupOldApks();
}

class _SingleDigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) {
    value = data;
  }

  @override
  void close() {}
}
