import 'dart:async';

import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/network/feedback_service.dart';
import 'package:aust_iums/core/security/biometric_auth_service.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/core/storage/cgpa_pin_store.dart';
import 'package:aust_iums/core/update/app_update_models.dart';
import 'package:aust_iums/core/update/app_update_platform.dart';
import 'package:aust_iums/core/update/app_update_service.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/features/about/presentation/about_screen.dart';
import 'package:aust_iums/features/feedback/presentation/feedback_screen.dart';
import 'package:aust_iums/features/payments/presentation/payments_screen.dart';
import 'package:aust_iums/features/profile/presentation/profile_screen.dart';
import 'package:aust_iums/features/settings/presentation/settings_screen.dart';
import 'package:aust_iums/features/shared/data/demo_iums_repository.dart';
import 'package:aust_iums/features/shared/domain/models/payment_models.dart';
import 'package:aust_iums/features/update/presentation/app_update_sheet.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeFeedbackService extends FeedbackService {
  String? lastSubject;
  String? lastCategory;

  @override
  Future<void> submitFeedback({
    required String senderName,
    required String category,
    required String subject,
    required String message,
  }) async {
    lastCategory = category;
    lastSubject = subject;
  }
}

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
        versionName: '2.2.0',
        versionCode: 12,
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
  void Function(int received, int total)? onProgressCb;

  @override
  Future<bool> canRequestPackageInstalls() async => true;

  @override
  Future<String> downloadAndVerifyUpdate(
    AppUpdateInfo update, {
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) {
    onProgressCb = onProgress;
    onProgress?.call(15500000, 25000000);
    return completer.future;
  }

  @override
  Future<ApkInstallResult> installDownloadedApk(String filePath) async =>
      const ApkInstallResult(status: ApkInstallStatus.launched);
}

Future<AppPreferences> _makePrefs() async {
  SharedPreferences.setMockInitialValues(const <String, Object>{});
  return AppPreferences(await SharedPreferences.getInstance());
}

