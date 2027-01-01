import 'dart:io';
import 'dart:typed_data';

import 'package:aust_iums/core/cache/snapshot_cache.dart';
import 'package:aust_iums/core/errors/app_failure.dart';
import 'package:aust_iums/core/identity/app_identity.dart';
import 'package:aust_iums/core/network/iums_api_client.dart';
import 'package:aust_iums/core/network/iums_endpoints.dart';
import 'package:aust_iums/features/shared/data/cached_iums_repository.dart';
import 'package:aust_iums/features/shared/data/demo_iums_repository.dart';
import 'package:aust_iums/features/shared/data/iums_repository.dart';
import 'package:aust_iums/features/shared/data/live_iums_repository.dart';
import 'package:aust_iums/features/shared/data/routine_catalog_service.dart';
import 'package:aust_iums/features/shared/domain/models/attendance_models.dart';
import 'package:aust_iums/features/shared/domain/models/notice_models.dart';
import 'package:aust_iums/features/shared/domain/models/payment_models.dart';
import 'package:aust_iums/features/shared/domain/models/result_models.dart';
import 'package:aust_iums/features/shared/domain/models/routine_models.dart';
import 'package:aust_iums/features/shared/domain/models/student_profile.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class _CountingCache extends SnapshotCache {
  int profileReads = 0;

  @override
  Future<CachedSnapshot<StudentProfile>?> readProfile({String? studentId}) async {
    profileReads++;
    return null;
  }
}

class _StubCatalogService extends RoutineCatalogService {
  _StubCatalogService(this._catalog);

  final RoutineCatalog _catalog;

  @override
  Future<RoutineCatalog> loadCatalog({
    RoutineRemoteDataSource? dataSource,
    bool forceReload = false,
  }) async =>
      _catalog;
}

class _FixedStatusAdapter implements HttpClientAdapter {
  _FixedStatusAdapter(this.statusCode);

  final int statusCode;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      '{"error":"expired_token"}',
      statusCode,
      headers: const <String, List<String>>{
        Headers.contentTypeHeader: <String>['application/json'],
      },
    );
  }
}

class _FakeRemoteRepository implements IumsRepository {
  _FakeRemoteRepository({
    this.profile,
    this.results,
    this.payments,
    this.routine,
    this.photo,
    this.throwOnFetch,
    this.notices = const [],
  });

  StudentProfile? profile;
  AcademicResults? results;
  PaymentSummary? payments;
  List<RoutineClass>? routine;
  Uint8List? photo;
  Object? throwOnFetch;
  List<NoticeItem> notices;
  int noticeCalls = 0;

  int profileCalls = 0;
  int resultsCalls = 0;
  int paymentsCalls = 0;
  int routineCalls = 0;
  int photoCalls = 0;

  @override
  bool get isDemo => false;

  @override
  Future<StudentProfile> fetchProfile() async {
    profileCalls++;
    if (throwOnFetch != null) throw throwOnFetch!;
    return profile!;
  }

  @override
  Future<AcademicResults> fetchResults() async {
    resultsCalls++;
    if (throwOnFetch != null) throw throwOnFetch!;
    return results!;
  }

  @override
  Future<PaymentSummary> fetchPayments() async {
    paymentsCalls++;
    if (throwOnFetch != null) throw throwOnFetch!;
    return payments!;
  }

  @override
  Future<List<RoutineClass>> fetchRoutine() async {
    routineCalls++;
    if (throwOnFetch != null) throw throwOnFetch!;
    return routine!;
  }

  @override
  Future<Uint8List?> fetchProfilePhoto(String studentId) async {
    photoCalls++;
    if (throwOnFetch != null) throw throwOnFetch!;
    return photo;
  }

  @override
  Future<List<CourseAttendance>> fetchAttendance() async =>
      const <CourseAttendance>[];

  @override
  Future<List<NoticeItem>> fetchNotices() async {
    noticeCalls++;
    return notices;
  }
}

