import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../domain/club_models.dart';
import '../domain/coordinator_models.dart';

typedef ClubIdTokenProvider = Future<String?> Function();
typedef IumsTokenReader = String? Function();
typedef IumsSilentReloginFn = Future<bool> Function();

abstract interface class ClubCoordinatorApi {
  Future<ClubInfo> checkCode(String code);
  Future<({ClubInfo club, bool alreadyJoined})> joinClub(
    String code, {
    String? displayName,
    String? studentId,
    String? department,
  });
  Future<List<String>> recoverCoordinatorAccess({
    String? displayName,
    String? department,
  });
  Future<void> syncFollowedClubs(Set<String> clubIds);
  Future<void> leaveClub(String clubId);
  Future<List<CoordinatedClub>> fetchMyClubs();
  Future<PosterUploadResult> uploadPoster({
    required String clubId,
    required Uint8List bytes,
    String filename = 'poster.jpg',
    void Function(double progress)? onProgress,
  });
  Future<ClubPost> createPost({
    required String clubId,
    required ClubPostKind kind,
    required String title,
    required String details,
    required bool hasTime,
    required String place,
    required bool notify,
    required String requestId,
    DateTime? eventAt,
    String? posterId,
  });
  Future<ClubPost> updatePost({
    required String clubId,
    required String postId,
    required String title,
    required String details,
    required bool hasTime,
    required String place,
    DateTime? eventAt,
    String? posterId,
    bool removePoster = false,
  });
  Future<void> removePost({
    required String clubId,
    required String postId,
  });
}

