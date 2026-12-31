import 'dart:async';
import 'dart:io';

import 'package:aust_iums/app/app.dart';
import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/app/startup.dart';
import 'package:aust_iums/core/remote_config/data_manifest_service.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/core/storage/cgpa_pin_store.dart';
import 'package:aust_iums/features/auth/presentation/login_screen.dart';
import 'package:aust_iums/features/home/presentation/home_screen.dart';
import 'package:aust_iums/features/quizzes/data/shared_quiz_repository.dart';
import 'package:aust_iums/features/quizzes/domain/shared_quiz.dart';
import 'package:aust_iums/features/shared/domain/models/routine_models.dart';
import 'package:aust_iums/features/shared/domain/models/student_profile.dart';
import 'package:aust_iums/features/splash/presentation/amraust_intro_animation.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppPreferences> _preferences() async {
  SharedPreferences.setMockInitialValues({});
  return AppPreferences(await SharedPreferences.getInstance());
}

class _FirstLoginQuizRepository implements SharedQuizRepository {
  final sections = <String>[];

  @override
  Stream<List<SharedQuizDoc>> watchSectionQuizzes(String sectionKey) {
    sections.add(sectionKey);
    return Stream.value([
      SharedQuizDoc(
        id: 'section-quiz',
        sectionKey: sectionKey,
        subjectName: 'CSE 3201',
        topic: 'Testing',
        dateTime: DateTime.now().add(const Duration(days: 1)),
        createdByUid: 'classmate',
        status: 'active',
        reportCount: 0,
      ),
    ]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('first sign-in watches the published quiz section before schedule downloads finish', () async {
    final prefs = await _preferences();
    final storage = await Directory.systemTemp.createTemp('quiz-first-login-');
    addTearDown(() => storage.delete(recursive: true));
    final manifestRequested = Completer<void>();
    final releaseRequested = Completer<void>();
    final release = Completer<void>();
    final metadata = Completer<void>();
    final manifest = File('aust-iums-data/manifest.json').readAsStringSync();
    final dio = Dio(BaseOptions(baseUrl: DataManifestService.baseUrl));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          if (options.path == 'manifest.json') {
            if (!manifestRequested.isCompleted) manifestRequested.complete();
            await metadata.future;
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: manifest,
              ),
            );
          } else {
            if (!releaseRequested.isCompleted) releaseRequested.complete();
            await release.future;
            handler.resolve(Response(requestOptions: options, statusCode: 404));
          }
        },
      ),
    );
    final service = DataManifestService(
      dio: dio,
      directoryProvider: () async => storage,
    );
    final repo = _FirstLoginQuizRepository();
    final container = ProviderContainer(
      overrides: [
        appPreferencesProvider.overrideWithValue(prefs),
        onlineCgpaPinStoreProvider.overrideWithValue(
          CgpaPinStore(useMemoryFallbackForTest: true),
        ),
        dataManifestServiceProvider.overrideWithValue(service),
        sharedQuizRepositoryProvider.overrideWithValue(repo),
        profileProvider.overrideWith(
          (_) => StudentProfile.fromJson({
            'id': '20230104088',
            'fullName': 'Student A',
            'departmentName': 'Computer Science & Engineering',
            'year': 3,
            'academicSemester': 2,
            'theorySection': 'A',
            'batch': 'Fall 2025',
          }),
        ),
      ],
    );
    addTearDown(container.dispose);
    final received = Completer<List<SharedQuizDoc>>();
    final subscription = container.listen(sectionSharedQuizzesProvider, (
      _,
      next,
    ) {
      final quizzes = next.valueOrNull ?? [];
      if (quizzes.isNotEmpty && !received.isCompleted) {
        received.complete(quizzes);
      }
    }, fireImmediately: true);
    addTearDown(subscription.close);
    expect(await container.read(sectionSharedQuizzesProvider.future), isEmpty);
    await container
        .read(appSessionProvider.notifier)
        .enterLiveSession(
          studentId: '20230104088',
          accessToken: 'fresh-session',
        );
    await manifestRequested.future;
    expect(container.read(sectionKeyProvider), isNull);
    expect(repo.sections, isEmpty);
    final refresh = service.refresh();
    metadata.complete();
    await releaseRequested.future;
    final quizzes = await received.future;
    expect(quizzes.single.subjectName, 'CSE 3201');
    expect(repo.sections, ['spring2026_cse_3-2_a']);
    expect(prefs.cachedCurrentTermId, isNull);
    release.complete();
    await refresh;
  });

  testWidgets(
    'slow storage never flashes Login and Firebase cannot block Home',
    (tester) async {
      final frame = Completer<void>();
      final local = Completer<LocalSession>();
      final cloud = Completer<bool>();
      final profile = Completer<StudentProfile>();
      final prefs = await _preferences();
      await prefs.setIsSignedIn(true);
      await prefs.setIsDemoMode(true);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            firstFrameProvider.overrideWithValue(frame.future),
            postLaunchProvider.overrideWith((_) => false),
            localSessionProvider.overrideWith((_) => local.future),
            firebaseStartupProvider.overrideWith((_) => cloud.future),
            profileProvider.overrideWith((_) => profile.future),
            routineClockProvider.overrideWithValue(
              () => DateTime(2026, 12, 29, 9, 2),
            ),
            routineProvider.overrideWith(
              (_) => const [
                RoutineClass(
                  dayIndex: 3,
                  startMinutes: 580,
                  endMinutes: 630,
                  courseCode: 'CSE101',
                  courseTitle: 'Saved class',
                  room: '7C03',
                  instructor: 'Teacher',
                  classType: 'Theory',
                  colorIndex: 0,
                ),
              ],
            ),
          ],
          child: const IumsApp(),
        ),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(IumsApp)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      final intro = tester.widget<AmraustIntroAnimation>(
        find.byType(AmraustIntroAnimation),
      );
      expect(intro.progress.value, 0);
      frame.complete();
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(intro.progress.value, greaterThan(0));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(intro.progress.value, 1);
      expect(find.byType(LoginScreen), findsNothing);
      expect(container.read(postLaunchProvider), isFalse);

      local.complete((preferences: prefs, token: null));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(LoginScreen), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text('Saved class'), findsOneWidget);
      expect(container.read(postLaunchProvider), isTrue);
      expect(container.read(firebaseReadyProvider), isFalse);
      profile.completeError(StateError('offline'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Saved class'), findsOneWidget);
      expect(find.text('Could not load profile'), findsOneWidget);
      cloud.complete(true);
      await tester.pump();
      expect(container.read(firebaseReadyProvider), isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('signed out launch reaches Login even if Firebase fails', (
    tester,
  ) async {
    final prefs = await _preferences();
    await prefs.setIsSignedIn(false);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          postLaunchProvider.overrideWith((_) => false),
          localSessionProvider.overrideWith(
            (_) async => (preferences: prefs, token: 'old'),
          ),
          firebaseStartupProvider.overrideWith(
            (_) async => throw StateError('offline'),
          ),
        ],
        child: const IumsApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2050));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test(
    'saved shared quizzes remain available without a Firebase connection',
    () async {
      final prefs = await _preferences();
      const section = 'spring2026_cse_3-2_a';
      await prefs.saveCachedSharedQuizzes(section, [
        SharedQuizDoc(
          id: 'q1',
          sectionKey: section,
          subjectName: 'CSE 3201',
          topic: 'Testing',
          dateTime: DateTime.now().add(const Duration(days: 1)),
          createdByUid: 'uid1',
          status: 'active',
          reportCount: 0,
        ),
      ]);
      final container = ProviderContainer(
        overrides: [
          appPreferencesProvider.overrideWithValue(prefs),
          initialAccessTokenProvider.overrideWithValue('token'),
          sectionKeyProvider.overrideWithValue(section),
          firebaseReadyProvider.overrideWithValue(false),
        ],
      );
      addTearDown(container.dispose);
      final result = await container.read(sectionSharedQuizzesProvider.future);
      expect(result.single.subjectName, 'CSE 3201');
    },
  );
}
