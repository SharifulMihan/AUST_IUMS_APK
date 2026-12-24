import '../identity/section_key.dart';
import '../notifications/notification_channels.dart';

/// Canonical FCM topic names and push message types for AUST IUMS v2.0.
abstract final class TopicNames {
  /// Subscribed on first launch even when logged out (notices, data updates, sync nudges).
  static const String allUsers = 'all_users';

  /// Per-section topic subscribed when identity is known (`sec_<sectionKey>`).
  static String? forSection(String? sectionKey) {
    final clean = sectionKey?.trim().toLowerCase() ?? '';
    if (!SectionKey.isValid(clean)) return null;
    return 'sec_$clean';
  }
}

/// Canonical `data.type` values carried in FCM messages.
abstract final class PushMessageTypes {
  static const String notice = 'notice';
  static const String quizNew = 'quiz_new';
  static const String quizWithdrawn = 'quiz_withdrawn';
  static const String dataUpdated = 'data_updated';
  static const String syncNudge = 'sync_nudge';
  static const String paymentDue = 'payment_due';
}

/// Pure deep-link and channel routing logic for FCM payloads and local
/// notification tap payloads.
abstract final class PushDeepLink {
  static String channelForType(String type) {
    return switch (type) {
      PushMessageTypes.notice => NotificationChannels.noticesId,
      PushMessageTypes.quizNew ||
      PushMessageTypes.quizWithdrawn =>
        NotificationChannels.quizzesId,
      PushMessageTypes.paymentDue => NotificationChannels.paymentsId,
      PushMessageTypes.syncNudge ||
      PushMessageTypes.dataUpdated =>
        NotificationChannels.syncId,
      _ => NotificationChannels.noticesId,
    };
  }

  static const Set<String> _allowedExplicitRoutes = <String>{
    '/home',
    '/routine',
    '/all-routines',
    '/exams',
    '/results',
    '/payments',
    '/notices',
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
    if (!_allowedExplicitRoutes.contains(uri.path)) return null;
    return trimmed;
  }

  /// Resolves a GoRouter destination path from an FCM `data` map, or `null`
  /// for silent messages that should not navigate.
  static String? resolveFromData(Map<String, dynamic> data) {
    final type = (data['type'] ?? '').toString().trim().toLowerCase();
    switch (type) {
      case PushMessageTypes.notice:
        return '/notices';
      case PushMessageTypes.quizNew:
      case PushMessageTypes.quizWithdrawn:
        final quizId = (data['quizId'] ?? data['id'] ?? '').toString().trim();
        if (quizId.isNotEmpty) {
          return '/home?quiz=${Uri.encodeQueryComponent(quizId)}';
        }
        return '/home';
      case PushMessageTypes.paymentDue:
        return '/payments';
      case PushMessageTypes.syncNudge:
        return '/home';
      case PushMessageTypes.dataUpdated:
        return null;
      default:
        final explicitRoute = (data['route'] ?? '').toString();
        return _sanitizeExplicitRoute(explicitRoute);
    }
  }

  /// Resolves a GoRouter destination path from a local notification string
  /// payload (e.g. `route:/notices`, `quiz:q123`, `exam:spring26_midterm`,
  /// `payment:due_1`).
  static String? resolveFromLocalPayload(String? payload) {
    final raw = payload?.trim() ?? '';
    if (raw.isEmpty) return null;
    if (raw.startsWith('/')) return raw;
    if (raw.startsWith('route:')) {
      final route = raw.substring('route:'.length).trim();
      return route.startsWith('/') ? route : null;
    }
    if (raw.startsWith('quiz:')) {
      final id = raw.substring('quiz:'.length).trim();
      return id.isNotEmpty
          ? '/home?quiz=${Uri.encodeQueryComponent(id)}'
          : '/home';
    }
    if (raw.startsWith('exam:')) return '/exams';
    if (raw.startsWith('payment:')) return '/payments';
    if (raw.startsWith('notice:')) return '/notices';
    return null;
  }
}