/// Cloudflare Worker client for all club coordinator writes and `/club/mine`.
/// Phones never write club docs directly to Firestore.
class WorkerClubCoordinatorApi implements ClubCoordinatorApi {
  WorkerClubCoordinatorApi({
    Dio? dio,
    String? workerBaseUrl,
    ClubIdTokenProvider? idTokenProvider,
    this._iumsTokenReader,
    this._silentLogin,
    this.isDemo = false,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 25),
                headers: const <String, String>{
                  'Content-Type': 'application/json',
                  'Accept': 'application/json',
                },
                validateStatus: (status) => status != null && status < 600,
              ),
            ),
        _workerBaseUrl = (workerBaseUrl ?? defaultWorkerBaseUrl).trim(),
        _idTokenProvider = idTokenProvider ?? _defaultIdTokenProvider;

  static const String defaultWorkerBaseUrl = String.fromEnvironment(
    'AUST_WORKER_URL',
    defaultValue: 'https://aust-iums-worker.mihanshariful.workers.dev',
  );

  final Dio _dio;
  final String _workerBaseUrl;
  final ClubIdTokenProvider _idTokenProvider;
  final IumsTokenReader? _iumsTokenReader;
  final IumsSilentReloginFn? _silentLogin;
  final bool isDemo;

  static Future<String?> _defaultIdTokenProvider() async {
    if (Firebase.apps.isEmpty) return null;
    final auth = FirebaseAuth.instance;
    var user = auth.currentUser;
    if (user == null) {
      final cred = await auth.signInAnonymously();
      user = cred.user;
    }
    return user?.getIdToken();
  }

  String _endpoint(String path) =>
      '${_workerBaseUrl.replaceAll(RegExp(r'/+$'), '')}$path';

  Future<String> _requireToken() async {
    final token = await _idTokenProvider();
    if (token == null || token.trim().isEmpty) {
      throw const ClubApiException(
        message:
            'Could not verify your session. Check your connection and try again.',
        statusCode: 401,
      );
    }
    return token.trim();
  }

  ClubCodeException _parseCodeError(Response<dynamic> res) {
    final code = res.statusCode ?? 0;
    final map = res.data is Map ? res.data as Map<dynamic, dynamic> : const {};
    final errCode = (map['code'] ?? '').toString().trim();
    final serverMsg = (map['error'] ?? '').toString().trim();
    final triesRaw = map['triesLeft'];
    final triesLeft = triesRaw is int ? triesRaw : null;
    final resetRaw = (map['resetAt'] ?? '').toString().trim();
    final resetAt =
        resetRaw.isNotEmpty ? DateTime.tryParse(resetRaw)?.toLocal() : null;

    if (code == 429 || errCode == 'rate_limited') {
      return ClubCodeException(
        message: serverMsg.isNotEmpty
            ? serverMsg
            : 'Too many wrong codes. Try again later.',
        kind: ClubCodeErrorKind.rateLimited,
        triesLeft: 0,
        resetAt: resetAt,
      );
    }
    if (errCode == 'invalid_format') {
      return ClubCodeException(
        message:
            serverMsg.isNotEmpty ? serverMsg : 'Enter a 6-character club code.',
        kind: ClubCodeErrorKind.invalidFormat,
      );
    }
    return ClubCodeException(
      message: serverMsg.isNotEmpty ? serverMsg : 'This code did not work.',
      kind: ClubCodeErrorKind.wrongCode,
      triesLeft: triesLeft,
      resetAt: resetAt,
    );
  }

  String _errorMessage(Response<dynamic> res, String fallback) {
    final map = res.data is Map ? res.data as Map<dynamic, dynamic> : const {};
    final msg = (map['error'] ?? '').toString().trim();
    if (msg.isNotEmpty) return msg;
    return '$fallback (HTTP ${res.statusCode ?? 0})';
  }

  Future<Response<dynamic>> _withIumsSession(
    Future<Response<dynamic>> Function(String token) send,
  ) async {
    var token = _iumsTokenReader?.call()?.trim() ?? '';
    if (token.isEmpty && _silentLogin != null && await _silentLogin()) {
      token = _iumsTokenReader?.call()?.trim() ?? '';
    }
    if (token.isEmpty) {
      throw const ClubApiException(
        message: 'Sign in to IUMS to sync your coordinator access.',
        statusCode: 401,
      );
    }
    final response = await send(token);
    final data = response.data;
    if (response.statusCode == 401 &&
        data is Map &&
        data['code'] == 'iums_token_invalid' &&
        _silentLogin != null &&
        await _silentLogin()) {
      final refreshed = _iumsTokenReader?.call()?.trim() ?? '';
      if (refreshed.isNotEmpty && refreshed != token) return send(refreshed);
    }
    return response;
  }

  @override
  Future<ClubInfo> checkCode(String code) async {
    final token = await _requireToken();
    try {
      final res = await _dio.post<dynamic>(
        _endpoint('/club/check-code'),
        data: <String, dynamic>{'code': code.trim().toUpperCase()},
        options: Options(
            headers: <String, String>{'Authorization': 'Bearer $token'}),
      );
      if ((res.statusCode ?? 0) != 200 || res.data is! Map) {
        throw _parseCodeError(res);
      }
      final clubMap = (res.data as Map<dynamic, dynamic>)['club'];
      if (clubMap is! Map) {
        throw const ClubCodeException(
          message: 'Unexpected response from server.',
          kind: ClubCodeErrorKind.network,
        );
      }
      return ClubInfo.fromMap(
        (clubMap['id'] ?? '').toString(),
        Map<String, dynamic>.from(clubMap),
      );
    } on ClubCodeException {
      rethrow;
    } on DioException {
      throw const ClubCodeException(
        message:
            'Could not reach the server. Check your internet and try again.',
        kind: ClubCodeErrorKind.network,
      );
    }
  }

  @override
  Future<({ClubInfo club, bool alreadyJoined})> joinClub(
    String code, {
    String? displayName,
    String? studentId,
    String? department,
  }) async {
    final token = await _requireToken();
    try {
      final res = await _withIumsSession((iumsToken) => _dio.post<dynamic>(
            _endpoint('/club/join'),
            data: <String, dynamic>{
              'code': code.trim().toUpperCase(),
              if (displayName != null && displayName.trim().isNotEmpty)
                'displayName': displayName.trim(),
              if (department != null && department.trim().isNotEmpty)
                'department': department.trim(),
            },
            options: Options(
              headers: <String, String>{
                'Authorization': 'Bearer $token',
                'X-IUMS-Token': iumsToken,
              },
            ),
          ));
      if ((res.statusCode ?? 0) != 200 || res.data is! Map) {
        final error = res.data;
        if (res.statusCode == 401 ||
            res.statusCode == 503 ||
            (error is Map && error['code'] == 'missing_iums_token')) {
          throw ClubApiException(
            message: _errorMessage(
                res, 'Could not link this club to your IUMS account'),
            statusCode: res.statusCode ?? 0,
          );
        }
        throw _parseCodeError(res);
      }
      final data = res.data as Map<dynamic, dynamic>;
      final clubMap = data['club'];
      if (clubMap is! Map) {
        throw const ClubCodeException(
          message: 'Unexpected response from server.',
          kind: ClubCodeErrorKind.network,
        );
      }
      return (
        club: ClubInfo.fromMap(
          (clubMap['id'] ?? '').toString(),
          Map<String, dynamic>.from(clubMap),
        ),
        alreadyJoined: data['alreadyJoined'] == true,
      );
    } on ClubCodeException {
      rethrow;
    } on DioException {
      throw const ClubCodeException(
        message:
            'Could not reach the server. Check your internet and try again.',
        kind: ClubCodeErrorKind.network,
      );
    }
  }

  @override
  Future<List<String>> recoverCoordinatorAccess({
    String? displayName,
    String? department,
  }) async {
    if (isDemo) return const <String>[];
    final token = await _idTokenProvider();
    if (token == null || token.trim().isEmpty) {
      return const <String>[];
    }
    final payload = <String, dynamic>{
      if (displayName != null && displayName.trim().isNotEmpty)
        'displayName': displayName.trim(),
      if (department != null && department.trim().isNotEmpty)
        'department': department.trim(),
    };

    Future<Response<dynamic>> send(String currentIumsToken) {
      return _dio.post<dynamic>(
        _endpoint('/club/recover'),
        data: payload,
        options: Options(
          headers: <String, String>{
            'Authorization': 'Bearer ${token.trim()}',
            'X-IUMS-Token': currentIumsToken,
          },
        ),
      );
    }

    try {
      final res = await _withIumsSession(send);
      if ((res.statusCode ?? 0) != 200 || res.data is! Map) {
        throw ClubApiException(
          message: _errorMessage(res, 'Could not restore club access'),
          statusCode: res.statusCode ?? 0,
        );
      }
      final rawIds = (res.data as Map<dynamic, dynamic>)['recoveredClubIds'];
      if (rawIds is! List) return const <String>[];
      return rawIds
          .map((e) => e.toString().trim().toLowerCase())
          .where((e) => e.isNotEmpty)
          .toList(growable: false);
    } on ClubApiException {
      rethrow;
    } on DioException {
      throw const ClubApiException(
        message: 'Could not reach the server to restore club access.',
      );
    }
  }

  @override
  Future<void> syncFollowedClubs(Set<String> clubIds) async {
    if (isDemo) return;
    try {
      final token = await _idTokenProvider();
      if (token == null || token.trim().isEmpty) return;
      final cleanIds = clubIds
          .map((id) => id.trim().toLowerCase())
          .where((id) => id.isNotEmpty)
          .toList(growable: false);
      await _dio.post<dynamic>(
        _endpoint('/club/follow-sync'),
        data: <String, dynamic>{'followedClubIds': cleanIds},
        options: Options(
          headers: <String, String>{'Authorization': 'Bearer ${token.trim()}'},
        ),
      );
    } catch (_) {
      // Best-effort follower count sync; never interrupt student UX.
    }
  }

  @override
  Future<void> leaveClub(String clubId) async {
    final token = await _requireToken();
    final res = await _dio.post<dynamic>(
      _endpoint('/club/leave'),
      data: <String, dynamic>{'clubId': clubId.trim().toLowerCase()},
      options:
          Options(headers: <String, String>{'Authorization': 'Bearer $token'}),
    );
    if ((res.statusCode ?? 0) != 200) {
      throw ClubApiException(
        message: _errorMessage(res, 'Could not leave club'),
        statusCode: res.statusCode ?? 0,
      );
    }
  }

  @override
  Future<List<CoordinatedClub>> fetchMyClubs() async {
    if (isDemo) return const <CoordinatedClub>[];
    final token = await _idTokenProvider();
    if (token == null || token.trim().isEmpty) {
      return const <CoordinatedClub>[];
    }
    final res = await _dio.get<dynamic>(
      _endpoint('/club/mine'),
      options: Options(
        headers: <String, String>{'Authorization': 'Bearer ${token.trim()}'},
      ),
    );
    if ((res.statusCode ?? 0) != 200 || res.data is! Map) {
      throw ClubApiException(
        message: _errorMessage(res, 'Could not load your clubs'),
        statusCode: res.statusCode ?? 0,
      );
    }
    final rawClubs = (res.data as Map<dynamic, dynamic>)['clubs'];
    if (rawClubs is! List) return const <CoordinatedClub>[];
    final out = <CoordinatedClub>[];
    for (final entry in rawClubs) {
      if (entry is! Map) continue;
      final clubMap = Map<String, dynamic>.from(entry);
      final clubId = (clubMap['id'] ?? '').toString().trim().toLowerCase();
      final club = ClubInfo.fromMap(clubId, clubMap);
      final joinedAt = DateTime.tryParse((clubMap['joinedAt'] ?? '').toString())
              ?.toLocal() ??
          DateTime.now();
      final rawPosts = clubMap['posts'];
      final posts = <CoordinatorPost>[];
      if (rawPosts is List) {
        for (final p in rawPosts) {
          if (p is! Map) continue;
          final postMap = Map<String, dynamic>.from(p);
          final post = ClubPost.fromMap(
            (postMap['id'] ?? '').toString(),
            clubId,
            postMap,
          );
          posts.add(CoordinatorPost(post: post, mine: postMap['mine'] == true));
        }
      }
      out.add(CoordinatedClub(club: club, joinedAt: joinedAt, posts: posts));
    }
    return out;
  }

  @override
  Future<PosterUploadResult> uploadPoster({
    required String clubId,
    required Uint8List bytes,
    String filename = 'poster.jpg',
    void Function(double progress)? onProgress,
  }) async {
    final token = await _requireToken();
    final cleanClubId = clubId.trim().toLowerCase();
    final formData = FormData.fromMap(<String, dynamic>{
      'clubId': cleanClubId,
      'file': MultipartFile.fromBytes(bytes, filename: filename),
    });

    final res = await _dio.post<dynamic>(
      _endpoint('/club/posters/upload'),
      data: formData,
      options: Options(
        headers: <String, String>{
          'Authorization': 'Bearer $token',
          'Content-Type': 'multipart/form-data',
        },
      ),
      onSendProgress: (sent, total) {
        if (onProgress != null && total > 0) {
          onProgress((sent / total).clamp(0.0, 1.0));
        }
      },
    );
    final code = res.statusCode ?? 0;
    if (code == 403) {
      throw CoordinatorAccessRevokedException(clubId: cleanClubId);
    }
    if (code != 200 || res.data is! Map) {
      throw ClubApiException(
        message: _errorMessage(res, 'Could not upload poster'),
        statusCode: code,
      );
    }
    final data = res.data as Map<dynamic, dynamic>;
    final posterId = (data['posterId'] ?? '').toString().trim();
    final posterUrl = (data['posterUrl'] ?? '').toString().trim();
    if (posterId.isEmpty || posterUrl.isEmpty) {
      throw const ClubApiException(
          message: 'Poster upload response incomplete.');
    }
    return PosterUploadResult(posterId: posterId, posterUrl: posterUrl);
  }

  @override
  Future<ClubPost> createPost({
    required String clubId,
    required ClubPostKind kind,
    required String title,
    required String details,
    required bool hasTime,
    required String place,
    required bool notify,
    required String requestId,
    DateTime? eventAt,
    String? posterId,
  }) async {
    final token = await _requireToken();
    final cleanClubId = clubId.trim().toLowerCase();
    final res = await _dio.post<dynamic>(
      _endpoint('/club/posts'),
      data: <String, dynamic>{
        'clubId': cleanClubId,
        'kind': kind == ClubPostKind.poster ? 'poster' : 'announcement',
        'title': title.trim(),
        'details': details.trim(),
        'eventAt': eventAt?.toUtc().toIso8601String(),
        'hasTime': eventAt != null && hasTime,
        'place': place.trim(),
        if (posterId != null && posterId.isNotEmpty) 'posterId': posterId,
        'notify': notify,
        'requestId': requestId.trim(),
      },
      options:
          Options(headers: <String, String>{'Authorization': 'Bearer $token'}),
    );
    final code = res.statusCode ?? 0;
    if (code == 403) {
      throw CoordinatorAccessRevokedException(clubId: cleanClubId);
    }
    if (code != 200 || res.data is! Map) {
      throw ClubApiException(
        message: _errorMessage(res, 'Could not publish post'),
        statusCode: code,
      );
    }
    final postMap = (res.data as Map<dynamic, dynamic>)['post'];
    if (postMap is! Map) {
      throw const ClubApiException(
          message: 'Server response missing post data.');
    }
    return ClubPost.fromMap(
      (postMap['id'] ?? '').toString(),
      cleanClubId,
      Map<String, dynamic>.from(postMap),
    );
  }

  @override
  Future<ClubPost> updatePost({
    required String clubId,
    required String postId,
    required String title,
    required String details,
    required bool hasTime,
    required String place,
    DateTime? eventAt,
    String? posterId,
    bool removePoster = false,
  }) async {
    final token = await _requireToken();
    final cleanClubId = clubId.trim().toLowerCase();
    final res = await _dio.post<dynamic>(
      _endpoint('/club/posts/update'),
      data: <String, dynamic>{
        'clubId': cleanClubId,
        'postId': postId.trim(),
        'title': title.trim(),
        'details': details.trim(),
        'eventAt': eventAt?.toUtc().toIso8601String(),
        'hasTime': eventAt != null && hasTime,
        'place': place.trim(),
        if (posterId != null && posterId.isNotEmpty) 'posterId': posterId,
        if (removePoster) 'removePoster': true,
      },
      options:
          Options(headers: <String, String>{'Authorization': 'Bearer $token'}),
    );
    final code = res.statusCode ?? 0;
    if (code == 403) {
      throw CoordinatorAccessRevokedException(clubId: cleanClubId);
    }
    if (code != 200 || res.data is! Map) {
      throw ClubApiException(
        message: _errorMessage(res, 'Could not update post'),
        statusCode: code,
      );
    }
    final postMap = (res.data as Map<dynamic, dynamic>)['post'];
    if (postMap is! Map) {
      throw const ClubApiException(
          message: 'Server response missing post data.');
    }
    return ClubPost.fromMap(
      (postMap['id'] ?? '').toString(),
      cleanClubId,
      Map<String, dynamic>.from(postMap),
    );
  }

  @override
  Future<void> removePost({
    required String clubId,
    required String postId,
  }) async {
    final token = await _requireToken();
    final cleanClubId = clubId.trim().toLowerCase();
    final res = await _dio.post<dynamic>(
      _endpoint('/club/posts/remove'),
      data: <String, dynamic>{
        'clubId': cleanClubId,
        'postId': postId.trim(),
      },
      options:
          Options(headers: <String, String>{'Authorization': 'Bearer $token'}),
    );
    final code = res.statusCode ?? 0;
    if (code == 403) {
      throw CoordinatorAccessRevokedException(clubId: cleanClubId);
    }
    if (code != 200) {
      throw ClubApiException(
        message: _errorMessage(res, 'Could not remove post'),
        statusCode: code,
      );
    }
  }
}
