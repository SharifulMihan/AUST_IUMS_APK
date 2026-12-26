import 'dart:convert';
import 'dart:io';

import 'package:aust_iums/core/remote_config/data_manifest_service.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/features/exams/domain/exam_models.dart';
import 'package:aust_iums/features/shared/data/routine_catalog_service.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MapAssetBundle extends CachingAssetBundle {
  _MapAssetBundle(this._assets);
  final Map<String, String> _assets;

  @override
  Future<ByteData> load(String key) async {
    final text = _assets[key];
    if (text == null) throw FlutterError('Missing asset $key');
    final bytes = Uint8List.fromList(utf8.encode(text));
    return ByteData.sublistView(bytes);
  }
}

class _FakeDataAdapter implements HttpClientAdapter {
  _FakeDataAdapter(this._responses);
  final Map<String, ({int status, List<int> bytes})> _responses;
  final List<String> requestedPaths = <String>[];
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.path;
    requestedPaths.add(path);
    requests.add(options);
    final res = _responses[path];
    if (res == null) {
      return ResponseBody.fromString('Not found', 404);
    }
    return ResponseBody.fromBytes(
      res.bytes,
      res.status,
      headers: const <String, List<String>>{
        Headers.contentTypeHeader: <String>['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory tempDir;
  late String bundledRoutine;
  late String bundledCalendar;
  late String bundledHolidays;

  setUpAll(() {
    bundledRoutine = File('assets/data/aust_routines.json').readAsStringSync();
    bundledCalendar =
        File('assets/data/calendar_fallback.json').readAsStringSync();
    bundledHolidays =
        File('assets/data/holidays_fallback.json').readAsStringSync();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    tempDir = await Directory.systemTemp.createTemp('aust_iums_manifest_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Dio buildDio(_FakeDataAdapter adapter) {
    return Dio(
      BaseOptions(
        baseUrl: DataManifestService.baseUrl,
        validateStatus: (s) => s != null && s < 500,
      ),
    )..httpClientAdapter = adapter;
  }

  test('downloads verified updates, reflects renamed holiday immediately, and throttles for 6h',
      () async {
    final prefs = AppPreferences(await SharedPreferences.getInstance());
    final updatedHolidays = bundledHolidays.replaceFirst(
      'Shab-e-Meraj',
      'Shab-e-Meraj (Updated Remote)',
    );
    final updatedBytes = utf8.encode(updatedHolidays);
    final updatedHash = sha256.convert(updatedBytes).toString();
    final calBytes = utf8.encode(bundledCalendar);
    final calHash = sha256.convert(calBytes).toString();
    final routineBytes = utf8.encode(bundledRoutine);
    final routineHash = sha256.convert(routineBytes).toString();

    final manifestJson = jsonEncode(<String, dynamic>{
      'schemaVersion': 1,
      'currentTermId': 'fall2026',
      'minAppVersion': '2.1.0',
      'files': <String, dynamic>{
        'routine': <String, dynamic>{
          'path': 'routines/spring2026.json',
          'version': 2,
          'sha256': routineHash,
        },
        'calendar': <String, dynamic>{
          'path': 'calendar/spring2026.json',
          'version': 2,
          'sha256': calHash,
        },
        'holidays': <String, dynamic>{
          'path': 'holidays/2027.json',
          'version': 2,
          'sha256': updatedHash,
        },
      },
      'syncWindows': <Map<String, dynamic>>[
        <String, dynamic>{
          'from': '2027-05-20',
          'to': '2027-06-10',
          'reason': 'results',
        },
      ],
      'updatedAt': '2026-12-23T15:00:00Z',
    });

    final adapter = _FakeDataAdapter(<String, ({int status, List<int> bytes})>{
      'manifest.json': (status: 200, bytes: utf8.encode(manifestJson)),
      'routines/spring2026.json': (status: 200, bytes: routineBytes),
      'calendar/spring2026.json': (status: 200, bytes: calBytes),
      'holidays/2027.json': (status: 200, bytes: updatedBytes),
    });

    var now = DateTime.utc(2026, 12, 23, 12, 0);
    final bundle = _MapAssetBundle(<String, String>{
      RoutineCatalogService.assetPath: bundledRoutine,
      DataManifestService.calendarFallbackAsset: bundledCalendar,
      DataManifestService.holidaysFallbackAsset: bundledHolidays,
    });

    final service = DataManifestService(
      dio: buildDio(adapter),
      prefs: prefs,
      directoryProvider: () async => tempDir,
      bundle: bundle,
      clock: () => now,
    );

    // Before refresh, resolves bundled fallback.
    final fallbackHolidays = await service.loadHolidayCalendar();
    expect(fallbackHolidays.holidays.first.name, 'Shab-e-Meraj');

    // First refresh fetches manifest + updated datasets and flags minAppVersion.
    final res = await service.refresh(currentAppVersion: '2.0.0');
    expect(res.fetched, isTrue);
    expect(
      res.updatedKeys,
      containsAll(<String>['routine', 'calendar', 'holidays']),
    );
    expect(res.manifest?.currentTermId, 'fall2026');
    expect(res.manifest?.syncWindows.length, 1);
    expect(res.requiresAppUpdate, isTrue);

    // After refresh, resolves remote cached holiday with updated name.
    final remoteHolidays = await service.loadHolidayCalendar();
    expect(
      remoteHolidays.holidays.first.name,
      'Shab-e-Meraj (Updated Remote)',
    );

    // RoutineCatalogService resolves remote cache first.
    final routineService = RoutineCatalogService(
      bundle: bundle,
      remoteDataSource: () =>
          service.readCachedJson(DataManifestService.keyRoutine),
    );
    final catalog = await routineService.loadCatalog();
    expect(catalog.departments.length, 7);

    // Within 6h throttle -> does NOT hit network again.
    adapter.requestedPaths.clear();
    now = now.add(const Duration(hours: 3));
    final throttled = await service.refresh(currentAppVersion: '2.1.0');
    expect(throttled.fetched, isFalse);
    expect(throttled.requiresAppUpdate, isFalse);
    expect(adapter.requestedPaths, isEmpty);

    // After 6h -> checks manifest again, skips unchanged version downloads.
    now = now.add(const Duration(hours: 4));
    final second = await service.refresh(currentAppVersion: '2.1.0');
    expect(second.fetched, isTrue);
    expect(second.updatedKeys, isEmpty);
    expect(adapter.requestedPaths, ['manifest.json']);
  });

  test('rejects corrupted SHA-256 and malformed JSON without overwriting fallback',
      () async {
    final prefs = AppPreferences(await SharedPreferences.getInstance());
    final badHashManifest = jsonEncode(<String, dynamic>{
      'schemaVersion': 1,
      'currentTermId': 'spring2026',
      'minAppVersion': '1.0.0',
      'files': <String, dynamic>{
        'holidays': <String, dynamic>{
          'path': 'holidays/2027.json',
          'version': 2,
          'sha256':
              '0000000000000000000000000000000000000000000000000000000000000000',
        },
        'calendar': <String, dynamic>{
          'path': 'calendar/spring2026.json',
          'version': 2,
          'sha256': sha256.convert(utf8.encode('{"broken": true}')).toString(),
        },
      },
      'syncWindows': const <dynamic>[],
      'updatedAt': '2026-12-23T15:00:00Z',
    });

    final adapter = _FakeDataAdapter(<String, ({int status, List<int> bytes})>{
      'manifest.json': (status: 200, bytes: utf8.encode(badHashManifest)),
      'holidays/2027.json': (status: 200, bytes: utf8.encode(bundledHolidays)),
      'calendar/spring2026.json': (
        status: 200,
        bytes: utf8.encode('{"broken": true}'),
      ),
    });

    final bundle = _MapAssetBundle(<String, String>{
      DataManifestService.calendarFallbackAsset: bundledCalendar,
      DataManifestService.holidaysFallbackAsset: bundledHolidays,
    });

    final service = DataManifestService(
      dio: buildDio(adapter),
      prefs: prefs,
      directoryProvider: () async => tempDir,
      bundle: bundle,
    );

    final res = await service.refresh(force: true);
    expect(res.fetched, isTrue);
    expect(res.updatedKeys, isEmpty);
    expect(prefs.lastManifestFetchAt, isNull);
    expect(adapter.requests.first.queryParameters['t'], isNotNull);
    expect(adapter.requests.first.headers['Cache-Control'], 'no-cache');
    expect(adapter.requests[1].queryParameters['sha256'], isNotNull);

    adapter.requests.clear();
    await service.refresh();
    expect(adapter.requests.first.queryParameters['t'], isNotNull);
    expect(await service.readCachedJson(DataManifestService.keyHolidays), isNull);
    expect(await service.readCachedJson(DataManifestService.keyCalendar), isNull);

    // Fallback bundled assets still resolve cleanly.
    expect((await service.loadAcademicCalendar()).majorExams.length, 2);
    expect((await service.loadHolidayCalendar()).holidays.length, 20);
  });

  test('calendar dates and day counters use Dhaka time', () {
    final exam = AcademicExamEvent.fromJson({
      'id': 'midterm',
      'title': 'Midterm',
      'startDate': '2027-01-31T00:00:00',
      'endDate': '2027-02-06T23:59:59+06:00',
    });
    expect(exam.startDate.toUtc(), DateTime.utc(2027, 1, 30, 18));
    expect(exam.endDate.toUtc(), DateTime.utc(2027, 2, 6, 17, 59, 59));
    expect(exam.totalSpanDays, 7);
    expect(exam.currentOngoingDay(DateTime.utc(2027, 1, 31, 18)), 2);
  });

  test('calendar dates and day counters use Dhaka time', () {
    final exam = AcademicExamEvent.fromJson({
      'id': 'midterm',
      'title': 'Midterm',
      'startDate': '2027-01-31T00:00:00',
      'endDate': '2027-02-06T23:59:59+06:00',
    });
    expect(exam.startDate.toUtc(), DateTime.utc(2027, 1, 30, 18));
    expect(exam.endDate.toUtc(), DateTime.utc(2027, 2, 6, 17, 59, 59));
    expect(exam.totalSpanDays, 7);
    expect(exam.currentOngoingDay(DateTime.utc(2027, 1, 31, 18)), 2);
  });

  test('falls back to empty calendars when both cache and bundled asset are unavailable',
      () async {
    final service = DataManifestService(
      dio: buildDio(_FakeDataAdapter(const {})),
      directoryProvider: () async => tempDir,
      bundle: _MapAssetBundle(const <String, String>{}),
    );

    expect((await service.loadAcademicCalendar()).events, isEmpty);
    expect((await service.loadHolidayCalendar()).holidays, isEmpty);
  });
}
