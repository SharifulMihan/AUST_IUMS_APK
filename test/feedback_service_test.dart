import 'dart:convert';
import 'dart:typed_data';

import 'package:aust_iums/core/network/feedback_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _MockAdapter implements HttpClientAdapter {
  _MockAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options) _handler;
  RequestOptions? lastRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastRequest = options;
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
  group('FeedbackService (Worker Proxy)', () {
    test('sends authenticated HTTPS POST to /feedback and never contacts ntfy.sh',
        () async {
      final adapter = _MockAdapter((_) async => _jsonResponse({'ok': true}));
      final dio = Dio(BaseOptions(validateStatus: (s) => s != null && s < 600))
        ..httpClientAdapter = adapter;

      final service = FeedbackService(
        dio: dio,
        workerBaseUrl: 'https://aust-iums-worker.example.workers.dev/',
        idTokenProvider: () async => 'firebase-id-token-123',
      );

      await service.submitFeedback(
        senderName: 'Tanvir Ahmed',
        category: 'Bug Report',
        subject: 'Routine issue',
        message: 'Testing feedback delivery via worker.',
      );

      final req = adapter.lastRequest!;
      expect(
        req.uri.toString(),
        'https://aust-iums-worker.example.workers.dev/feedback',
      );
      expect(req.uri.host, isNot(contains('ntfy.sh')));
      expect(req.headers['Authorization'], 'Bearer firebase-id-token-123');
      expect(req.data, <String, String>{
        'senderName': 'Tanvir Ahmed',
        'category': 'Bug Report',
        'subject': 'Routine issue',
        'message': 'Testing feedback delivery via worker.',
      });
    });

    test('maps 429 and 400 responses to clear FeedbackException messages',
        () async {
      final rateLimitDio =
          Dio(BaseOptions(validateStatus: (s) => s != null && s < 600))
            ..httpClientAdapter = _MockAdapter(
              (_) async => _jsonResponse(
                {'error': 'Daily feedback limit reached'},
                statusCode: 429,
              ),
            );
      final rateLimited = FeedbackService(
        dio: rateLimitDio,
        workerBaseUrl: 'https://aust-iums-worker.example.workers.dev',
        idTokenProvider: () async => 'token',
      );
      await expectLater(
        rateLimited.submitFeedback(
          senderName: 'Student',
          category: 'General',
          subject: 'Hello',
          message: 'Rate limited feedback message.',
        ),
        throwsA(
          isA<FeedbackException>().having(
            (e) => e.message,
            'message',
            contains('Daily feedback limit'),
          ),
        ),
      );

      final badReqDio =
          Dio(BaseOptions(validateStatus: (s) => s != null && s < 600))
            ..httpClientAdapter = _MockAdapter(
              (_) async => _jsonResponse({'error': 'Bad request'}, statusCode: 400),
            );
      final badReq = FeedbackService(
        dio: badReqDio,
        workerBaseUrl: 'https://aust-iums-worker.example.workers.dev',
        idTokenProvider: () async => 'token',
      );
      await expectLater(
        badReq.submitFeedback(
          senderName: 'Student',
          category: 'General',
          subject: 'Hi',
          message: 'short',
        ),
        throwsA(isA<FeedbackException>()),
      );
    });

    test('rejects non-HTTPS worker base URLs', () async {
      final adapter = _MockAdapter((_) async => _jsonResponse({'ok': true}));
      final dio = Dio(BaseOptions(validateStatus: (s) => s != null && s < 600))
        ..httpClientAdapter = adapter;

      final service = FeedbackService(
        dio: dio,
        workerBaseUrl: 'http://insecure.example.com',
        idTokenProvider: () async => 'token',
      );

      await expectLater(
        service.submitFeedback(
          senderName: 'Student',
          category: 'General',
          subject: 'Hello',
          message: 'Should never be sent over HTTP.',
        ),
        throwsA(isA<FeedbackException>()),
      );
      expect(adapter.lastRequest, isNull);
    });
  });
}
