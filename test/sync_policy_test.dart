import 'dart:io';
import 'dart:typed_data';

import 'package:aust_iums/core/cache/snapshot_cache.dart';
import 'package:aust_iums/core/cache/sync_policy.dart';
import 'package:aust_iums/features/shared/data/cached_iums_repository.dart';
import 'package:aust_iums/features/shared/data/demo_iums_repository.dart';
import 'package:aust_iums/features/shared/data/iums_repository.dart';
import 'package:aust_iums/features/shared/domain/models/attendance_models.dart';
import 'package:aust_iums/features/shared/domain/models/notice_models.dart';
import 'package:aust_iums/features/shared/domain/models/payment_models.dart';
import 'package:aust_iums/features/shared/domain/models/result_models.dart';
import 'package:aust_iums/features/shared/domain/models/routine_models.dart';
import 'package:aust_iums/features/shared/domain/models/student_profile.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class _CountingRemoteRepo implements IumsRepository {
  _CountingRemoteRepo(this._demo);
  final DemoIumsRepository _demo;
  int profileFetches = 0;

  @override
  bool get isDemo => false;

  @override
  Future<StudentProfile> fetchProfile() async {
    profileFetches++;
    return _demo.fetchProfile();
  }

  @override
  Future<AcademicResults> fetchResults() => _demo.fetchResults();

  @override
  Future<PaymentSummary> fetchPayments() => _demo.fetchPayments();

  @override
  Future<List<RoutineClass>> fetchRoutine() => _demo.fetchRoutine();

  @override
  Future<Uint8List?> fetchProfilePhoto(String studentId) =>
      _demo.fetchProfilePhoto(studentId);

  @override
  Future<List<CourseAttendance>> fetchAttendance() => _demo.fetchAttendance();

  @override
  Future<List<NoticeItem>> fetchNotices() => _demo.fetchNotices();
}

void main() {
  group('SyncPolicy', () {
    final now = DateTime.utc(2027, 5, 25, 14, 0);
    final resultsWindow = SyncWindow(
      from: DateTime.utc(2027, 5, 20),
      to: DateTime.utc(2027, 6, 10),
      reason: 'results',
    );

    test('skips auto-refresh within 24h outside sync windows', () {
      expect(
        SyncPolicy.shouldAutoRefresh(
          syncedAt: now.subtract(const Duration(hours: 23, minutes: 59)),
          now: now,
        ),
        isFalse,
      );
      expect(
        SyncPolicy.shouldAutoRefresh(
          syncedAt: now.subtract(const Duration(hours: 24)),
          now: now,
        ),
        isTrue,
      );
      expect(
        SyncPolicy.shouldAutoRefresh(syncedAt: null, now: now),
        isTrue,
      );
    });

    test('triggers auto-refresh inside an active SyncWindow even within 24h',
        () {
      expect(
        SyncPolicy.shouldAutoRefresh(
          syncedAt: now.subtract(const Duration(hours: 2)),
          now: now,
          syncWindows: <SyncWindow>[resultsWindow],
        ),
        isTrue,
      );

      // Inclusive end date (2027-06-10 23:30) is inside; next day (2027-06-11) is outside.
      expect(
        resultsWindow.contains(DateTime.utc(2027, 6, 10, 23, 30)),
        isTrue,
      );
      expect(
        resultsWindow.contains(DateTime.utc(2027, 6, 11, 0, 0)),
        isFalse,
      );
    });

    test('parses SyncWindow JSON and rejects invalid/inverted ranges', () {
      final parsed = SyncWindow.tryFromJson(const <String, dynamic>{
        'from': '2027-05-20',
        'to': '2027-06-10',
        'reason': 'results',
      });
      expect(parsed, resultsWindow);
      expect(
        SyncWindow.tryFromJson(const <String, dynamic>{
          'from': '2027-06-10',
          'to': '2027-05-20',
          'reason': 'invalid',
        }),
        isNull,
      );
    });
  });

  group('CachedIumsRepository + SyncPolicy integration', () {
    late Directory tempDir;

    setUp(() async {
      FlutterSecureStorage.setMockInitialValues(<String, String>{});
      tempDir = await Directory.systemTemp.createTemp('aust_iums_sync_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('makes ZERO IUMS requests within 24h, but pull-to-refresh forces live sync',
        () async {
      const demo = DemoIumsRepository();
      final remote = _CountingRemoteRepo(demo);
      final cache = SnapshotCache(directoryProvider: () async => tempDir);
      final baseTime = DateTime.utc(2026, 12, 23, 10, 0);
      var currentTime = baseTime;

      final repo = CachedIumsRepository(
        remote: remote,
        cache: cache,
        hasLiveToken: () => true,
        clock: () => currentTime,
        shouldAutoRefresh: ({required scope, required syncedAt}) =>
            SyncPolicy.shouldAutoRefresh(
          syncedAt: syncedAt,
          now: currentTime,
        ),
      );

      // 1. Initial sync hits remote once.
      await repo.fetchProfile();
      expect(remote.profileFetches, 1);

      // 2. Normal app open 6 hours later -> ZERO IUMS requests.
      currentTime = baseTime.add(const Duration(hours: 6));
      await repo.fetchProfile();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(remote.profileFetches, 1);

      // 3. Explicit pull-to-refresh -> ALWAYS refreshes immediately.
      repo.requestForceRefresh(const <String>[CachedIumsRepository.scopeProfile]);
      await repo.fetchProfile();
      expect(remote.profileFetches, 2);

      // 4. App open 25 hours after last sync -> background auto-refresh triggers.
      currentTime = currentTime.add(const Duration(hours: 25));
      await repo.fetchProfile();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(remote.profileFetches, 3);
    });
  });
}
