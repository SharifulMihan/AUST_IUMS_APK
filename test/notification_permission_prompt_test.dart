import 'package:aust_iums/app/app.dart';
import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/app/router.dart';
import 'package:aust_iums/app/startup.dart';
import 'package:aust_iums/core/notifications/exam_notification_service.dart';
import 'package:aust_iums/core/notifications/notification_channels.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/core/storage/cgpa_pin_store.dart';
import 'package:aust_iums/features/auth/presentation/login_screen.dart';
import 'package:aust_iums/features/home/presentation/home_screen.dart';
import 'package:aust_iums/features/notifications/presentation/notifications_providers.dart';
import 'package:aust_iums/features/shared/data/demo_iums_repository.dart';
import 'package:aust_iums/features/shared/domain/models/routine_models.dart';
import 'package:aust_iums/features/shared/domain/models/student_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeExamNotificationService extends ExamNotificationService {
  NotificationPermissionState permissionState =
      NotificationPermissionState.canRequestSystemPrompt;
  bool? enabled = false;
  bool openSettingsResult = true;
  Future<bool> Function()? onRequestPermission;

  int getPermissionStateCalls = 0;
  int requestPermissionCalls = 0;
  int openSettingsCalls = 0;
  bool? lastOsPromptAttempted;

  @override
  Future<NotificationPermissionState> getPermissionState({
    required bool osPromptAttempted,
  }) async {
    getPermissionStateCalls++;
    lastOsPromptAttempted = osPromptAttempted;
    return permissionState;
  }

  @override
  Future<bool?> areNotificationsEnabled() async => enabled;

  @override
  Future<bool> requestPermission() async {
    requestPermissionCalls++;
    final callback = onRequestPermission;
    if (callback != null) return callback();
    return false;
  }

  @override
  Future<bool> openNotificationSettings() async {
    openSettingsCalls++;
    return openSettingsResult;
  }
}

Future<AppPreferences> _makePrefs({
  bool signedIn = false,
  bool demoMode = false,
  bool osPromptAttempted = false,
}) async {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues(const <String, String>{});
  final prefs = AppPreferences(await SharedPreferences.getInstance());
  if (signedIn) await prefs.setIsSignedIn(true);
  if (demoMode) await prefs.setIsDemoMode(true);
  if (osPromptAttempted) await prefs.setNotificationOsPromptAttempted(true);
  return prefs;
}

Future<ProviderContainer> _pumpIumsApp(
  WidgetTester tester, {
  required AppPreferences prefs,
  required _FakeExamNotificationService notifService,
  bool skipSplash = false,
  bool needsPinSetup = false,
}) async {
  final pinStore = CgpaPinStore(useMemoryFallbackForTest: true);
  if (!needsPinSetup) {
    await pinStore.savePin('20230104088', '1234');
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        skipSplashProvider.overrideWithValue(skipSplash),
        messageFeedProvider.overrideWithValue(null),
        iumsRepositoryProvider.overrideWithValue(const DemoIumsRepository()),
        appPreferencesProvider.overrideWithValue(prefs),
        onlineCgpaPinStoreProvider.overrideWithValue(pinStore),
        firstFrameProvider.overrideWithValue(Future<void>.value()),
        postLaunchProvider.overrideWith((_) => false),
        localSessionProvider.overrideWith(
          (_) async => (preferences: prefs, token: null),
        ),
        firebaseStartupProvider.overrideWith((_) async => false),
        examNotificationServiceProvider.overrideWithValue(notifService),
        if (needsPinSetup) needsCgpaPinSetupProvider.overrideWith((_) => true),
        routineClockProvider.overrideWithValue(
          () => DateTime(2026, 12, 29, 9, 2),
        ),
        profileProvider.overrideWith(
          (_) async => StudentProfile.fromJson({
            'id': '20230104088',
            'fullName': 'Test Student',
            'departmentName': 'Computer Science & Engineering',
            'year': 3,
            'academicSemester': 2,
            'theorySection': 'A',
          }),
        ),
        routineProvider.overrideWith(
          (_) async => const <RoutineClass>[],
        ),
      ],
      child: const IumsApp(),
    ),
  );
  final container = ProviderScope.containerOf(
    tester.element(find.byType(IumsApp)),
  );
  if (skipSplash) {
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  } else {
    // Allow firstFrame future and post-frame callback to kick off the 2s intro.
    await tester.pump();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
  }
  return container;
}

