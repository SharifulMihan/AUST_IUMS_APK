import '../identity/section_key.dart';
import '../notifications/notification_channels.dart';

/// Canonical FCM topic names and push message types for Amraust.
abstract final class TopicNames {
  /// Receives public data updates and broadcasts filtered by the app session.
  static const String allUsers = 'all_users';

  static final RegExp _clubIdRe = RegExp(r'^[a-z0-9_-]{2,32}$');

  /// Per-section topic subscribed when identity is known (`sec_<sectionKey>`).
  static String? forSection(String? sectionKey) {
    final clean = sectionKey?.trim().toLowerCase() ?? '';
    if (!SectionKey.isValid(clean)) return null;
    return 'sec_$clean';
  }

  /// Per-club topic subscribed when the student follows a club (`club_<clubId>`).
  static String? forClub(String? clubId) {
    final clean = clubId?.trim().toLowerCase() ?? '';
    if (!_clubIdRe.hasMatch(clean)) return null;
    return 'club_$clean';
  }
}

/// Canonical `data.type` values carried in FCM messages.
abstract final class PushMessageTypes {
  static const String notice = 'notice';
  static const String quizNew = 'quiz_new';
  static const String quizWithdrawn = 'quiz_withdrawn';
  static const String dataUpdated = 'data_updated';
  static const String messagesUpdated = 'messages_updated';
  static const String syncNudge = 'sync_nudge';
  static const String paymentDue = 'payment_due';
  static const String clubPost = 'club_post';
  static const String appUpdate = 'app_update';
}

/// Pure deep-link and channel routing logic for FCM payloads and local
/// notification tap payloads.
abstract final class PushDeepLink {
  static final RegExp _clubIdRe = RegExp(r'^[a-z0-9_-]{2,32}$');
  static final RegExp _postIdRe = RegExp(r'^[a-zA-Z0-9_-]{4,64}$');
  static final RegExp _clubPostRouteRe = RegExp(
    r'^/clubs/[a-z0-9_-]{2,32}/posts/[a-zA-Z0-9_-]{4,64}$',
  );

  static String channelForType(String type) {
    return switch (type) {
      PushMessageTypes.notice => NotificationChannels.noticesId,
      PushMessageTypes.quizNew ||
      PushMessageTypes.quizWithdrawn =>
        NotificationChannels.quizzesId,
      PushMessageTypes.paymentDue => NotificationChannels.paymentsId,
      PushMessageTypes.clubPost => NotificationChannels.clubsId,
      PushMessageTypes.syncNudge ||
      PushMessageTypes.dataUpdated ||
      PushMessageTypes.messagesUpdated ||
      PushMessageTypes.appUpdate =>
        NotificationChannels.syncId,
      _ => NotificationChannels.noticesId,
    };
  }

  static const Set<String> _allowedExplicitRoutes = <String>{
    '/home',
    '/routine',
    '/all-routines',
    '/exams',
    '/quizzes',
    '/results',
    '/payments',
    '/notices',
    '/clubs',
    '/clubs/follow',
    '/bus',
    '/notifications',
    '/whats-new',
    '/profile',
    '/settings',
    '/holidays',
    '/more',
  };

  static String? _sanitizeExplicitRoute(String raw) {
    final trimmed = raw.trim();
    if (!trimmed.startsWith('/') || trimmed.startsWith('//')) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.hasScheme || uri.hasAuthority) return null;
    if (_allowedExplicitRoutes.contains(uri.path) ||
        _clubPostRouteRe.hasMatch(uri.path)) {
      return trimmed;
    }
    return null;
  }

  /// Resolves a GoRouter destination path from an FCM `data` map, or `null`
  /// for silent messages that should not navigate.
  static String? resolveFromData(Map<String, dynamic> data) {
    final type = (data['type'] ?? '').toString().trim().toLowerCase();
    switch (type) {
      case PushMessageTypes.notice:
        return '/notices';
      case PushMessageTypes.quizWithdrawn:
        return null;
      case PushMessageTypes.quizNew:
        final quizId = (data['quizId'] ?? data['id'] ?? '').toString().trim();
        if (quizId.isNotEmpty) {
          return '/home?quiz=${Uri.encodeQueryComponent(quizId)}';
        }
        return '/home';
      case PushMessageTypes.paymentDue:
        return '/payments';
      case PushMessageTypes.clubPost:
        final clubId = (data['clubId'] ?? '').toString().trim().toLowerCase();
        final postId = (data['postId'] ?? '').toString().trim();
        if (_clubIdRe.hasMatch(clubId) && _postIdRe.hasMatch(postId)) {
          return '/clubs/$clubId/posts/$postId';
        }
        return '/clubs';
      case PushMessageTypes.appUpdate:
        return '/whats-new';
      case PushMessageTypes.syncNudge:
        return '/home';
      case PushMessageTypes.dataUpdated:
      case PushMessageTypes.messagesUpdated:
        return null;
      default:
        final explicitRoute = (data['route'] ?? '').toString();
        return _sanitizeExplicitRoute(explicitRoute);
    }
  }

  /// Resolves a GoRouter destination path from a local notification string
  /// payload (e.g. `route:/notices`, `quiz:q123`, `exam:spring26_midterm`,
  /// `payment:due_1`, `club_post:austpic:p123`).
  static String? resolveFromLocalPayload(String? payload) {
    final raw = payload?.trim() ?? '';
    if (raw.isEmpty) return null;
    if (raw.startsWith('/')) return _sanitizeExplicitRoute(raw);
    if (raw.startsWith('route:')) {
      final route = raw.substring('route:'.length).trim();
      return _sanitizeExplicitRoute(route);
    }
    if (raw.startsWith('club_post:')) {
      final parts = raw.substring('club_post:'.length).split(':');
      if (parts.length == 2) {
        final clubId = parts[0].trim().toLowerCase();
        final postId = parts[1].trim();
        if (_clubIdRe.hasMatch(clubId) && _postIdRe.hasMatch(postId)) {
          return '/clubs/$clubId/posts/$postId';
        }
      }
      return '/clubs';
    }
    if (raw.startsWith('quiz:')) {
      final id = raw.substring('quiz:'.length).trim();
      return id.isNotEmpty
          ? '/home?quiz=${Uri.encodeQueryComponent(id)}'
          : '/home';
    }
    if (raw.startsWith('bus:')) return '/bus';
    if (raw.startsWith('exam:')) return '/exams';
    if (raw.startsWith('payment:')) return '/payments';
    if (raw.startsWith('student_ann:')) {
      final parts = raw.substring('student_ann:'.length).split(':');
      if (parts.length >= 3) {
        final route = parts.sublist(2).join(':').trim();
        final sanitized = _sanitizeExplicitRoute(route);
        if (sanitized != null) {
          final uri = Uri.parse(sanitized);
          return uri
              .replace(
                queryParameters: <String, String>{
                  ...uri.queryParameters,
                  'direct': '1',
                },
              )
              .toString();
        }
      }
      return '/notifications';
    }
    if (raw == 'student-test') return '/notifications';
    if (raw.startsWith('student:')) {
      final rest = raw.substring('student:'.length);
      final sep = rest.indexOf(':');
      if (sep != -1) {
        final route = rest.substring(sep + 1).trim();
        final sanitized = _sanitizeExplicitRoute(route);
        if (sanitized != null) {
          final uri = Uri.parse(sanitized);
          return uri
              .replace(
                queryParameters: <String, String>{
                  ...uri.queryParameters,
                  'direct': '1',
                },
              )
              .toString();
        }
      }
      return '/notifications';
    }
    if (raw.startsWith('notice:')) return '/notices';
    return null;
  }
}
