import 'schedule_fixtures.dart';
import 'dart:async';
import 'dart:io';

import 'package:aust_iums/app/app.dart';
import 'package:aust_iums/app/app_shell.dart';
import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/app/router.dart';
import 'package:aust_iums/core/notifications/exam_notification_service.dart';
import 'package:aust_iums/core/security/biometric_auth_service.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/core/storage/cgpa_pin_store.dart';
import 'package:aust_iums/core/update/app_update_models.dart';
import 'package:aust_iums/core/update/app_update_platform.dart';
import 'package:aust_iums/core/update/app_update_service.dart';
import 'package:aust_iums/design/components/state_views.dart';
import 'package:aust_iums/design/components/student_avatar.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/design/tokens/app_tokens.dart';
import 'package:aust_iums/features/exams/presentation/exams_screen.dart';
import 'package:aust_iums/features/more/presentation/more_screen.dart';
import 'package:aust_iums/features/profile/presentation/profile_screen.dart';
import 'package:aust_iums/features/results/presentation/results_screen.dart';
import 'package:aust_iums/features/shared/data/demo_iums_repository.dart';
import 'package:aust_iums/features/shared/data/routine_catalog_service.dart';
import 'package:aust_iums/features/shared/domain/models/result_models.dart';
import 'package:aust_iums/features/shared/domain/models/student_profile.dart';
import 'package:aust_iums/features/splash/presentation/amraust_intro_animation.dart';
import 'package:aust_iums/features/splash/presentation/splash_screen.dart';
import 'package:dio/dio.dart';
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
      holidaysProvider.overrideWith((_) async => testHolidays),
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

void _openResults(WidgetTester tester) {
  final container = ProviderScope.containerOf(tester.element(find.byType(IumsApp)));
  unawaited(container.read(routerProvider).push<void>('/results'));
}

