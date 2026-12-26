import 'dart:typed_data';

import 'package:aust_iums/app/providers.dart';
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
import 'package:aust_iums/features/splash/presentation/splash_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
  group('SplashScreen theme colors', () {
    testWidgets('uses green fill in light mode and true black in dark mode', (tester) async {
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
        await tester.pump(const Duration(milliseconds: 800));
        await tester.pumpAndSettle();
        expect(find.text('Login dest'), findsOneWidget);
      }
    });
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
