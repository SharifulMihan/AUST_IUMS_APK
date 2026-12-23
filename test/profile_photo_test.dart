import 'dart:convert';
import 'dart:typed_data';

import 'package:aust_iums/core/network/iums_api_client.dart';
import 'package:aust_iums/core/network/iums_endpoints.dart';
import 'package:aust_iums/features/shared/data/live_iums_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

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

Uint8List _fakeJpeg() {
  return Uint8List.fromList(<int>[
    0xFF,
    0xD8,
    0xFF,
    0xE0,
    ...List<int>.filled(40, 0x11),
  ]);
}

Uint8List _fakePng() {
  return Uint8List.fromList(<int>[
    0x89,
    0x50,
    0x4E,
    0x47,
    0x0D,
    0x0A,
    0x1A,
    0x0A,
    ...List<int>.filled(40, 0x22),
  ]);
}

IumsApiClient _createClient(_MockAdapter adapter, {String? token}) {
  final dio = Dio(
    BaseOptions(
      baseUrl: IumsEndpoints.serviceBaseUrl,
      validateStatus: (s) => s != null && s < 500,
    ),
  )..httpClientAdapter = adapter;

  return IumsApiClient(
    dioOverride: dio,
    initialAccessToken: token,
  );
}

ResponseBody _bytesResponse(Uint8List bytes, {int statusCode = 200}) {
  return ResponseBody.fromBytes(
    bytes,
    statusCode,
    headers: const <String, List<String>>{
      Headers.contentTypeHeader: <String>['image/jpeg'],
    },
  );
}

void main() {
  group('IUMS profile photo', () {
    test('IumsEndpoints.profilePicture defaults to 0 and encodes IDs', () {
      expect(IumsEndpoints.profilePicture(), 'profilePicture/0');
      expect(
        IumsEndpoints.profilePicture('id/with space'),
        'profilePicture/id%2Fwith%20space',
      );
    });

    test('isSupportedImageBytes recognizes image signatures and rejects text',
        () {
      expect(LiveIumsRepository.isSupportedImageBytes(_fakeJpeg()), isTrue);
      expect(LiveIumsRepository.isSupportedImageBytes(_fakePng()), isTrue);
      expect(
        LiveIumsRepository.isSupportedImageBytes(
          Uint8List.fromList(<int>[
            0x47,
            0x49,
            0x46,
            0x38,
            0x39,
            0x61,
            ...List<int>.filled(32, 0),
          ]),
        ),
        isTrue,
      );
      expect(
        LiveIumsRepository.isSupportedImageBytes(
          Uint8List.fromList(<int>[
            0x52,
            0x49,
            0x46,
            0x46,
            0x00,
            0x00,
            0x00,
            0x00,
            0x57,
            0x45,
            0x42,
            0x50,
            ...List<int>.filled(32, 0),
          ]),
        ),
        isTrue,
      );
      expect(
        LiveIumsRepository.isSupportedImageBytes(
          Uint8List.fromList(utf8.encode('<!doctype html><html>login</html>')),
        ),
        isFalse,
      );
      expect(
        LiveIumsRepository.isSupportedImageBytes(
          Uint8List.fromList(
            utf8.encode('{"error":"not found","message":"missing image"}'),
          ),
        ),
        isFalse,
      );
      expect(
        LiveIumsRepository.isSupportedImageBytes(
          Uint8List.fromList(<int>[0xFF, 0xD8, 0xFF, 0xE0]),
        ),
        isFalse,
      );
    });

    test('fetchProfilePhoto fetches profilePicture/0 first with Accept */*',
        () async {
      final jpeg = _fakeJpeg();
      final adapter = _MockAdapter((options) async {
        expect(options.headers['Authorization'], 'Bearer test-token');
        expect(options.headers['Accept'], '*/*');
        return _bytesResponse(jpeg);
      });

      final repo = LiveIumsRepository(
        _createClient(adapter, token: 'Bearer test-token'),
      );
      final result = await repo.fetchProfilePhoto('00725105101069');

      expect(result, jpeg);
      expect(adapter.requests.map((r) => r.path), <String>['profilePicture/0']);
    });

    test('fetchProfilePhoto works even when studentId is N/A', () async {
      final png = _fakePng();
      final adapter = _MockAdapter((_) async => _bytesResponse(png));

      final repo = LiveIumsRepository(
        _createClient(adapter, token: 'Bearer test-token'),
      );
      final result = await repo.fetchProfilePhoto('N/A');

      expect(result, png);
      expect(adapter.requests.map((r) => r.path), <String>['profilePicture/0']);
    });

    test('fetchProfilePhoto falls back when primary returns 404 or non-image',
        () async {
      final jpeg = _fakeJpeg();
      final adapter = _MockAdapter((options) async {
        if (options.path == 'profilePicture/0') {
          return _bytesResponse(
            Uint8List.fromList(
              utf8.encode('{"message":"no photo for user id zero"}'),
            ),
          );
        }
        if (options.path == 'profilePicture/00725105101069') {
          return _bytesResponse(Uint8List(0), statusCode: 404);
        }
        if (options.path == 'academic/userImage/00725105101069') {
          return _bytesResponse(jpeg);
        }
        return _bytesResponse(Uint8List(0), statusCode: 404);
      });

      final repo = LiveIumsRepository(
        _createClient(adapter, token: 'Bearer test-token'),
      );
      final result = await repo.fetchProfilePhoto('00725105101069');

      expect(result, jpeg);
      expect(
        adapter.requests.map((r) => r.path),
        <String>[
          'profilePicture/0',
          'profilePicture/00725105101069',
          'academic/userImage/00725105101069',
        ],
      );
    });

    test('fetchProfilePhoto attempts token refresh only on first candidate',
        () async {
      final adapter = _MockAdapter((options) async {
        return _bytesResponse(Uint8List(0), statusCode: 401);
      });

      final repo = LiveIumsRepository(
        _createClient(adapter, token: 'Bearer expired-token'),
      );
      final result = await repo.fetchProfilePhoto('00725105101069');

      expect(result, isNull);
      final refreshCalls = adapter.requests
          .where((r) => r.path == IumsEndpoints.refreshToken)
          .length;
      expect(refreshCalls, 1);
    });

    test('fetchProfilePhoto returns null without token', () async {
      final adapter = _MockAdapter((_) async => _bytesResponse(_fakeJpeg()));
      final repo = LiveIumsRepository(_createClient(adapter));
      expect(await repo.fetchProfilePhoto('00725105101069'), isNull);
      expect(adapter.requests, isEmpty);
    });
  });
}
