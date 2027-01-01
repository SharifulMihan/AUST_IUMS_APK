import 'dart:io';

import 'package:aust_iums/app/app.dart';
import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/app/router.dart';
import 'package:aust_iums/core/notifications/exam_notification_service.dart';
import 'package:aust_iums/core/remote_config/data_manifest_service.dart';
import 'package:aust_iums/core/security/biometric_auth_service.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/core/storage/cgpa_pin_store.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/features/auth/presentation/login_screen.dart';
import 'package:aust_iums/features/bus/domain/bus_timetable.dart';
import 'package:aust_iums/features/bus/presentation/bus_screen.dart';
import 'package:aust_iums/features/clubs/presentation/club_post_detail_screen.dart';
import 'package:aust_iums/features/clubs/presentation/clubs_screen.dart';
import 'package:aust_iums/features/exams/domain/exam_models.dart';
import 'package:aust_iums/features/exams/presentation/exams_screen.dart';
import 'package:aust_iums/features/holidays/domain/holiday_models.dart';
import 'package:aust_iums/features/holidays/presentation/holidays_screen.dart';
import 'package:aust_iums/features/home/presentation/home_screen.dart';
import 'package:aust_iums/features/more/presentation/more_screen.dart';
import 'package:aust_iums/features/notices/presentation/notices_screen.dart';
import 'package:aust_iums/features/notifications/presentation/notifications_providers.dart';
import 'package:aust_iums/features/payments/presentation/payments_screen.dart';
import 'package:aust_iums/features/profile/presentation/profile_screen.dart';
import 'package:aust_iums/features/results/presentation/cgpa_calculator_screen.dart';
import 'package:aust_iums/features/results/presentation/results_screen.dart';
import 'package:aust_iums/features/routine/presentation/routine_screen.dart';
import 'package:aust_iums/features/settings/presentation/settings_screen.dart';
import 'package:aust_iums/features/shared/data/demo_iums_repository.dart';
import 'package:aust_iums/features/shared/data/routine_catalog_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _OfflineStubDataManifestService extends DataManifestService {
  @override
  Future<DataManifest?> readCachedManifest() async => null;

  @override
  Future<String?> loadPublishedTermId() async => null;

  @override
  Future<RoutineCatalog?> loadRoutineCatalog() async => null;

  @override
  Future<AcademicCalendar> loadAcademicCalendar() async =>
      AcademicCalendar.empty;

  @override
  Future<HolidayCalendar> loadHolidayCalendar() async => HolidayCalendar.empty;

  @override
  Future<BusTimetable> loadBusTimetable() async {
    throw const FormatException('Offline');
  }

  @override
  Future<DataRefreshResult> refresh({
    bool force = false,
    String? currentAppVersion,
  }) async =>
      const DataRefreshResult(fetched: false, updatedKeys: <String>{});
}

class _QuietNotificationService extends ExamNotificationService {
  @override
  Future<NotificationPermissionState> getPermissionState({
    bool osPromptAttempted = false,
  }) async =>
      NotificationPermissionState.enabled;

  @override
  Future<bool?> areNotificationsEnabled() async => true;

  @override
  Future<bool> requestPermission() async => true;
}

Future<void> _loadAnekBangla() async {
  final file = File('assets/fonts/AnekBangla-VariableFont_wdth,wght.ttf');
  final bytes = await file.readAsBytes();
  final loader = FontLoader('Anek Bangla')
    ..addFont(Future.value(ByteData.view(bytes.buffer)));
  await loader.load();
}

