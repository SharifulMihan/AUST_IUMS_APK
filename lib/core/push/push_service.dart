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

  try {
    final sp = await SharedPreferences.getInstance();
    // Background isolates otherwise retain old session and preferences.
    await sp.reload();
    final prefs = AppPreferences(sp);
    final type = (message.data['type'] ?? '').toString().trim().toLowerCase();
    if (type == PushMessageTypes.dataUpdated) {
      await DataManifestService(prefs: prefs).refresh(force: true);
      return;
    }
    // Older Worker payloads are still displayed by Play Services.
    if (message.notification != null) return;
    final uid = PushService._defaultCurrentUid();
    if (type == PushMessageTypes.quizNew && uid == null) return;
    final decision = PushService.evaluateForegroundMessage(
      data: message.data,
      prefs: prefs.notificationPreferences,
      currentUid: uid,
      canDisplay: PushService._matchesActiveSession(prefs, message.data),
    );
    if (decision.shouldDisplay) {
      await PushService._display(ExamNotificationService(), message, decision);
    }
  } catch (_) {}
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
    this._canSubscribe,
    String? Function()? currentUidProvider,
    this._onNavigateRoute,
    this._onDataUpdated,
    this._onFcmUnavailable,
  }) : _currentUidProvider = currentUidProvider ?? _defaultCurrentUid;

  final ExamNotificationService _notificationService;
  final AppPreferences? _prefs;
  PushTopicTransport? _transport;
  final bool Function()? _canSubscribe;
  Future<void> _topicQueue = Future<void>.value();
  bool _subscribedAllUsers = false;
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
    bool canDisplay = true,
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

    if (!canDisplay || type == PushMessageTypes.quizWithdrawn) {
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
      title: title.isNotEmpty ? title : 'amraust',
      body: body,
      deepLinkRoute: route,
    );
  }

  /// Initializes FCM listeners, notification taps, and public data updates.
  Future<void> initialize({
    String? initialSectionKey,
    Set<String>? initialFollowedClubIds,
  }) async {
    if (_initialized || kIsWeb) return;
    _initialized = true;

    _notificationService.setNotificationTapHandler((payload) {
      final route = PushDeepLink.resolveFromLocalPayload(payload);
      if (route != null &&
          _prefs?.isSignedIn == true &&
          _prefs?.isDemoMode == false) {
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
      } else {
        final launch = await _notificationService.plugin
            .getNotificationAppLaunchDetails();
        if (launch?.didNotificationLaunchApp == true &&
            _prefs?.isSignedIn == true &&
            _prefs?.isDemoMode == false) {
          final route = PushDeepLink.resolveFromLocalPayload(
            launch?.notificationResponse?.payload,
          );
          if (route != null) _onNavigateRoute?.call(route);
        }
      }
    } catch (_) {}

    await syncTopics(
      sectionKey: _lastPrefs == null ? initialSectionKey : _lastSectionKey,
      followedClubIds:
          _lastFollowedClubIds ??
          initialFollowedClubIds ??
          _prefs?.followedClubIds ??
          AppPreferences.defaultFollowedClubIds,
      prefs: _prefs?.notificationPreferences ??
          const NotificationPreferences.defaults(),
      forceResubscribe: true,
    );
  }

  /// Keeps public data updates subscribed and serializes changes to private topics.
  Future<void> syncTopics({
    required NotificationPreferences prefs,
    String? sectionKey,
    Set<String>? followedClubIds,
    bool forceResubscribe = false,
  }) {
    _lastPrefs = prefs;
    _lastSectionKey = sectionKey;
    if (followedClubIds != null) {
      _lastFollowedClubIds = Set<String>.of(followedClubIds);
    }
    final followed = _lastFollowedClubIds;
    final next = _topicQueue.then(
      (_) => _applyTopics(
        prefs: prefs,
        sectionKey: sectionKey,
        followedClubIds: followed,
        forceResubscribe: forceResubscribe,
      ),
    );
    _topicQueue = next.catchError((Object _) {});
    return _topicQueue;
  }

  Future<void> _applyTopics({
    required NotificationPreferences prefs,
    required String? sectionKey,
    required Set<String>? followedClubIds,
    required bool forceResubscribe,
  }) async {
    final signedIn = _canSubscribe?.call() ?? true;
    final desiredSection = signedIn && prefs.quizzesEnabled
        ? TopicNames.forSection(sectionKey)
        : null;
    await _prefs?.setDesiredSectionTopic(desiredSection);

    final transport = _resolveTransport();
    if (transport == null) return;
    if (!_subscribedAllUsers || forceResubscribe) {
      _subscribedAllUsers = await _changeTopic(
        TopicNames.allUsers,
        transport.subscribeToTopic,
      );
    }

    final previousSection = _prefs?.subscribedSectionTopic;
    final removedOldSection =
        previousSection == null ||
        previousSection == desiredSection ||
        await _changeTopic(previousSection, transport.unsubscribeFromTopic);
    if (removedOldSection) {
      if (previousSection != null && previousSection != desiredSection) {
        await _prefs?.setSubscribedSectionTopic(null);
      }
      if (desiredSection != null &&
          (forceResubscribe || desiredSection != previousSection) &&
          await _changeTopic(desiredSection, transport.subscribeToTopic)) {
        await _prefs?.setSubscribedSectionTopic(desiredSection);
      }
    }

    if (followedClubIds == null && signedIn) return;
    final desiredClubs = signedIn && prefs.clubsEnabled
        ? (followedClubIds ?? const <String>{})
              .map(TopicNames.forClub)
              .whereType<String>()
              .toSet()
        : const <String>{};
    final subscribedClubs = _prefs?.subscribedClubTopics ?? <String>{};
    for (final old in subscribedClubs.difference(desiredClubs)) {
      if (await _changeTopic(old, transport.unsubscribeFromTopic)) {
        subscribedClubs.remove(old);
      }
    }
    for (final topic in desiredClubs) {
      if ((forceResubscribe || !subscribedClubs.contains(topic)) &&
          await _changeTopic(topic, transport.subscribeToTopic)) {
        subscribedClubs.add(topic);
      }
    }
    await _prefs?.setSubscribedClubTopics(subscribedClubs);
  }

  Future<bool> _changeTopic(
    String topic,
    Future<void> Function(String) change,
  ) async {
    try {
      await change(topic);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Drops account-specific topics when signing out or switching accounts.
  Future<void> unsubscribeSectionTopic() => syncTopics(
    prefs:
        _lastPrefs ??
        _prefs?.notificationPreferences ??
        const NotificationPreferences.defaults(),
    followedClubIds: const <String>{},
  );

  static bool _matchesActiveSession(
    AppPreferences? prefs,
    Map<String, dynamic> data,
  ) {
    if (prefs == null || !prefs.isSignedIn || prefs.isDemoMode) return false;
    final type = (data['type'] ?? '').toString().trim().toLowerCase();
    if (type == PushMessageTypes.quizNew) {
      final incoming = TopicNames.forSection(data['sectionKey']?.toString());
      return incoming != null && incoming == prefs.desiredSectionTopic;
    }
    if (type == PushMessageTypes.clubPost) {
      final clubId = data['clubId']?.toString().trim().toLowerCase();
      return prefs.followedClubIds.contains(clubId);
    }
    return true;
  }

  Future<void> _handleForeground(RemoteMessage message) async {
    final decision = evaluateForegroundMessage(
      data: message.data,
      prefs:
          _prefs?.notificationPreferences ??
          const NotificationPreferences.defaults(),
      notificationTitle: message.notification?.title,
      notificationBody: message.notification?.body,
      currentUid: _currentUidProvider(),
      canDisplay: _matchesActiveSession(_prefs, message.data),
    );
    if (decision.shouldRefreshData) {
      await _onDataUpdated?.call();
    } else if (decision.shouldDisplay) {
      await _display(_notificationService, message, decision);
    }
  }

  static Future<void> _display(
    ExamNotificationService service,
    RemoteMessage message,
    ForegroundPushDecision decision,
  ) {
    final id =
        (message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch) &
        0x7FFFFFFF;
    return service.showImmediate(
      id: id,
      channelId: decision.channelId,
      title: decision.title,
      body: decision.body,
      payload: decision.deepLinkRoute != null
          ? 'route:${decision.deepLinkRoute}'
          : null,
    );
  }

  void _handleNotificationTap(RemoteMessage message) {
    if (!_matchesActiveSession(_prefs, message.data)) return;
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
