import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../firebase_options.dart';
import '../notifications/exam_notification_service.dart';
import '../remote_config/data_manifest_service.dart';
import '../storage/app_preferences.dart';
import 'topic_names.dart';

/// Top-level background FCM entrypoint registered in `main.dart`.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
  } catch (_) {}

  final type = (message.data['type'] ?? '').toString().trim().toLowerCase();
  if (type == PushMessageTypes.dataUpdated) {
    try {
      final sp = await SharedPreferences.getInstance();
      final prefs = AppPreferences(sp);
      await DataManifestService(prefs: prefs).refresh(force: true);
    } catch (_) {}
  }
}

/// Abstract topic subscriber so unit tests can verify subscribe/unsubscribe
/// transitions without needing a live Play Services FCM backend.
abstract interface class PushTopicTransport {
  Future<String?> getToken();
  Future<void> subscribeToTopic(String topic);
  Future<void> unsubscribeFromTopic(String topic);
}

class FirebasePushTopicTransport implements PushTopicTransport {
  FirebasePushTopicTransport({FirebaseMessaging? messaging})
      : _messaging = messaging ?? FirebaseMessaging.instance;

  final FirebaseMessaging _messaging;

  @override
  Future<String?> getToken() {
    // Standard Android FCM registration (FID-based register() requires opt-in manifest flag).
    // ignore: deprecated_member_use
    return _messaging.getToken();
  }

  @override
  Future<void> subscribeToTopic(String topic) =>
      _messaging.subscribeToTopic(topic);

  @override
  Future<void> unsubscribeFromTopic(String topic) =>
      _messaging.unsubscribeFromTopic(topic);
}

/// Result of evaluating an incoming foreground FCM message against user
/// preferences and creator self-suppression rules.
@immutable
class ForegroundPushDecision {
  const ForegroundPushDecision({
    required this.shouldDisplay,
    required this.shouldRefreshData,
    required this.channelId,
    this.title = '',
    this.body = '',
    this.deepLinkRoute,
  });

  final bool shouldDisplay;
  final bool shouldRefreshData;
  final String channelId;
  final String title;
  final String body;
  final String? deepLinkRoute;
}

/// Manages FCM topic subscriptions, foreground display, background data
/// refreshes, creator self-suppression, and deep-link routing.
class PushService {
  PushService({
    required this._notificationService,
    this._prefs,
    this._transport,
    String? Function()? currentUidProvider,
    this._onNavigateRoute,
    this._onDataUpdated,
    this._onFcmUnavailable,
  }) : _currentUidProvider = currentUidProvider ?? _defaultCurrentUid;

  final ExamNotificationService _notificationService;
  final AppPreferences? _prefs;
  PushTopicTransport? _transport;
  final String? Function() _currentUidProvider;
  void Function(String route)? _onNavigateRoute;
  Future<void> Function()? _onDataUpdated;
  void Function()? _onFcmUnavailable;

  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onOpenedAppSub;
  StreamSubscription<String>? _onTokenRefreshSub;
  String? _lastSectionKey;
  Set<String>? _lastFollowedClubIds;
  NotificationPreferences? _lastPrefs;
  bool _initialized = false;
  bool _fcmAvailable = true;

  bool get isFcmAvailable => _fcmAvailable;

  @visibleForTesting
  String? get debugLastSectionKey => _lastSectionKey;

