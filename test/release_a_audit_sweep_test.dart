import 'dart:async';
import 'dart:io';

import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/security/biometric_auth_service.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/core/storage/cgpa_pin_store.dart';
import 'package:aust_iums/core/update/app_update_models.dart';
import 'package:aust_iums/core/update/app_update_platform.dart';
import 'package:aust_iums/core/update/app_update_service.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/features/about/presentation/about_screen.dart';
import 'package:aust_iums/features/auth/presentation/login_screen.dart';
import 'package:aust_iums/features/exams/domain/exam_models.dart';
import 'package:aust_iums/features/exams/presentation/exams_screen.dart';
import 'package:aust_iums/features/feedback/presentation/feedback_screen.dart';
import 'package:aust_iums/features/holidays/presentation/holidays_screen.dart';
import 'package:aust_iums/features/home/presentation/home_screen.dart';
import 'package:aust_iums/features/more/presentation/more_screen.dart';
import 'package:aust_iums/features/notices/presentation/notice_detail_screen.dart';
import 'package:aust_iums/features/notices/presentation/notices_screen.dart';
import 'package:aust_iums/features/payments/presentation/payments_screen.dart';
import 'package:aust_iums/features/profile/presentation/profile_screen.dart';
import 'package:aust_iums/features/quizzes/domain/shared_quiz.dart';
import 'package:aust_iums/features/results/presentation/cgpa_calculator_screen.dart';
import 'package:aust_iums/features/results/presentation/results_screen.dart';
import 'package:aust_iums/features/results/presentation/semester_detail_screen.dart';
import 'package:aust_iums/features/routine/presentation/all_routines_screen.dart';
import 'package:aust_iums/features/routine/presentation/routine_screen.dart';
import 'package:aust_iums/features/settings/presentation/settings_screen.dart';
import 'package:aust_iums/features/shared/data/demo_iums_repository.dart';
import 'package:aust_iums/features/shared/data/routine_catalog_service.dart';
import 'package:aust_iums/features/shared/domain/models/notice_models.dart';
import 'package:aust_iums/features/shared/domain/models/payment_models.dart';
import 'package:aust_iums/features/splash/presentation/splash_screen.dart';
import 'package:aust_iums/features/update/presentation/app_update_sheet.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeUpdatePlatform implements AppUpdatePlatform {
  @override
  bool get isSupported => true;

  @override
  Future<bool> canRequestPackageInstalls() async => true;

  @override
  Future<void> cleanupOldApks() async {}

  @override
  Future<AppUpdateEnvironment> getEnvironment() async =>
      const AppUpdateEnvironment(
        versionName: '3.1.0',
        versionCode: 14,
        supportedAbis: <String>['arm64-v8a'],
        updatesDir: '/cache/apk_updates',
        canRequestPackageInstalls: true,
        sdkInt: 34,
      );

  @override
  Future<ApkInstallResult> installApk(String filePath) async =>
      const ApkInstallResult(status: ApkInstallStatus.launched);

  @override
  Future<bool> openUnknownAppSourcesSettings() async => true;
}

class _ProgressUpdateService extends AppUpdateService {
  _ProgressUpdateService() : super(platform: _FakeUpdatePlatform());

  final Completer<String> completer = Completer<String>();

  @override
  Future<bool> canRequestPackageInstalls() async => true;

