import 'dart:convert';
import 'dart:typed_data';

import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/errors/app_failure.dart';
import 'package:aust_iums/core/network/iums_api_client.dart';
import 'package:aust_iums/core/network/iums_endpoints.dart';
import 'package:aust_iums/design/components/sync_status_chip.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options) _handler;
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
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

void main() {
  group('IumsApiClient.silentLogin (Option A)', () {
    test('succeeds on 401 after refresh fails and retries original request once',
        () async {
      var profileAttempts = 0;
      String? refreshedToken;

      final adapter = _MockAdapter((options) async {
        final path = options.path;
        if (path == IumsEndpoints.studentProfile) {
          profileAttempts++;
          if (profileAttempts == 1) {
            return _jsonResponse('expired_token', statusCode: 401);
          }
          expect(options.headers['Authorization'], 'Bearer fresh-token-999');
          return _jsonResponse(<String, dynamic>{'id': '20230104088'});
        }
        if (path == IumsEndpoints.refreshToken) {
          return _jsonResponse('expired_token', statusCode: 401);
        }
        if (path == IumsEndpoints.loginAttemptCount) {
          expect(options.queryParameters['username'], '20230104088');
          expect(options.headers['Authorization'], isNull);
          return _jsonResponse(0);
        }
        if (path == IumsEndpoints.login) {
          final expectedBasic =
              'Basic ${base64Encode(utf8.encode('20230104088:secret123'))}';
          expect(options.headers['Authorization'], expectedBasic);
          expect(options.queryParameters['userId'], '20230104088');
          expect(options.queryParameters['captchaResponse'], '');
          return _jsonResponse(<String, dynamic>{
            'access_token': 'Bearer fresh-token-999',
            'expires_in': 1800,
          });
        }
        return _jsonResponse(<String, dynamic>{}, statusCode: 404);
      });

      final dio = Dio(
        BaseOptions(
          baseUrl: IumsEndpoints.serviceBaseUrl,
          validateStatus: (s) => s != null && s < 500,
        ),
      )..httpClientAdapter = adapter;

      final client = IumsApiClient(
        dioOverride: dio,
        initialAccessToken: 'Bearer expired-token',
        onTokenRefreshed: (token, _) async => refreshedToken = token,
        readSavedCredentials: () async =>
            (studentId: '20230104088', password: 'secret123'),
      );

      final res = await client.getJson(IumsEndpoints.studentProfile);
      expect(res.statusCode, 200);
      expect(profileAttempts, 2);
      expect(refreshedToken, 'Bearer fresh-token-999');
      expect(client.accessToken, 'Bearer fresh-token-999');
    });

    test('skips /login when loginAttemptCount >= 2 to prevent reCAPTCHA/lockout',
        () async {
      final adapter = _MockAdapter((options) async {
        if (options.path == IumsEndpoints.loginAttemptCount) {
          return _jsonResponse(2);
        }
        fail('Should not call ${options.path} when attemptCount >= 2');
      });

      final dio = Dio(
        BaseOptions(
          baseUrl: IumsEndpoints.serviceBaseUrl,
          validateStatus: (s) => s != null && s < 500,
        ),
      )..httpClientAdapter = adapter;

      final client = IumsApiClient(
        dioOverride: dio,
        readSavedCredentials: () async =>
            (studentId: '20230104088', password: 'secret123'),
      );

      expect(await client.silentLogin(), isFalse);
      expect(
        adapter.requests.map((r) => r.path),
        [IumsEndpoints.loginAttemptCount],
      );
    });

    test('pauses silent login after a single 401 and invokes auth failure callback',
        () async {
      var authFailureStatus = 0;
      var loginCalls = 0;

      final adapter = _MockAdapter((options) async {
        if (options.path == IumsEndpoints.loginAttemptCount) {
          return _jsonResponse(0);
        }
        if (options.path == IumsEndpoints.login) {
          loginCalls++;
          return _jsonResponse('Invalid password', statusCode: 401);
        }
        return _jsonResponse(<String, dynamic>{}, statusCode: 404);
      });

      final dio = Dio(
        BaseOptions(
          baseUrl: IumsEndpoints.serviceBaseUrl,
          validateStatus: (s) => s != null && s < 500,
        ),
      )..httpClientAdapter = adapter;

      final client = IumsApiClient(
        dioOverride: dio,
        readSavedCredentials: () async =>
            (studentId: '20230104088', password: 'wrong'),
        onSilentLoginAuthFailed: (status) async => authFailureStatus = status,
      );

      expect(await client.silentLogin(), isFalse);
      expect(authFailureStatus, 401);
      expect(loginCalls, 1);

      // Second call is immediately skipped without hitting network again.
      expect(await client.silentLogin(), isFalse);
      expect(loginCalls, 1);
    });

    test('rejects requests outside HTTPS iums.aust.edu', () async {
      final adapter = _MockAdapter((_) async => _jsonResponse(<String, dynamic>{}));
      final dio = Dio(BaseOptions(validateStatus: (s) => s != null && s < 500))
        ..httpClientAdapter = adapter;
      final client = IumsApiClient(dioOverride: dio);

      await expectLater(
        client.getJson('https://evil.example.com/steal'),
        throwsA(isA<ServerFailure>()),
      );
      expect(adapter.requests, isEmpty);
    });
  });

  group('SyncStatusChip', () {
    test('formats relative timestamps cleanly', () {
      final now = DateTime.utc(2026, 12, 23, 12, 0);
      expect(
        SyncStatusChip.formatRelativeTime(
          now.subtract(const Duration(seconds: 20)),
          now,
        ),
        'just now',
      );
      expect(
        SyncStatusChip.formatRelativeTime(
          now.subtract(const Duration(minutes: 15)),
          now,
        ),
        '15m ago',
      );
      expect(
        SyncStatusChip.formatRelativeTime(
          now.subtract(const Duration(hours: 3)),
          now,
        ),
        '3h ago',
      );
      expect(
        SyncStatusChip.formatRelativeTime(
          now.subtract(const Duration(days: 2)),
          now,
        ),
        '2d ago',
      );
    });

    testWidgets('renders expired and synced labels and triggers tap callback',
        (tester) async {
      var tapped = false;
      final now = DateTime.utc(2026, 12, 23, 12, 0);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SyncStatusChip(
              sessionState: IumsSessionState.expired,
              lastSyncedAt: now.subtract(const Duration(hours: 2)),
              now: now,
              onTap: () => tapped = true,
            ),
          ),
        ),
      );

      expect(find.text('Last synced 2h ago · Tap to sync'), findsOneWidget);
      await tester.tap(find.byType(SyncStatusChip));
      expect(tapped, isTrue);
    });
  });
}