void main() {
  group('Payments states & tablet layout', () {
    testWidgets('shows Nothing hero when settled and 2-col layout on tablet', (tester) async {
      final prefs = await _makePrefs();
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
            paymentsProvider.overrideWith(
              (_) async => const PaymentSummary(
                totalDueBdt: 0,
                totalPaidThisYearBdt: 260550,
                nextDeadlineLabel: null,
                records: <PaymentRecord>[
                  PaymentRecord(
                    id: 'INV-1',
                    title: 'Final exam and lab fee',
                    semester: 'Fall 2025',
                    amountBdt: 26150,
                    dueDateLabel: '12 Nov 2025',
                    paidDateLabel: '12 Nov 2025',
                    receiptNo: 'AUST-884210',
                    status: PaymentStatus.paid,
                    semesterSortKey: 20252,
                  ),
                ],
              ),
            ),
          ],
          child: MaterialApp(theme: AppTheme.light, home: const PaymentsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Nothing'), findsOneWidget);
      expect(find.text('৳260,550'), findsOneWidget);
      expect(
        tester.getCenter(find.text('Nothing')).dx,
        lessThan(tester.getCenter(find.text('Fall 2025')).dx),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows due hero with urgent highlighter and Pay on IUMS button', (tester) async {
      final prefs = await _makePrefs();
      final dueDate = DateTime.now().add(const Duration(days: 3));
      final dueLabel = '${dueDate.day}-${dueDate.month}-${dueDate.year}';

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
            paymentsProvider.overrideWith(
              (_) async => PaymentSummary(
                totalDueBdt: 38500,
                totalPaidThisYearBdt: 112650,
                nextDeadlineLabel: dueLabel,
                records: <PaymentRecord>[
                  PaymentRecord(
                    id: 'INV-2026-21-02',
                    title: 'Tuition, 2nd installment',
                    semester: 'Spring 2026',
                    amountBdt: 38500,
                    dueDateLabel: dueLabel,
                    status: PaymentStatus.due,
                    semesterSortKey: 20261,
                  ),
                ],
              ),
            ),
          ],
          child: MaterialApp(theme: AppTheme.dark, home: const PaymentsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('৳38,500'), findsWidgets);
      expect(find.text('3 days left'), findsOneWidget);
      expect(find.text('Pay on the IUMS website'), findsOneWidget);
      expect(find.textContaining('Paid so far ৳112,650'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Profile & About', () {
    testWidgets('Profile hides standing when locked, shows on tablet 2-col', (tester) async {
      final prefs = await _makePrefs();
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
            iumsRepositoryProvider.overrideWithValue(const DemoIumsRepository()),
          ],
          child: MaterialApp(theme: AppTheme.light, home: const ProfileScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unlock in Results'), findsOneWidget);
      expect(find.text('Sign out'), findsOneWidget);
      expect(
        tester.getCenter(find.text('Academic')).dx,
        lessThan(tester.getCenter(find.text('Contact')).dx),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('About page shows version, Terminal 55 and non-profit highlight without unofficial notice', (tester) async {
      final prefs = await _makePrefs();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
            appUpdatePlatformProvider.overrideWithValue(_FakeUpdatePlatform()),
          ],
          child: MaterialApp(theme: AppTheme.dark, home: const AboutScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('About'), findsOneWidget);
      expect(find.text('Version 2.2.0'), findsOneWidget);
      expect(find.byKey(const Key('about_non_profit_card')), findsOneWidget);
      expect(find.text('Non-profit software'), findsOneWidget);
      expect(find.text('Made by Terminal 55.'), findsOneWidget);
      expect(find.textContaining('Not an official AUST app'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Settings, Feedback & Update sheet', () {
    testWidgets('Settings switches Appearance, persists themeMode, shows Club/App updates switches', (tester) async {
      final prefs = await _makePrefs();
      final store = CgpaPinStore(useMemoryFallbackForTest: true);

      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
            cgpaPinStoreProvider.overrideWithValue(store),
            biometricAuthServiceProvider.overrideWithValue(
              BiometricAuthService(overrideBiometricAvailable: true),
            ),
          ],
          child: MaterialApp(theme: AppTheme.light, home: const SettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Club announcements'), findsOneWidget);
      expect(find.text('App updates'), findsOneWidget);
      expect(find.text('Auto'), findsOneWidget);
      expect(find.text('Light'), findsOneWidget);
      expect(find.text('Dark'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Appearance')).dy,
        lessThan(tester.getTopLeft(find.text('Sync')).dy),
      );

      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(prefs.themeMode, ThemeMode.dark);

      // Open Set PIN sheet/dialog on tablet
      await tester.tap(find.text('Set PIN'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('Set a 4-digit PIN'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('FeedbackScreen submits and shows success screen', (tester) async {
      final prefs = await _makePrefs();
      final fakeFeedback = _FakeFeedbackService();
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const FeedbackScreen()),
        ],
      );

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
            feedbackServiceProvider.overrideWithValue(fakeFeedback),
            iumsRepositoryProvider.overrideWithValue(const DemoIumsRepository()),
          ],
          child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Bug'));
      await tester.pump();
      await tester.enterText(find.byType(TextField).at(0), 'Routine alignment');
      await tester.enterText(
        find.byType(TextField).at(1),
        'The time badge slightly overlaps on small phones.',
      );
      await tester.ensureVisible(find.text('Send feedback').last);
      await tester.tap(find.text('Send feedback').last);
      await tester.pumpAndSettle();

      expect(fakeFeedback.lastCategory, 'Bug Report');
      expect(fakeFeedback.lastSubject, 'Routine alignment');
      expect(find.text('Feedback sent'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('AppUpdateSheet shows 62% progress bar and tablet dialog', (tester) async {
      final service = _ProgressUpdateService();
      const update = AppUpdateInfo(
        tagName: 'v2.3.0',
        version: AppVersion(major: 2, minor: 3, patch: 0),
        currentVersion: AppVersion(major: 2, minor: 2, patch: 0),
        title: 'Amraust v2.3.0',
        releaseNotes: '- Black dark mode\n- A calmer Home',
        releasePageUrl: AppUpdateService.defaultReleasePageUrl,
        asset: ReleaseAsset(
          name: 'app-arm64-v8a.apk',
          downloadUrl: 'https://github.com/SharifulMihan/amraust/releases/download/v2.3.0/app-arm64-v8a.apk',
          sizeBytes: 25000000,
        ),
      );

      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () => showAppUpdateSheet(
                  context: ctx,
                  service: service,
                  update: update,
                ),
                child: const Text('Open update'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open update'));
      await tester.pumpAndSettle();

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('Version 2.3.0 is ready'), findsOneWidget);
      expect(find.text('You have 2.2.0 · 23.8 MB'), findsOneWidget);
      expect(find.text('Make your 2027 fantastic with amraust'), findsOneWidget);
      expect(find.text('Black dark mode'), findsNothing);

      await tester.tap(find.text('Update now'));
      await tester.pump();

      expect(find.text('Downloading version 2.3.0'), findsOneWidget);
      expect(find.text('62%'), findsOneWidget);
      expect(find.text('Cancel download'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Phase 6 viewport & text-scale sweep', () {
    testWidgets(
      'zero overflow across 360/390/800/1024 light/dark at 1.3x text scale',
      (tester) async {
        final prefs = await _makePrefs();
        final store = CgpaPinStore(useMemoryFallbackForTest: true);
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
                    cgpaPinStoreProvider.overrideWithValue(store),
                    biometricAuthServiceProvider.overrideWithValue(
                      BiometricAuthService(overrideBiometricAvailable: false),
                    ),
                    appUpdatePlatformProvider
                        .overrideWithValue(_FakeUpdatePlatform()),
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

            for (final (name, widget) in <(String, Widget)>[
              ('Payments', const PaymentsScreen()),
              ('Profile', const ProfileScreen()),
              ('Settings', const SettingsScreen()),
              ('Feedback', const FeedbackScreen()),
              ('About', const AboutScreen()),
            ]) {
              await tester.pumpWidget(wrap(widget));
              await tester.pumpAndSettle();
              expect(
                tester.takeException(),
                isNull,
                reason: '$name overflow at $size ${theme.brightness}',
              );
            }
          }
        }
      },
    );
  });
}
