import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aust_iums/app/app.dart';
import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/features/notifications/presentation/notifications_providers.dart';
import 'package:aust_iums/core/network/iums_api_client.dart';
import 'package:aust_iums/core/network/iums_endpoints.dart';
import 'package:aust_iums/core/notifications/notification_channels.dart';
import 'package:aust_iums/core/security/biometric_auth_service.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/core/storage/cgpa_pin_store.dart';
import 'package:aust_iums/core/storage/secure_credential_store.dart';
import 'package:aust_iums/features/shared/data/demo_iums_repository.dart';
import 'package:aust_iums/features/shared/data/routine_catalog_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options) _handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      _handler(options);

  @override
  void close({bool force = false}) {}
}

class _InMemoryCredentialStore extends SecureCredentialStore {
  _InMemoryCredentialStore() : super();

  StoredCredentials? savedCredentials;
  String? savedToken;
  String? savedRawTokenJson;

  @override
  Future<void> saveCredentials({
    required String studentId,
    required String password,
  }) async {
    savedCredentials = StoredCredentials(
      studentId: studentId,
      password: password,
    );
  }

  @override
  Future<StoredCredentials?> readCredentials() async => savedCredentials;

  @override
  Future<void> clearCredentials() async {
    savedCredentials = null;
  }

  @override
  Future<void> saveSessionToken({
    required String accessToken,
    String? rawTokenJson,
  }) async {
    savedToken = accessToken;
    savedRawTokenJson = rawTokenJson;
  }

  @override
  Future<String?> readAccessToken() async => savedToken;

  @override
  Future<String?> readRawTokenJson() async => savedRawTokenJson;

  @override
  Future<void> clearSessionToken() async {
    savedToken = null;
    savedRawTokenJson = null;
  }
}

ResponseBody _jsonResponse(Object payload, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(payload),
    statusCode,
    headers: const <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    },
  );
}

Future<
    ({
      ProviderContainer container,
      AppPreferences prefs,
      _InMemoryCredentialStore store,
    })> _buildHarness({
  required Future<ResponseBody> Function(RequestOptions options) handler,
}) async {
  SharedPreferences.setMockInitialValues(const <String, Object>{});
  FlutterSecureStorage.setMockInitialValues(const <String, String>{});
  final sp = await SharedPreferences.getInstance();
  final prefs = AppPreferences(sp);
  final store = _InMemoryCredentialStore();
  final rawCatalog = File('assets/data/aust_routines.json').readAsStringSync();
  final catalog = RoutineCatalog.fromJsonString(rawCatalog);

  final dio = Dio(
    BaseOptions(
      baseUrl: IumsEndpoints.serviceBaseUrl,
      validateStatus: (s) => s != null && s < 500,
    ),
  )..httpClientAdapter = _MockAdapter(handler);

  final client = IumsApiClient(dioOverride: dio);

  final container = ProviderContainer(
    overrides: [
      messageFeedProvider.overrideWithValue(null),
      appPreferencesProvider.overrideWithValue(prefs),
      skipSplashProvider.overrideWithValue(true),
      routineCatalogProvider.overrideWith((_) async => catalog),
      onlineCgpaPinStoreProvider.overrideWithValue(
        CgpaPinStore(useMemoryFallbackForTest: true),
      ),
      biometricAuthServiceProvider.overrideWithValue(
        BiometricAuthService(
          overrideBiometricAvailable: false,
          overrideAuthResult: false,
        ),
      ),
      secureCredentialStoreProvider.overrideWithValue(store),
      iumsApiClientProvider.overrideWithValue(client),
      iumsRepositoryProvider.overrideWithValue(const DemoIumsRepository()),
    ],
  );

  return (container: container, prefs: prefs, store: store);
}