void _simulateBackgroundAndResume(WidgetTester tester) {
  for (final state in const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

void main() {
  testWidgets(
    'fresh install on /login shows popup and Not Now re-prompts on next resume',
    (tester) async {
      final prefs = await _makePrefs();
      final notif = _FakeExamNotificationService();

      await _pumpIumsApp(tester, prefs: prefs, notifService: notif);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.text('Enable Notifications'), findsOneWidget);
      expect(find.text('Allow'), findsOneWidget);
      expect(find.text('Not Now'), findsOneWidget);

      await tester.tap(find.text('Not Now'));
      await tester.pumpAndSettle();
      expect(find.text('Enable Notifications'), findsNothing);
      expect(notif.requestPermissionCalls, 0);

      // Returning from background triggers the prompt again.
      _simulateBackgroundAndResume(tester);
      await tester.pumpAndSettle();
      expect(find.text('Enable Notifications'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Allow with OS denial records attempt, avoids infinite loop, and re-prompts on next resume',
    (tester) async {
      final prefs = await _makePrefs();
      final notif = _FakeExamNotificationService();
      notif.onRequestPermission = () async {
        _simulateBackgroundAndResume(tester);
        return false;
      };

      await _pumpIumsApp(tester, prefs: prefs, notifService: notif);
      expect(find.text('Enable Notifications'), findsOneWidget);

      await tester.tap(find.text('Allow'));
      await tester.pumpAndSettle();
      expect(prefs.notificationOsPromptAttempted, isTrue);
      expect(notif.requestPermissionCalls, 1);
      expect(notif.openSettingsCalls, 0);
      // Must NOT immediately loop after OS permission dialog closes.
      expect(find.text('Enable Notifications'), findsNothing);

      // A genuine new app opening prompts again.
      _simulateBackgroundAndResume(tester);
      await tester.pumpAndSettle();
      expect(find.text('Enable Notifications'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'permanent denial shows Open Settings, handles return without loop, and stops once granted',
    (tester) async {
      final prefs = await _makePrefs(osPromptAttempted: true);
      final notif = _FakeExamNotificationService()
        ..permissionState = NotificationPermissionState.needsSystemSettings
        ..enabled = false;

      final container = await _pumpIumsApp(
        tester,
        prefs: prefs,
        notifService: notif,
      );
      expect(find.text('Enable Notifications'), findsOneWidget);
      expect(find.text('Open Settings'), findsOneWidget);

      await tester.tap(find.text('Open Settings'));
      await tester.pumpAndSettle();
      expect(notif.openSettingsCalls, 1);
      expect(find.text('Enable Notifications'), findsNothing);

      // Returning from Settings with permission still disabled does not loop.
      _simulateBackgroundAndResume(tester);
      await tester.pumpAndSettle();
      expect(find.text('Enable Notifications'), findsNothing);

      // Next real reopen prompts again.
      _simulateBackgroundAndResume(tester);
      await tester.pumpAndSettle();
      expect(find.text('Enable Notifications'), findsOneWidget);

      // Now user opens Settings and enables notifications.
      final revBefore = container.read(notificationPermissionRevisionProvider);
      await tester.tap(find.text('Open Settings'));
      await tester.pumpAndSettle();
      expect(notif.openSettingsCalls, 2);

      notif.enabled = true;
      notif.permissionState = NotificationPermissionState.enabled;
      _simulateBackgroundAndResume(tester);
      await tester.pumpAndSettle();
      expect(
        container.read(notificationPermissionRevisionProvider),
        revBefore + 1,
      );

      // Once enabled, future opens never prompt again.
      _simulateBackgroundAndResume(tester);
      await tester.pumpAndSettle();
      expect(find.text('Enable Notifications'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'silent Android rejection without lifecycle transition falls back to Open Settings',
    (tester) async {
      final prefs = await _makePrefs();
      final notif = _FakeExamNotificationService()
        ..permissionState = NotificationPermissionState.canRequestSystemPrompt
        ..enabled = false
        ..onRequestPermission = () async => false;

      await _pumpIumsApp(tester, prefs: prefs, notifService: notif);
      expect(find.text('Enable Notifications'), findsOneWidget);

      await tester.tap(find.text('Allow'));
      await tester.pumpAndSettle();
      expect(notif.requestPermissionCalls, 1);
      expect(notif.openSettingsCalls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'post-login arrival prompts on /home even if dismissed on /login, and skips when granted',
    (tester) async {
      final prefs = await _makePrefs();
      final notif = _FakeExamNotificationService();

      final container = await _pumpIumsApp(
        tester,
        prefs: prefs,
        notifService: notif,
      );
      expect(find.byType(LoginScreen), findsOneWidget);
      await tester.tap(find.text('Not Now'));
      await tester.pumpAndSettle();
      expect(find.text('Enable Notifications'), findsNothing);

      // Simulate completing interactive login and reaching /home.
      await container.read(appSessionProvider.notifier).enterLiveSession(
            accessToken: 'test-token',
            studentId: '20230104088',
          );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text('Enable Notifications'), findsOneWidget);

      await tester.tap(find.text('Not Now'));
      await tester.pumpAndSettle();

      // If notifications are already enabled, pending flag shows nothing.
      notif.permissionState = NotificationPermissionState.enabled;
      notif.enabled = true;
      container.read(pendingNotificationPromptProvider.notifier).state = true;
      container.read(routerProvider).go('/home');
      await tester.pumpAndSettle();
      expect(find.text('Enable Notifications'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'excluded /setup-pin route suppresses dialog until navigating to /home',
    (tester) async {
      final prefs = await _makePrefs(signedIn: true, demoMode: true);
      final notif = _FakeExamNotificationService();

      final container = await _pumpIumsApp(
        tester,
        prefs: prefs,
        notifService: notif,
        skipSplash: true,
        needsPinSetup: true,
      );
      expect(find.text('Enable Notifications'), findsNothing);

      container.read(needsCgpaPinSetupProvider.notifier).state = false;
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text('Enable Notifications'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'showNotificationPermissionDialog(openSettings: true) fits 320x640 cleanly',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      bool? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await showNotificationPermissionDialog(
                    ctx,
                    openSettings: true,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Enable Notifications'), findsOneWidget);
      expect(
        find.textContaining('currently turned off in Android Settings'),
        findsOneWidget,
      );
      expect(find.text('Open Settings'), findsOneWidget);
      expect(find.text('Not Now'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Open Settings'));
      await tester.pumpAndSettle();
      expect(result, isTrue);

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not Now'));
      await tester.pumpAndSettle();
      expect(result, isFalse);
    },
  );
}
