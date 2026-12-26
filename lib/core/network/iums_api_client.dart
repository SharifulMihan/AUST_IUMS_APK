import 'dart:convert';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:flutter/foundation.dart';

import '../errors/app_failure.dart';
import 'iums_endpoints.dart';

typedef TokenPersister = Future<void> Function(
  String accessToken,
  String? rawJson,
);

typedef CredentialReader = Future<({String studentId, String password})?>
    Function();

typedef SilentLoginAuthFailureHandler = Future<void> Function(int statusCode);

/// Outcome categories for interactive credential sign-in against IUMS.
enum IumsLoginStatus {
  success,
  invalidCredentials,
  captchaOrLocked,
  networkError,
  serverError,
  unexpected,
}

/// Result returned by [IumsApiClient.loginWithCredentials].
class IumsLoginResult {
  const IumsLoginResult({
    required this.status,
    this.accessToken,
    this.rawTokenJson,
    this.statusCode,
  });

  final IumsLoginStatus status;
  final String? accessToken;
  final String? rawTokenJson;
  final int? statusCode;

  bool get isSuccess =>
      status == IumsLoginStatus.success &&
      accessToken != null &&
      accessToken!.trim().isNotEmpty;
}

/// Safe HTTPS-only Dio client for AUST's `/ums-webservice-academic/` API.
class IumsApiClient {
  IumsApiClient({
    CookieJar? cookieJar,
    String? initialAccessToken,
    this.onTokenRefreshed,
    this.readSavedCredentials,
    this.onSilentLoginAuthFailed,
    Dio? dioOverride,
  })  : _cookieJar = cookieJar ?? CookieJar(),
        _accessToken = initialAccessToken,
        _dio = dioOverride ??
            Dio(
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
    if (dioOverride == null) {
      _dio.interceptors.addAll(<Interceptor>[
        CookieManager(_cookieJar),
        _SecurityAndAuthInterceptor(getToken: () => _accessToken),
        if (kDebugMode) _SafeDebugLogInterceptor(),
      ]);
    } else {
      _dio.interceptors.add(
        _SecurityAndAuthInterceptor(getToken: () => _accessToken),
      );
    }
  }

  /// Maximum failed login attempts allowed before skipping silent login so the
  /// app never triggers IUMS reCAPTCHA (`> 3`) or account lockout.
  static const int maxSafeAttemptCount = 1;

  final CookieJar _cookieJar;
  final Dio _dio;
  final TokenPersister? onTokenRefreshed;
  final CredentialReader? readSavedCredentials;
  final SilentLoginAuthFailureHandler? onSilentLoginAuthFailed;

  String? _accessToken;
  int _sessionGeneration = 0;
  int? _silentLoginGeneration;
  Future<bool>? _recoveryInFlight;
  bool _silentLoginPaused = false;

  Dio get dio => _dio;

  String? get accessToken => _accessToken;

  bool get hasToken => _accessToken != null && _accessToken!.trim().isNotEmpty;

  void setAccessToken(String? token) {
    _sessionGeneration++;
    _recoveryInFlight = null;
    _accessToken = token?.trim().isEmpty ?? true ? null : token!.trim();
    if (_accessToken != null) {
      _silentLoginPaused = false;
    }
  }