void main() {
  testWidgets(
      'LoginScreen matches official AUST IUMS style, hides fallback and disclaimer, and fits 320x640 and 390x844',
      (tester) async {
    final harness = await _buildHarness(
      handler: (_) async => _jsonResponse(0),
    );
    addTearDown(harness.container.dispose);

    for (final size in const <Size>[Size(320, 640), Size(390, 844)]) {
      await tester.binding.setSurfaceSize(size);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: harness.container,
          child: const IumsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sign in with your IUMS ID'), findsOneWidget);
      expect(find.text('Student ID'), findsOneWidget);
      expect(find.text('IUMS password'), findsOneWidget);
      expect(find.text('Sign in'), findsOneWidget);
      expect(find.text('Use the IUMS website'), findsOneWidget);
      expect(find.text('Forgot password?'), findsOneWidget);
      expect(find.text('Sign in via web portal'), findsNothing);
      expect(
        find.text(
          'amraust is not an official AUST app. Your password is sent only to iums.aust.edu.',
        ),
        findsNothing,
      );
      expect(find.text('Try a demo view before signing in'), findsOneWidget);
      expect(find.byKey(const Key('login_guest_mode_button')), findsOneWidget);
      expect(find.text('Guest mode'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }

    await tester.binding.setSurfaceSize(null);
  });

  testWidgets(
      'Successful native login saves encrypted credentials, enables Auto-Sync, and enters live session',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final harness = await _buildHarness(
      handler: (options) async {
        if (options.path == IumsEndpoints.loginAttemptCount) {
          return _jsonResponse(0);
        }
        if (options.path == IumsEndpoints.login) {
          return _jsonResponse(<String, dynamic>{
            'access_token': 'Bearer live-native-token',
            'expires_in': 1800,
          });
        }
        return _jsonResponse(<String, dynamic>{}, statusCode: 404);
      },
    );
    addTearDown(harness.container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: harness.container,
        child: const IumsApp(),
      ),
    );
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '20230104088');
    await tester.enterText(fields.at(1), 'mySecretPw');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(harness.store.savedCredentials?.studentId, '20230104088');
    expect(harness.store.savedCredentials?.password, 'mySecretPw');
    expect(harness.store.savedToken, 'Bearer live-native-token');
    expect(harness.prefs.autoSyncEnabled, isTrue);
    expect(harness.container.read(autoSyncEnabledProvider), isTrue);
    expect(
      harness.container.read(appSessionProvider).authMode,
      AuthMode.livePortalSession,
    );
    // New student without a CGPA PIN is redirected to mandatory PIN setup before Home.
    expect(find.text('Sign in with your IUMS ID'), findsNothing);
    expect(find.text('Protect your CGPA'), findsOneWidget);
    expect(find.text('Choose a 4-digit PIN'), findsOneWidget);

    // Enter 1234, confirm 1234 -> lands on Home.
    for (final d in const <String>['1', '2', '3', '4']) {
      await tester.tap(find.text(d));
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Type your PIN again'), findsOneWidget);
    for (final d in const <String>['1', '2', '3', '4']) {
      await tester.tap(find.text(d));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('Protect your CGPA'), findsNothing);
    expect(harness.container.read(needsCgpaPinSetupProvider), isFalse);
    expect(harness.container.read(cgpaUnlockedProvider), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Returning student with existing CGPA PIN skips setup and enters Home directly',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final harness = await _buildHarness(
      handler: (options) async {
        if (options.path == IumsEndpoints.loginAttemptCount) {
          return _jsonResponse(0);
        }
        if (options.path == IumsEndpoints.login) {
          return _jsonResponse(<String, dynamic>{
            'access_token': 'Bearer live-returning-token',
            'expires_in': 1800,
          });
        }
        return _jsonResponse(<String, dynamic>{}, statusCode: 404);
      },
    );
    addTearDown(harness.container.dispose);
    await harness.container
        .read(cgpaPinStoreProvider)
        .savePin('20230104088', '4321');

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: harness.container,
        child: const IumsApp(),
      ),
    );
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '20230104088');
    await tester.enterText(fields.at(1), 'mySecretPw');
    await tester.tap(find.text('Sign in'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Sign in with your IUMS ID'), findsNothing);
    expect(find.text('Protect your CGPA'), findsNothing);
    expect(harness.container.read(needsCgpaPinSetupProvider), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Single 401 failure shows inline error, does not save credentials, and keeps web portal fallback hidden',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final harness = await _buildHarness(
      handler: (options) async {
        if (options.path == IumsEndpoints.loginAttemptCount) {
          return _jsonResponse(0);
        }
        if (options.path == IumsEndpoints.login) {
          return _jsonResponse('bad password', statusCode: 401);
        }
        return _jsonResponse(<String, dynamic>{}, statusCode: 404);
      },
    );
    addTearDown(harness.container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: harness.container,
        child: const IumsApp(),
      ),
    );
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '20230104088');
    await tester.enterText(fields.at(1), 'wrongPw');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Invalid User ID or password.'), findsOneWidget);
    expect(find.text('Sign in via web portal'), findsNothing);
    expect(harness.store.savedCredentials, isNull);
    expect(harness.prefs.autoSyncEnabled, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'captchaOrLocked and serverError reveal Sign in via web portal fallback',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    // captchaOrLocked
    final captchaHarness = await _buildHarness(
      handler: (options) async {
        if (options.path == IumsEndpoints.loginAttemptCount) {
          return _jsonResponse(3);
        }
        return _jsonResponse(<String, dynamic>{}, statusCode: 404);
      },
    );
    addTearDown(captchaHarness.container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: captchaHarness.container,
        child: const IumsApp(),
      ),
    );
    await tester.pumpAndSettle();

    var fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '20230104088');
    await tester.enterText(fields.at(1), 'pw');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Additional verification is required. Please sign in via web portal.',
      ),
      findsOneWidget,
    );
    expect(find.text('Sign in via web portal'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // serverError
    final serverHarness = await _buildHarness(
      handler: (options) async {
        if (options.path == IumsEndpoints.loginAttemptCount) {
          return _jsonResponse(0);
        }
        return _jsonResponse('down', statusCode: 503);
      },
    );
    addTearDown(serverHarness.container.dispose);

    await tester.pumpWidget(
      KeyedSubtree(
        key: const ValueKey('server-error'),
        child: UncontrolledProviderScope(
          container: serverHarness.container,
          child: const IumsApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '20230104088');
    await tester.enterText(fields.at(1), 'pw');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'IUMS server is temporarily unavailable. You can try the web portal.',
      ),
      findsOneWidget,
    );
    expect(find.text('Sign in via web portal'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'showNotificationPermissionDialog renders short text at 320x640 and returns button result',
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
                result = await showNotificationPermissionDialog(ctx);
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
      find.text(
        'See your class routine on the lock screen and get alerts for '
        'notices, exams, fees, weekend tips and holidays. '
        'You can change this anytime in Settings.',
      ),
      findsOneWidget,
    );
    expect(find.text('Allow'), findsOneWidget);
    expect(find.text('Not Now'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    expect(result, isTrue);

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not Now'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });
}
