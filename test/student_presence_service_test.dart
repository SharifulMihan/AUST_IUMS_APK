import 'dart:async';

import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/identity/app_identity.dart';
import 'package:aust_iums/core/identity/student_presence_service.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/core/storage/cgpa_pin_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

AppIdentity _testIdentity(String studentId) {
  return AppIdentity(
    studentId: studentId,
    name: 'Test Student',
    department: 'Computer Science & Engineering',
    departmentCode: 'CSE',
    yearSemester: '3rd Year · 2nd Semester',
    section: 'A',
    year: 3,
    academicSemester: 2,
    theorySection: 'A',
    programId: '11',
    termId: 'spring2026',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('StudentPresenceService', () {
    test('ignores invalid section keys', () async {
      var writes = 0;
      final service = StudentPresenceService(
        onWriteActive: ({
          required sectionKey,
          appVersion,
          required platform,
        }) async {
          writes++;
        },
      );

      await service.recordActive(sectionKey: 'BAD KEY!');
      await service.recordActive(sectionKey: 'a');
      await service.recordActive(sectionKey: '');
      expect(writes, 0);
    });

    test('safely no-ops when Firebase is uninitialized', () async {
      final service = StudentPresenceService();
      await expectLater(
        service.recordActive(sectionKey: 'spring2026_cse_3-2_a'),
        completes,
      );
      await expectLater(service.recordSignedOut(), completes);
    });

    test('throttles heartbeats per section and resets on sign-out or force', () async {
      var now = DateTime.utc(2026, 12, 24, 10, 0);
      final calls = <String>[];

      final service = StudentPresenceService(
        throttle: const Duration(minutes: 15),
        nowProvider: () => now,
        onWriteActive: ({
          required sectionKey,
          appVersion,
          required platform,
        }) async {
          calls.add('$sectionKey|$appVersion|$platform');
        },
        onWriteSignedOut: () async {
          calls.add('signed_out');
        },
      );

      await service.recordActive(
        sectionKey: 'spring2026_cse_3-2_a',
        appVersion: '2.1.3',
      );
      expect(calls, hasLength(1));

      // Within 15 min for same section -> throttled.
      now = now.add(const Duration(minutes: 5));
      await service.recordActive(
        sectionKey: 'spring2026_cse_3-2_a',
        appVersion: '2.1.3',
      );
      expect(calls, hasLength(1));

      // Force bypasses throttle.
      await service.recordActive(
        sectionKey: 'spring2026_cse_3-2_a',
        appVersion: '2.1.3',
        force: true,
      );
      expect(calls, hasLength(2));

      // Section change bypasses throttle.
      await service.recordActive(
        sectionKey: 'spring2026_cse_3-2_b',
        appVersion: '2.1.3',
      );
      expect(calls, hasLength(3));

      // After throttle window passes -> writes again.
      now = now.add(const Duration(minutes: 16));
      await service.recordActive(
        sectionKey: 'spring2026_cse_3-2_b',
        appVersion: '2.1.3',
      );
      expect(calls, hasLength(4));

      // Sign out resets throttle state.
      await service.recordSignedOut();
      expect(calls.last, 'signed_out');
      await service.recordActive(
        sectionKey: 'spring2026_cse_3-2_b',
        appVersion: '2.1.3',
      );
      expect(calls, hasLength(6));
    });

    test('persists a valid installId across clearSession()', () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final prefs = AppPreferences(await SharedPreferences.getInstance());

      expect(prefs.installId, isNull);
      final firstId = await prefs.getOrCreateInstallId();
      expect(RegExp(r'^[a-zA-Z0-9_-]{16,64}$').hasMatch(firstId), isTrue);

      await prefs.setPendingSignedOutUid('old-uid-123');
      await prefs.clearSession();

      expect(prefs.installId, firstId);
      expect(await prefs.getOrCreateInstallId(), firstId);
      expect(prefs.pendingSignedOutUid, 'old-uid-123');
    });

    test('recordSignedOut invalidates in-flight recordActive so throttle stays cleared', () async {
      final activeGate = Completer<void>();
      var activeCalls = 0;
      var signOutCalls = 0;
      final now = DateTime.utc(2026, 12, 24, 10, 0);

      final service = StudentPresenceService(
        throttle: const Duration(minutes: 15),
        nowProvider: () => now,
        onWriteActive: ({
          required sectionKey,
          appVersion,
          required platform,
        }) async {
          activeCalls++;
          if (activeCalls == 1) {
            await activeGate.future;
          }
        },
        onWriteSignedOut: () async {
          signOutCalls++;
        },
      );

      final inFlight = service.recordActive(sectionKey: 'spring2026_cse_3-2_a');
      await service.recordSignedOut();
      activeGate.complete();
      await inFlight;

      expect(signOutCalls, 1);
      // Because sign-out incremented generation, the stale in-flight write must
      // not prime the throttle window.
      await service.recordActive(sectionKey: 'spring2026_cse_3-2_a');
      expect(activeCalls, 2);
    });

    test('bypasses throttle when appVersion arrives after a null-version write', () async {
      final now = DateTime.utc(2026, 12, 24, 10, 0);
      final calls = <String>[];

      final service = StudentPresenceService(
        throttle: const Duration(minutes: 15),
        nowProvider: () => now,
        onWriteActive: ({
          required sectionKey,
          appVersion,
          required platform,
        }) async {
          calls.add('$sectionKey|$appVersion');
        },
      );

      await service.recordActive(sectionKey: 'spring2026_cse_3-2_a');
      expect(calls, <String>['spring2026_cse_3-2_a|null']);

      // Same section within throttle, but version arrived -> must write.
      await service.recordActive(
        sectionKey: 'spring2026_cse_3-2_a',
        appVersion: '3.2.1',
      );
      expect(
        calls,
        <String>[
          'spring2026_cse_3-2_a|null',
          'spring2026_cse_3-2_a|3.2.1',
        ],
      );

      // Repeating the same version within throttle -> throttled.
      await service.recordActive(
        sectionKey: 'spring2026_cse_3-2_a',
        appVersion: '3.2.1',
      );
      expect(calls, hasLength(2));
    });

    test('normalizes leading v prefix and uses appVersionResolver when null', () async {
      final calls = <String?>[];
      final service = StudentPresenceService(
        appVersionResolver: () async => '3.2.1',
        onWriteActive: ({
          required sectionKey,
          appVersion,
          required platform,
        }) async {
          calls.add(appVersion);
        },
      );

      await service.recordActive(
        sectionKey: 'spring2026_cse_3-2_a',
        appVersion: 'v3.2.1',
      );
      await service.recordActive(
        sectionKey: 'spring2026_cse_3-2_b',
      );
      expect(calls, <String?>['3.2.1', '3.2.1']);
    });

    test('aborts recordActive if recordSignedOut runs while appVersionResolver is pending', () async {
      final resolverGate = Completer<String?>();
      var activeCalls = 0;
      var signOutCalls = 0;

      final service = StudentPresenceService(
        appVersionResolver: () => resolverGate.future,
        onWriteActive: ({
          required sectionKey,
          appVersion,
          required platform,
        }) async {
          activeCalls++;
        },
        onWriteSignedOut: () async {
          signOutCalls++;
        },
      );

      final pendingActive = service.recordActive(
        sectionKey: 'spring2026_cse_3-2_a',
      );
      await service.recordSignedOut();
      resolverGate.complete('3.2.1');
      await pendingActive;

      expect(signOutCalls, 1);
      expect(activeCalls, 0);
    });
  });

  group('AppSessionNotifier presence lifecycle', () {
    setUp(() {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      FlutterSecureStorage.setMockInitialValues(const <String, String>{});
    });

    test('enterLiveSession awaits pending signOut presence write and records signOut on account switch', () async {
      final prefs = AppPreferences(await SharedPreferences.getInstance());
      await prefs.setIsSignedIn(true);
      await prefs.saveAppIdentity(_testIdentity('20230104088'));
      await prefs.setFirebaseUidOwnerStudentId('20230104088');

      final pendingSignOutGate = Completer<void>();
      var signOutCalls = 0;
      final presence = StudentPresenceService(
        prefs: prefs,
        onWriteSignedOut: () async {
          signOutCalls++;
          if (signOutCalls == 1) {
            await pendingSignOutGate.future;
          }
        },
      );

      final container = ProviderContainer(
        overrides: [
          appPreferencesProvider.overrideWithValue(prefs),
          studentPresenceServiceProvider.overrideWithValue(presence),
          onlineCgpaPinStoreProvider.overrideWithValue(
            CgpaPinStore(useMemoryFallbackForTest: true),
          ),
          webViewSessionCleanerProvider.overrideWithValue(() async {}),
        ],
      );
      addTearDown(container.dispose);

      // Kick off signOut (do not await yet so its presence write is still pending).
      unawaited(container.read(appSessionProvider.notifier).signOut());
      await Future<void>.delayed(Duration.zero);
      expect(signOutCalls, 1);

      var enterFinished = false;
      final enterFuture = container
          .read(appSessionProvider.notifier)
          .enterLiveSession(
            accessToken: 'Bearer student-b-token',
            studentId: '20230104099',
          )
          .then((_) => enterFinished = true);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(enterFinished, isFalse);

      pendingSignOutGate.complete();
      await enterFuture;
      expect(enterFinished, isTrue);
      // Once for explicit signOut, once before rotating Firebase Auth on switch.
      expect(signOutCalls, 2);
      expect(container.read(appSessionProvider).studentId, '20230104099');
    });

    test('saveIdentity records signOut when firebaseUidOwnerStudentId mismatches', () async {
      final prefs = AppPreferences(await SharedPreferences.getInstance());
      await prefs.setIsSignedIn(true);
      await prefs.setFirebaseUidOwnerStudentId('20230104088');

      var signOutCalls = 0;
      final presence = StudentPresenceService(
        prefs: prefs,
        onWriteSignedOut: () async {
          signOutCalls++;
        },
      );

      final container = ProviderContainer(
        overrides: [
          appPreferencesProvider.overrideWithValue(prefs),
          studentPresenceServiceProvider.overrideWithValue(presence),
          onlineCgpaPinStoreProvider.overrideWithValue(
            CgpaPinStore(useMemoryFallbackForTest: true),
          ),
          webViewSessionCleanerProvider.overrideWithValue(() async {}),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(appSessionProvider.notifier)
          .saveIdentity(_testIdentity('20230104099'));

      expect(signOutCalls, 1);
      expect(prefs.firebaseUidOwnerStudentId, '20230104099');
    });

    test('canonicalizes formatting/case variants without false account switch', () async {
      final prefs = AppPreferences(await SharedPreferences.getInstance());
      await prefs.setIsSignedIn(true);
      await prefs.saveAppIdentity(_testIdentity('20230104088'));
      await prefs.setFirebaseUidOwnerStudentId('20230104088');

      var signOutCalls = 0;
      final presence = StudentPresenceService(
        prefs: prefs,
        onWriteSignedOut: () async {
          signOutCalls++;
        },
      );

      final container = ProviderContainer(
        overrides: [
          appPreferencesProvider.overrideWithValue(prefs),
          studentPresenceServiceProvider.overrideWithValue(presence),
          onlineCgpaPinStoreProvider.overrideWithValue(
            CgpaPinStore(useMemoryFallbackForTest: true),
          ),
          webViewSessionCleanerProvider.overrideWithValue(() async {}),
        ],
      );
      addTearDown(container.dispose);

      await container.read(appSessionProvider.notifier).enterLiveSession(
            accessToken: 'Bearer same-student-token',
            studentId: '2023.01.04.088',
          );
      await container
          .read(appSessionProvider.notifier)
          .saveIdentity(_testIdentity('2023-01-04-088'));

      expect(signOutCalls, 0);
      expect(canonicalStudentAccountId('2023.01.04.088'), '20230104088');
      expect(canonicalStudentAccountId('  2023-01_04 088 '), '20230104088');
    });
  });
}
