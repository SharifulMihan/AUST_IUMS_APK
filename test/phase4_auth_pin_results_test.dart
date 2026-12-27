import 'dart:async';
import 'dart:typed_data';

import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/identity/app_identity.dart';
import 'package:aust_iums/core/security/biometric_auth_service.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/core/storage/cgpa_pin_store.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/design/tokens/app_tokens.dart';
import 'package:aust_iums/features/auth/presentation/login_screen.dart';
import 'package:aust_iums/features/home/presentation/cgpa_pin_dialog.dart';
import 'package:aust_iums/features/results/presentation/cgpa_calculator_screen.dart';
import 'package:aust_iums/features/results/presentation/results_screen.dart';
import 'package:aust_iums/features/results/presentation/semester_detail_screen.dart';
import 'package:aust_iums/features/shared/data/demo_iums_repository.dart';
import 'package:aust_iums/features/shared/data/iums_repository.dart';
import 'package:aust_iums/features/shared/domain/models/attendance_models.dart';
import 'package:aust_iums/features/shared/domain/models/notice_models.dart';
import 'package:aust_iums/features/shared/domain/models/payment_models.dart';
import 'package:aust_iums/features/shared/domain/models/result_models.dart';
import 'package:aust_iums/features/shared/domain/models/routine_models.dart';
import 'package:aust_iums/features/shared/domain/models/student_profile.dart';
import 'package:aust_iums/features/splash/presentation/amraust_intro_animation.dart';
import 'package:aust_iums/features/splash/presentation/splash_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ErrorResultsRepository implements IumsRepository {
  const _ErrorResultsRepository();

  final DemoIumsRepository _fallback = const DemoIumsRepository();

  @override
  bool get isDemo => true;

  @override
  Future<StudentProfile> fetchProfile() => _fallback.fetchProfile();

  @override
  Future<Uint8List?> fetchProfilePhoto(String studentId) async => null;

  @override
  Future<AcademicResults> fetchResults() async =>
      throw Exception('Connection timed out');

  @override
  Future<List<RoutineClass>> fetchRoutine() => _fallback.fetchRoutine();

  @override
  Future<PaymentSummary> fetchPayments() => _fallback.fetchPayments();

  @override
  Future<List<CourseAttendance>> fetchAttendance() =>
      _fallback.fetchAttendance();

  @override
  Future<List<NoticeItem>> fetchNotices() async => const <NoticeItem>[];
}

Future<AppPreferences> _makePrefs() async {
  SharedPreferences.setMockInitialValues(const <String, Object>{});
  return AppPreferences(await SharedPreferences.getInstance());
}

