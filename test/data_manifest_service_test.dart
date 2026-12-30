import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aust_iums/core/remote_config/data_manifest_service.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/features/exams/domain/exam_models.dart';
import 'package:aust_iums/features/shared/data/routine_catalog_service.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  final busBytes = File('aust-iums-data/bus/timetable.json').readAsBytesSync();
  final busEntry = {
    'path': 'bus/timetable.json',
    'version': 1,
    'sha256': sha256.convert(busBytes).toString(),
  };
  late String sourceRoutine;
  late String sourceCalendar;
  late String sourceHolidays;

  setUpAll(() {
    sourceRoutine = File('aust-iums-data/routines/spring2026.json')
        .readAsStringSync();
    sourceCalendar = File('aust-iums-data/calendar/spring2026.json')
        .readAsStringSync();
    sourceHolidays = File('aust-iums-data/holidays/2027.json')
        .readAsStringSync();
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

  test('concurrent reads share one parse and an old load cannot overwrite an update', () async {
    final first = Completer<RoutineCatalog?>();
    final latest = RoutineCatalog.fromJsonString(sourceRoutine);
    var reads = 0;
    final service = RoutineCatalogService(
      remoteDataSource: () {
        reads++;
        return reads == 1 ? first.future : Future.value(latest);
      },
    );
    final splash = service.loadCatalog();
    final home = service.loadCatalog();
    expect(reads, 1);
    service.clearMemoryCache();
    expect(await service.loadCatalog(), same(latest));
    first.complete(RoutineCatalog.fromJsonString(sourceRoutine));
    expect(await splash, same(await home));
    expect(await service.loadCatalog(), same(latest));
    expect(reads, 2);
  });

  test('live release downloads and survives an offline restart', () async {
    final live = DataManifestService(directoryProvider: () async => tempDir);
    final result = await live.refresh(force: true);
    expect(result.updatedKeys, containsAll(DataManifestService.knownKeys));
    final offline = DataManifestService(
      dio: buildDio(_FakeDataAdapter({})),
      directoryProvider: () async => tempDir,
    );
    expect((await offline.refresh(force: true)).fetched, isFalse);
    expect((await offline.loadBusTimetable()).byId, isNotEmpty);
    expect((await offline.loadAcademicCalendar()).events, isNotEmpty);
    expect((await offline.loadHolidayCalendar()).holidays, isNotEmpty);
    expect((await offline.loadRoutineCatalog())!.departments, isNotEmpty);
  }, skip: !const bool.fromEnvironment('LIVE_SCHEDULES'));

  test('downloads verified updates, reflects renamed holiday immediately, and throttles for 15 minutes', () async {
    final prefs = AppPreferences(await SharedPreferences.getInstance());
    final updatedHolidays = sourceHolidays.replaceFirst(
      'Shab-e-Meraj',
      'Shab-e-Meraj (Updated Remote)',
    );
    final updatedBytes = utf8.encode(updatedHolidays);
    final updatedHash = sha256.convert(updatedBytes).toString();
    final calBytes = utf8.encode(sourceCalendar);
    final calHash = sha256.convert(calBytes).toString();
    final routineBytes = utf8.encode(sourceRoutine);
    final routineHash = sha256.convert(routineBytes).toString();

    final manifestJson = jsonEncode(<String, dynamic>{
      'schemaVersion': 1,
      'currentTermId': 'spring2026',
      'minAppVersion': '2.1.0',
      'files': <String, dynamic>{
        'bus': busEntry,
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
      'bus/timetable.json': (status: 200, bytes: busBytes),
      'routines/spring2026.json': (status: 200, bytes: routineBytes),
      'calendar/spring2026.json': (status: 200, bytes: calBytes),
      'holidays/2027.json': (status: 200, bytes: updatedBytes),
    });

    var now = DateTime.utc(2026, 12, 23, 12, 0);

    final service = DataManifestService(
      dio: buildDio(adapter),
      prefs: prefs,
      directoryProvider: () async => tempDir,
      clock: () => now,
    );

    // Before refresh, has no bundled fallback.
    final fallbackHolidays = await service.loadHolidayCalendar();
    expect(fallbackHolidays.holidays, isEmpty);

    // First refresh fetches manifest + updated datasets and flags minAppVersion.
    final res = await service.refresh(currentAppVersion: '2.0.0');
    expect(res.fetched, isTrue);
    expect(
      res.updatedKeys,
      containsAll(<String>['routine', 'calendar', 'holidays', 'bus']),
    );
    expect(res.manifest?.currentTermId, 'spring2026');
    expect(res.manifest?.syncWindows.length, 1);
    expect(res.requiresAppUpdate, isTrue);

    // After refresh, resolves remote cached holiday with updated name.
    final remoteHolidays = await service.loadHolidayCalendar();
    expect(remoteHolidays.holidays.first.name, 'Shab-e-Meraj (Updated Remote)');

    // RoutineCatalogService resolves remote cache first.
    final routineService = RoutineCatalogService(
      remoteDataSource: service.loadRoutineCatalog,
    );
    final catalog = await routineService.loadCatalog();
    expect(catalog.departments.length, 7);

    // Within 15 minutes throttle -> does NOT hit network again.
    adapter.requestedPaths.clear();
    now = now.add(const Duration(minutes: 10));
    final throttled = await service.refresh(currentAppVersion: '2.1.0');
    expect(throttled.fetched, isFalse);
    expect(throttled.requiresAppUpdate, isFalse);
    expect(adapter.requestedPaths, isEmpty);

    // After 15 minutes -> checks manifest again, skips unchanged version downloads.
    now = now.add(const Duration(minutes: 6));
    final second = await service.refresh(currentAppVersion: '2.1.0');
    expect(second.fetched, isTrue);
    expect(second.updatedKeys, isEmpty);
    expect(adapter.requestedPaths, ['manifest.json']);

    // Simulate a restart without connectivity.
    final offline = DataManifestService(
      dio: buildDio(_FakeDataAdapter({})),
      directoryProvider: () async => tempDir,
    );
    expect((await offline.refresh(force: true)).fetched, isFalse);
    expect((await offline.loadBusTimetable()).byId.length, 27);
    expect((await offline.loadAcademicCalendar()).majorExams.length, 2);
    expect(
      (await offline.loadHolidayCalendar()).holidays.first.name,
      'Shab-e-Meraj (Updated Remote)',
    );
    expect(await offline.readCachedJson('routine'), sourceRoutine);

    final next = jsonDecode(manifestJson) as Map<String, dynamic>;
    final broken = utf8.encode('[]');
    next['files']['bus'] = {
      'path': 'bus/timetable.json',
      'version': 2,
      'sha256': sha256.convert(broken).toString(),
    };
    next['currentTermId'] = 'fall2026';
    adapter._responses['manifest.json'] = (
      status: 200,
      bytes: utf8.encode(jsonEncode(next)),
    );
    adapter._responses['bus/timetable.json'] = (status: 200, bytes: broken);
    adapter.requestedPaths.clear();
    final failed = await service.refresh(force: true);
    expect(failed.updatedKeys, isEmpty);
    expect(adapter.requestedPaths, ['manifest.json', 'bus/timetable.json']);
    expect((await offline.readCachedManifest())!.currentTermId, 'spring2026');
    expect((await offline.loadBusTimetable()).byId.length, 27);
    next['files']['bus']['sha256'] = '0' * 64;
    adapter._responses['manifest.json'] = (
      status: 200,
      bytes: utf8.encode(jsonEncode(next)),
    );
    adapter._responses['bus/timetable.json'] = (status: 200, bytes: busBytes);
    expect((await service.refresh(force: true)).updatedKeys, isEmpty);
    expect((await offline.loadBusTimetable()).byId.length, 27);
  });

  test(
    'rejects corrupted SHA-256 and malformed JSON without overwriting fallback',
    () async {
      final prefs = AppPreferences(await SharedPreferences.getInstance());
      final badHashManifest = jsonEncode(<String, dynamic>{
        'schemaVersion': 1,
        'currentTermId': 'spring2026',
        'minAppVersion': '1.0.0',
        'files': <String, dynamic>{
          'bus': busEntry,
          'routine': {
            'path': 'routines/spring2026.json',
            'version': 2,
            'sha256': sha256.convert(utf8.encode(sourceRoutine)).toString(),
          },
          'holidays': <String, dynamic>{
            'path': 'holidays/2027.json',
            'version': 2,
            'sha256': '0000000000000000000000000000000000000000000000000000000000000000',
          },
          'calendar': <String, dynamic>{
            'path': 'calendar/spring2026.json',
            'version': 2,
            'sha256': sha256
                .convert(utf8.encode('{"broken": true}'))
                .toString(),
          },
        },
        'syncWindows': const <dynamic>[],
        'updatedAt': '2026-12-23T15:00:00Z',
      });

      final adapter = _FakeDataAdapter(
        <String, ({int status, List<int> bytes})>{
          'manifest.json': (status: 200, bytes: utf8.encode(badHashManifest)),
          'routines/spring2026.json': (
            status: 200,
            bytes: utf8.encode(sourceRoutine),
          ),
          'holidays/2027.json': (
            status: 200,
            bytes: utf8.encode(sourceHolidays),
          ),
          'calendar/spring2026.json': (
            status: 200,
            bytes: utf8.encode('{"broken": true}'),
          ),
        },
      );

      final service = DataManifestService(
        dio: buildDio(adapter),
        prefs: prefs,
        directoryProvider: () async => tempDir,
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
      expect(
        await service.readCachedJson(DataManifestService.keyHolidays),
        isNull,
      );
      expect(
        await service.readCachedJson(DataManifestService.keyCalendar),
        isNull,
      );

      // No partially downloaded release becomes visible.
      expect((await service.loadAcademicCalendar()).majorExams, isEmpty);
      expect((await service.loadHolidayCalendar()).holidays, isEmpty);
    },
  );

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

  test('falls back to empty calendars when both cache and bundled asset are unavailable', () async {
    final service = DataManifestService(
      dio: buildDio(_FakeDataAdapter(const {})),
      directoryProvider: () async => tempDir,
    );

    expect((await service.loadAcademicCalendar()).events, isEmpty);
    expect((await service.loadHolidayCalendar()).holidays, isEmpty);
  });
}