  @override
  Future<String> downloadAndVerifyUpdate(
    AppUpdateInfo update, {
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) {
    onProgress?.call(15500000, 25000000);
    return completer.future;
  }

  @override
  Future<ApkInstallResult> installDownloadedApk(String filePath) async =>
      const ApkInstallResult(status: ApkInstallStatus.launched);
}

const _sampleUpdate = AppUpdateInfo(
  tagName: 'v3.1.0',
  version: AppVersion(major: 3, minor: 1, patch: 0),
  currentVersion: AppVersion(major: 3, minor: 0, patch: 0),
  title: 'Amraust v3.1.0',
  releaseNotes: '- Calm flat Amraust redesign\n- True-black dark mode\n- Tablet side rail layout',
  releasePageUrl: AppUpdateService.defaultReleasePageUrl,
  asset: ReleaseAsset(
    name: 'app-arm64-v8a-release.apk',
    downloadUrl:
        'https://github.com/SharifulMihan/amraust/releases/download/v3.1.0/app-arm64-v8a-release.apk',
    sizeBytes: 25000000,
  ),
);

const _settledPayments = PaymentSummary(
  totalDueBdt: 0,
  totalPaidThisYearBdt: 260550,
  nextDeadlineLabel: null,
  records: <PaymentRecord>[
    PaymentRecord(
      id: 'INV-1',
      title: 'Final exam and lab fee',
      semester: 'Spring 2026',
      amountBdt: 26150,
      dueDateLabel: '12 May 2026',
      paidDateLabel: '10 May 2026',
      receiptNo: 'AUST-884210',
      status: PaymentStatus.paid,
      semesterSortKey: 20261,
    ),
  ],
);

const _duePayments = PaymentSummary(
  totalDueBdt: 46500,
  totalPaidThisYearBdt: 112000,
  nextDeadlineLabel: '15 Jan 2027',
  records: <PaymentRecord>[
    PaymentRecord(
      id: 'INV-2',
      title: '3rd Year 2nd Sem · Tuition (2nd Installment)',
      semester: 'Fall 2026',
      amountBdt: 46500,
      dueDateLabel: '15 Jan 2027',
      status: PaymentStatus.due,
      semesterSortKey: 20262,
    ),
    PaymentRecord(
      id: 'INV-3',
      title: '3rd Year 2nd Sem · Registration & 1st Installment',
      semester: 'Fall 2026',
      amountBdt: 52000,
      dueDateLabel: '20 Aug 2026',
      paidDateLabel: '18 Aug 2026',
      receiptNo: 'AUST-991002',
      status: PaymentStatus.paid,
      semesterSortKey: 20262,
    ),
  ],
);

final _sampleNotice = NoticeItem(
  id: 'n1',
  title: 'Spring 2026 Semester Final Examination Schedule Published',
  summary:
      'Students are advised to check room allocations and bring their valid AUST ID card.',
  body:
      'Students are advised to check room allocations and bring their valid AUST ID card.',
  publishedAtLabel: '12 May 2026',
  publishedAt: DateTime(2026, 5, 12),
  category: NoticeCategory.exam,
  url: 'https://www.aust.edu/notice/sample',
);

final _sampleQuiz = ScheduledQuiz(
  id: 'q1',
  subjectName: 'CSE 2103 Data Structures Quiz 1',
  topic: 'Linked Lists & Stacks · Room 7A04',
  dateTime: DateTime(2026, 12, 29, 10, 0),
  source: QuizSource.shared,
  remoteId: 'q1',
  sectionKey: 'spring2026_cse_2-1_b',
  isMine: false,
);

void main() {
  testWidgets(
    'Release A screens have zero overflow or exceptions at 360/390/800/1024 light/dark 1.3x',
    (tester) async {
      final rawCatalog =
          File('assets/data/aust_routines.json').readAsStringSync();
      final catalog = RoutineCatalog.fromJsonString(rawCatalog);
      const repo = DemoIumsRepository();
      final sampleResults = await repo.fetchResults();
      final sampleSemester = sampleResults.semesters.first;

      SharedPreferences.setMockInitialValues(<String, Object>{
        'is_signed_in': true,
        'is_demo_mode': true,
        'notification_prompt_shown_v1': true,
      });
      FlutterSecureStorage.setMockInitialValues(const <String, String>{});
      final prefs = AppPreferences(await SharedPreferences.getInstance());
      final pinStore = CgpaPinStore(useMemoryFallbackForTest: true);
      await pinStore.savePin('20230104088', '1234');

      final sizes = <Size>[
        const Size(360, 800),
        const Size(390, 844),
        const Size(800, 1024),
        const Size(1024, 768),
      ];
      final themes = <(String, ThemeData)>[
        ('light', AppTheme.light),
        ('dark', AppTheme.dark),
      ];

      final errors = <String>[];
      final prevOnError = FlutterError.onError;
      var activeLabel = 'setup';
      FlutterError.onError = (FlutterErrorDetails details) {
        errors.add('[$activeLabel] ${details.exceptionAsString()}');
      };
      addTearDown(() {
        tester.view.reset();
      });

      Future<void> pumpScreen({
        required String name,
        required Size size,
        required String themeName,
        required ThemeData theme,
        required Widget child,
        List<Override> extraOverrides = const <Override>[],
        bool useRouter = false,
        Duration wait = const Duration(milliseconds: 250),
        Future<void> Function()? afterPump,
      }) async {
        activeLabel = '$name @ ${size.width.toInt()}x${size.height.toInt()} $themeName 1.3x';
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        final scopeOverrides = <Override>[
          appPreferencesProvider.overrideWithValue(prefs),
          cgpaPinStoreProvider.overrideWithValue(pinStore),
          biometricAuthServiceProvider.overrideWithValue(
            BiometricAuthService(overrideBiometricAvailable: true),
          ),
          appUpdatePlatformProvider.overrideWithValue(_FakeUpdatePlatform()),
          iumsRepositoryProvider.overrideWithValue(repo),
          routineCatalogProvider.overrideWith((_) async => catalog),
          sectionSharedQuizzesProvider.overrideWith(
            (_) => const Stream<List<SharedQuizDoc>>.empty(),
          ),
          homeQuizzesProvider.overrideWith((_) => <ScheduledQuiz>[_sampleQuiz]),
          routineClockProvider.overrideWithValue(
            () => DateTime(2026, 12, 27, 14, 5),
          ),
          ...extraOverrides,
        ];

        Widget app;
        if (useRouter) {
          final router = GoRouter(
            initialLocation: '/',
            routes: <RouteBase>[
              GoRoute(path: '/', builder: (_, _) => child),
              GoRoute(
                path: '/home',
                builder: (_, _) => const Scaffold(body: Text('Home')),
              ),
              GoRoute(
                path: '/login',
                builder: (_, _) => const Scaffold(body: Text('Login')),
              ),
              GoRoute(
                path: '/portal',
                builder: (_, _) => const Scaffold(body: Text('Portal')),
              ),
            ],
          );
          app = MaterialApp.router(
            theme: theme,
            routerConfig: router,
            builder: (context, w) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.3),
              ),
              child: w!,
            ),
          );
        } else {
          app = MaterialApp(
            theme: theme,
            home: child,
            builder: (context, w) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.3),
              ),
              child: w!,
            ),
          );
        }

        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey<String>(activeLabel),
            overrides: scopeOverrides,
            child: app,
          ),
        );
        await tester.pump();
        await tester.pump(wait);
        if (afterPump != null) {
          await afterPump();
        }
        final ex = tester.takeException();
        if (ex != null) {
          errors.add('[$activeLabel] takeException: $ex');
        }
        // Unmount cleanly so periodic timers (Splash/Home/Exams) dispose.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }

      try {
        for (final size in sizes) {
        for (final (themeName, theme) in themes) {
          await pumpScreen(
            name: 'SplashScreen',
            size: size,
            themeName: themeName,
            theme: theme,
            useRouter: true,
            wait: const Duration(milliseconds: 100),
            child: const SplashScreen(),
          );
          await pumpScreen(
            name: 'LoginScreen',
            size: size,
            themeName: themeName,
            theme: theme,
            useRouter: true,
            child: const LoginScreen(),
          );
          await pumpScreen(
            name: 'HomeScreen(normal)',
            size: size,
            themeName: themeName,
            theme: theme,
            useRouter: true,
            child: const HomeScreen(),
          );
          await pumpScreen(
            name: 'HomeScreen(examWeek)',
            size: size,
            themeName: themeName,
            theme: theme,
            useRouter: true,
            extraOverrides: [
              academicCalendarProvider.overrideWith(
                (_) async => AcademicCalendar(
                  termId: 'spring2026',
                  termLabel: 'Spring 2026',
                  events: <AcademicExamEvent>[
                    AcademicExamEvent(
                      id: 'mid_now',
                      title: 'Midterm Examinations',
                      shortTitle: 'Midterm',
                      dateRangeLabel: '26 Dec – 31 Dec',
                      details: 'Spring 2026 midterm exam week.',
                      startDate: DateTime(2026, 12, 26),
                      endDate: DateTime(2026, 12, 31),
                      isMajorExam: true,
                    ),
                  ],
                ),
              ),
            ],
            child: const HomeScreen(),
          );
          await pumpScreen(
            name: 'RoutineScreen(day)',
            size: size,
            themeName: themeName,
            theme: theme,
            useRouter: true,
            child: const RoutineScreen(),
          );
          await pumpScreen(
            name: 'RoutineScreen(week)',
            size: size,
            themeName: themeName,
            theme: theme,
            useRouter: true,
            child: const RoutineScreen(),
            afterPump: () async {
              final weekTab = find.text('Week');
              if (weekTab.evaluate().isNotEmpty) {
                await tester.tap(weekTab.first);
                await tester.pump();
                await tester.pump(const Duration(milliseconds: 200));
              }
            },
          );
          await pumpScreen(
            name: 'AllRoutinesScreen',
            size: size,
            themeName: themeName,
            theme: theme,
            child: const AllRoutinesScreen(),
          );
          await pumpScreen(
            name: 'ResultsScreen(locked)',
            size: size,
            themeName: themeName,
            theme: theme,
            extraOverrides: [
              cgpaUnlockedProvider.overrideWith((_) => false),
            ],
            child: const ResultsScreen(),
          );
          await pumpScreen(
            name: 'ResultsScreen(unlocked)',
            size: size,
            themeName: themeName,
            theme: theme,
            extraOverrides: [
              cgpaUnlockedProvider.overrideWith((_) => true),
            ],
            child: const ResultsScreen(),
          );
          await pumpScreen(
            name: 'SemesterDetailScreen',
            size: size,
            themeName: themeName,
            theme: theme,
            child: SemesterDetailScreen(semester: sampleSemester),
          );
          await pumpScreen(
            name: 'CgpaCalculatorScreen',
            size: size,
            themeName: themeName,
            theme: theme,
            child: CgpaCalculatorScreen(results: sampleResults),
          );
          await pumpScreen(
            name: 'ExamsScreen(populated)',
            size: size,
            themeName: themeName,
            theme: theme,
            useRouter: true,
            child: const ExamsScreen(),
          );
          await pumpScreen(
            name: 'ExamsScreen(emptyQuizzes)',
            size: size,
            themeName: themeName,
            theme: theme,
            useRouter: true,
            extraOverrides: [
              homeQuizzesProvider.overrideWith((_) => const <ScheduledQuiz>[]),
            ],
            child: const ExamsScreen(),
          );
          await pumpScreen(
            name: 'NoticesScreen',
            size: size,
            themeName: themeName,
            theme: theme,
            useRouter: true,
            child: const NoticesScreen(),
          );
          await pumpScreen(
            name: 'NoticeDetailScreen',
            size: size,
            themeName: themeName,
            theme: theme,
            useRouter: true,
            child: NoticeDetailScreen(notice: _sampleNotice),
          );
          await pumpScreen(
            name: 'HolidaysScreen',
            size: size,
            themeName: themeName,
            theme: theme,
            child: const HolidaysScreen(),
          );
          await pumpScreen(
            name: 'MoreScreen',
            size: size,
            themeName: themeName,
            theme: theme,
            useRouter: true,
            child: const MoreScreen(),
          );
          await pumpScreen(
            name: 'PaymentsScreen(settled)',
            size: size,
            themeName: themeName,
            theme: theme,
            useRouter: true,
            extraOverrides: [
              paymentsProvider.overrideWith((_) async => _settledPayments),
            ],
            child: const PaymentsScreen(),
          );
          await pumpScreen(
            name: 'PaymentsScreen(due)',
            size: size,
            themeName: themeName,
            theme: theme,
            useRouter: true,
            extraOverrides: [
              paymentsProvider.overrideWith((_) async => _duePayments),
            ],
            child: const PaymentsScreen(),
          );
          await pumpScreen(
            name: 'ProfileScreen',
            size: size,
            themeName: themeName,
            theme: theme,
            useRouter: true,
            child: const ProfileScreen(),
          );
          await pumpScreen(
            name: 'SettingsScreen',
            size: size,
            themeName: themeName,
            theme: theme,
            child: const SettingsScreen(),
          );
          await pumpScreen(
            name: 'FeedbackScreen',
            size: size,
            themeName: themeName,
            theme: theme,
            child: const FeedbackScreen(),
          );
          await pumpScreen(
            name: 'AboutScreen',
            size: size,
            themeName: themeName,
            theme: theme,
            child: const AboutScreen(),
          );

          final updateService = _ProgressUpdateService();
          await pumpScreen(
            name: 'AppUpdateSheet(ready+downloading)',
            size: size,
            themeName: themeName,
            theme: theme,
            child: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showAppUpdateSheet(
                      context: ctx,
                      service: updateService,
                      update: _sampleUpdate,
                    ),
                    child: const Text('Open update'),
                  ),
                ),
              ),
            ),
            afterPump: () async {
              await tester.tap(find.text('Open update'));
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 300));
              final errReady = tester.takeException();
              if (errReady != null) {
                errors.add('[$activeLabel/ready] $errReady');
              }
              await tester.tap(find.text('Update now'));
              await tester.pump();
              await tester.pump(const Duration(milliseconds: 100));
            },
          );
        }
        }
      } finally {
        FlutterError.onError = prevOnError;
      }

      expect(errors, isEmpty, reason: errors.join('\n---\n'));
    },
  );
}