Future<void> _openProfileForCgpa(WidgetTester tester) async {
  if (find.byType(ProfileScreen).evaluate().isNotEmpty) return;
  await tester.tap(find.byTooltip('Your profile'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

void main() {
  testWidgets('Quiz opens in the footer and keeps tab navigation available', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(await _buildApp(
      initialToken: 'test_live_access_token',
      overrideRepositoryForTest: true,
    ));
    await tester.pumpAndSettle();

    final shellScaffold = find.descendant(
      of: find.byType(AppShell),
      matching: find.byWidgetPredicate(
        (widget) => widget is Scaffold && widget.bottomNavigationBar != null,
      ),
    );
    Finder footer() => find.byWidget(
      tester.widget<Scaffold>(shellScaffold).bottomNavigationBar!,
    );
    Finder footerTab(String label) =>
        find.descendant(of: footer(), matching: find.text(label));

    expect(footerTab('Results'), findsNothing);
    await tester.tap(footerTab('Quiz'));
    await tester.pumpAndSettle();
    final examsScreen = find.byType(ExamsScreen);
    expect(tester.widget<ExamsScreen>(examsScreen).isTab, isTrue);
    expect(find.byTooltip('Back'), findsNothing);
    await tester.tap(footerTab('Home'));
    await tester.pumpAndSettle();
    expect(examsScreen, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'SplashScreen displays animated Amraust wordmark for 2 seconds before LoginScreen',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final app = await _buildApp(skipSplash: false);
    await tester.pumpWidget(app);

    expect(find.byType(AmraustIntroAnimation), findsOneWidget);
    expect(find.text('Made by students, for AUST students'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    // Wait for the first advancing animation frame.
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
            SplashScreen.introDuration.inMilliseconds - elapsedMs - 400,
      ),
    );
    expect(find.text('Sign in with your IUMS ID'), findsNothing);

    await tester.pump(const Duration(milliseconds: 405));
    await tester.pumpAndSettle();

    expect(find.text('Sign in with your IUMS ID'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Sign in via web portal'), findsNothing);
    expect(find.textContaining('Demo'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Biometric-capable phone sets PIN first, then offers Fingerprint, and later shows fingerprint icon beside PIN boxes',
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

    // Results can still show inline PIN setup when opened directly.
    _openResults(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Choose a 4-digit PIN'), findsOneWidget);
    expect(find.text('CGPA'), findsNothing);
    expect(
      find.byKey(const Key('cgpa_fingerprint_unlock_button')),
      findsNothing,
    );
    expect(find.text('Unlock faster with your fingerprint'), findsNothing);

    await _tapPinDigits(tester, '1234');
    expect(find.text('Type your PIN again'), findsOneWidget);
    expect(
      find.byKey(const Key('cgpa_fingerprint_unlock_button')),
      findsNothing,
    );
    await _tapPinDigits(tester, '1234');
    await tester.pump(const Duration(milliseconds: 350));

    // After PIN is set, offers fingerprint for faster unlock
    expect(find.text('Unlock faster with your fingerprint'), findsOneWidget);
    expect(find.text('Turn on fingerprint'), findsOneWidget);
    expect(find.text('Not now'), findsOneWidget);

    await tester.tap(find.text('Turn on fingerprint'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Results is now unlocked and shows CGPA.
    expect(find.text('CGPA'), findsOneWidget);
    expect(find.text('3.74'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await _openProfileForCgpa(tester);
    expect(find.text('3.74'), findsAtLeastNWidgets(1));
    await tester.ensureVisible(find.text('View results'));
    await tester.tap(find.text('View results'));
    await tester.pumpAndSettle();
    expect(find.byType(ResultsScreen), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    // Re-lock and reopen -> shows 4-digit PIN sheet WITH fingerprint key left of 0
    await tester.ensureVisible(find.byTooltip('Hide CGPA'));
    await tester.tap(find.byTooltip('Hide CGPA'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('3.74'), findsNothing);
    expect(find.text('View results'), findsNothing);

    await _openProfileForCgpa(tester);
    await tester.ensureVisible(find.text('CGPA'));
    await tester.tap(find.text('CGPA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Enter your PIN to see your results'), findsOneWidget);
    final fpFinder = find.byKey(const Key('cgpa_fingerprint_unlock_button'));
    expect(fpFinder, findsOneWidget);

    final zeroCenter = tester.getCenter(find.text('0'));
    final fpCenter = tester.getCenter(fpFinder);
    expect(fpCenter.dx, lessThan(zeroCenter.dx));
    expect((fpCenter.dy - zeroCenter.dy).abs(), lessThan(4.0));

    await tester.tap(fpFinder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('3.74'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Non-biometric phone uses 4-digit PIN lock, shows Aust CSE 55 in About, clean Feedback form, and deep Routine cards',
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

    // Home points new users to their profile, where the PIN guard remains.
    expect(find.byKey(const Key('home_profile_hint_dot')), findsOneWidget);
    expect(find.text('CGPA'), findsNothing);
    await _openProfileForCgpa(tester);
    expect(find.byKey(const Key('profile_cgpa_hidden_dots')), findsOneWidget);
    expect(find.text('Unlock CGPA'), findsOneWidget);
    expect(find.text('3.74'), findsNothing);

    // 1st time tap opens 4-digit PIN setup with zero fingerprint UI
    await _openProfileForCgpa(tester);
    await tester.ensureVisible(find.text('CGPA'));
    await tester.tap(find.text('CGPA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Choose a 4-digit PIN'), findsOneWidget);
    expect(
      find.byKey(const Key('cgpa_fingerprint_unlock_button')),
      findsNothing,
    );
    expect(find.textContaining('fingerprint'), findsNothing);
    await _tapPinDigits(tester, '1234');
    expect(find.text('Type your PIN again'), findsOneWidget);
    expect(
      find.byKey(const Key('cgpa_fingerprint_unlock_button')),
      findsNothing,
    );
    await _tapPinDigits(tester, '1234');
    await tester.pump(const Duration(milliseconds: 300));
    // Directly unlocked without fingerprint offer
    expect(find.text('Unlock faster with your fingerprint'), findsNothing);
    expect(
      find.byKey(const Key('cgpa_fingerprint_unlock_button')),
      findsNothing,
    );
    expect(find.text('3.74'), findsOneWidget);

    // Re-lock & test wrong PIN -> right PIN with zero fingerprint icon
    await tester.ensureVisible(find.byTooltip('Hide CGPA'));
    await tester.tap(find.byTooltip('Hide CGPA'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('3.74'), findsNothing);

    await _openProfileForCgpa(tester);
    await tester.ensureVisible(find.text('CGPA'));
    await tester.tap(find.text('CGPA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Enter your PIN to see your results'), findsOneWidget);
    expect(
      find.byKey(const Key('cgpa_fingerprint_unlock_button')),
      findsNothing,
    );
    expect(find.textContaining('fingerprint'), findsNothing);
    await _tapPinDigits(tester, '0000');
    expect(find.textContaining('Incorrect 4-digit PIN'), findsOneWidget);
    await _tapPinDigits(tester, '1234');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('3.74'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    // Switch to Routine tab -> Amraust Day/Week views without Scheduled spam
    await tester.tap(find.text('Routine').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Day'), findsOneWidget);
    expect(find.text('Week'), findsOneWidget);
    expect(find.text('Scheduled'), findsNothing);

    // Switch to More -> About App shows Developed by Aust CSE 55 & Feedback has no intro card
    await tester.tap(find.text('More'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final moreScrollable = find
        .descendant(
          of: find.byType(MoreScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('About amraust'),
      200,
      scrollable: moreScrollable,
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Sign Out'), findsNothing);

    await tester.tap(find.text('About amraust'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Made by Terminal 55.'), findsOneWidget);
    expect(find.text('Non-profit software'), findsOneWidget);
    expect(find.textContaining('Not an official AUST app'), findsNothing);
    await tester.tap(find.byTooltip('Back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Send feedback'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Share your thoughts'), findsNothing);
    expect(find.textContaining('no Gmail or email login'), findsNothing);
    expect(find.text('Your name'), findsOneWidget);
    expect(find.text('20230104088@aust.edu'), findsNothing);
    expect(find.text('Message'), findsOneWidget);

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
      'Tablet layout (1024x768) uses 96dp side rail, clean More tab, and official 2027 Holidays screen',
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

    // Tablet uses 96dp left Amraust side rail instead of phone bottom bar or wide NavigationRail
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(NavigationBar), findsNothing);
    final semanticsHandle = tester.ensureSemantics();
    try {
      await tester.pump();
      expect(find.bySemanticsLabel('amraust icon'), findsOneWidget);
    } finally {
      semanticsHandle.dispose();
    }
    expect(tester.getCenter(find.text('More')).dx, lessThan(AmraustSizes.tabletRail));

    // Navigate to More tab via side rail
    await tester.tap(find.text('More'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));

    // Clean More screen: no verbose subtitles, Holidays row present
    expect(find.text('Holidays'), findsOneWidget);
    expect(find.text('All department routines'), findsOneWidget);
    expect(find.textContaining('Browse BBA'), findsNothing);

    // Open Holidays -> official 2027 holiday list renders cleanly on tablet
    await tester.tap(find.text('Holidays'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.text('Holidays 2027'), findsOneWidget);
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
    final clearWebView = Completer<void>();
    await tester.binding.setSurfaceSize(const Size(390, 844));
    final phoneApp = await _buildApp(
      initialToken: 'test_live_access_token',
      overrideRepositoryForTest: true,
      onWebViewClear: () async {
        await clearWebView.future;
        webViewCleared = true;
      },
    );
    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey<Size>(Size(390, 844)),
        child: phoneApp,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Hi, Saber'), findsOneWidget);
    expect(find.byTooltip('Notifications'), findsOneWidget);
    expect(find.byTooltip('Your profile'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Tapping Notifications bell opens Notifications hub
    await tester.tap(find.byTooltip('Notifications'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('AUST notices'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Navigate back and tap profile avatar to open Student Profile
    await tester.tap(find.byTooltip('Back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byTooltip('Your profile'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Profile'), findsOneWidget);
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
    await tester.ensureVisible(find.text('Sign out'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Sign out'), findsOneWidget);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(webViewCleared, isFalse);
    expect(find.text('Sign in with your IUMS ID'), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(IumsApp)),
    );
    expect(container.read(routerProvider).canPop(), isFalse);
    expect(container.read(iumsApiClientProvider).hasToken, isFalse);
    expect(container.read(appPreferencesProvider)?.isSignedIn, isFalse);
    clearWebView.complete();
    await tester.pumpAndSettle();
    expect(webViewCleared, isTrue);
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

    expect(find.text('Hi, Saber'), findsOneWidget);
    expect(find.byTooltip('Notifications'), findsOneWidget);
    expect(find.byTooltip('Your profile'), findsOneWidget);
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

    // First-time setup: PIN first, then enable fingerprint
    await _openProfileForCgpa(tester);
    await tester.ensureVisible(find.text('CGPA'));
    await tester.tap(find.text('CGPA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await _tapPinDigits(tester, '1234');
    await _tapPinDigits(tester, '1234');
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Unlock faster with your fingerprint'), findsOneWidget);
    await tester.tap(find.text('Turn on fingerprint'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('3.74'), findsOneWidget);

    // App going to background auto-locks CGPA
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await _openProfileForCgpa(tester);
    expect(find.byKey(const Key('profile_cgpa_hidden_dots')), findsOneWidget);
    expect(find.text('Unlock CGPA'), findsOneWidget);
    expect(find.text('3.74'), findsNothing);

    // Unlock sheet renders 4-digit PIN dots + fingerprint key with zero overflow
    await _openProfileForCgpa(tester);
    await tester.ensureVisible(find.text('CGPA'));
    await tester.tap(find.text('CGPA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Enter your PIN to see your results'), findsOneWidget);
    expect(
      find.byKey(const Key('cgpa_fingerprint_unlock_button')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(
      find.byKey(const Key('cgpa_fingerprint_unlock_button')),
    );
    await tester.tap(find.byKey(const Key('cgpa_fingerprint_unlock_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('3.74'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Restored CGPA PIN offers fingerprint only after successful verification',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const studentId = '20230104088';
    final store = CgpaPinStore(
      useMemoryFallbackForTest: true,
      onlineRequest: (id, operation, fields) async {
        expect(id, studentId);
        final status = switch (operation) {
          'status' => 200,
          'verify' => fields['pin'] == '1234' ? 200 : 422,
          _ => throw StateError('Unexpected CGPA PIN operation: $operation'),
        };
        return (status: status, data: {'exists': true, 'revision': 'restored'});
      },
    );
    await tester.pumpWidget(await _buildApp(
      initialToken: 'test_live_access_token',
      overrideRepositoryForTest: true,
      biometricAvailable: true,
      pinStore: store,
    ));
    await tester.pumpAndSettle();

    await _openProfileForCgpa(tester);
    await tester.ensureVisible(find.text('CGPA'));
    await tester.tap(find.text('CGPA'));
    await tester.pumpAndSettle();

    final fingerprintKey =
        find.byKey(const Key('cgpa_fingerprint_unlock_button'));
    final enableFingerprint = find.text('Turn on fingerprint');
    expect(find.text('Enter your PIN to see your results'), findsOneWidget);
    expect(fingerprintKey, findsNothing);
    expect(enableFingerprint, findsNothing);

    await _tapPinDigits(tester, '4321');
    expect(find.text('Incorrect 4-digit PIN. Try again.'), findsOneWidget);
    expect(enableFingerprint, findsNothing);
    expect(find.text('3.74'), findsNothing);

    await _tapPinDigits(tester, '1234');
    expect(enableFingerprint, findsOneWidget);
    expect(await store.isBiometricEnabled(studentId), isFalse);
    expect(find.text('3.74'), findsNothing);
    await tester.tap(enableFingerprint);
    await tester.pumpAndSettle();
    expect(await store.isBiometricEnabled(studentId), isTrue);
    expect(find.text('3.74'), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('Hide CGPA'));
    await tester.tap(find.byTooltip('Hide CGPA'));
    await tester.pumpAndSettle();
    await _openProfileForCgpa(tester);
    await tester.ensureVisible(find.text('CGPA'));
    await tester.tap(find.text('CGPA'));
    await tester.pumpAndSettle();
    expect(fingerprintKey, findsOneWidget);
    await tester.tap(fingerprintKey);
    await tester.pumpAndSettle();
    expect(find.text('3.74'), findsOneWidget);

    await store.setBiometricEnabled(studentId, false);
    await tester.tap(find.byTooltip('Hide CGPA'));
    await tester.pumpAndSettle();
    _openResults(tester);
    await tester.pumpAndSettle();
    expect(fingerprintKey, findsNothing);
    await _tapPinDigits(tester, '1234');
    await tester.pumpAndSettle();
    expect(enableFingerprint, findsNothing);
    expect(find.byTooltip('Lock Results'), findsOneWidget);
  });

  testWidgets(
      'Biometric phone user declining fingerprint with Not Now unlocks and keeps unlock PIN-only',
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

    await _openProfileForCgpa(tester);
    await tester.ensureVisible(find.text('CGPA'));
    await tester.tap(find.text('CGPA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Choose a 4-digit PIN'), findsOneWidget);
    await _tapPinDigits(tester, '1234');
    await _tapPinDigits(tester, '1234');
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Unlock faster with your fingerprint'), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('3.74'), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('Hide CGPA'));
    await tester.tap(find.byTooltip('Hide CGPA'));
    await tester.pump(const Duration(milliseconds: 200));
    await _openProfileForCgpa(tester);
    await tester.ensureVisible(find.text('CGPA'));
    await tester.tap(find.text('CGPA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Enter your PIN to see your results'), findsOneWidget);
    expect(
      find.byKey(const Key('cgpa_fingerprint_unlock_button')),
      findsNothing,
    );
    await _tapPinDigits(tester, '1234');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('3.74'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Biometric phone user failing fingerprint during post-PIN setup can continue with Not Now',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final app = await _buildApp(
      initialToken: 'test_live_access_token',
      overrideRepositoryForTest: true,
      biometricAvailable: true,
      biometricSucceeds: false,
    );
    await tester.pumpWidget(app);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await _openProfileForCgpa(tester);
    await tester.ensureVisible(find.text('CGPA'));
    await tester.tap(find.text('CGPA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await _tapPinDigits(tester, '4321');
    await _tapPinDigits(tester, '4321');
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Unlock faster with your fingerprint'), findsOneWidget);
    await tester.tap(find.text('Turn on fingerprint'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      find.textContaining('Fingerprint verification did not complete'),
      findsOneWidget,
    );

    await tester.tap(find.text('Not now'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('3.74'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Cold restart preserves PIN and fingerprint button beside password box even when FlutterSecureStorage fails',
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
              overrideBiometricAvailable: true,
              overrideAuthResult: true,
            ),
          ),
          webViewSessionCleanerProvider.overrideWithValue(() async {}),
          initialAccessTokenProvider.overrideWithValue('test_live_token'),
          iumsRepositoryProvider.overrideWithValue(const DemoIumsRepository()),
        ],
        child: const IumsApp(),
      );
    }

    // Launch 1: set PIN 1234 and enable fingerprint
    await tester.pumpWidget(
      KeyedSubtree(key: const ValueKey<int>(1), child: buildRestartableApp()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await _openProfileForCgpa(tester);
    await tester.ensureVisible(find.text('CGPA'));
    await tester.tap(find.text('CGPA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await _tapPinDigits(tester, '1234');
    await _tapPinDigits(tester, '1234');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.text('Turn on fingerprint'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('3.74'), findsOneWidget);

    // Simulate process kill / swipe-close
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    // Launch 2: fresh ProviderScope & CgpaPinStore reusing persisted prefs
    await tester.pumpWidget(
      KeyedSubtree(key: const ValueKey<int>(2), child: buildRestartableApp()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await _openProfileForCgpa(tester);
    expect(find.byKey(const Key('profile_cgpa_hidden_dots')), findsOneWidget);
    expect(find.text('Unlock CGPA'), findsOneWidget);
    await _openProfileForCgpa(tester);
    await tester.ensureVisible(find.text('CGPA'));
    await tester.tap(find.text('CGPA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Enter your PIN to see your results'), findsOneWidget);
    expect(
      find.byKey(const Key('cgpa_fingerprint_unlock_button')),
      findsOneWidget,
    );

    // Unlock via fingerprint button
    await tester.tap(find.byKey(const Key('cgpa_fingerprint_unlock_button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('3.74'), findsOneWidget);

    // Re-lock and also unlock via 4-digit PIN
    await tester.ensureVisible(find.byTooltip('Hide CGPA'));
    await tester.tap(find.byTooltip('Hide CGPA'));
    await tester.pump(const Duration(milliseconds: 200));
    await _openProfileForCgpa(tester);
    await tester.ensureVisible(find.text('CGPA'));
    await tester.tap(find.text('CGPA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Enter your PIN to see your results'), findsOneWidget);
    await _tapPinDigits(tester, '1234');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('3.74'), findsOneWidget);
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

    await _openProfileForCgpa(tester);
    await tester.ensureVisible(find.text('CGPA'));
    await tester.tap(find.text('CGPA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Choose a 4-digit PIN'), findsOneWidget);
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

    await _openProfileForCgpa(tester);
    expect(find.byKey(const Key('profile_cgpa_hidden_dots')), findsOneWidget);
    expect(find.text('Unlock CGPA'), findsOneWidget);
    await _openProfileForCgpa(tester);
    await tester.ensureVisible(find.text('CGPA'));
    await tester.tap(find.text('CGPA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Enter your PIN to see your results'), findsOneWidget);
    expect(find.text('Choose a 4-digit PIN'), findsNothing);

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
    _openResults(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Inline PIN flow waits for delayed profile before showing setup
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Choose a 4-digit PIN'), findsOneWidget);
    await _tapPinDigits(tester, '2580');
    await _tapPinDigits(tester, '2580');
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('CGPA'), findsOneWidget);

    // Stored under real student ID (20230104088), NOT default
    expect(sp.getString('cgpa_pin_v1_20230104088'), isNotNull);
    expect(sp.getString('cgpa_pin_v1_default'), isNull);

    // Re-lock and verify Home prompts unlock (not setup)
    await tester.tap(find.byTooltip('Lock Results'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byTooltip('Back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    await _openProfileForCgpa(tester);
    await tester.ensureVisible(find.text('CGPA'));
    await tester.tap(find.text('CGPA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Enter your PIN to see your results'), findsOneWidget);
    expect(find.text('Choose a 4-digit PIN'), findsNothing);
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

    await _openProfileForCgpa(tester);
    await tester.ensureVisible(find.text('CGPA'));
    await tester.tap(find.text('CGPA'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Choose a 4-digit PIN'), findsOneWidget);

    await _tapPinDigits(tester, '1234');
    await _tapPinDigits(tester, '1234');
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.text('Could not save CGPA PIN to device storage. Please try again.'),
      findsOneWidget,
    );
    expect(find.text('Choose a 4-digit PIN'), findsOneWidget);
    expect(find.text('3.74'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Startup update check opens AppUpdateSheet and tapping Update Now downloads and launches installer',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final updateService = _FakeAppUpdateService(
      checkResult: AppUpdateCheckResult.updateAvailable(
        update: _sampleUpdateInfo(),
        currentVersion: const AppVersion(major: 1, minor: 0, patch: 0, buildNumber: 1),
      ),
    );
    final app = await _buildAppWithUpdateService(updateService);
    await tester.pumpWidget(app);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Version 1.1.0 is ready'), findsOneWidget);
    expect(find.text('NEW VERSION'), findsNothing);
    expect(find.text('You have 1.0.0 · 21.7 MB'), findsOneWidget);
    expect(find.textContaining('arm64-v8a'), findsNothing);
    expect(find.text('Make your 2027 fantastic with amraust'), findsOneWidget);
    expect(find.text('Fixed CGPA lock persistence.'), findsNothing);

    await tester.tap(find.text('Update now'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(updateService.downloadCalls, 1);
    expect(updateService.installedPaths, ['/cache/apk_updates/aust_iums_v1.1.0_arm64-v8a.apk']);
    expect(find.text('Ready to install'), findsOneWidget);
    expect(find.text('Install again'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Android 8+ missing install permission shows Allow & Continue and auto-resumes on lifecycle resume',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final updateService = _FakeAppUpdateService(
      canInstall: false,
      checkResult: AppUpdateCheckResult.updateAvailable(
        update: _sampleUpdateInfo(),
        currentVersion: const AppVersion(major: 1, minor: 0, patch: 0, buildNumber: 1),
      ),
    );
    final app = await _buildAppWithUpdateService(updateService);
    await tester.pumpWidget(app);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text('Update now'));
    await tester.pump();
    expect(find.text('Allow app updates'), findsOneWidget);
    expect(find.text('Allow & continue'), findsOneWidget);

    await tester.tap(find.text('Allow & continue'));
    await tester.pump();
    expect(updateService.settingsOpenedCount, 1);

    // Simulate user enabling permission and returning to the app
    updateService.canInstall = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(updateService.downloadCalls, 1);
    expect(find.text('Ready to install'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'signatureMismatch displays reinstall guidance cleanly at 320x640 without Retry button',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final updateService = _FakeAppUpdateService(
      checkResult: AppUpdateCheckResult.updateAvailable(
        update: _sampleUpdateInfo(),
        currentVersion: const AppVersion(major: 1, minor: 0, patch: 0, buildNumber: 1),
      ),
      installResult: const ApkInstallResult(
        status: ApkInstallStatus.signatureMismatch,
        message: 'This update was signed with a different certificate. Uninstall the current app first to install this release.',
      ),
    );
    final app = await _buildAppWithUpdateService(updateService);
    await tester.pumpWidget(app);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.ensureVisible(find.text('Update now'));
    await tester.pump();
    await tester.tap(find.text('Update now'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Reinstall required'), findsOneWidget);
    expect(find.textContaining('different certificate'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'More -> Check for Updates shows latest version SnackBar when up to date and opens sheet when update exists',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final updateService = _FakeAppUpdateService(
      checkResult: const AppUpdateCheckResult.upToDate(
        currentVersion: AppVersion(major: 1, minor: 0, patch: 0, buildNumber: 1),
      ),
    );
    final app = await _buildAppWithUpdateService(updateService);
    await tester.pumpWidget(app);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('More'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final moreScrollable = find
        .descendant(
          of: find.byType(MoreScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Check for updates'),
      200,
      scrollable: moreScrollable,
    );
    await tester.pump(const Duration(milliseconds: 100));

    // Up to date case: no red update dot on More tab
    expect(find.byKey(const Key('more_tab_update_dot')), findsNothing);
    await tester.tap(find.text('Check for updates'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text("You're on the latest version (v1.0.0)."), findsOneWidget);
    expect(find.text('Up to date (v1.0.0)'), findsOneWidget);
    expect(find.byKey(const Key('more_tab_update_dot')), findsNothing);

    // Update available case: red dot appears on More tab icon
    updateService.checkResult = AppUpdateCheckResult.updateAvailable(
      update: _sampleUpdateInfo(),
      currentVersion: const AppVersion(major: 1, minor: 0, patch: 0, buildNumber: 1),
    );
    await tester.tap(find.text('Check for updates'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Version 1.1.0 is ready'), findsOneWidget);
    final moreBadge = tester.widget<Badge>(
      find.byKey(const Key('more_tab_update_dot')),
    );
    expect(moreBadge.backgroundColor, AmraustPalette.highlightLight);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'More -> Check for Updates stops loading and shows error feedback when check throws',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final updateService = _FakeAppUpdateService(
      checkResult: const AppUpdateCheckResult.upToDate(
        currentVersion: AppVersion(major: 1, minor: 0, patch: 0, buildNumber: 1),
      ),
    );
    final app = await _buildAppWithUpdateService(updateService);
    await tester.pumpWidget(app);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('More'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final moreScrollable = find
        .descendant(
          of: find.byType(MoreScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Check for updates'),
      200,
      scrollable: moreScrollable,
    );
    await tester.pump(const Duration(milliseconds: 100));

    updateService.checkError = StateError('boom');
    await tester.tap(find.text('Check for updates'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Could not check for updates'), findsOneWidget);
    expect(
      find.text('Could not check for updates. Please try again.'),
      findsOneWidget,
    );

    // Tile remains tappable and recovers cleanly on the next check.
    updateService.checkError = null;
    await tester.tap(find.text('Check for updates'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Up to date (v1.0.0)'), findsOneWidget);
    expect(find.text("You're on the latest version (v1.0.0)."), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'HomeScreen shows tappable Update Available banner even when startup prompt is snoozed',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final updateService = _FakeAppUpdateService(
      checkResult: AppUpdateCheckResult.updateAvailable(
        update: _sampleUpdateInfo(),
        currentVersion: const AppVersion(major: 1, minor: 0, patch: 0, buildNumber: 1),
        isSnoozed: true,
      ),
    );
    final app = await _buildAppWithUpdateService(updateService);
    await tester.pumpWidget(app);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Startup prompt stayed closed because it was snoozed, but Home banner & yellow More dot are visible
    expect(find.text('Update now'), findsNothing);
    expect(find.text('Update Available (v1.1.0)'), findsOneWidget);
    final moreBadge = tester.widget<Badge>(
      find.byKey(const Key('more_tab_update_dot')),
    );
    expect(moreBadge.backgroundColor, AmraustPalette.highlightLight);

    await tester.tap(find.text('Update Available (v1.1.0)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Version 1.1.0 is ready'), findsOneWidget);
    expect(find.text('Update now'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'AppUpdateSheet highlights the amraust rename notice and hides release update log',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const richUpdate = AppUpdateInfo(
      tagName: 'v2.1.0',
      version: AppVersion(major: 2, minor: 1, patch: 0),
      currentVersion: AppVersion(major: 2, minor: 0, patch: 0, buildNumber: 5),
      title: 'AUST IUMS v2.1.0',
      releaseNotes: '''
### What's New
- **Cleaner Settings:** Moved Auto-Sync and Notifications into Settings.
- **Instant Routine Fallback:** Always shows your class routine even when offline or unsynced.

### SHA-256 Checksums
```
a9df0c3b5860ff8793051e98b9e991267f1bbadaead3eded95ebb80f89c3c9c6  app-arm64-v8a-release.apk
```
''',
      releasePageUrl: AppUpdateService.defaultReleasePageUrl,
      asset: ReleaseAsset(
        name: 'app-arm64-v8a-release.apk',
        downloadUrl:
            'https://github.com/SharifulMihan/AUST_IUMS_APK/releases/download/v2.1.0/app-arm64-v8a-release.apk',
        sizeBytes: 22744211,
        matchedAbi: 'arm64-v8a',
      ),
    );
    final updateService = _FakeAppUpdateService(
      checkResult: const AppUpdateCheckResult.updateAvailable(
        update: richUpdate,
        currentVersion: AppVersion(major: 2, minor: 0, patch: 0, buildNumber: 5),
      ),
    );
    final app = await _buildAppWithUpdateService(updateService);
    await tester.pumpWidget(app);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('You have 2.0.0 · 21.7 MB'), findsOneWidget);
    expect(find.text('Make your 2027 fantastic with amraust'), findsOneWidget);
    expect(find.text('Instant Routine Fallback'), findsNothing);
    expect(find.textContaining('Cleaner Settings'), findsNothing);
    expect(find.textContaining('SHA-256'), findsNothing);
    expect(find.textContaining('a9df0c3b5860'), findsNothing);
    expect(find.textContaining('###'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'AppShell checks for updates on foreground resume and displays More red dot and popup',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final updateService = _FakeAppUpdateService(
      checkResult: const AppUpdateCheckResult.upToDate(
        currentVersion: AppVersion(major: 1, minor: 0, patch: 0, buildNumber: 1),
      ),
    );
    final app = await _buildAppWithUpdateService(updateService);
    await tester.pumpWidget(app);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(updateService.bypassFlags.first, isTrue);
    expect(find.byKey(const Key('more_tab_update_dot')), findsNothing);

    updateService.checkResult = AppUpdateCheckResult.updateAvailable(
      update: _sampleUpdateInfo(),
      currentVersion: const AppVersion(major: 1, minor: 0, patch: 0, buildNumber: 1),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(updateService.checkCalls, 2);
    expect(find.byKey(const Key('more_tab_update_dot')), findsOneWidget);
    expect(find.text('Version 1.1.0 is ready'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'MoreScreen moves Auto-Sync and Notifications into Settings with clean text and styled Switch',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final app = await _buildApp(
      initialToken: 'test_live_access_token',
      overrideRepositoryForTest: true,
    );
    await tester.pumpWidget(app);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();

    expect(find.text('Security & Notifications'), findsNothing);
    expect(find.text('Stay signed in (auto-sync)'), findsNothing);
    expect(find.text('Notification Preferences'), findsNothing);

    final moreScrollable = find
        .descendant(
          of: find.byType(MoreScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Settings'),
      200,
      scrollable: moreScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(
      tester.getTopLeft(find.text('Sync')).dy,
      greaterThan(
        tester.getBottomLeft(find.textContaining('Reminders late?')).dy,
      ),
    );
    expect(find.text('Auto-sync'), findsOneWidget);
    expect(find.text('Keeps CGPA and dues up to date'), findsOneWidget);
    expect(find.text('Notify me about'), findsOneWidget);
    expect(find.text('AUST notices'), findsOneWidget);
    expect(find.text('Section quizzes'), findsOneWidget);
    expect(find.text('Payments due'), findsOneWidget);
    expect(find.text('Results and data'), findsOneWidget);

    final switchCtx = tester.element(find.byKey(const Key('settings_auto_sync_switch')));
    final switchTheme = Theme.of(switchCtx).switchTheme;
    expect(switchTheme.trackColor?.resolve(<WidgetState>{}), isNotNull);
    expect(switchTheme.thumbColor?.resolve(<WidgetState>{}), isNotNull);
    expect(switchTheme.trackOutlineColor?.resolve(<WidgetState>{}), isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'MoreScreen displays compact year/sem line directly below student ID',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    expect(
      MoreScreen.formatCompactYearSemester('2nd Year · 1st Semester'),
      '2nd Year 1st Sem',
    );

    final app = await _buildApp(
      initialToken: 'test_live_access_token',
      overrideRepositoryForTest: true,
    );
    await tester.pumpWidget(app);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();

    final idFinder = find.text('ID: 20230104088');
    final semFinder = find.text('3rd Year 2nd Sem');
    expect(idFinder, findsOneWidget);
    expect(semFinder, findsOneWidget);
    expect(find.textContaining('Semester'), findsNothing);
    expect(
      tester.getTopLeft(semFinder).dy,
      greaterThan(tester.getTopLeft(idFinder).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'ResultsScreen CGPA Calculator pre-fills last semester courses including 0.75 cr lab, live-updates, and resets at 320x640',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    SharedPreferences.setMockInitialValues(const <String, Object>{});
    FlutterSecureStorage.setMockInitialValues(const <String, String>{});
    final prefs = AppPreferences(await SharedPreferences.getInstance());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPreferencesProvider.overrideWithValue(prefs),
          cgpaUnlockedProvider.overrideWith((_) => true),
          iumsRepositoryProvider
              .overrideWithValue(const _NineCourseDemoRepository()),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const ResultsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Try grades in the calculator'), findsOneWidget);
    expect(find.text('What-If'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Try grades in the calculator'));
    await tester.pumpAndSettle();

    expect(find.text('CGPA calculator'), findsOneWidget);
    expect(find.text('Semester 2.1'), findsOneWidget);
    expect(find.text('9 courses'), findsOneWidget);
    expect(find.text('Same as 3.50'), findsOneWidget);
    expect(find.text('Semester GPA 3.50'), findsOneWidget);
    expect(find.textContaining('CSE2101'), findsOneWidget);

    // Scroll to bottom of the 9-course list to verify 0.75 cr lab renders cleanly
    final calcScrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.textContaining('0.75 credits'),
      150,
      scrollable: calcScrollable,
    );
    expect(find.textContaining('0.75 credits'), findsOneWidget);

    // Scroll back up to first course (CSE2101, 3.0 cr, A- -> A -> A+)
    await tester.drag(calcScrollable, const Offset(0, 1200));
    await tester.pumpAndSettle();

    final semantics = tester.ensureSemantics();
    try {
      await tester.pump();
      final raiseBtn = find.bySemanticsLabel('Raise grade for CSE2101');
      await tester.ensureVisible(raiseBtn);
      await tester.pumpAndSettle();
      await tester.tap(raiseBtn);
      await tester.pumpAndSettle();
      await tester.tap(raiseBtn);
      await tester.pumpAndSettle();
    } finally {
      semantics.dispose();
    }

    // Replacing immediate previous semester: +1.50 / 40.5 = +0.037 -> Up 0.04 from 3.50
    expect(find.text('Up 0.04 from 3.50'), findsOneWidget);
    expect(find.text('Semester GPA 3.57 (was 3.50)'), findsOneWidget);

    await tester.ensureVisible(find.text('Reset'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(find.text('Same as 3.50'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Scheduling a quiz in ExamsScreen requests permission and posts notification',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    SharedPreferences.setMockInitialValues(const <String, Object>{});
    final prefs = AppPreferences(await SharedPreferences.getInstance());
    final fakeNotifs = _FakeExamNotificationService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPreferencesProvider.overrideWithValue(prefs),
          examNotificationServiceProvider.overrideWithValue(fakeNotifs),
          iumsRepositoryProvider.overrideWithValue(const DemoIumsRepository()),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const ExamsScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text('Add a quiz'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    if (find.text('Other').evaluate().isNotEmpty) {
      await tester.tap(find.text('Other'));
      await tester.pump();
    }
    await tester.enterText(
      find.byType(TextField).first,
      'CSE 2103 Quiz 1',
    );
    await tester.ensureVisible(find.text('Save quiz'));
    await tester.tap(find.text('Save quiz'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(fakeNotifs.permissionRequests, greaterThanOrEqualTo(1));
    expect(fakeNotifs.scheduledAlerts, hasLength(1));
    expect(fakeNotifs.scheduledAlerts.first.subjectName, 'CSE 2103 Quiz 1');
    expect(fakeNotifs.scheduledAlerts.first.isShared, isFalse);
    expect(tester.takeException(), isNull);
  });
}

class _NineCourseDemoRepository extends DemoIumsRepository {
  const _NineCourseDemoRepository();

  @override
  Future<AcademicResults> fetchResults() async {
    return const AcademicResults(
      cgpa: 3.50,
      completedCredits: 40.5,
      totalCredits: 160.0,
      standing: 'Good Academic Standing',
      semesters: <SemesterResult>[
        SemesterResult(
          semesterName: '2nd Year · 1st Semester (Spring 2026)',
          shortLabel: '2-1',
          gpa: 3.50,
          cumulativeCgpa: 3.50,
          credits: 20.25,
          courses: <CourseGrade>[
            CourseGrade(courseCode: 'CSE2101', courseTitle: 'Discrete Math', credits: 3.0, gradeLetter: 'A-', gradePoint: 3.50),
            CourseGrade(courseCode: 'CSE2103', courseTitle: 'Data Structures', credits: 3.0, gradeLetter: 'A-', gradePoint: 3.50),
            CourseGrade(courseCode: 'CSE2104', courseTitle: 'Data Structures Lab', credits: 1.5, gradeLetter: 'A-', gradePoint: 3.50),
            CourseGrade(courseCode: 'CSE2105', courseTitle: 'Digital Logic', credits: 3.0, gradeLetter: 'A-', gradePoint: 3.50),
            CourseGrade(courseCode: 'CSE2106', courseTitle: 'Digital Logic Lab', credits: 1.5, gradeLetter: 'A-', gradePoint: 3.50),
            CourseGrade(courseCode: 'MATH2101', courseTitle: 'Mathematics III', credits: 3.0, gradeLetter: 'A-', gradePoint: 3.50),
            CourseGrade(courseCode: 'EEE2141', courseTitle: 'Electronics', credits: 3.0, gradeLetter: 'A-', gradePoint: 3.50),
            CourseGrade(courseCode: 'EEE2142', courseTitle: 'Electronics Lab', credits: 1.5, gradeLetter: 'A-', gradePoint: 3.50),
            CourseGrade(courseCode: 'CSE2100', courseTitle: 'Software Dev II', credits: 0.75, gradeLetter: 'A-', gradePoint: 3.50),
          ],
        ),
      ],
    );
  }
}

class _FakeExamNotificationService extends ExamNotificationService {
  int permissionRequests = 0;
  final List<({String quizId, String subjectName, bool isShared})>
      scheduledAlerts = <({String quizId, String subjectName, bool isShared})>[];

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return true;
  }

  @override
  Future<void> showQuizScheduledNotification({
    required String quizId,
    required String subjectName,
    required DateTime dateTime,
    String topic = '',
    bool isShared = false,
    String? sectionLabel,
  }) async {
    scheduledAlerts.add((
      quizId: quizId,
      subjectName: subjectName,
      isShared: isShared,
    ));
  }
}

AppUpdateInfo _sampleUpdateInfo() {
  return const AppUpdateInfo(
    tagName: 'v1.1.0',
    version: AppVersion(major: 1, minor: 1, patch: 0),
    currentVersion: AppVersion(major: 1, minor: 0, patch: 0, buildNumber: 1),
    title: 'AUST IUMS v1.1.0',
    releaseNotes: 'Fixed CGPA lock persistence.',
    releasePageUrl: AppUpdateService.defaultReleasePageUrl,
    asset: ReleaseAsset(
      name: 'AUST IUMS (arm64-v8a).apk',
      downloadUrl:
          'https://github.com/SharifulMihan/AUST_IUMS_APK/releases/download/v1.1.0/app-arm64-v8a.apk',
      sizeBytes: 22744211,
      matchedAbi: 'arm64-v8a',
    ),
  );
}

Future<ProviderScope> _buildAppWithUpdateService(
  AppUpdateService updateService,
) async {
  SharedPreferences.setMockInitialValues(const <String, Object>{});
  FlutterSecureStorage.setMockInitialValues(const <String, String>{});
  final sp = await SharedPreferences.getInstance();
  final prefs = AppPreferences(sp);
  final rawCatalog = File('assets/data/aust_routines.json').readAsStringSync();
  final catalog = RoutineCatalog.fromJsonString(rawCatalog);

  return ProviderScope(
    overrides: [
      appPreferencesProvider.overrideWithValue(prefs),
      skipSplashProvider.overrideWithValue(true),
      routineCatalogProvider.overrideWith((_) async => catalog),
      cgpaPinStoreProvider.overrideWithValue(
        CgpaPinStore(useMemoryFallbackForTest: true),
      ),
      biometricAuthServiceProvider.overrideWithValue(
        BiometricAuthService(
          overrideBiometricAvailable: false,
          overrideAuthResult: false,
        ),
      ),
      webViewSessionCleanerProvider.overrideWithValue(() async {}),
      appUpdatePlatformProvider.overrideWithValue(const _NoOpUpdatePlatform()),
      appUpdateServiceProvider.overrideWithValue(updateService),
      initialAccessTokenProvider.overrideWithValue('test_live_access_token'),
      iumsRepositoryProvider.overrideWithValue(const DemoIumsRepository()),
    ],
    child: const IumsApp(),
  );
}

class _FakeAppUpdateService extends AppUpdateService {
  _FakeAppUpdateService({
    required this.checkResult,
    this.canInstall = true,
    this.installResult = const ApkInstallResult(status: ApkInstallStatus.launched),
  }) : super(platform: const _NoOpUpdatePlatform());

  AppUpdateCheckResult checkResult;
  Object? checkError;
  bool canInstall;
  ApkInstallResult installResult;
  int checkCalls = 0;
  final List<bool> bypassFlags = <bool>[];
  int downloadCalls = 0;
  int settingsOpenedCount = 0;
  final List<String> installedPaths = <String>[];

  @override
  bool get isSupportedPlatform => true;

  @override
  Future<void> cleanupOldApks() async {}

  @override
  Future<AppUpdateCheckResult> getCachedUpdate({DateTime? now}) async =>
      const AppUpdateCheckResult.upToDate();

  @override
  Future<AppUpdateCheckResult> checkForUpdate({
    bool force = false,
    bool bypassCooldown = false,
    DateTime? now,
  }) async {
    checkCalls++;
    bypassFlags.add(bypassCooldown);
    if (checkError != null) {
      throw checkError!;
    }
    return checkResult;
  }

  @override
  Future<bool> canRequestPackageInstalls() async => canInstall;

  @override
  Future<bool> openUnknownAppSourcesSettings() async {
    settingsOpenedCount++;
    return true;
  }

  @override
  Future<String> downloadAndVerifyUpdate(
    AppUpdateInfo update, {
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    downloadCalls++;
    onProgress?.call(update.asset.sizeBytes, update.asset.sizeBytes);
    return '/cache/apk_updates/aust_iums_${update.tagName}_${update.asset.matchedAbi}.apk';
  }

  @override
  Future<ApkInstallResult> installDownloadedApk(String filePath) async {
    installedPaths.add(filePath);
    return installResult;
  }
}

class _NoOpUpdatePlatform implements AppUpdatePlatform {
  const _NoOpUpdatePlatform();

  @override
  bool get isSupported => true;

  @override
  Future<bool> canRequestPackageInstalls() async => true;

  @override
  Future<void> cleanupOldApks() async {}

  @override
  Future<AppUpdateEnvironment> getEnvironment() async =>
      const AppUpdateEnvironment(
        versionName: '1.0.0',
        versionCode: 1,
        supportedAbis: ['arm64-v8a'],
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
