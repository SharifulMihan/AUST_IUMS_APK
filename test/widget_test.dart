import 'dart:io';

import 'package:aust_iums/app/app.dart';
import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/security/biometric_auth_service.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/core/storage/cgpa_pin_store.dart';
import 'package:aust_iums/design/components/state_views.dart';
import 'package:aust_iums/design/components/student_avatar.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/features/more/presentation/more_screen.dart';
import 'package:aust_iums/features/profile/presentation/profile_screen.dart';
import 'package:aust_iums/features/shared/data/demo_iums_repository.dart';
import 'package:aust_iums/features/shared/data/routine_catalog_service.dart';
import 'package:aust_iums/features/shared/domain/models/student_profile.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderScope> _buildApp({
  String? initialToken,
  bool overrideRepositoryForTest = false,
  bool skipSplash = true,
  CgpaPinStore? pinStore,
  bool biometricAvailable = false,
  bool biometricSucceeds = true,
  WebViewSessionCleaner? onWebViewClear,
}) async {
  SharedPreferences.setMockInitialValues(const <String, Object>{});
  FlutterSecureStorage.setMockInitialValues(const <String, String>{});
  final sp = await SharedPreferences.getInstance();
  final prefs = AppPreferences(sp);
  final rawCatalog = File('assets/data/aust_routines.json').readAsStringSync();
  final catalog = RoutineCatalog.fromJsonString(rawCatalog);

  return ProviderScope(
    overrides: [
      appPreferencesProvider.overrideWithValue(prefs),
      skipSplashProvider.overrideWithValue(skipSplash),
      routineCatalogProvider.overrideWith((_) async => catalog),
      cgpaPinStoreProvider.overrideWithValue(
        pinStore ?? CgpaPinStore(useMemoryFallbackForTest: true),
      ),
      biometricAuthServiceProvider.overrideWithValue(
        BiometricAuthService(
          overrideBiometricAvailable: biometricAvailable,
          overrideAuthResult: biometricSucceeds,
        ),
      ),
      webViewSessionCleanerProvider.overrideWithValue(
        onWebViewClear ?? () async {},
      ),
      if (initialToken != null)
        initialAccessTokenProvider.overrideWithValue(initialToken),
      if (overrideRepositoryForTest)
        iumsRepositoryProvider.overrideWithValue(const DemoIumsRepository()),
    ],
    child: const IumsApp(),
  );
}

Future<void> _tapPinDigits(WidgetTester tester, String digits) async {
  for (var i = 0; i < digits.length; i++) {
    await tester.tap(find.text(digits[i]).last);
    await tester.pump(const Duration(milliseconds: 80));
  }
  await tester.pump(const Duration(milliseconds: 220));
}

