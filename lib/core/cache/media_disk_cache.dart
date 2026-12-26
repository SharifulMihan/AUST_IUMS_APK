import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Lightweight in-memory + disk image cache for club posters and club logos so
/// Home and Clubs render immediately on app launch without waiting on network.
///
/// Fails gracefully to `null` inside widget tests or offline environments
/// without platform channels.
class MediaDiskCache {
  MediaDiskCache({
    Dio? dio,
    Future<Directory> Function()? directoryProvider,
    this.maxMemoryEntries = 30,
    this.maxDiskFiles = 60,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 15),
                responseType: ResponseType.bytes,
                validateStatus: (s) => s != null && s >= 200 && s < 300,
              ),
            ),
        _directoryProvider = directoryProvider ?? getApplicationSupportDirectory;

  static final MediaDiskCache instance = MediaDiskCache();

  final Dio _dio;
  final Future<Directory> Function() _directoryProvider;
  final int maxMemoryEntries;
  final int maxDiskFiles;

  final LinkedHashMap<String, Uint8List> _memory =
      LinkedHashMap<String, Uint8List>();
  final Map<String, Future<Uint8List?>> _inFlight =
      <String, Future<Uint8List?>>{};
  Directory? _cachedDir;
  bool _dirUnavailable = false;

  /// Synchronous memory lookup for zero-jank first frame rendering.
  Uint8List? getFromMemory(String url) {
    final key = _cacheKey(url);
    final hit = _memory.remove(key);
    if (hit != null) {
      // Touch for LRU order.
      _memory[key] = hit;
    }
    return hit;
  }

  /// Resolves image bytes from memory → disk → HTTP GET, caching the result.
  Future<Uint8List?> getOrFetch(String url) {
    final cleanUrl = url.trim();
    if (cleanUrl.isEmpty ||
        (!cleanUrl.startsWith('https://') && !cleanUrl.startsWith('http://'))) {
      return Future<Uint8List?>.value(null);
    }
    final memHit = getFromMemory(cleanUrl);
    if (memHit != null) return Future<Uint8List?>.value(memHit);

    final key = _cacheKey(cleanUrl);
    final existing = _inFlight[key];
    if (existing != null) return existing;

    final future = _loadOrDownload(cleanUrl, key);
    _inFlight[key] = future;
    future.whenComplete(() => _inFlight.remove(key));
    return future;
  }

  /// Fire-and-forget warmup with bounded concurrency (max 3 simultaneous).
  Future<void> prefetchUrls(Iterable<String> urls) async {
    final unique = <String>[];
    final seen = <String>{};
    for (final raw in urls) {
      final clean = raw.trim();
      if (clean.isEmpty || seen.contains(clean)) continue;
      if (!clean.startsWith('https://') && !clean.startsWith('http://')) continue;
      seen.add(clean);
      if (getFromMemory(clean) == null) {
        unique.add(clean);
      }
    }
    if (unique.isEmpty) return;

    const batchSize = 3;
    for (var i = 0; i < unique.length; i += batchSize) {
      final end = (i + batchSize < unique.length) ? i + batchSize : unique.length;
      final batch = unique.sublist(i, end);
      await Future.wait(
        batch.map((url) => getOrFetch(url).catchError((_) => null)),
      );
    }
  }

  Future<Uint8List?> _loadOrDownload(String url, String key) async {
    // 1. Check disk cache.
    final diskBytes = await _readFromDisk(key);
    if (diskBytes != null && diskBytes.isNotEmpty) {
      _putMemory(key, diskBytes);
      return diskBytes;
    }

    // 2. Skip real HTTP calls inside automated flutter tests unless mocked.
    if (_isFlutterTestBinding()) {
      return null;
    }

    // 3. Download from network.
    try {
      final res = await _dio.get<List<int>>(url);
      final raw = res.data;
      if (raw == null || raw.isEmpty) return null;
      final bytes = raw is Uint8List ? raw : Uint8List.fromList(raw);
      _putMemory(key, bytes);
      unawaited(_writeToDisk(key, bytes));
      return bytes;
    } catch (_) {
      return null;
    }
  }

  bool _isFlutterTestBinding() {
    try {
      return kDebugMode &&
          Platform.environment.containsKey('FLUTTER_TEST');
    } catch (_) {
      return false;
    }
  }

  void _putMemory(String key, Uint8List bytes) {
    _memory.remove(key);
    _memory[key] = bytes;
    while (_memory.length > maxMemoryEntries) {
      _memory.remove(_memory.keys.first);
    }
  }

  String _cacheKey(String url) => sha256.convert(url.codeUnits).toString();

  Future<Directory?> _ensureDir() async {
    if (_dirUnavailable) return null;
    if (_cachedDir != null) return _cachedDir;
    try {
      final root = await _directoryProvider();
      final dir = Directory(
        '${root.path}${Platform.pathSeparator}club_media_cache',
      );
      if (!dir.existsSync()) {
        await dir.create(recursive: true);
      }
      _cachedDir = dir;
      return dir;
    } on MissingPluginException {
      _dirUnavailable = true;
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List?> _readFromDisk(String key) async {
    try {
      final dir = await _ensureDir();
      if (dir == null) return null;
      final file = File('${dir.path}${Platform.pathSeparator}$key.img');
      if (!file.existsSync()) return null;
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeToDisk(String key, Uint8List bytes) async {
    try {
      final dir = await _ensureDir();
      if (dir == null) return;
      final file = File('${dir.path}${Platform.pathSeparator}$key.img');
      await file.writeAsBytes(bytes, flush: true);
      unawaited(_pruneDisk(dir));
    } catch (_) {}
  }

  Future<void> _pruneDisk(Directory dir) async {
    try {
      final files = dir.listSync().whereType<File>().toList();
      if (files.length <= maxDiskFiles) return;
      files.sort((a, b) {
        final am = a.statSync().modified;
        final bm = b.statSync().modified;
        return am.compareTo(bm);
      });
      final removeCount = files.length - maxDiskFiles;
      for (var i = 0; i < removeCount; i++) {
        try {
          files[i].deleteSync();
        } catch (_) {}
      }
    } catch (_) {}
  }
}
