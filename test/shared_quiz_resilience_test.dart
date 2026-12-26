import 'dart:async';

import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/identity/user_section_coordinator.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/features/clubs/domain/club_models.dart';
import 'package:aust_iums/features/clubs/presentation/clubs_providers.dart';
import 'package:aust_iums/features/quizzes/data/shared_quiz_repository.dart';
import 'package:aust_iums/features/quizzes/domain/shared_quiz.dart';
import 'package:aust_iums/features/shared/domain/models/notice_models.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('UserSectionCoordinator', () {
    test('executes tasks serially in FIFO order and recovers after errors', () async {
      final coordinator = UserSectionCoordinator();
      final events = <String>[];
      final gate = Completer<void>();

      final f1 = coordinator.runSerialized<int>(() async {
        events.add('start_1');
        await gate.future;
        events.add('end_1');
        return 1;
      });
      final f2 = coordinator.runSerialized<int>(() async {
        events.add('start_2');
        throw StateError('boom');
      });
      final f3 = coordinator.runSerialized<int>(() async {
        events.add('start_3');
        return 3;
      });

      await Future<void>.delayed(Duration.zero);
      expect(events, ['start_1']);

      gate.complete();
      expect(await f1, 1);
      await expectLater(f2, throwsStateError);
      expect(await f3, 3);
      expect(events, ['start_1', 'end_1', 'start_2', 'start_3']);
    });

    test('marks superseded section key as stale and clears confirmation', () {
      final coordinator = UserSectionCoordinator();
      coordinator.setDesiredSectionKey('fall2025_me_2-1_a');
      coordinator.markServerConfirmed(
        uid: 'uid_me',
        sectionKey: 'fall2025_me_2-1_a',
      );
      expect(coordinator.serverConfirmedSectionKey, 'fall2025_me_2-1_a');

      coordinator.setDesiredSectionKey('spring2026_me_2-1_a');
      expect(coordinator.isStaleSectionKey('fall2025_me_2-1_a'), isTrue);
      expect(coordinator.isStaleSectionKey('spring2026_me_2-1_a'), isFalse);
      expect(coordinator.serverConfirmedSectionKey, isNull);

      // Stale confirmation must be ignored.
      coordinator.markServerConfirmed(
        uid: 'uid_me',
        sectionKey: 'fall2025_me_2-1_a',
      );
      expect(coordinator.serverConfirmedSectionKey, isNull);

      coordinator.reset();
      expect(coordinator.desiredSectionKey, isNull);
      expect(coordinator.isStaleSectionKey('fall2025_me_2-1_a'), isFalse);
    });

    test('utcDayCandidates returns today, yesterday, and tomorrow in UTC across boundaries', () {
      expect(
        UserSectionCoordinator.utcDayCandidates(DateTime.utc(2026, 12, 31, 23, 59)),
        <String>['2026-12-31', '2026-12-30', '2027-01-01'],
      );
      expect(
        UserSectionCoordinator.utcDayCandidates(DateTime.utc(2026, 3, 1, 0, 1)),
        <String>['2026-03-01', '2026-02-28', '2026-03-02'],
      );
    });
  });

  group('SharedQuizRepository.resilientWatch', () {
    test(
      'caps permission retries even when cached snapshots arrive first',
      () async {
        var listeners = 0;
        final stream = SharedQuizRepository.resilientWatch<int>(
          sectionKey: 'spring2026_cse_3-2_a',
          ensureUser: (_) async {},
          openStream: () async* {
            listeners++;
            yield 0;
            throw FirebaseException(
              plugin: 'cloud_firestore',
              code: 'permission-denied',
            );
          },
          isStale: () => false,
          backoffBuilder: (_, _) => Duration.zero,
        );
        await expectLater(
          stream.drain<void>(),
          throwsA(isA<FirebaseException>()),
        );
        expect(listeners, 7);
      },
    );

    test('recovers from initial ensureUser failure and permission-denied stream errors', () async {
      var ensureCalls = 0;
      var openCalls = 0;
      var resets = 0;
      final forceFlags = <bool>[];
      final received = <List<String>>[];

      final secondController = StreamController<List<String>>();
      addTearDown(secondController.close);

      final stream = SharedQuizRepository.resilientWatch<List<String>>(
        sectionKey: 'spring2026_me_2-1_a',
        ensureUser: (force) async {
          ensureCalls++;
          forceFlags.add(force);
          if (ensureCalls == 1) {
            throw StateError('transient offline');
          }
        },
        openStream: () {
          openCalls++;
          if (openCalls == 1) {
            return Stream<List<String>>.error(
              FirebaseException(
                plugin: 'cloud_firestore',
                code: 'permission-denied',
                message: 'Missing or insufficient permissions.',
              ),
            );
          }
          return secondController.stream;
        },
        isStale: () => false,
        onErrorReset: () => resets++,
        backoffBuilder: (_, _) => const Duration(milliseconds: 10),
      );

      final sub = stream.listen(received.add);
      await Future<void>.delayed(const Duration(milliseconds: 80));

      secondController.add(const <String>['ME 2101 Quiz']);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(ensureCalls, greaterThanOrEqualTo(3));
      expect(forceFlags.first, isFalse);
      expect(forceFlags[1], isTrue);
      expect(forceFlags[2], isTrue);
      expect(resets, 2);
      expect(received, [
        ['ME 2101 Quiz'],
      ]);

      await sub.cancel();
    });

    test('stops retrying when cancelled or section becomes stale', () async {
      var ensureCalls = 0;
      var stale = false;

      final stream = SharedQuizRepository.resilientWatch<List<String>>(
        sectionKey: 'fall2025_me_2-1_a',
        ensureUser: (_) async {
          ensureCalls++;
          stale = true;
          throw StateError('fail');
        },
        openStream: () => const Stream<List<String>>.empty(),
        isStale: () => stale,
        backoffBuilder: (_, _) => const Duration(milliseconds: 10),
      );

      final sub = stream.listen((_) {});
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(ensureCalls, 1);
      await sub.cancel();
    });
  });

  group('QuizListMerger.myCreatedRemoteIds', () {
    test('marks quiz as mine using myCreatedRemoteIds even when currentUid is null', () {
      final doc = SharedQuizDoc(
        id: 'quiz_me_1',
        sectionKey: 'spring2026_me_2-1_a',
        subjectName: 'ME 2101',
        topic: 'Thermodynamics',
        dateTime: DateTime(2027, 2, 10, 10, 0),
        createdByUid: 'uid_me',
        status: 'active',
        reportCount: 3,
      );

      final merged = QuizListMerger.merge(
        privateQuizzes: const [],
        remoteQuizzes: [doc],
        pinnedSnapshots: const [],
        hiddenRemoteIds: const {},
        currentUid: null,
        myCreatedRemoteIds: const {'quiz_me_1'},
      );

      expect(merged, hasLength(1));
      expect(merged.first.isMine, isTrue);
      expect(merged.first.remoteId, 'quiz_me_1');
    });

    test('SharedQuizRepository.computeOwnerKey is deterministic and hides raw student ID', () {
      final k1 = SharedQuizRepository.computeOwnerKey('20230104088');
      final k2 = SharedQuizRepository.computeOwnerKey(' 20230104088 ');
      expect(k1, isNotNull);
      expect(k1!.length, 64);
      expect(k1, k2);
      expect(k1.contains('20230104088'), isFalse);
      expect(SharedQuizRepository.computeOwnerKey('guest'), isNull);
      expect(SharedQuizRepository.computeOwnerKey('N/A'), isNull);
    });
  });

  group('Local feed caches & department default club follows', () {
    test('AppPreferences round-trips shared quizzes, clubs, posts, and notices caches', () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final prefs = AppPreferences(await SharedPreferences.getInstance());

      final quiz = SharedQuizDoc(
        id: 'q1',
        sectionKey: 'spring2026_cse_3-2_a',
        subjectName: 'CSE 3201',
        topic: 'Agile',
        dateTime: DateTime(2027, 1, 20, 10, 0),
        createdByUid: 'uid1',
        status: 'active',
        reportCount: 0,
      );
      await prefs.saveCachedSharedQuizzes('spring2026_cse_3-2_a', [quiz]);
      final loadedQuizzes = prefs.getCachedSharedQuizzes('spring2026_cse_3-2_a');
      expect(loadedQuizzes, hasLength(1));
      expect(loadedQuizzes.single.subjectName, 'CSE 3201');
      await prefs.removeCachedSharedQuiz('spring2026_cse_3-2_a', 'q1');
      expect(prefs.getCachedSharedQuizzes('spring2026_cse_3-2_a'), isEmpty);

      const club = ClubInfo(
        id: 'austpic',
        name: 'AUSTPIC',
        fullName: 'Programming Club',
        colorHex: '#2456E6',
        iconName: 'austpic-code',
        defaultDepartments: ['cse', 'eee'],
      );
      await prefs.saveCachedClubs([club]);
      final loadedClubs = prefs.getCachedClubs();
      expect(loadedClubs.single.defaultDepartments, ['cse', 'eee']);

      final post = ClubPost(
        id: 'p1',
        clubId: 'austpic',
        kind: ClubPostKind.poster,
        title: 'AI Era',
        posterUrl: 'https://worker.test/media/club-posters/austpic/p1.jpg',
        createdAt: DateTime(2026, 12, 27, 10, 0),
        updatedAt: DateTime(2026, 12, 27, 10, 0),
      );
      await prefs.saveCachedClubPosts([post]);
      expect(prefs.getCachedClubPosts().single.title, 'AI Era');

      const notice = NoticeItem(
        id: 'n1',
        title: 'Winter Break',
        summary: 'Closed',
        body: 'Closed for break',
        publishedAtLabel: '26 Dec 2026',
        category: NoticeCategory.holiday,
      );
      await prefs.saveCachedNotices([notice]);
      expect(prefs.getCachedNotices().single.title, 'Winter Break');
    });

    test('FollowedClubsNotifier applies department defaults once and respects manual changes', () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final prefs = AppPreferences(await SharedPreferences.getInstance());
      final container = ProviderContainer(
        overrides: [appPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);

      final clubs = <ClubInfo>[
        const ClubInfo(
          id: 'austpic',
          name: 'AUSTPIC',
          fullName: '',
          colorHex: '#2456E6',
          iconName: 'austpic-code',
          defaultDepartments: ['cse'],
        ),
        const ClubInfo(
          id: 'austidc',
          name: 'AUSTIDC',
          fullName: '',
          colorHex: '#6B2149',
          iconName: 'austidc-bulb',
          defaultDepartments: ['eee'],
        ),
      ];

      await container
          .read(followedClubIdsProvider.notifier)
          .applyDepartmentDefaultsIfUnset(clubs: clubs, departmentCode: 'CSE');
      expect(container.read(followedClubIdsProvider), {'austpic'});
      expect(prefs.hasUserCustomizedFollowedClubs, isFalse);

      // User manually toggles austidc -> marked customized -> future defaults ignored.
      await container.read(followedClubIdsProvider.notifier).toggle('austidc');
      expect(prefs.hasUserCustomizedFollowedClubs, isTrue);
      await container
          .read(followedClubIdsProvider.notifier)
          .applyDepartmentDefaultsIfUnset(clubs: clubs, departmentCode: 'EEE');
      expect(container.read(followedClubIdsProvider), {'austpic', 'austidc'});
    });
  });
}
