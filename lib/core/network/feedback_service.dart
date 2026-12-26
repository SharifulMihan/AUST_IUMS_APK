import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

typedef FeedbackIdTokenProvider = Future<String?> Function();

/// Delivers student feedback through the authenticated Cloudflare Worker
/// (`POST /feedback`) so no destination topic or secret is ever embedded in
/// the client APK.
class FeedbackService {
  FeedbackService({
    Dio? dio,
    String? workerBaseUrl,
    FeedbackIdTokenProvider? idTokenProvider,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 15),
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
  final FeedbackIdTokenProvider _idTokenProvider;

  static Future<String?> _defaultIdTokenProvider() async {
    if (Firebase.apps.isEmpty) return null;
    final auth = FirebaseAuth.instance;
    var user = auth.currentUser;
    if (user == null) {
      final cred = await auth.signInAnonymously();
      user = cred.user;
    }
    if (user == null) return null;
    return user.getIdToken();
  }

  /// Builds a privacy-preserving feedback payload containing only the sender's
  /// display name (never their university email or student ID).
  static String buildPayload({
    required String senderName,
    required String category,
    required String subject,
    required String message,
  }) {
    final cleanName =
        senderName.trim().isNotEmpty ? senderName.trim() : 'AUST Student';
    final cleanCategory = category.trim().isNotEmpty ? category.trim() : 'General';
    final cleanMessage = message
        .trim()
        .replaceAll('\r\n', '\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n');
    return (StringBuffer()
          ..writeln('Sender: $cleanName')
          ..writeln('Category: $cleanCategory')
          ..writeln()
          ..write(cleanMessage))
        .toString();
  }

  Future<void> submitFeedback({
    required String senderName,
    required String category,
    required String subject,
    required String message,
  }) async {
    final uri = Uri.tryParse(_workerBaseUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const FeedbackException(
        'Feedback service address is invalid. Please update the app.',
      );
    }

    final cleanName =
        senderName.trim().isNotEmpty ? senderName.trim() : 'AUST Student';
    final cleanCategory = category.trim().isNotEmpty ? category.trim() : 'General';
    final cleanSubject = subject.trim();
    final cleanMessage = message.trim();

    try {
      final idToken = await _idTokenProvider();
      if (idToken == null || idToken.trim().isEmpty) {
        throw const FeedbackException(
          'Could not verify your session to send feedback. Please try again.',
        );
      }

      final endpoint =
          '${_workerBaseUrl.replaceAll(RegExp(r'/+$'), '')}/feedback';
      final response = await _dio.post<dynamic>(
        endpoint,
        data: <String, String>{
          'senderName': cleanName,
          'category': cleanCategory,
          'subject': cleanSubject,
          'message': cleanMessage,
        },
        options: Options(
          contentType: 'application/json',
          headers: <String, String>{
            'Authorization': 'Bearer ${idToken.trim()}',
          },
        ),
      );

      final status = response.statusCode ?? 0;
      if (status == 200 || status == 201) return;
      if (status == 429) {
        throw const FeedbackException(
          'Daily feedback limit reached. Please try again tomorrow.',
        );
      }
      if (status == 400) {
        throw const FeedbackException(
          'Please check your feedback subject and message length and try again.',
        );
      }
      throw const FeedbackException(
        'Could not submit your feedback right now. Please try again shortly.',
      );
    } on FeedbackException {
      rethrow;
    } catch (_) {
      throw const FeedbackException(
        'Network error while sending feedback. Please check your internet connection and retry.',
      );
    }
  }
}

class FeedbackException implements Exception {
  const FeedbackException(this.message);
  final String message;

  @override
  String toString() => message;
}