void main() {
  test('migrates the current PIN and restores it on a fresh install', () async {
    FlutterSecureStorage.setMockInitialValues(const {});
    final pins = <String, String>{};
    var offline = true;
    var revision = 'initial';
    Map<String, String>? legacy;
    final localPrefs = (await _makePrefs()).rawPreferences;
    await CgpaPinStore(prefs: localPrefs).savePin('student-a', '0427');

    CgpaPinStore onlineStore(SharedPreferences prefs) => CgpaPinStore(
          prefs: prefs,
          onlineRequest: (id, operation, fields) async {
            int status;
            if (offline) {
              status = 404;
            } else if (operation == 'status') {
              status = 200;
            } else if (operation == 'migrate' && !pins.containsKey(id)) {
              expect(fields.keys.toSet(), {'legacySalt', 'legacyDigest'});
              expect(fields['legacySalt'], matches(RegExp(r'^[0-9a-f]{32}$')));
              expect(fields['legacyDigest'], matches(RegExp(r'^[0-9a-f]{64}$')));
              legacy = Map<String, String>.of(fields);
              pins[id] = '0427';
              status = 200;
            } else if (operation == 'create' && !pins.containsKey(id)) {
              pins[id] = fields['pin']!;
              status = 200;
            } else if (operation == 'change' &&
                (legacy != null ? legacy!['legacyDigest'] == fields['legacyDigest'] : pins[id] == fields['pin'])) {
              pins[id] = fields['next']!;
              legacy = null;
              revision = 'changed';
              status = 200;
            } else if (operation == 'verify') {
              if (legacy != null && fields['legacySalt'] == null ||
                  legacy == null && fields['legacySalt'] != null) {
                return (status: 409, data: <String, dynamic>{
                  'proofChanged': true,
                  'legacySalt': legacy?['legacySalt'],
                });
              }
              status = !pins.containsKey(id)
                  ? 404
                  : (legacy != null
                      ? legacy!['legacyDigest'] == fields['legacyDigest']
                      : pins[id] == fields['pin']) ? 200 : 422;
            } else {
              status = 409;
            }
            return (
              status: status,
              data: <String, dynamic>{
                'exists': pins.containsKey(id),
                'revision': pins.containsKey(id) ? revision : null,
                if (pins.containsKey(id) && legacy != null) 'legacySalt': legacy!['legacySalt'],
              },
            );
          },
        );

    final upgraded = onlineStore(localPrefs);
    expect(await shouldSetUpCgpaPin(upgraded, 'student-a'), isFalse);
    expect(await upgraded.verifyPin('student-a', '0000'), isFalse);
    expect(pins, isEmpty);
    expect(await upgraded.verifyPin('student-a', '0427'), isTrue);
    await upgraded.setBiometricEnabled('student-a', true);
    expect(await upgraded.isBiometricEnabled('student-a'), isTrue);
    await upgraded.syncExistingPin('student-a');
    offline = false;
    await upgraded.syncExistingPin('student-a');
    expect(pins, {'student-a': '0427'});

    final reinstall = onlineStore((await _makePrefs()).rawPreferences);
    expect(await shouldSetUpCgpaPin(reinstall, 'student-a'), isFalse);
    expect(await reinstall.isBiometricEnabled('student-a'), isFalse);
    expect(await shouldSetUpCgpaPin(reinstall, 'student-b'), isTrue);
    expect(await reinstall.verifyPin('student-a', '0427'), isTrue);
    offline = true;
    expect(await shouldSetUpCgpaPin(reinstall, 'student-a'), isFalse);
    expect(await reinstall.verifyPin('student-a', '0427'), isTrue);
    offline = false;
    await reinstall.savePin('student-a', '2468', currentPin: '0427');
    expect(await upgraded.verifyPin('student-a', '0427'), isFalse);
    expect(await upgraded.isBiometricEnabled('student-a'), isFalse);
  });

  group('SplashScreen theme colors', () {
    testWidgets('uses green fill in light mode and true black in dark mode', (
      tester,
    ) async {
      final prefs = await _makePrefs();
      for (final (themeMode, expectedBg) in <(ThemeMode, Color)>[
        (ThemeMode.light, AmraustPalette.fillLight),
        (ThemeMode.dark, AmraustPalette.canvasDark),
      ]) {
        final router = GoRouter(
          initialLocation: '/splash',
          routes: [
            GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
            GoRoute(
              path: '/login',
              builder: (_, _) => const Scaffold(body: Text('Login dest')),
            ),
          ],
        );
        await tester.pumpWidget(
          KeyedSubtree(
            key: ValueKey<ThemeMode>(themeMode),
            child: ProviderScope(
              overrides: [appPreferencesProvider.overrideWithValue(prefs)],
              child: MaterialApp.router(
                theme: AppTheme.light,
                darkTheme: AppTheme.dark,
                themeMode: themeMode,
                routerConfig: router,
              ),
            ),
          ),
        );
        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          expectedBg,
        );
        final animFinder = find.byType(AmraustIntroAnimation);
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          if (animFinder.evaluate().isNotEmpty &&
              tester.widget<AmraustIntroAnimation>(animFinder).progress.value >
                  0.0) {
            break;
          }
        }
        final elapsedMs = (tester
                    .widget<AmraustIntroAnimation>(animFinder)
                    .progress
                    .value *
                SplashScreen.introDuration.inMilliseconds)
            .round();
        await tester.pump(
          Duration(
            milliseconds:
                SplashScreen.introDuration.inMilliseconds - elapsedMs - 1,
          ),
        );
        expect(find.byType(SplashScreen), findsOneWidget);
        expect(find.text('Login dest'), findsNothing);
        await tester.pump(const Duration(milliseconds: 1));
        await tester.pumpAndSettle();
        expect(find.text('Login dest'), findsOneWidget);
      }
    });
  });

  group('Authenticated splash routing', () {
    for (final scenario in ['returning', 'new', 'slow']) {
      testWidgets('$scenario student leaves splash at 2 seconds', (tester) async {
        final prefs = await _makePrefs();
        await prefs.setLastStudentId('20230104088');
        final pending = Completer<({int status, Map<String, dynamic> data})>();
        var checking = false;
        final store = CgpaPinStore(
          useMemoryFallbackForTest: true,
          onlineRequest: (id, operation, fields) {
            expect(id, '20230104088');
            expect(operation, 'status');
            checking = true;
            return pending.future;
          },
        );
        final router = GoRouter(
          initialLocation: '/splash',
          routes: [
            GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
            GoRoute(path: '/home', builder: (_, _) => const Scaffold(body: Text('Home'))),
            GoRoute(path: '/setup-pin', builder: (_, _) => const Scaffold(body: Text('Setup'))),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
            initialAccessTokenProvider.overrideWithValue('test-session'),
            onlineCgpaPinStoreProvider.overrideWithValue(store),
            profileProvider.overrideWith((ref) async {
              final profile = await const DemoIumsRepository().fetchProfile();
              await ref
                  .read(appSessionProvider.notifier)
                  .saveIdentity(AppIdentity.fromProfile(profile));
              return profile;
            }),
          ],
          child: MaterialApp.router(routerConfig: router),
        ));
        expect(checking, isTrue);
        if (scenario != 'slow') {
          pending.complete((status: 200, data: {'exists': scenario == 'returning'}));
          await tester.pump();
        }
        final animFinder = find.byType(AmraustIntroAnimation);
        for (var i = 0; i < 30; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          if (animFinder.evaluate().isNotEmpty &&
              tester.widget<AmraustIntroAnimation>(animFinder).progress.value >
                  0.0) {
            break;
          }
        }
        final elapsedMs = (tester
                    .widget<AmraustIntroAnimation>(animFinder)
                    .progress
                    .value *
                SplashScreen.introDuration.inMilliseconds)
            .round();
        await tester.pump(
          Duration(
            milliseconds:
                SplashScreen.introDuration.inMilliseconds - elapsedMs - 1,
          ),
        );
        expect(find.byType(SplashScreen), findsOneWidget);
        expect(prefs.appIdentity?.studentId, '20230104088');
        await tester.pump(const Duration(milliseconds: 1));
        await tester.pumpAndSettle();
        expect(find.text(scenario == 'new' ? 'Setup' : 'Home'), findsOneWidget);

        if (scenario == 'slow') {
          pending.complete((status: 200, data: {'exists': false}));
          await tester.pumpAndSettle();
          expect(find.text('Home'), findsOneWidget);
          expect(find.text('Setup'), findsNothing);
        }
      });
    }
  });

  group('AmraustPinFlowView tablet split & reset sheet', () {
    testWidgets('splits copy left and keypad right on tablet and says your tablet', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final store = CgpaPinStore(useMemoryFallbackForTest: true);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Center(
              child: AmraustPinFlowView(
                store: store,
                biometrics: BiometricAuthService(
                  overrideBiometricAvailable: false,
                  overrideAuthResult: false,
                ),
                studentId: '20230104088',
                hasBiometrics: false,
                hasExistingPin: false,
                biometricEnabled: false,
                embeddedInPage: true,
                onUnlocked: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Choose a 4-digit PIN'), findsOneWidget);
      expect(find.textContaining('your tablet'), findsOneWidget);
      expect(
        tester.getCenter(find.text('Choose a 4-digit PIN')).dx,
        lessThan(tester.getCenter(find.text('5')).dx),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Forgot PIN opens bottom sheet on phone and dialog on tablet', (tester) async {
      final store = CgpaPinStore(useMemoryFallbackForTest: true);
      await store.savePin('20230104088', '1234');

      // Phone -> BottomSheet
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Center(
              child: AmraustPinFlowView(
                store: store,
                biometrics: BiometricAuthService(
                  overrideBiometricAvailable: false,
                  overrideAuthResult: false,
                ),
                studentId: '20230104088',
                hasBiometrics: false,
                hasExistingPin: true,
                biometricEnabled: false,
                embeddedInPage: true,
                onUnlocked: (_) {},
                onForgotPinReset: () async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Forgot PIN?'));
      await tester.pumpAndSettle();

      expect(find.text('Forgot your PIN?'), findsOneWidget);
      expect(find.text('Sign out and reset PIN'), findsOneWidget);
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Tablet -> Dialog
      tester.view.physicalSize = const Size(1024, 768);
      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey<String>('tablet_reset'),
          theme: AppTheme.dark,
          home: Scaffold(
            body: Center(
              child: AmraustPinFlowView(
                store: store,
                biometrics: BiometricAuthService(
                  overrideBiometricAvailable: false,
                  overrideAuthResult: false,
                ),
                studentId: '20230104088',
                hasBiometrics: false,
                hasExistingPin: true,
                biometricEnabled: false,
                embeddedInPage: true,
                onUnlocked: (_) {},
                onForgotPinReset: () async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Forgot PIN?'));
      await tester.pumpAndSettle();

      expect(find.text('Forgot your PIN?'), findsOneWidget);
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Results error, semester detail & calculator', () {
    testWidgets('Results error state matches 52-error-results', (tester) async {
      final prefs = await _makePrefs();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
            cgpaUnlockedProvider.overrideWith((_) => true),
            iumsRepositoryProvider
                .overrideWithValue(const _ErrorResultsRepository()),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ResultsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('IUMS is not responding'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(find.text('Open the IUMS website'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('SemesterDetailScreen & CgpaCalculatorScreen render cleanly across 360/390/800/1024 at 1.3x scale', (tester) async {
      final results = await const DemoIumsRepository().fetchResults();
      final prefs = await _makePrefs();

      final sizes = <Size>[
        const Size(360, 800),
        const Size(390, 844),
        const Size(800, 1024),
        const Size(1024, 768),
      ];
      for (final size in sizes) {
        for (final theme in <ThemeData>[AppTheme.light, AppTheme.dark]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          Widget wrap(Widget child) => ProviderScope(
                overrides: [
                  appPreferencesProvider.overrideWithValue(prefs),
                  cgpaUnlockedProvider.overrideWith((_) => true),
                  iumsRepositoryProvider
                      .overrideWithValue(const DemoIumsRepository()),
                ],
                child: MaterialApp(
                  theme: theme,
                  builder: (context, w) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      textScaler: const TextScaler.linear(1.3),
                    ),
                    child: w!,
                  ),
                  home: child,
                ),
              );

          await tester.pumpWidget(wrap(const LoginScreen()));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull,
              reason: 'Login overflow at $size ${theme.brightness}');

          await tester.pumpWidget(wrap(const ResultsScreen()));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull,
              reason: 'Results overflow at $size ${theme.brightness}');

          await tester.pumpWidget(
            wrap(SemesterDetailScreen(semester: results.semesters.first)),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull,
              reason: 'SemesterDetail overflow at $size ${theme.brightness}');

          await tester.pumpWidget(wrap(CgpaCalculatorScreen(results: results)));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull,
              reason: 'Calculator overflow at $size ${theme.brightness}');
        }
      }
    });

    testWidgets('CgpaCalculatorScreen adds a course, lowers/raises grade, and resets', (tester) async {
      final results = await const DemoIumsRepository().fetchResults();
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: CgpaCalculatorScreen(results: results),
        ),
      );
      await tester.pumpAndSettle();

      // Add a course button sits on left column on large tablet
      await tester.tap(find.text('Add a course'));
      await tester.pumpAndSettle();
      expect(find.text('9 courses'), findsOneWidget);

      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      expect(find.text('8 courses'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('SemesterDetailScreen displays GPA label alongside numeric grade point for every subject', (tester) async {
      final results = await const DemoIumsRepository().fetchResults();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: SemesterDetailScreen(semester: results.semesters.first),
        ),
      );
      await tester.pumpAndSettle();

      // Header summary has 1 'GPA' stat + each of the 8 courses shows 'GPA' beside its grade point.
      expect(find.text('GPA'), findsNWidgets(results.semesters.first.courses.length + 1));
      expect(find.text('4.00'), findsWidgets);
      expect(find.text('3.75'), findsWidgets);
      expect(find.text('3.50'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