Future<({ProviderContainer container, AppPreferences prefs})>
    _buildGuestHarness({
  bool startSignedInAsGuest = false,
  DateTime? fixedNow,
}) async {
  SharedPreferences.setMockInitialValues(const <String, Object>{});
  FlutterSecureStorage.setMockInitialValues(const <String, String>{});
  final sp = await SharedPreferences.getInstance();
  final prefs = AppPreferences(sp);
  if (startSignedInAsGuest) {
    await prefs.setIsSignedIn(true);
    await prefs.setIsDemoMode(true);
  }
  final manifestService = _OfflineStubDataManifestService();
  final now = fixedNow ?? DateTime(2027, 1, 2, 9, 30); // Saturday

  final container = ProviderContainer(
    overrides: [
      appPreferencesProvider.overrideWithValue(prefs),
      skipSplashProvider.overrideWithValue(true),
      messageFeedProvider.overrideWithValue(null),
      dataManifestServiceProvider.overrideWithValue(manifestService),
      routineClockProvider.overrideWithValue(() => now),
      examNotificationServiceProvider.overrideWithValue(
        _QuietNotificationService(),
      ),
      biometricAuthServiceProvider.overrideWithValue(
        BiometricAuthService(
          overrideBiometricAvailable: false,
          overrideAuthResult: false,
        ),
      ),
      onlineCgpaPinStoreProvider.overrideWithValue(
        CgpaPinStore(useMemoryFallbackForTest: true),
      ),
    ],
  );

  return (container: container, prefs: prefs);
}

void _cleanupHarness(
  ({ProviderContainer container, AppPreferences prefs}) harness,
) {
  harness.container.dispose();
}