  static String? _defaultCurrentUid() {
    try {
      if (Firebase.apps.isEmpty) return null;
      return FirebaseAuth.instance.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  PushTopicTransport? _resolveTransport() {
    if (_transport != null) return _transport;
    try {
      if (Firebase.apps.isEmpty) return null;
      _transport = FirebasePushTopicTransport();
      return _transport;
    } catch (_) {
      return null;
    }
  }

  void configureHandlers({
    void Function(String route)? onNavigateRoute,
    Future<void> Function()? onDataUpdated,
    void Function()? onFcmUnavailable,
  }) {
    if (onNavigateRoute != null) _onNavigateRoute = onNavigateRoute;
    if (onDataUpdated != null) _onDataUpdated = onDataUpdated;
    if (onFcmUnavailable != null) _onFcmUnavailable = onFcmUnavailable;
  }

  /// Pure decision engine for foreground FCM messages.
  static ForegroundPushDecision evaluateForegroundMessage({
    required Map<String, dynamic> data,
    required NotificationPreferences prefs,
    String? notificationTitle,
    String? notificationBody,
    String? currentUid,
  }) {
    final type = (data['type'] ?? '').toString().trim().toLowerCase();
    final channelId = PushDeepLink.channelForType(type);
    final route = PushDeepLink.resolveFromData(data);

    if (type == PushMessageTypes.dataUpdated) {
      return ForegroundPushDecision(
        shouldDisplay: false,
        shouldRefreshData: true,
        channelId: channelId,
        deepLinkRoute: route,
      );
    }

    if (type == PushMessageTypes.quizWithdrawn) {
      return ForegroundPushDecision(
        shouldDisplay: false,
        shouldRefreshData: false,
        channelId: channelId,
        deepLinkRoute: route,
      );
    }

    // Suppress quiz_new notifications created by the current student.
    if (type == PushMessageTypes.quizNew) {
      final createdByUid = (data['createdByUid'] ?? '').toString().trim();
      if (currentUid != null &&
          currentUid.isNotEmpty &&
          createdByUid.isNotEmpty &&
          createdByUid == currentUid) {
        return ForegroundPushDecision(
          shouldDisplay: false,
          shouldRefreshData: false,
          channelId: channelId,
          deepLinkRoute: route,
        );
      }
      if (!prefs.quizzesEnabled) {
        return ForegroundPushDecision(
          shouldDisplay: false,
          shouldRefreshData: false,
          channelId: channelId,
          deepLinkRoute: route,
        );
      }
    } else if (type == PushMessageTypes.notice && !prefs.noticesEnabled) {
      return ForegroundPushDecision(
        shouldDisplay: false,
        shouldRefreshData: false,
        channelId: channelId,
        deepLinkRoute: route,
      );
    } else if (type == PushMessageTypes.paymentDue && !prefs.paymentsEnabled) {
      return ForegroundPushDecision(
        shouldDisplay: false,
        shouldRefreshData: false,
        channelId: channelId,
        deepLinkRoute: route,
      );
    } else if (type == PushMessageTypes.clubPost && !prefs.clubsEnabled) {
      return ForegroundPushDecision(
        shouldDisplay: false,
        shouldRefreshData: false,
        channelId: channelId,
        deepLinkRoute: route,
      );
    } else if (type == PushMessageTypes.appUpdate && !prefs.appUpdatesEnabled) {
      return ForegroundPushDecision(
        shouldDisplay: false,
        shouldRefreshData: false,
        channelId: channelId,
        deepLinkRoute: route,
      );
    } else if (type == PushMessageTypes.syncNudge && !prefs.syncUpdatesEnabled) {
      return ForegroundPushDecision(
        shouldDisplay: false,
        shouldRefreshData: false,
        channelId: channelId,
        deepLinkRoute: route,
      );
    }

    final title = (notificationTitle ?? data['title'] ?? '').toString().trim();
    final body = (notificationBody ?? data['body'] ?? '').toString().trim();

    return ForegroundPushDecision(
      shouldDisplay: title.isNotEmpty || body.isNotEmpty,
      shouldRefreshData: false,
      channelId: channelId,
      title: title.isNotEmpty ? title : 'Amraust',
      body: body,
      deepLinkRoute: route,
    );
  }

  /// Initializes FCM listeners, local notification tap routing, and subscribes
  /// to `all_users` even when logged out.
  Future<void> initialize({
    String? initialSectionKey,
    Set<String>? initialFollowedClubIds,
  }) async {
    if (_initialized || kIsWeb) return;
    _initialized = true;

    _notificationService.setNotificationTapHandler((payload) {
      final route = PushDeepLink.resolveFromLocalPayload(payload);
      if (route != null) {
        _onNavigateRoute?.call(route);
      }
    });

    final transport = _resolveTransport();
    if (transport == null) {
      _fcmAvailable = false;
      _onFcmUnavailable?.call();
      return;
    }

    try {
      final token = await transport.getToken();
      if (token == null || token.trim().isEmpty) {
        _fcmAvailable = false;
        _onFcmUnavailable?.call();
      } else {
        _fcmAvailable = true;
      }
    } catch (_) {
      _fcmAvailable = false;
      _onFcmUnavailable?.call();
    }

    try {
      final messaging = FirebaseMessaging.instance;
      _onMessageSub = FirebaseMessaging.onMessage.listen(_handleForeground);
      _onOpenedAppSub =
          FirebaseMessaging.onMessageOpenedApp.listen(_handleNotificationTap);
      // Standard Android FCM registration (matches getToken() above).
      // ignore: deprecated_member_use
      _onTokenRefreshSub = messaging.onTokenRefresh.listen((_) {
        unawaited(
          syncTopics(
            prefs: _lastPrefs ??
                _prefs?.notificationPreferences ??
                const NotificationPreferences.defaults(),
            sectionKey: _lastSectionKey,
            followedClubIds: _lastFollowedClubIds,
            forceResubscribe: true,
          ),
        );
      });

      final initial = await messaging.getInitialMessage();
      if (initial != null) {
        _handleNotificationTap(initial);
      }
    } catch (_) {}

    await syncTopics(
      sectionKey: initialSectionKey,
      followedClubIds: initialFollowedClubIds ??
          _prefs?.followedClubIds ??
          AppPreferences.defaultFollowedClubIds,
      prefs: _prefs?.notificationPreferences ??
          const NotificationPreferences.defaults(),
      forceResubscribe: true,
    );
  }

  /// Keeps `all_users`, `sec_<sectionKey>`, and `club_<clubId>` topics
  /// synchronized with the student's section, followed clubs, and toggles.
  Future<void> syncTopics({
    required NotificationPreferences prefs,
    String? sectionKey,
    Set<String>? followedClubIds,
    bool forceResubscribe = false,
  }) async {
    _lastPrefs = prefs;
    _lastSectionKey = sectionKey;
    if (followedClubIds != null) {
      _lastFollowedClubIds = Set<String>.from(followedClubIds);
    }
    final transport = _resolveTransport();
    if (transport == null) return;

    // Keep `all_users` subscribed even when logged out for notices & silent
    // `data_updated` refreshes (muted categories are suppressed locally).
    try {
      await transport.subscribeToTopic(TopicNames.allUsers);
    } catch (_) {}

    final desiredSectionTopic =
        prefs.quizzesEnabled ? TopicNames.forSection(sectionKey) : null;
    final previousSectionTopic = _prefs?.subscribedSectionTopic;

    if (previousSectionTopic != null &&
        previousSectionTopic != desiredSectionTopic) {
      try {
        await transport.unsubscribeFromTopic(previousSectionTopic);
      } catch (_) {}
      await _prefs?.setSubscribedSectionTopic(null);
    }

    if (desiredSectionTopic != null &&
        (forceResubscribe || desiredSectionTopic != previousSectionTopic)) {
      try {
        await transport.subscribeToTopic(desiredSectionTopic);
        await _prefs?.setSubscribedSectionTopic(desiredSectionTopic);
      } catch (_) {}
    }

    final activeFollowedClubs = _lastFollowedClubIds;
    if (activeFollowedClubs != null) {
      final desiredClubTopics = prefs.clubsEnabled
          ? activeFollowedClubs
              .map(TopicNames.forClub)
              .whereType<String>()
              .toSet()
          : const <String>{};
      final previousClubTopics =
          _prefs?.subscribedClubTopics ?? const <String>{};

      for (final oldTopic in previousClubTopics) {
        if (!desiredClubTopics.contains(oldTopic)) {
          try {
            await transport.unsubscribeFromTopic(oldTopic);
          } catch (_) {}
        }
      }

      for (final topic in desiredClubTopics) {
        if (forceResubscribe || !previousClubTopics.contains(topic)) {
          try {
            await transport.subscribeToTopic(topic);
          } catch (_) {}
        }
      }

      await _prefs?.setSubscribedClubTopics(desiredClubTopics);
    }
  }

  /// Unsubscribes the active section topic on explicit sign-out while keeping
  /// `all_users` active for public notices.
  Future<void> unsubscribeSectionTopic() async {
    _lastSectionKey = null;
    final transport = _resolveTransport();
    final previous = _prefs?.subscribedSectionTopic;
    if (previous != null && transport != null) {
      try {
        await transport.unsubscribeFromTopic(previous);
      } catch (_) {}
    }
    await _prefs?.setSubscribedSectionTopic(null);
  }

  Future<void> _handleForeground(RemoteMessage message) async {
    final prefs = _prefs?.notificationPreferences ??
        const NotificationPreferences.defaults();
    final decision = evaluateForegroundMessage(
      data: message.data,
      prefs: prefs,
      notificationTitle: message.notification?.title,
      notificationBody: message.notification?.body,
      currentUid: _currentUidProvider(),
    );

    if (decision.shouldRefreshData) {
      await _onDataUpdated?.call();
      return;
    }

    if (!decision.shouldDisplay) return;

    final notifId =
        (message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch) &
            0x7FFFFFFF;
    await _notificationService.showImmediate(
      id: notifId,
      channelId: decision.channelId,
      title: decision.title,
      body: decision.body,
      payload: decision.deepLinkRoute != null
          ? 'route:${decision.deepLinkRoute}'
          : null,
    );
  }

  void _handleNotificationTap(RemoteMessage message) {
    final route = PushDeepLink.resolveFromData(message.data);
    if (route != null) {
      _onNavigateRoute?.call(route);
    }
  }

  Future<void> dispose() async {
    await _onMessageSub?.cancel();
    await _onOpenedAppSub?.cancel();
    await _onTokenRefreshSub?.cancel();
  }
}