  Future<Response<dynamic>> getJson(
    String path, {
    Map<String, dynamic>? queryParameters,
    bool allowRefresh = true,
  }) async {
    final requestToken = _accessToken;
    final generation = _sessionGeneration;
    try {
      final response = await _dio.get<dynamic>(
        path,
        queryParameters: queryParameters,
      );
      if (allowRefresh &&
          (response.statusCode == 401 || response.statusCode == 403) &&
          !_isAuthEndpoint(path)) {
        final recovered = await _recoverSession(requestToken, generation);
        if (recovered) {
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

  /// Fetches binary bytes (such as `profilePicture/0` or
  /// `academic/userImage/<studentId>`) securely.
  Future<Uint8List?> getBytes(String path, {bool allowRefresh = true}) async {
    final requestToken = _accessToken;
    final generation = _sessionGeneration;
    try {
      final response = await _dio.get<List<int>>(
        path,
        options: Options(
          responseType: ResponseType.bytes,
          headers: const <String, String>{'Accept': '*/*'},
        ),
      );
      if (allowRefresh &&
          (response.statusCode == 401 || response.statusCode == 403)) {
        final recovered = await _recoverSession(requestToken, generation);
        if (recovered) {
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

  /// Performs an interactive direct login against
  /// `https://iums.aust.edu/ums-webservice-academic/login`.
  ///
  /// Does not invoke [onSilentLoginAuthFailed] (reserved for background silent
  /// login). Only aborts on `loginAttemptCount >= 3` when the server returns a
  /// valid HTTP 200 integer; otherwise proceeds to `/login`.
  Future<IumsLoginResult> loginWithCredentials({
    required String studentId,
    required String password,
  }) async {
    final id = studentId.trim();
    if (id.isEmpty || password.isEmpty) {
      return const IumsLoginResult(status: IumsLoginStatus.invalidCredentials);
    }

    try {
      // Soft pre-check: abort only when the server clearly reports >= 3 failed
      // attempts (where IUMS may require reCAPTCHA).
      try {
        final attemptRes = await _dio.get<dynamic>(
          IumsEndpoints.loginAttemptCount,
          queryParameters: <String, dynamic>{'username': id},
          options: Options(
            extra: const <String, dynamic>{_skipTokenHeaderKey: true},
            headers: const <String, String>{'Accept': 'application/json'},
          ),
        );
        if (attemptRes.statusCode == 200) {
          final attemptCount = _parseAttemptCount(attemptRes.data);
          if (attemptCount != null && attemptCount >= 3) {
            return IumsLoginResult(
              status: IumsLoginStatus.captchaOrLocked,
              statusCode: attemptRes.statusCode,
            );
          }
        }
      } on DioException catch (error) {
        final status = error.response?.statusCode;
        if (status != null && status >= 500) {
          return IumsLoginResult(
            status: IumsLoginStatus.serverError,
            statusCode: status,
          );
        }
        // Network/non-5xx errors during soft pre-check fall through to /login
        // or get classified cleanly by the /login call below.
      } catch (_) {}

      final basic = 'Basic ${base64Encode(utf8.encode('$id:$password'))}';
      final loginRes = await _dio.get<dynamic>(
        IumsEndpoints.login,
        queryParameters: <String, dynamic>{
          'userId': id,
          'captchaResponse': '',
        },
        options: Options(
          extra: const <String, dynamic>{_skipTokenHeaderKey: true},
          headers: <String, String>{
            'Authorization': basic,
            'Accept': 'application/json',
          },
        ),
      );

      final status = loginRes.statusCode ?? 0;
      final bodyText = _stringifyBody(loginRes.data).toLowerCase();

      if (status == 200) {
        final parsed = _extractAccessToken(loginRes.data);
        if (parsed != null) {
          setAccessToken(parsed.accessToken);
          _silentLoginPaused = false;
          await onTokenRefreshed?.call(parsed.accessToken, parsed.rawJson);
          return IumsLoginResult(
            status: IumsLoginStatus.success,
            accessToken: parsed.accessToken,
            rawTokenJson: parsed.rawJson,
            statusCode: status,
          );
        }
        if (bodyText.contains('captcha')) {
          return IumsLoginResult(
            status: IumsLoginStatus.captchaOrLocked,
            statusCode: status,
          );
        }
        return IumsLoginResult(
          status: IumsLoginStatus.unexpected,
          statusCode: status,
        );
      }

      if (status == 401 || status == 403) {
        if (bodyText.contains('captcha') || bodyText.contains('locked')) {
          return IumsLoginResult(
            status: IumsLoginStatus.captchaOrLocked,
            statusCode: status,
          );
        }
        return IumsLoginResult(
          status: IumsLoginStatus.invalidCredentials,
          statusCode: status,
        );
      }

      if (status >= 500) {
        return IumsLoginResult(
          status: IumsLoginStatus.serverError,
          statusCode: status,
        );
      }

      return IumsLoginResult(
        status: IumsLoginStatus.unexpected,
        statusCode: status,
      );
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (status != null && status >= 500) {
        return IumsLoginResult(
          status: IumsLoginStatus.serverError,
          statusCode: status,
        );
      }
      if (status == 401 || status == 403) {
        return IumsLoginResult(
          status: IumsLoginStatus.invalidCredentials,
          statusCode: status,
        );
      }
      return IumsLoginResult(
        status: IumsLoginStatus.networkError,
        statusCode: status,
      );
    } catch (_) {
      return const IumsLoginResult(status: IumsLoginStatus.unexpected);
    }
  }

  static String _stringifyBody(dynamic data) {
    if (data == null) return '';
    if (data is String) return data;
    try {
      return jsonEncode(data);
    } catch (_) {
      return data.toString();
    }
  }

  /// Performs a single guarded direct login against
  /// `https://iums.aust.edu/ums-webservice-academic/login` (Option A).
  ///
  /// Guardrails:
  /// - Never sends credentials outside `https://iums.aust.edu`.
  /// - Checks `loginAttemptCount` first; aborts if `>= 2` (or unparseable) so
  ///   reCAPTCHA / account lock is never triggered.
  /// - Single attempt only: on 401/403, pauses silent login and notifies
  ///   [onSilentLoginAuthFailed].
  Future<bool> silentLogin({
    String? studentId,
    String? password,
    bool ignorePaused = false,
  }) async {
    final generation = _sessionGeneration;
    if (_silentLoginGeneration == generation) return false;
    if (_silentLoginPaused && !ignorePaused) return false;

    _silentLoginGeneration = generation;
    try {
      String? id = studentId?.trim();
      String? pw = password;
      if (id == null || id.isEmpty || pw == null || pw.isEmpty) {
        final saved = await readSavedCredentials?.call();
        if (saved == null) return false;
        id = saved.studentId.trim();
        pw = saved.password;
      }
      if (id.isEmpty || pw.isEmpty || generation != _sessionGeneration) {
        return false;
      }

      // Pre-flight attempt-count check to avoid triggering reCAPTCHA (>3).
      final attemptRes = await _dio.get<dynamic>(
        IumsEndpoints.loginAttemptCount,
        queryParameters: <String, dynamic>{'username': id},
        options: Options(
          extra: const <String, dynamic>{_skipTokenHeaderKey: true},
          headers: const <String, String>{'Accept': 'application/json'},
        ),
      );
      if (attemptRes.statusCode != 200 || generation != _sessionGeneration) {
        return false;
      }
      final attemptCount = _parseAttemptCount(attemptRes.data);
      if (attemptCount == null || attemptCount > maxSafeAttemptCount) {
        return false;
      }

      final basic = 'Basic ${base64Encode(utf8.encode('$id:$pw'))}';
      final loginRes = await _dio.get<dynamic>(
        IumsEndpoints.login,
        queryParameters: <String, dynamic>{
          'userId': id,
          'captchaResponse': '',
        },
        options: Options(
          extra: const <String, dynamic>{_skipTokenHeaderKey: true},
          headers: <String, String>{
            'Authorization': basic,
            'Accept': 'application/json',
          },
        ),
      );

      if (generation != _sessionGeneration) return false;
      final status = loginRes.statusCode ?? 0;
      if (status == 401 || status == 403) {
        _silentLoginPaused = true;
        await onSilentLoginAuthFailed?.call(status);
        return false;
      }
      if (status != 200) return false;

      final parsed = _extractAccessToken(loginRes.data);
      if (parsed == null) return false;

      _accessToken = parsed.accessToken;
      _silentLoginPaused = false;
      await onTokenRefreshed?.call(parsed.accessToken, parsed.rawJson);
      return true;
    } catch (_) {
      return false;
    } finally {
      if (_silentLoginGeneration == generation) _silentLoginGeneration = null;
    }
  }

  Future<bool> _recoverSession(String? requestToken, int generation) async {
    if (generation != _sessionGeneration) return false;
    final inFlight = _recoveryInFlight;
    if (inFlight != null) {
      return await inFlight && generation == _sessionGeneration;
    }
    if (hasToken && requestToken != _accessToken) return true;

    final recovery = _refreshOrLogin(generation);
    _recoveryInFlight = recovery;
    try {
      return await recovery && generation == _sessionGeneration;
    } finally {
      if (identical(_recoveryInFlight, recovery)) _recoveryInFlight = null;
    }
  }

  Future<bool> _refreshOrLogin(int generation) async {
    if (hasToken && await _tryRefreshToken(generation)) return true;
    if (generation != _sessionGeneration) return false;
    return silentLogin();
  }

  static bool _isAuthEndpoint(String path) {
    return path == IumsEndpoints.refreshToken ||
        path == IumsEndpoints.login ||
        path == IumsEndpoints.loginAttemptCount;
  }

  static int? _parseAttemptCount(dynamic payload) {
    if (payload is int) return payload;
    if (payload is num) return payload.toInt();
    if (payload is String) return int.tryParse(payload.trim());
    return null;
  }

  Future<bool> _tryRefreshToken(int generation) async {
    try {
      final response = await _dio.get<dynamic>(IumsEndpoints.refreshToken);
      if (response.statusCode != 200 || generation != _sessionGeneration) {
        return false;
      }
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
    setAccessToken(null);
    _silentLoginPaused = false;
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

const String _skipTokenHeaderKey = '_skip_token_header';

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

    final skipToken = options.extra[_skipTokenHeaderKey] == true;
    final hasExplicitAuth = options.headers.containsKey('Authorization');
    if (!skipToken && !hasExplicitAuth) {
      final token = getToken();
      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = token;
      }
    }
    handler.next(options);
  }
}

/// Debug-only logger that prints only HTTP method, path, and status code.
/// Never logs headers, Authorization tokens, query params, or request bodies.
class _SafeDebugLogInterceptor extends Interceptor {
  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    debugPrint(
      '[IUMS] ${response.requestOptions.method} '
      '${response.requestOptions.uri.path} -> ${response.statusCode}',
    );
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    debugPrint(
      '[IUMS] ${err.requestOptions.method} '
      '${err.requestOptions.uri.path} -> ERROR (${err.response?.statusCode ?? err.type.name})',
    );
    handler.next(err);
  }
}