void main() {
  test(
    'stale cached notices older than 14 days are evicted and trigger immediate remote fetch',
    () async {
      final now = DateTime(2027, 1, 1, 12);
      final staleNotice = NoticeItem(
        id: 'stale-1',
        title: 'Grade Sheet Application Status: WAITING FOR PAYMENT',
        summary: 'Old alert',
        body: 'Old alert',
        publishedAtLabel: '05-11-2026 10:',
        publishedAt: DateTime(2026, 11, 5),
        category: NoticeCategory.exam,
      );
      final freshNotice = NoticeItem(
        id: '3555',
        title: 'Recent AUST Notice',
        summary: 'Published yesterday',
        body: 'Published yesterday',
        publishedAtLabel: '31 Dec 2026',
        publishedAt: DateTime(2026, 12, 31),
        category: NoticeCategory.academic,
      );
      final remote = _FakeRemoteRepository(notices: <NoticeItem>[freshNotice]);
      List<NoticeItem> stored = <NoticeItem>[staleNotice];
      DateTime? lastSync = now.toUtc();

      final repo = CachedIumsRepository(
        remote: remote,
        cache: SnapshotCache(),
        hasLiveToken: () => true,
        clock: () => now,
        readCachedNotices: () => stored,
        readNoticesSyncedAt: () => lastSync,
        writeCachedNotices: (items, syncedAt) async {
          stored = items;
          lastSync = syncedAt;
        },
      );

      final result = await repo.fetchNotices();
      expect(remote.noticeCalls, 1);
      expect(result.map((n) => n.id).toList(), <String>['3555']);
      expect(stored.map((n) => n.id).toList(), <String>['3555']);
    },
  );

  test(
    'notice reads triggered by a refresh do not fetch again during cooldown',
    () async {
      final notices = await const DemoIumsRepository().fetchNotices();
      final remote = _FakeRemoteRepository(notices: notices);
      var now = DateTime.utc(2027, 1, 1);
      DateTime? lastSync;
      late CachedIumsRepository repo;
      const scope = CachedIumsRepository.scopeNotices;

      CachedIumsRepository createRepository() => CachedIumsRepository(
        remote: remote,
        cache: SnapshotCache(),
        hasLiveToken: () => false,
        clock: () => now,
        readCachedNotices: () => notices,
        readNoticesSyncedAt: () => lastSync,
        writeCachedNotices: (_, syncedAt) async => lastSync = syncedAt,
        onBackgroundRefreshed: (_) => repo.fetchNotices(),
      );

      repo = createRepository();
      await repo.fetchNotices();
      await Future<void>.delayed(Duration.zero);
      expect(remote.noticeCalls, 1);

      repo = createRepository();
      await repo.fetchNotices();
      expect(remote.noticeCalls, 1);
      now = now.add(const Duration(minutes: 15));
      await repo.fetchNotices();
      await Future<void>.delayed(Duration.zero);
      expect(remote.noticeCalls, 2);

      repo.requestForceRefresh([scope]);
      await repo.fetchNotices();
      expect(remote.noticeCalls, 3);
    },
  );

  test('results and payments propagate a failed IUMS lookup', () async {
    final client = IumsApiClient(
      initialAccessToken: 'test-token',
      dioOverride: Dio(
        BaseOptions(
          baseUrl: 'https://iums.aust.edu/',
          validateStatus: (_) => true,
        ),
      )..httpClientAdapter = _FixedStatusAdapter(503),
    );
    final remote = LiveIumsRepository(client);
    final unavailable = isA<ServerFailure>().having(
      (error) => error.statusCode,
      'statusCode',
      503,
    );
    await expectLater(remote.fetchResults(), throwsA(unavailable));
    await expectLater(remote.fetchPayments(), throwsA(unavailable));
  });

  test('an empty refresh preserves populated results and payments', () async {
    const demo = DemoIumsRepository();
    final results = await demo.fetchResults();
    final payments = await demo.fetchPayments();
    final cache = SnapshotCache();
    final savedAt = DateTime.utc(2027, 1, 1);
    await cache.writeResults(results, syncedAt: savedAt);
    await cache.writePayments(payments, syncedAt: savedAt);
    final remote = _FakeRemoteRepository(
      results: const AcademicResults(
        cgpa: 0,
        completedCredits: 0,
        totalCredits: 160,
        standing: '',
        semesters: [],
      ),
      payments: const PaymentSummary(
        totalDueBdt: 0,
        totalPaidThisYearBdt: 0,
        nextDeadlineLabel: null,
        records: [],
      ),
    );
    final repo = CachedIumsRepository(
      remote: remote,
      cache: cache,
      hasLiveToken: () => true,
    )..requestForceRefresh();
    expect((await repo.fetchResults()).cgpa, results.cgpa);
    expect((await repo.fetchPayments()).totalDueBdt, payments.totalDueBdt);
    expect((await cache.readResults())?.syncedAt, savedAt);
    expect((await cache.readPayments())?.syncedAt, savedAt);
  });

  late Directory tempDir;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    tempDir = await Directory.systemTemp.createTemp('aust_iums_cache_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Model toJson / fromJson round-trip', () {
    test('preserves StudentProfile, AcademicResults, PaymentSummary, RoutineClass without double-prefixing',
        () async {
      const demo = DemoIumsRepository();
      final profile = await demo.fetchProfile();
      final results = await demo.fetchResults();
      final payments = await demo.fetchPayments();
      final routine = await demo.fetchRoutine();

      final decodedProfile = StudentProfile.fromJson(profile.toJson());
      expect(decodedProfile.id, profile.id);
      expect(decodedProfile.name, profile.name);
      expect(decodedProfile.section, profile.section);
      expect(decodedProfile.theorySection, 'B');
      expect(decodedProfile.year, profile.year);
      expect(decodedProfile.academicSemester, profile.academicSemester);
      expect(decodedProfile.cgpa, profile.cgpa);

      // Verify SemesterResult with "1.2 · Fall, 2025" does not double-prefix.
      final prefixedSem = SemesterResult(
        semesterName: '1.2 · Fall, 2025',
        shortLabel: '1-2',
        gpa: 3.78,
        cumulativeCgpa: 3.60,
        credits: 20.25,
        cumulativeCredits: 40.5,
        semesterIdNumber: 11022025,
        year: 1,
        semester: 2,
        allCoursesGraded: true,
        isCalculatedLocally: true,
        courses: results.semesters.first.courses,
      );
      final wrappedResults = AcademicResults(
        cgpa: results.cgpa,
        completedCredits: results.completedCredits,
        totalCredits: results.totalCredits,
        standing: results.standing,
        semesters: <SemesterResult>[prefixedSem],
      );
      final decodedResults = AcademicResults.fromJson(wrappedResults.toJson());
      expect(decodedResults.cgpa, wrappedResults.cgpa);
      expect(decodedResults.semesters.single.semesterName, '1.2 · Fall, 2025');
      expect(decodedResults.semesters.single.cumulativeCredits, 40.5);
      expect(decodedResults.semesters.single.isCalculatedLocally, isTrue);

      final decodedPayments = PaymentSummary.fromJson(payments.toJson());
      expect(decodedPayments.totalDueBdt, payments.totalDueBdt);
      expect(decodedPayments.records.length, payments.records.length);
      for (var i = 0; i < payments.records.length; i++) {
        expect(
          decodedPayments.records[i].dueDateLabel,
          payments.records[i].dueDateLabel,
        );
        expect(decodedPayments.records[i].status, payments.records[i].status);
      }

      final decodedRoutine = routine
          .map((c) => RoutineClass.fromJson(c.toJson()))
          .toList(growable: false);
      expect(decodedRoutine.length, routine.length);
      expect(decodedRoutine.first.room, routine.first.room);
      expect(decodedRoutine.first.courseCode, routine.first.courseCode);
    });
  });

  group('SnapshotCache', () {
    test('large photos round-trip off the UI isolate and remain account scoped', () async {
      final cache = SnapshotCache(directoryProvider: () async => tempDir);
      final bytes = Uint8List.fromList(List.generate(32768, (i) => i % 256));
      await cache.writeProfilePhoto('test-a', bytes);
      expect((await cache.readProfilePhoto('test-a'))?.data, bytes);
      expect(await cache.readProfilePhoto('test-b'), isNull);
    });
    test('stores and restores profile, results, payments, routine, and encrypted photo',
        () async {
      const demo = DemoIumsRepository();
      final cache = SnapshotCache(directoryProvider: () async => tempDir);
      final t1 = DateTime.utc(2026, 12, 23, 12, 0);

      final profile = await demo.fetchProfile();
      final results = await demo.fetchResults();
      final payments = await demo.fetchPayments();
      final routine = await demo.fetchRoutine();
      final photoBytes = Uint8List.fromList(
        List<int>.generate(128, (i) => (i * 7) % 256),
      );

      await cache.writeProfile(profile, syncedAt: t1);
      await cache.writeResults(results, syncedAt: t1);
      await cache.writePayments(payments, syncedAt: t1);
      await cache.writeRoutine(routine, syncedAt: t1);
      await cache.writeProfilePhoto(profile.id, photoBytes, syncedAt: t1);

      expect((await cache.readProfile())?.data.id, profile.id);
      expect((await cache.readResults())?.data.cgpa, results.cgpa);
      expect((await cache.readPayments())?.data.totalDueBdt, payments.totalDueBdt);
      expect((await cache.readRoutine())?.data.length, routine.length);
      expect((await cache.readProfilePhoto(profile.id))?.data, photoBytes);
      expect(await cache.readLatestSyncedAt(), t1);

      // Verify photo file on disk is actually encrypted (not plaintext JSON/bytes).
      final encFile = File(
        '${tempDir.path}${Platform.pathSeparator}cache${Platform.pathSeparator}profile_photo_v1.enc',
      );
      expect(await encFile.exists(), isTrue);
      final rawOnDisk = await encFile.readAsBytes();
      expect(String.fromCharCodes(rawOnDisk), isNot(contains(profile.id)));

      // Tampering with ciphertext invalidates MAC and returns null cleanly.
      final tampered = Uint8List.fromList(rawOnDisk);
      tampered[20] ^= 0xff;
      await encFile.writeAsBytes(tampered, flush: true);
      expect(await cache.readProfilePhoto(profile.id), isNull);

      // clearAll removes both secure storage snapshots and encrypted file.
      await cache.clearAll();
      expect(await cache.readProfile(), isNull);
      expect(await cache.readResults(), isNull);
      expect(await cache.readPayments(), isNull);
      expect(await cache.readRoutine(), isNull);
      expect(await encFile.exists(), isFalse);
    });

    test('isolates profile, results, payments, and routine snapshots by studentId',
        () async {
      const demo = DemoIumsRepository();
      final cache = SnapshotCache(directoryProvider: () async => tempDir);
      final t1 = DateTime.utc(2026, 12, 24, 9, 0);

      final profile = await demo.fetchProfile();
      final results = await demo.fetchResults();
      final payments = await demo.fetchPayments();
      final routine = await demo.fetchRoutine();

      await cache.writeProfile(profile, syncedAt: t1, studentId: '20230104088');
      await cache.writeResults(results, syncedAt: t1, studentId: '20230104088');
      await cache.writePayments(payments, syncedAt: t1, studentId: '20230104088');
      await cache.writeRoutine(routine, syncedAt: t1, studentId: '20230104088');

      expect(await cache.readCachedStudentId(), '20230104088');

      // Matching student reads succeed.
      expect(
        (await cache.readProfile(studentId: '20230104088'))?.data.id,
        profile.id,
      );
      expect(
        (await cache.readResults(studentId: '20230104088'))?.data.cgpa,
        results.cgpa,
      );
      expect(
        (await cache.readPayments(studentId: '20230104088'))?.data.totalDueBdt,
        payments.totalDueBdt,
      );
      expect(
        (await cache.readRoutine(studentId: '20230104088'))?.data.length,
        routine.length,
      );

      // Different student must receive null across all envelopes.
      expect(await cache.readProfile(studentId: '20230104099'), isNull);
      expect(await cache.readResults(studentId: '20230104099'), isNull);
      expect(await cache.readPayments(studentId: '20230104099'), isNull);
      expect(await cache.readRoutine(studentId: '20230104099'), isNull);
    });
  });

  group('CachedIumsRepository', () {
    test('serves cached profile, CGPA, payments, and routine when token is expired/cleared',
        () async {
      const demo = DemoIumsRepository();
      final profile = await demo.fetchProfile();
      final results = await demo.fetchResults();
      final payments = await demo.fetchPayments();
      final routine = await demo.fetchRoutine();

      final cache = SnapshotCache(directoryProvider: () async => tempDir);
      var hasToken = true;
      DateTime? lastSynced;
      var expiredCount = 0;

      final photoBytes = Uint8List.fromList(const <int>[1, 2, 3, 4, 5, 6, 7, 8]);
      final remote = _FakeRemoteRepository(
        profile: profile,
        results: results,
        payments: payments,
        routine: routine,
        photo: photoBytes,
      );

      final repo = CachedIumsRepository(
        remote: remote,
        cache: cache,
        hasLiveToken: () => hasToken,
        onSynced: (at) => lastSynced = at,
        onSessionExpired: () => expiredCount++,
      );

      // Initial live sync populates cache.
      expect((await repo.fetchProfile()).id, profile.id);
      expect((await repo.fetchResults()).cgpa, results.cgpa);
      expect((await repo.fetchPayments()).totalDueBdt, payments.totalDueBdt);
      expect((await repo.fetchRoutine()).length, routine.length);
      expect(await repo.fetchProfilePhoto(profile.id), photoBytes);
      expect(lastSynced, isNotNull);
      expect(remote.profileCalls, 1);
      expect(remote.photoCalls, 1);

      // Simulate killing app and clearing expired token (>30 min later).
      hasToken = false;
      final cachedRepo = CachedIumsRepository(
        remote: remote,
        cache: cache,
        hasLiveToken: () => hasToken,
        onSynced: (at) => lastSynced = at,
        onSessionExpired: () => expiredCount++,
      );

      expect((await cachedRepo.fetchProfile()).id, profile.id);
      expect((await cachedRepo.fetchResults()).cgpa, results.cgpa);
      expect((await cachedRepo.fetchPayments()).totalDueBdt, payments.totalDueBdt);
      expect((await cachedRepo.fetchRoutine()).length, routine.length);
      expect(await cachedRepo.fetchProfilePhoto(profile.id), photoBytes);

      // Zero extra remote calls made; no exception thrown.
      expect(remote.profileCalls, 1);
      expect(remote.resultsCalls, 1);
      expect(remote.paymentsCalls, 1);
      expect(remote.routineCalls, 1);
      expect(remote.photoCalls, 1);
      expect(expiredCount, 0);
    });

    test('stale-while-revalidate refreshes in background and swallows SessionExpiredFailure',
        () async {
      const demo = DemoIumsRepository();
      final initialProfile = await demo.fetchProfile();
      final updatedProfile = initialProfile.copyWith(cgpa: 3.91);

      final cache = SnapshotCache(directoryProvider: () async => tempDir);
      await cache.writeProfile(
        initialProfile,
        syncedAt: DateTime.utc(2026, 12, 20),
      );

      final refreshedScopes = <String>[];
      var expiredCount = 0;
      final remote = _FakeRemoteRepository(profile: updatedProfile);

      final repo = CachedIumsRepository(
        remote: remote,
        cache: cache,
        hasLiveToken: () => true,
        onBackgroundRefreshed: refreshedScopes.add,
        onSessionExpired: () => expiredCount++,
      );

      // Returns cached immediately, then updates in background.
      final first = await repo.fetchProfile();
      expect(first.cgpa, initialProfile.cgpa);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(refreshedScopes, [CachedIumsRepository.scopeProfile]);
      expect((await cache.readProfile())?.data.cgpa, 3.91);
      expect(expiredCount, 0);

      // Next background refresh hits SessionExpiredFailure -> no throw, marks expired.
      final expiringRemote = _FakeRemoteRepository(
        throwOnFetch: const SessionExpiredFailure(),
      );
      final expiringRepo = CachedIumsRepository(
        remote: expiringRemote,
        cache: cache,
        hasLiveToken: () => true,
        onSessionExpired: () => expiredCount++,
      );
      final second = await expiringRepo.fetchProfile();
      expect(second.cgpa, 3.91);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(expiredCount, 1);
    });

    test('throws SessionExpiredFailure only when there is no cache and no token',
        () async {
      final cache = SnapshotCache(directoryProvider: () async => tempDir);
      final remote = _FakeRemoteRepository();
      var expiredCount = 0;

      final repo = CachedIumsRepository(
        remote: remote,
        cache: cache,
        hasLiveToken: () => false,
        onSessionExpired: () => expiredCount++,
      );

      await expectLater(
        repo.fetchResults(),
        throwsA(isA<SessionExpiredFailure>()),
      );
      expect(expiredCount, 1);
    });

    test('fetchRoutine self-heals empty cached list using profile and AppIdentity fallbacks when unsynced',
        () async {
      final rawCatalog = File('assets/data/aust_routines.json').readAsStringSync();
      final catalog = RoutineCatalog.fromJsonString(rawCatalog);
      final catalogService = _StubCatalogService(catalog);

      const profile = StudentProfile(
        id: '20230104088',
        name: 'Test Student',
        shortName: 'Test',
        department: 'Computer Science & Engineering',
        program: 'B.Sc. in Computer Science and Engineering',
        yearSemester: '3rd Year · 2nd Semester',
        section: 'Section B (Lab B1)',
        advisor: 'Advisor',
        email: 'a@aust.edu',
        phone: '01700000000',
        bloodGroup: 'O+',
        batch: 'Spring, 2026',
        cgpa: 3.5,
        cgpaDelta: 0.0,
        completedCredits: 90,
        totalCredits: 160,
        standing: 'Good',
      );
      expect(catalog.findRoutineForProfile(profile), isNotEmpty);

      final identity = AppIdentity.fromProfile(profile);
      expect(catalog.findRoutineForIdentity(identity), isNotEmpty);

      final cache = SnapshotCache(directoryProvider: () async => tempDir);
      // Simulate a poisoned empty routine cache saved previously.
      await cache.writeRoutine(const <RoutineClass>[], syncedAt: DateTime.utc(2026, 12, 20));
      await cache.writeProfile(profile, syncedAt: DateTime.utc(2026, 12, 20));

      final remote = _FakeRemoteRepository(routine: const <RoutineClass>[]);
      final repoWithProfile = CachedIumsRepository(
        remote: remote,
        cache: cache,
        routineCatalog: catalogService,
        hasLiveToken: () => false,
      );

      final fromProfile = await repoWithProfile.fetchRoutine();
      expect(fromProfile, isNotEmpty);
      expect(remote.routineCalls, 0);

      // A matching saved identity takes the fast path even when the profile
      // store is busy serving Home's parallel profile request.
      final counting = _CountingCache();
      final fast = CachedIumsRepository(
        remote: remote,
        cache: counting,
        routineCatalog: catalogService,
        readIdentity: () => identity,
        readActiveStudentId: () => identity.studentId,
        hasLiveToken: () => true,
      );
      expect((await fast.fetchRoutine()).length, fromProfile.length);
      expect(counting.profileReads, 0);
      expect(remote.routineCalls, 0);

      // Clear all snapshots and verify fallback via persistent AppIdentity alone.
      await cache.clearAll();
      final repoWithIdentity = CachedIumsRepository(
        remote: remote,
        cache: cache,
        routineCatalog: catalogService,
        readIdentity: () => identity,
        hasLiveToken: () => false,
      );

      final fromIdentity = await repoWithIdentity.fetchRoutine();
      expect(fromIdentity, isNotEmpty);
    });

    test('fetchRoutine never persists an empty list to cache in foreground or background',
        () async {
      final cache = SnapshotCache(directoryProvider: () async => tempDir);
      final emptyRemote = _FakeRemoteRepository(routine: const <RoutineClass>[]);
      final repo = CachedIumsRepository(
        remote: emptyRemote,
        cache: cache,
        hasLiveToken: () => true,
      );

      final result = await repo.fetchRoutine();
      expect(result, isEmpty);
      expect(await cache.readRoutine(), isNull);

      // Seed valid routine then simulate background returning empty list.
      const sample = RoutineClass(
        dayIndex: 1,
        startMinutes: 510,
        endMinutes: 560,
        courseCode: 'CSE 3201',
        courseTitle: 'Software Engineering',
        room: 'Room 7A01',
        instructor: 'TBA',
        classType: 'Theory',
        colorIndex: 0,
      );
      await cache.writeRoutine(const <RoutineClass>[sample], syncedAt: DateTime.utc(2026, 12, 20));
      final bgResult = await repo.fetchRoutine();
      expect(bgResult.length, 1);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect((await cache.readRoutine())?.data.length, 1);
    });

    test('profile and routine share the same pending portal profile request', () async {
      final dio = Dio(BaseOptions(
        baseUrl: 'https://iums.aust.edu/ums-webservice-academic/',
        validateStatus: (status) => status != null && status < 500,
      ))..httpClientAdapter = _FixedStatusAdapter(401);
      final requests = <String>[];
      dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
        requests.add(options.path);
        handler.next(options);
      }));
      final repo = LiveIumsRepository(IumsApiClient(
        initialAccessToken: 'Bearer expired',
        dioOverride: dio,
      ));
      final profile = repo.fetchProfile();
      expect(repo.fetchProfile(), same(profile));
      await Future.wait([
        expectLater(profile, throwsA(isA<SessionExpiredFailure>())),
        expectLater(repo.fetchRoutine(), throwsA(isA<SessionExpiredFailure>())),
      ]);
      // An expired token requires a separate session recovery call.
      expect(requests, [IumsEndpoints.studentProfile, IumsEndpoints.refreshToken]);
    });

    test('LiveIumsRepository.fetchRoutine rethrows SessionExpiredFailure on 401 instead of returning empty list',
        () async {
      final dio = Dio(BaseOptions(
        baseUrl: 'https://iums.aust.edu/ums-webservice-academic/',
        validateStatus: (status) => status != null && status < 500,
      ))
        ..httpClientAdapter = _FixedStatusAdapter(401);
      final client = IumsApiClient(
        initialAccessToken: 'Bearer expired',
        dioOverride: dio,
      );
      final liveRepo = LiveIumsRepository(client);

      await expectLater(
        liveRepo.fetchRoutine(),
        throwsA(isA<SessionExpiredFailure>()),
      );
    });

    test('drops in-flight background refresh when sessionRevision changes mid-flight',
        () async {
      const demo = DemoIumsRepository();
      final initialProfile = await demo.fetchProfile();
      final staleUpdatedProfile = initialProfile.copyWith(cgpa: 1.99);

      final cache = SnapshotCache(directoryProvider: () async => tempDir);
      await cache.writeProfile(
        initialProfile,
        syncedAt: DateTime.utc(2026, 12, 20),
        studentId: initialProfile.id,
      );

      var revision = 1;
      final remote = _FakeRemoteRepository(profile: staleUpdatedProfile);
      var refreshedCallbacks = 0;

      final repo = CachedIumsRepository(
        remote: remote,
        cache: cache,
        hasLiveToken: () => true,
        readActiveStudentId: () => initialProfile.id,
        readSessionRevision: () {
          // Advance session revision while background fetch is executing.
          if (remote.profileCalls > 0) {
            revision = 2;
          }
          return revision;
        },
        onBackgroundRefreshed: (_) => refreshedCallbacks++,
      );

      final first = await repo.fetchProfile();
      expect(first.cgpa, initialProfile.cgpa);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(refreshedCallbacks, 0);
      expect(
        (await cache.readProfile(studentId: initialProfile.id))?.data.cgpa,
        initialProfile.cgpa,
      );
    });
  });
}
