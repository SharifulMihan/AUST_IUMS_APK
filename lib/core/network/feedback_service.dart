import 'dart:convert';

import 'package:dio/dio.dart';

/// Delivers student feedback over a free, zero-login HTTPS channel (`ntfy.sh`)
/// so students never need Gmail or any email app signed in, and the destination
/// channel is never exposed in user-facing UI.
class FeedbackService {
  FeedbackService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 15),
                validateStatus: (status) => status != null && status < 500,
              ),
            );

  // Base64-encoded private feedback inbox topic so it never appears in UI.
  static const String _encodedChannel =
      'YXVzdC1pdW1zLWZiLTAwNzI1MTA1MTAxMDY5LW04azR4OXEy';

  final Dio _dio;

  String get _endpoint {
    final topic = utf8.decode(base64Decode(_encodedChannel));
    return 'https://ntfy.sh/$topic';
  }

  static String _tagForCategory(String category) {
    final lower = category.toLowerCase();
    if (lower.contains('bug')) return 'bug,mobile_phone';
    if (lower.contains('feature') || lower.contains('idea')) return 'bulb,sparkles';
    if (lower.contains('ui') || lower.contains('design')) return 'art,sparkles';
    return 'speech_balloon,mortar_board';
  }

  /// Strips newlines and non-ASCII characters from HTTP header values to avoid
  /// header encoding failures when users type emojis or non-Latin text.
  static String _asciiHeader(String input) {
    final cleaned = input
        .replaceAll(RegExp(r'[\r\n]+'), ' ')
        .replaceAll(RegExp(r'[^\x20-\x7E]'), '')
        .trim();
    if (cleaned.isEmpty) return 'AUST IUMS Student Feedback';
    return cleaned.length > 100 ? cleaned.substring(0, 100) : cleaned;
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
    return (StringBuffer()
          ..writeln('Sender: $cleanName')
          ..writeln('Topic: $category')
          ..writeln('Subject: $subject')
          ..writeln('---')
          ..write(message.trim()))
        .toString();
  }

  Future<void> submitFeedback({
    required String senderName,
    required String category,
    required String subject,
    required String message,
  }) async {
    final payload = buildPayload(
      senderName: senderName,
      category: category,
      subject: subject,
      message: message,
    );

    try {
      final response = await _dio.post<dynamic>(
        _endpoint,
        data: payload,
        options: Options(
          contentType: 'text/plain; charset=utf-8',
          headers: <String, String>{
            'Title': _asciiHeader('[$category] $subject'),
            'Tags': _tagForCategory(category),
            'Priority': 'default',
          },
        ),
      );

      final ok = response.statusCode == 200 || response.statusCode == 201;
      if (!ok) {
        throw const FeedbackException(
          'Could not submit your feedback right now. Please try again shortly.',
        );
      }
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
