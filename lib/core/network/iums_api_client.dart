import 'dart:convert';
import 'dart:typed_data';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';

import '../errors/app_failure.dart';
import 'iums_endpoints.dart';

typedef TokenPersister = Future<void> Function(
  String accessToken,
  String? rawJson,
);

/// Safe HTTPS-only Dio client for AUST's `/ums-webservice-academic/` API.
class IumsApiClient {
  IumsApiClient({
    CookieJar? cookieJar,
    String? initialAccessToken,
    this.onTokenRefreshed,
  })  : _cookieJar = cookieJar ?? CookieJar(),
        _accessToken = initialAccessToken,
        _dio = Dio(
          BaseOptions(
            baseUrl: IumsEndpoints.serviceBaseUrl,
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 20),
            sendTimeout: const Duration(seconds: 15),
            headers: const <String, String>{
              'Accept': 'application/json, text/plain, */*',
            },
            followRedirects: true,
            validateStatus: (status) => status != null && status < 500,
          ),
        ) {
    _dio.interceptors.addAll(<Interceptor>[
      CookieManager(_cookieJar),
      _SecurityAndAuthInterceptor(getToken: () => _accessToken),
    ]);
  }

  final CookieJar _cookieJar;
  final Dio _dio;
  final TokenPersister? onTokenRefreshed;

  String? _accessToken;

  Dio get dio => _dio;

  String? get accessToken => _accessToken;

  bool get hasToken => _accessToken != null && _accessToken!.trim().isNotEmpty;

  void setAccessToken(String? token) {
    _accessToken = token?.trim().isEmpty ?? true ? null : token!.trim();
  }

  Future<Response<dynamic>> getJson(
    String path, {
    Map<String, dynamic>? queryParameters,
    bool allowRefresh = true,
  }) async {
    try {
      final response = await _dio.get<dynamic>(
        path,
        queryParameters: queryParameters,
      );
      if (allowRefresh &&
          (response.statusCode == 401 || response.statusCode == 403) &&
          hasToken &&
          path != IumsEndpoints.refreshToken) {
        final refreshed = await _tryRefreshToken();
        if (refreshed) {
          return await getJson(
            path,
            queryParameters: queryParameters,
            allowRefresh: false,
          );
        }
      }
      return _validateResponse(response);
    } on DioException catch (error) {
      throw _mapDioError(error);
    }
  }

  /// Fetches binary bytes (such as `academic/userImage/<studentId>`) securely.
  Future<Uint8List?> getBytes(
    String path, {
    bool allowRefresh = true,
  }) async {
    try {
      final response = await _dio.get<List<int>>(
        path,
        options: Options(
          responseType: ResponseType.bytes,
          headers: const <String, String>{'Accept': 'image/*, */*'},
        ),
      );
      if (allowRefresh &&
          (response.statusCode == 401 || response.statusCode == 403) &&
          hasToken) {
        final refreshed = await _tryRefreshToken();
        if (refreshed) {
          return await getBytes(path, allowRefresh: false);
        }
      }
      if (response.statusCode != 200) return null;
      final data = response.data;
      if (data == null || data.length < 32) return null;
      return Uint8List.fromList(data);
    } catch (_) {
      return null;
    }
  }

  Future<Response<dynamic>> postJson(
    String path, {
    Object? data,
  }) async {
    try {
      final response = await _dio.post<dynamic>(path, data: data);
      return _validateResponse(response);
    } on DioException catch (error) {
      throw _mapDioError(error);
    }
  }

  Future<bool> _tryRefreshToken() async {
    try {
      final response = await _dio.get<dynamic>(IumsEndpoints.refreshToken);
      if (response.statusCode != 200) return false;
      final parsed = _extractAccessToken(response.data);
      if (parsed == null) return false;
      _accessToken = parsed.accessToken;
      await onTokenRefreshed?.call(parsed.accessToken, parsed.rawJson);
      return true;
    } catch (_) {
      return false;
    }
  }

  static ({String accessToken, String rawJson})? _extractAccessToken(
    dynamic payload,
  ) {
    Map<String, dynamic>? map;
    if (payload is Map<String, dynamic>) {
      map = payload;
    } else if (payload is Map) {
      map = payload.map((k, v) => MapEntry(k.toString(), v));
    } else if (payload is String && payload.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(payload);
        if (decoded is Map) {
          map = decoded.map((k, v) => MapEntry(k.toString(), v));
        }
      } catch (_) {}
    }
    if (map == null) return null;
    final token = map['access_token']?.toString().trim();
    if (token == null || token.isEmpty) return null;
    return (accessToken: token, rawJson: jsonEncode(map));
  }

  Future<void> clearCookies() async {
    _accessToken = null;
    await _cookieJar.deleteAll();
  }

  Response<dynamic> _validateResponse(Response<dynamic> response) {
    final status = response.statusCode ?? 0;
    if (status == 401 || status == 403) {
      throw const SessionExpiredFailure();
    }
    if (status >= 400) {
      throw ServerFailure(
        'IUMS server returned HTTP $status.',
        statusCode: status,
      );
    }

    final body = response.data;
    if (body is String && _looksLikeHtmlLogin(body)) {
      throw const SessionExpiredFailure();
    }
    return response;
  }

  AppFailure _mapDioError(DioException error) {
    final inner = error.error;
    if (inner is AppFailure) {
      return inner;
    }
    final status = error.response?.statusCode;
    if (status == 401 || status == 403) {
      return const SessionExpiredFailure();
    }
    if (status != null && status >= 500) {
      return ServerFailure(
        'IUMS server is temporarily unavailable (HTTP $status).',
        statusCode: status,
      );
    }
    return const NetworkFailure();
  }

  static bool _looksLikeHtmlLogin(String body) {
    final lower = body.toLowerCase();
    return lower.contains('<!doctype html') &&
        (lower.contains('login') || lower.contains('ng-app="ums"'));
  }
}

class _SecurityAndAuthInterceptor extends Interceptor {
  _SecurityAndAuthInterceptor({required this.getToken});

  final String? Function() getToken;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final uri = options.uri;
    if (uri.scheme != 'https' || uri.host.toLowerCase() != 'iums.aust.edu') {
      handler.reject(
        DioException(
          requestOptions: options,
          error: const ServerFailure(
            'Blocked request outside HTTPS iums.aust.edu.',
          ),
        ),
      );
      return;
    }

    final token = getToken();
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = token;
    }
    handler.next(options);
  }
}
