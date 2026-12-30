import 'dart:async';

import 'package:aust_iums/app/app.dart';
import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/app/startup.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/features/auth/presentation/login_screen.dart';
import 'package:aust_iums/features/home/presentation/home_screen.dart';
import 'package:aust_iums/features/quizzes/domain/shared_quiz.dart';
import 'package:aust_iums/features/shared/domain/models/routine_models.dart';
import 'package:aust_iums/features/shared/domain/models/student_profile.dart';
import 'package:aust_iums/features/splash/presentation/amraust_intro_animation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppPreferences> _preferences() async {
  SharedPreferences.setMockInitialValues({});
  return AppPreferences(await SharedPreferences.getInstance());
}

void main() {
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