void main() {
  setUpAll(() async {
    await _loadAnekBangla();
  });

  testWidgets(
      'Guest mode enters Home as Saber, unlocks CGPA with 1234, opens Results & Calculator, and exits cleanly',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final harness = await _buildGuestHarness();
    addTearDown(() => _cleanupHarness(harness));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: harness.container,
        child: const IumsApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Try a demo view before signing in'), findsOneWidget);

    await tester.tap(find.byKey(const Key('login_guest_mode_button')));
    await tester.pumpAndSettle();

    // Skips /setup-pin and lands straight on Home as Saber.
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Protect your CGPA'), findsNothing);
    expect(find.text('Hi, Saber'), findsOneWidget);
    expect(find.byKey(const Key('home_guest_mode_banner')), findsNothing);
    expect(find.text('Previewing as Saber'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const Key('home_profile_avatar')),
        matching: find.byType(Image),
      ),
      findsOneWidget,
    );

    final cgpaCard = find.byKey(const Key('home_guest_cgpa_card'));
    await tester.ensureVisible(cgpaCard);
    await tester.pumpAndSettle();
    expect(cgpaCard, findsOneWidget);
    expect(find.byKey(const Key('cgpa_card_demo_pin_badge')), findsOneWidget);
    expect(find.text('PIN: 1234'), findsOneWidget);
    expect(find.text('3.74'), findsNothing);

    // Tap locked CGPA card -> wrong PIN 0000 shows guest hint error.
    await tester.tap(find.text('Unlock CGPA'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cgpa_demo_pin_hint')), findsOneWidget);
    expect(find.text('Guest mode PIN: 1234'), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('0'));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('Incorrect PIN. Try 1234 in guest mode.'), findsOneWidget);
    expect(harness.container.read(cgpaUnlockedProvider), isFalse);

    // Enter 1234 -> unlocks and reveals 3.74.
    for (final digit in const <String>['1', '2', '3', '4']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(harness.container.read(cgpaUnlockedProvider), isTrue);
    expect(find.text('3.74'), findsOneWidget);
    expect(find.text('View results'), findsOneWidget);

    // Open ResultsScreen and verify overview, Calculator, and locking hint.
    await tester.tap(find.text('View results'));
    await tester.pumpAndSettle();
    expect(find.byType(ResultsScreen), findsOneWidget);
    expect(find.text('3.74'), findsOneWidget);
    expect(find.text('3rd Year · 1st Semester (Spring 2026)'), findsOneWidget);

    await tester.tap(find.text('Try grades in the calculator'));
    await tester.pumpAndSettle();
    expect(find.byType(CgpaCalculatorScreen), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    // Lock Results -> shows guest PIN hint and unlocks again with 1234.
    await tester.tap(find.byTooltip('Lock Results'));
    await tester.pumpAndSettle();
    expect(find.text('Guest mode PIN: 1234'), findsOneWidget);
    for (final digit in const <String>['1', '2', '3', '4']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('3.74'), findsOneWidget);

    // Return to Home and exit Guest Mode via More tab Sign in button.
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    final signInBtn = find.byKey(const Key('more_guest_sign_in_button'));
    await tester.ensureVisible(signInBtn);
    await tester.pumpAndSettle();
    await tester.tap(signInBtn);
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(harness.prefs.isDemoMode, isFalse);
    expect(harness.prefs.isSignedIn, isFalse);
    expect(harness.prefs.lastStudentId, isNull);
    expect(harness.prefs.firebaseUidOwnerStudentId, isNull);
    expect(harness.container.read(cgpaUnlockedProvider), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Guest mode Profile, Routine, Quiz, Clubs, Holidays, Bus, Payments, Notices, and Settings work offline',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final harness = await _buildGuestHarness(startSignedInAsGuest: true);
    addTearDown(() => _cleanupHarness(harness));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: harness.container,
        child: const IumsApp(),
      ),
    );
    await tester.pumpAndSettle();

    final router = harness.container.read(routerProvider);

    // Profile
    router.push('/profile');
    await tester.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(find.text(DemoIumsRepository.demoStudentName), findsOneWidget);
    expect(find.text('PIN: 1234'), findsOneWidget);
    expect(find.byKey(const Key('profile_guest_sign_in_button')), findsOneWidget);
    expect(find.text('Sign in with your IUMS account'), findsOneWidget);
    expect(tester.takeException(), isNull);
    router.pop();
    await tester.pumpAndSettle();

    // Routine
    router.go('/routine');
    await tester.pumpAndSettle();
    expect(find.byType(RoutineScreen), findsOneWidget);
    expect(find.textContaining('CSE3201'), findsWidgets);
    expect(tester.takeException(), isNull);

    // Quizzes & Exams (including in-memory private quiz addition)
    router.go('/quizzes');
    await tester.pumpAndSettle();
    expect(find.byType(ExamsScreen), findsOneWidget);
    expect(find.textContaining('CSE3207'), findsWidgets);
    expect(find.textContaining('CSE3201'), findsWidgets);
    final initialCount = harness.container.read(scheduledQuizzesProvider).length;
    await harness.container.read(scheduledQuizzesProvider.notifier).addQuiz(
          DemoIumsRepository.demoPrivateQuizzes().first.copyWith(
            id: 'guest_added_quiz',
            subjectName: 'CSE3211 · Computer Networks',
          ),
        );
    await tester.pumpAndSettle();
    expect(
      harness.container.read(scheduledQuizzesProvider).length,
      initialCount + 1,
    );
    expect(
      harness.prefs.getScheduledQuizzesJson(DemoIumsRepository.demoStudentId),
      isNull,
    );
    expect(tester.takeException(), isNull);

    // Clubs + post detail
    router.push('/clubs');
    await tester.pumpAndSettle();
    expect(find.byType(ClubsScreen), findsOneWidget);
    expect(find.text('Intra-AUST Programming Contest Warmup'), findsWidgets);
    await tester.tap(find.text('Intra-AUST Programming Contest Warmup').first);
    await tester.pumpAndSettle();
    expect(find.byType(ClubPostDetailScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    router.pop();
    await tester.pumpAndSettle();
    router.pop();
    await tester.pumpAndSettle();

    // Holidays
    router.push('/holidays');
    await tester.pumpAndSettle();
    expect(find.byType(HolidaysScreen), findsOneWidget);
    expect(find.text('Shab-e-Meraj'), findsWidgets);
    expect(tester.takeException(), isNull);
    router.pop();
    await tester.pumpAndSettle();

    // Bus (offline fallback)
    router.push('/bus');
    await tester.pumpAndSettle();
    expect(find.byType(BusScreen), findsOneWidget);
    expect(find.text('Korotoa'), findsOneWidget);
    expect(tester.takeException(), isNull);
    router.pop();
    await tester.pumpAndSettle();

    // Payments
    router.push('/payments');
    await tester.pumpAndSettle();
    expect(find.byType(PaymentsScreen), findsOneWidget);
    expect(find.textContaining('38,500'), findsWidgets);
    expect(tester.takeException(), isNull);
    router.pop();
    await tester.pumpAndSettle();

    // Notices
    router.push('/notices');
    await tester.pumpAndSettle();
    expect(find.byType(NoticesScreen), findsOneWidget);
    expect(
      find.text('Semester Final Examination Routine (Draft)'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    router.pop();
    await tester.pumpAndSettle();

    // Settings (Auto-sync guard + guest PIN subtitle)
    router.push('/settings');
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('Guest preview PIN: 1234'), findsOneWidget);
    expect(find.byKey(const Key('settings_fingerprint_switch')), findsNothing);
    final syncSwitch = find.byKey(const Key('settings_auto_sync_switch'));
    await tester.ensureVisible(syncSwitch);
    await tester.pumpAndSettle();
    await tester.tap(syncSwitch);
    await tester.pumpAndSettle();
    expect(
      find.text('Sign in with your IUMS account to turn on Auto-sync.'),
      findsOneWidget,
    );
    expect(harness.prefs.autoSyncEnabled, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Guest mode Home always shows a daily class routine on Friday off-hours instead of advice or messages',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final harness = await _buildGuestHarness(
      startSignedInAsGuest: true,
      fixedNow: DateTime(2027, 1, 1, 2, 28), // Friday 2:28 AM
    );
    addTearDown(() => _cleanupHarness(harness));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: harness.container,
        child: const IumsApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byKey(const Key('home_guest_mode_banner')), findsNothing);
    expect(find.text('Previewing as Saber'), findsNothing);
    expect(find.text('No classes today'), findsNothing);
    expect(find.byKey(const Key('home_today_advice')), findsNothing);
    expect(find.byKey(const Key('home_today_scheduled_card')), findsNothing);
    expect(find.text('Now'), findsOneWidget);
    expect(find.text('Software Engineering & IS Design'), findsOneWidget);
    expect(find.text('Later today'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('home_profile_avatar')),
        matching: find.byType(Image),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Login and Guest Mode screens have zero overflow at 320x640, 390x844, and 1024x768 in light/dark at 1.3x text scale',
      (tester) async {
    const sizes = <Size>[
      Size(320, 640),
      Size(390, 844),
      Size(1024, 768),
    ];
    final themes = <(String, ThemeData)>[
      ('light', AppTheme.light),
      ('dark', AppTheme.dark),
    ];

    final prevOnError = FlutterError.onError;
    final errors = <String>[];
    FlutterError.onError = (details) {
      errors.add(details.exceptionAsString());
    };
    addTearDown(() => FlutterError.onError = prevOnError);

    for (final size in sizes) {
      await tester.binding.setSurfaceSize(size);
      for (final (themeName, theme) in themes) {
        final harness = await _buildGuestHarness(startSignedInAsGuest: true);
        for (final (label, screen) in <(String, Widget)>[
          ('LoginScreen', const LoginScreen()),
          ('HomeScreen', const HomeScreen()),
          ('ProfileScreen', const ProfileScreen()),
          ('MoreScreen', const MoreScreen()),
        ]) {
          await tester.pumpWidget(
            UncontrolledProviderScope(
              key: ValueKey('$label-${size.width}-$themeName'),
              container: harness.container,
              child: MaterialApp(
                theme: theme,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: const TextScaler.linear(1.3),
                  ),
                  child: child!,
                ),
                home: screen,
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 250));
          final ex = tester.takeException();
          if (ex != null) {
            errors.add('[$label $size $themeName] $ex');
          }
        }
        _cleanupHarness(harness);
      }
    }

    await tester.binding.setSurfaceSize(null);
    expect(errors, isEmpty, reason: errors.join('\n---\n'));
  });
}