void main() {
  testWidgets(
      'SplashScreen waits 3 seconds with logo motion graphics and transitions to clean LoginScreen',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final app = await _buildApp(skipSplash: false);
    await tester.pumpWidget(app);

    expect(find.text('AUST IUMS'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    await tester.pump(const Duration(milliseconds: 2000));
    expect(find.text('Sign in with IUMS'), findsNothing);

    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pumpAndSettle();

    expect(find.text('Sign in with IUMS'), findsOneWidget);
    expect(find.textContaining('Demo'), findsNothing);
    expect(find.textContaining('Unofficial'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Biometric-capable phone recommends Fingerprint and unlocks both Results tab and Home CGPA',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final app = await _buildApp(
      initialToken: 'test_live_access_token',
      overrideRepositoryForTest: true,
      biometricAvailable: true,
      biometricSucceeds: true,
    );
    await tester.pumpWidget(app);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Switch to Results tab -> locked by default
    await tester.tap(find.text('Results'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Results Protected'), findsOneWidget);
    expect(find.text('Cumulative GPA'), findsNothing);

    // Tap Unlock Results -> recommends Fingerprint
    await tester.tap(find.text('Unlock Results'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('RECOMMENDED'), findsOneWidget);
    expect(find.text('Protect CGPA with Fingerprint'), findsOneWidget);
    expect(find.text('Use Fingerprint'), findsOneWidget);

    await tester.tap(find.text('Use Fingerprint'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Results tab is now unlocked showing Cumulative GPA
    expect(find.text('Cumulative GPA'), findsOneWidget);
    expect(find.text('3.74'), findsOneWidget);

    // Switching back to Home also shows unlocked CGPA
    await tester.tap(find.text('Home'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('3.74'), findsAtLeastNWidgets(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Non-biometric phone uses 4-digit PIN lock, shows Terminal_55 in About, clean Feedback form, and deep Routine cards',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final pinStore = CgpaPinStore(useMemoryFallbackForTest: true);
    final app = await _buildApp(
      initialToken: 'test_live_access_token',
      overrideRepositoryForTest: true,
      pinStore: pinStore,
      biometricAvailable: false,
    );
    await tester.pumpWidget(app);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // CGPA starts hidden on Home
    expect(find.text('• • • •'), findsOneWidget);
    expect(find.text('3.74'), findsNothing);

    // 1st time tap opens 4-digit PIN setup
    await tester.tap(find.text('CGPA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Set 4-Digit CGPA PIN'), findsOneWidget);
    await _tapPinDigits(tester, '1234');
    expect(find.text('Confirm Your PIN'), findsOneWidget);
    await _tapPinDigits(tester, '1234');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('3.74'), findsOneWidget);

    // Re-lock & test wrong PIN -> right PIN
    await tester.tap(find.byTooltip('Hide CGPA'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('3.74'), findsNothing);

    await tester.tap(find.text('CGPA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Unlock CGPA & Results'), findsOneWidget);
    await _tapPinDigits(tester, '0000');
    expect(find.textContaining('Incorrect 4-digit PIN'), findsOneWidget);
    await _tapPinDigits(tester, '1234');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('3.74'), findsOneWidget);

    // Switch to Routine tab -> deep editorial cards without Scheduled spam
    await tester.tap(find.text('Routine'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Class Routine'), findsOneWidget);
    expect(find.text('Scheduled'), findsNothing);

    // Switch to More -> About App shows Developed by Terminal_55 & Feedback has no intro card
    await tester.tap(find.text('More'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final moreScrollable = find
        .descendant(
          of: find.byType(MoreScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.drag(moreScrollable, const Offset(0, -560));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.ensureVisible(find.text('About App'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Sign Out'), findsNothing);

    await tester.tap(find.text('About App'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Developed by Terminal_55'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Send Feedback'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Share your thoughts'), findsNothing);
    expect(find.textContaining('no Gmail or email login'), findsNothing);
    expect(find.text('Your Name'), findsOneWidget);
    expect(find.text('20230104088@aust.edu'), findsNothing);
    expect(find.text('Feedback Message'), findsOneWidget);

    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'ErrorStateView shows ONLY Retry button with no Open Website button and zero overflow on narrow screens',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    var retried = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ErrorStateView(
            title: 'Session Expired',
            message: 'Your IUMS session expired. Please sign in again.',
            onRetry: () => retried = true,
            onOpenPortal: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Open Website'), findsNothing);
    await tester.tap(find.text('Retry'));
    expect(retried, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Tablet layout (1024x768) uses NavigationRail, clean More tab, and official 2027 Holidays screen',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final app = await _buildApp(
      initialToken: 'test_live_access_token',
      overrideRepositoryForTest: true,
    );
    await tester.pumpWidget(app);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Tablet uses left NavigationRail instead of phone bottom NavigationBar
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    // Navigate to More tab via NavigationRail
    await tester.tap(find.byIcon(Icons.grid_view_outlined));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));

    // Clean More screen: no verbose subtitles, highlighted Upcoming Holidays present
    expect(find.text('Upcoming Holidays'), findsOneWidget);
    expect(find.text('All Department Routines'), findsOneWidget);
    expect(find.textContaining('Browse BBA'), findsNothing);

    // Open Upcoming Holidays -> official 2027 holiday list renders cleanly on tablet
    await tester.tap(find.text('Upcoming Holidays'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.text('AUST Holidays 2027'), findsOneWidget);
    expect(find.text('Shab-e-Meraj'), findsAtLeastNWidgets(1));
    expect(find.text('Eid-ul-Fitr'), findsOneWidget);

    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Home student identity header renders cleanly on phone and tablet and navigates to Notices and Profile',
      (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));

    // Standard phone viewport (isWideTablet == false)
    var webViewCleared = false;
    await tester.binding.setSurfaceSize(const Size(390, 844));
    final phoneApp = await _buildApp(
      initialToken: 'test_live_access_token',
      overrideRepositoryForTest: true,
      onWebViewClear: () async => webViewCleared = true,
    );
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey<Size>(Size(390, 844)),
        child: phoneApp,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Tanvir Ahmed Chowdhury'), findsOneWidget);
    expect(
      find.text('Computer Science & Engineering (CSE)'),
      findsOneWidget,
    );
    expect(find.text('3rd Year · 2nd Semester'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Tapping Notices bell opens Notice Board
    await tester.tap(find.byTooltip('Notices'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Notice Board'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Navigate back and tap student name to open Student Profile
    await tester.tap(find.byType(BackButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Tanvir Ahmed Chowdhury'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Student Profile'), findsOneWidget);
    expect(find.textContaining('B.Sc. in Computer Science'), findsNothing);
    expect(find.textContaining('51st Batch'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(StudentAvatar),
        matching: find.byType(ClipOval),
      ),
      findsAtLeastNWidgets(1),
    );
    expect(tester.takeException(), isNull);

    // Scroll ProfileScreen to Account -> Sign Out and confirm sign out returns to LoginScreen
    final profileScrollable = find
        .descendant(
          of: find.byType(ProfileScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.drag(profileScrollable, const Offset(0, -500));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.ensureVisible(find.text('Sign Out'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Sign Out'), findsOneWidget);
    await tester.tap(find.text('Sign Out'));
    await tester.pumpAndSettle();
    expect(webViewCleared, isTrue);
    expect(find.text('Sign in with IUMS'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Wide tablet viewport (isWideTablet == true)
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    final tabletApp = await _buildApp(
      initialToken: 'test_live_access_token',
      overrideRepositoryForTest: true,
    );
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey<Size>(Size(1024, 768)),
        child: tabletApp,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Tanvir Ahmed Chowdhury'), findsOneWidget);
    expect(
      find.text('Computer Science & Engineering (CSE)'),
      findsOneWidget,
    );
    expect(find.text('3rd Year · 2nd Semester'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'HomeScreen has zero overflow at 320x640 and auto-locks CGPA when backgrounded',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final app = await _buildApp(
      initialToken: 'test_live_access_token',
      overrideRepositoryForTest: true,
      biometricAvailable: true,
      biometricSucceeds: true,
    );
    await tester.pumpWidget(app);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);

    // Unlock CGPA via fingerprint
    await tester.tap(find.text('CGPA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.text('Use Fingerprint'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('3.74'), findsOneWidget);

    // App going to background auto-locks CGPA
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('• • • •'), findsOneWidget);
    expect(find.text('3.74'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'PIN persists across full cold restart even when FlutterSecureStorage fails on low-end phones',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    SharedPreferences.setMockInitialValues(const <String, Object>{});
    final sp = await SharedPreferences.getInstance();
    final prefs = AppPreferences(sp);
    final rawCatalog = File('assets/data/aust_routines.json').readAsStringSync();
    final catalog = RoutineCatalog.fromJsonString(rawCatalog);

    ProviderScope buildRestartableApp() {
      return ProviderScope(
        overrides: [
          appPreferencesProvider.overrideWithValue(prefs),
          skipSplashProvider.overrideWithValue(true),
          routineCatalogProvider.overrideWith((_) async => catalog),
          cgpaPinStoreProvider.overrideWithValue(
            CgpaPinStore(
              storage: const _FailingWidgetSecureStorage(),
              prefs: sp,
            ),
          ),
          biometricAuthServiceProvider.overrideWithValue(
            BiometricAuthService(
              overrideBiometricAvailable: false,
              overrideAuthResult: false,
            ),
          ),
          webViewSessionCleanerProvider.overrideWithValue(() async {}),
          initialAccessTokenProvider.overrideWithValue('test_live_token'),
          iumsRepositoryProvider.overrideWithValue(const DemoIumsRepository()),
        ],
        child: const IumsApp(),
      );
    }

    // Launch 1: set PIN 1234
    await tester.pumpWidget(
      KeyedSubtree(key: const ValueKey<int>(1), child: buildRestartableApp()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('CGPA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Set 4-Digit CGPA PIN'), findsOneWidget);
    await _tapPinDigits(tester, '1234');
    await _tapPinDigits(tester, '1234');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('3.74'), findsOneWidget);

    // Simulate process kill / swipe-close
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    // Launch 2: brand-new ProviderScope & CgpaPinStore reusing persisted prefs
    await tester.pumpWidget(
      KeyedSubtree(key: const ValueKey<int>(2), child: buildRestartableApp()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('• • • •'), findsOneWidget);
    await tester.tap(find.text('CGPA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Unlock CGPA & Results'), findsOneWidget);
    expect(find.text('Set 4-Digit CGPA PIN'), findsNothing);

    await _tapPinDigits(tester, '1234');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('3.74'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Slow profile load on Results unlock still saves PIN under real student ID',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    SharedPreferences.setMockInitialValues(const <String, Object>{});
    final sp = await SharedPreferences.getInstance();
    final prefs = AppPreferences(sp);
    final rawCatalog = File('assets/data/aust_routines.json').readAsStringSync();
    final catalog = RoutineCatalog.fromJsonString(rawCatalog);

    const delayedRepo = _DelayedProfileDemoRepository(
      Duration(milliseconds: 250),
    );
    final pinStore = CgpaPinStore(
      storage: const _FailingWidgetSecureStorage(),
      prefs: sp,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPreferencesProvider.overrideWithValue(prefs),
          skipSplashProvider.overrideWithValue(true),
          routineCatalogProvider.overrideWith((_) async => catalog),
          cgpaPinStoreProvider.overrideWithValue(pinStore),
          biometricAuthServiceProvider.overrideWithValue(
            BiometricAuthService(
              overrideBiometricAvailable: false,
              overrideAuthResult: false,
            ),
          ),
          webViewSessionCleanerProvider.overrideWithValue(() async {}),
          initialAccessTokenProvider.overrideWithValue('test_live_token'),
          iumsRepositoryProvider.overrideWithValue(delayedRepo),
        ],
        child: const IumsApp(),
      ),
    );
    await tester.pump();

    // Go straight to Results before profileProvider completes
    await tester.tap(find.text('Results'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Tap Unlock Results while profile is still loading
    await tester.tap(find.text('Unlock Results'));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Set 4-Digit CGPA PIN'), findsOneWidget);
    await _tapPinDigits(tester, '2580');
    await _tapPinDigits(tester, '2580');
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Cumulative GPA'), findsOneWidget);

    // Stored under real student ID (20230104088), NOT default
    expect(sp.getString('cgpa_pin_v1_20230104088'), isNotNull);
    expect(sp.getString('cgpa_pin_v1_default'), isNull);

    // Re-lock and verify Home prompts unlock (not setup)
    await tester.tap(find.byTooltip('Lock Results'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Home'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    await tester.tap(find.text('CGPA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Unlock CGPA & Results'), findsOneWidget);
    expect(find.text('Set 4-Digit CGPA PIN'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Shows persistence error and stays locked when both storage layers fail during PIN setup',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final app = await _buildApp(
      initialToken: 'test_live_access_token',
      overrideRepositoryForTest: true,
      pinStore: CgpaPinStore(
        storage: const _FailingWidgetSecureStorage(),
        prefsLoader: () async => throw Exception('disk full'),
      ),
      biometricAvailable: false,
    );
    await tester.pumpWidget(app);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('CGPA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Set 4-Digit CGPA PIN'), findsOneWidget);

    await _tapPinDigits(tester, '1234');
    await _tapPinDigits(tester, '1234');
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.text('Could not save CGPA PIN to device storage. Please try again.'),
      findsOneWidget,
    );
    expect(find.text('Set 4-Digit CGPA PIN'), findsOneWidget);
    expect(find.text('3.74'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

class _FailingWidgetSecureStorage extends FlutterSecureStorage {
  const _FailingWidgetSecureStorage();

  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    throw PlatformException(
      code: 'keystore_error',
      message: 'EncryptedSharedPreferences initialization failed',
    );
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    throw PlatformException(
      code: 'keystore_error',
      message: 'KeyStoreException',
    );
  }

  @override
  Future<void> delete({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    throw PlatformException(
      code: 'keystore_error',
      message: 'KeyStoreException',
    );
  }
}

class _DelayedProfileDemoRepository extends DemoIumsRepository {
  const _DelayedProfileDemoRepository(this.delay);

  final Duration delay;

  @override
  Future<StudentProfile> fetchProfile() async {
    await Future<void>.delayed(delay);
    return super.fetchProfile();
  }
}
