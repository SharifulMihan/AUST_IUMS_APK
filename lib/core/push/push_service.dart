import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../firebase_options.dart';
import '../../features/bus/data/bus_reminders.dart';
import '../../features/notifications/data/message_feed.dart';
import '../../features/notifications/domain/student_messages.dart';
import '../background/background_tasks.dart';
import '../identity/section_key.dart';
import '../notifications/exam_notification_service.dart';
import '../remote_config/data_manifest_service.dart';
import '../storage/app_preferences.dart';
import '../update/app_update_models.dart';
import 'topic_names.dart';

/// Top-level background FCM entrypoint registered in `main.dart`.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    // Public notices already carry their title and body. They can go straight
    // to Android without starting Auth or waiting for Firebase initialization.
    if (message.data['type'] != PushMessageTypes.notice &&
        Firebase.apps.isEmpty) {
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
    final push = PushService(
      notificationService: ExamNotificationService(),
      prefs: prefs,
      onDataUpdated: () async {
        final service = DataManifestService(prefs: prefs);
        final result = await service.refresh(force: true);
        final account = BusReminderStore.accountId(prefs.noticeAccount);
        if (account != null &&
            result.updatedKeys.contains(DataManifestService.keyBus)) {
          await BusReminderStore(
            sp,
            ExamNotificationService(),
            account: account,
            legacyOwner: () => BusReminderStore.accountId(
              prefs.firebaseUidOwnerStudentId ?? prefs.noticeAccount,
            ),
            isActive: () => prefs.isSignedIn && !prefs.isDemoMode &&
                BusReminderStore.accountId(prefs.noticeAccount) == account,
          ).reconcile(await service.loadBusTimetable());
        }
        return result;
      },
      onMessagesUpdated: () async {
        final changed = await MessageFeed(prefs).refresh(force: true);
        final p = prefs.notificationPreferences;
        if (!prefs.isSignedIn ||
            prefs.isDemoMode ||
            (!p.studentMessagesEnabled && !p.studentAnnouncementsEnabled)) {
          return changed;
        }
        final messages =
            MessageFeed.parse(prefs.cachedMessageFeed) ??
            await loadBundledStudentMessages();
        final data = DataManifestService(prefs: prefs);
        final identity = prefs.appIdentity;
        final departmentCode = identity == null
            ? null
            : SectionKey.resolveDepartmentCode(
                departmentCode: identity.departmentCode,
                department: identity.department,
              );
        final schedule = StudentSchedule(
          messages,
          await data.loadHolidayCalendar(),
          await data.loadAcademicCalendar(),
          departmentCode: departmentCode,
        );
        await ExamNotificationService().syncStudentMessages(
          schedule,
          evergreenEnabled: p.studentMessagesEnabled,
          announcementsEnabled: p.studentAnnouncementsEnabled,
        );
        return changed;
      },
    );
    await push.receive(message, background: true);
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
    this.shouldRefreshMessages = false,
    this.title = '',
    this.body = '',
    this.deepLinkRoute,
  });

  final bool shouldDisplay;
  final bool shouldRefreshData;
  final bool shouldRefreshMessages;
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
    this._onMessagesUpdated,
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
  Future<DataRefreshResult?> Function()? _onDataUpdated;
  Future<bool> Function()? _onMessagesUpdated;
  void Function()? _onWithdrawal;
  void Function()? _onFcmUnavailable;

  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onOpenedAppSub;
  StreamSubscription<String>? _onTokenRefreshSub;
  String? _lastSectionKey;
  Set<String>? _lastFollowedClubIds;
  NotificationPreferences? _lastPrefs;
  Future<void>? _localLaunch;
  bool _initialized = false;
  bool _disposed = false;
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
    Future<DataRefreshResult?> Function()? onDataUpdated,
    Future<bool> Function()? onMessagesUpdated,
    void Function()? onWithdrawal,
    void Function()? onFcmUnavailable,
  }) {
    if (onNavigateRoute != null) _onNavigateRoute = onNavigateRoute;
    _onWithdrawal = onWithdrawal;
    if (onDataUpdated != null) _onDataUpdated = onDataUpdated;
    if (onMessagesUpdated != null) _onMessagesUpdated = onMessagesUpdated;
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

    if (type == PushMessageTypes.messagesUpdated) {
      return ForegroundPushDecision(
        shouldDisplay: false,
        shouldRefreshData: false,
        shouldRefreshMessages: true,
        channelId: channelId,
        deepLinkRoute: route,
      );
    }

    if (type == PushMessageTypes.dataUpdated ||
        type == PushMessageTypes.syncNudge) {
      return ForegroundPushDecision(
        shouldDisplay: false,
        shouldRefreshData: true,
        channelId: channelId,
        deepLinkRoute: route,
      );
    }

    if (!canDisplay ||
        type == PushMessageTypes.quizWithdrawn ||
        (type == PushMessageTypes.appUpdate && updateVersion(data) == null)) {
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
    }

    if (type == PushMessageTypes.appUpdate) {
      return ForegroundPushDecision(
        shouldDisplay: true,
        shouldRefreshData: false,
        channelId: channelId,
        title: 'App update available',
        body: 'Check for ${updateVersion(data)} in Amraust.',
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

  Future<void> captureLocalLaunch() {
    _notificationService.setNotificationTapHandler(_handleLocalTap);
    return _localLaunch ??= _handleLocalLaunch();
  }

  /// Initializes FCM listeners, notification taps, and public data updates.
  Future<void> initialize({
    Future<void>? afterFirstScreen,
    String? Function()? currentSectionKey,
    String? initialSectionKey,
    Set<String>? initialFollowedClubIds,
  }) async {
    if (_initialized || kIsWeb) return;
    _initialized = true;

    final localLaunch = captureLocalLaunch();
    final transport = _resolveTransport();
    if (transport == null) {
      _fcmAvailable = false;
      _onFcmUnavailable?.call();
      await localLaunch;
      return;
    }

    try {
      final messaging = FirebaseMessaging.instance;
      _onMessageSub = FirebaseMessaging.onMessage.listen(receive);
      _onOpenedAppSub = FirebaseMessaging.onMessageOpenedApp.listen(
        _handleNotificationTap,
      );
      // Standard Android FCM registration (matches getToken() above).
      // ignore: deprecated_member_use
      _onTokenRefreshSub = messaging.onTokenRefresh.listen((_) {
        // The initial forced subscription uses the latest token and section.
        if (_lastPrefs == null) return;
        unawaited(
          syncTopics(
            prefs:
                _lastPrefs ??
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

    await localLaunch;
    if (afterFirstScreen != null) await afterFirstScreen;
    if (_disposed) return;
    try {
      final token = await transport.getToken();
      _fcmAvailable = token != null && token.trim().isNotEmpty;
    } catch (_) {
      _fcmAvailable = false;
    }
    if (_disposed) return;
    if (!_fcmAvailable) _onFcmUnavailable?.call();

    await syncTopics(
      sectionKey: _lastPrefs == null
          ? (currentSectionKey == null ? initialSectionKey : currentSectionKey())
          : _lastSectionKey,
      followedClubIds:
          _lastFollowedClubIds ??
          initialFollowedClubIds ??
          _prefs?.followedClubIds ??
          AppPreferences.defaultFollowedClubIds,
      prefs:
          _prefs?.notificationPreferences ??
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
    if (type == PushMessageTypes.quizNew ||
        type == PushMessageTypes.quizWithdrawn) {
      final incoming = TopicNames.forSection(data['sectionKey']?.toString());
      return incoming != null && incoming == prefs.desiredSectionTopic;
    }
    if (type == PushMessageTypes.clubPost) {
      final clubId = data['clubId']?.toString().trim().toLowerCase();
      return prefs.followedClubIds.contains(clubId);
    }
    return true;
  }

  static AppVersion? updateVersion(Map<String, dynamic> data) {
    final version = data['version'];
    if (version is! String ||
        !RegExp(r'^v?\d{1,6}\.\d{1,6}\.\d{1,6}(?:\+\d{1,10})?$')
            .hasMatch(version)) {
      return null;
    }
    return AppVersion.tryParse(version);
  }

  static Future<bool> processWithdrawal(
    ExamNotificationService service,
    AppPreferences? prefs,
    Map<String, dynamic> data,
  ) async {
    if (prefs == null ||
        !_matchesActiveSession(prefs, data) ||
        data['type'] != PushMessageTypes.quizWithdrawn) {
      return false;
    }
    final id = data['quizId'];
    if (id is! String || !RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(id)) {
      return false;
    }
    final section = prefs.desiredSectionTopic!.substring(4);
    await service.cancelQuiz('shared_${section}_$id');
    await prefs.markWithdrawal(section, id);
    return true;
  }

  static Future<void> notifyChanges(
    ExamNotificationService service,
    AppPreferences? prefs,
    DataRefreshResult? result,
  ) async {
    if (prefs == null ||
        !prefs.isSignedIn ||
        prefs.isDemoMode ||
        !prefs.notificationPreferences.syncUpdatesEnabled ||
        result == null) {
      return;
    }
    final key = DataManifestService.knownKeys
        .where(result.updatedKeys.contains).firstOrNull;
    if (key == null) return;
    final (title, route) = switch (key) {
      DataManifestService.keyBus => ('Bus timetable updated', '/bus'),
      DataManifestService.keyHolidays => ('Holidays updated', '/holidays'),
      DataManifestService.keyRoutine => ('Class routine updated', '/routine'),
      _ => ('Academic calendar updated', '/exams'),
    };
    final file = result.manifest?.files[key];
    if (!result.updatedKeys.contains(key) ||
        file == null ||
        await service.areNotificationsEnabled() != true ||
        !await prefs.claimAlert(
          'sync',
          '$key:${file.sha256}',
          DateTime.now(),
        )) {
      return;
    }
    await service.showImmediate(
      id: 5000001,
      channelId: PushDeepLink.channelForType(PushMessageTypes.syncNudge),
      title: title,
      body: 'Open Amraust to see the changes.',
      payload: 'route:$route',
    );
  }

  Future<void> receive(RemoteMessage message, {bool background = false}) async {
    final type = message.data['type']?.toString().trim().toLowerCase();
    if (type == PushMessageTypes.quizWithdrawn) {
      if (await processWithdrawal(_notificationService, _prefs, message.data)) {
        if (background) {
          await _prefs?.recordBackgroundChange('quizzes');
        } else {
          _onWithdrawal?.call();
        }
      }
      return;
    }
    final uid = type == PushMessageTypes.quizNew ? _currentUidProvider() : null;
    if (background && type == PushMessageTypes.quizNew && uid == null) return;
    final decision = evaluateForegroundMessage(
      data: message.data,
      prefs:
          _prefs?.notificationPreferences ??
          const NotificationPreferences.defaults(),
      notificationTitle: message.notification?.title,
      notificationBody: message.notification?.body,
      currentUid: uid,
      canDisplay: _matchesActiveSession(_prefs, message.data),
    );
    if (decision.shouldRefreshMessages) {
      final changed = await _onMessagesUpdated?.call() ?? false;
      if (background && changed) {
        await _prefs?.recordBackgroundChange('student_messages');
      }
      return;
    }
    if (decision.shouldRefreshData) {
      final result = await _onDataUpdated?.call();
      if (background && result != null) {
        for (final key in result.updatedKeys) {
          await _prefs?.recordBackgroundChange(key);
        }
      }
      await notifyChanges(_notificationService, _prefs, result);
    } else if (decision.shouldDisplay &&
        (!background || message.notification == null)) {
      await _display(_notificationService, message, decision, _prefs);
    }
  }

  static Future<void> _display(
    ExamNotificationService service,
    RemoteMessage message,
    ForegroundPushDecision decision,
    AppPreferences? prefs,
  ) async {
    final noticeId = message.data['noticeId']?.toString().trim();
    if (prefs != null &&
        message.data['type'] == PushMessageTypes.notice &&
        noticeId != null &&
        noticeId.isNotEmpty) {
      return BackgroundTasks.postNotice(
        prefs,
        service,
        prefs.noticeAccount,
        [noticeId],
        title: decision.title,
        body: decision.body,
      );
    }
    final update =
        message.data['type'].toString().trim().toLowerCase() ==
        PushMessageTypes.appUpdate;
    if (update &&
        (prefs == null ||
            await service.areNotificationsEnabled() != true ||
            !await prefs.claimAlert(
              'update',
              updateVersion(message.data).toString(),
              DateTime.now(),
            ))) {
      return;
    }
    final id =
        (message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch) &
        0x7FFFFFFF;
    await service.showImmediate(
      id: update ? 5000002 : id,
      channelId: decision.channelId,
      title: decision.title,
      body: decision.body,
      payload: decision.deepLinkRoute != null
          ? 'route:${decision.deepLinkRoute}'
          : null,
    );
  }

  Future<void> _handleLocalLaunch() async {
    try {
      await _notificationService.initialize();
      final launch = await _notificationService.plugin
          .getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true) {
        _handleLocalTap(launch?.notificationResponse?.payload);
      }
    } catch (_) {}
  }

  void _handleLocalTap(String? payload) {
    if (!_matchesActiveSession(_prefs, const {})) return;
    _onNavigateRoute?.call(
      PushDeepLink.resolveFromLocalPayload(payload) ?? '/notifications',
    );
  }

  void _handleNotificationTap(RemoteMessage message) {
    if (!_matchesActiveSession(_prefs, message.data)) return;
    final type = (message.data['type'] ?? '').toString().trim().toLowerCase();
    if (type == PushMessageTypes.appUpdate &&
        (updateVersion(message.data) == null ||
            !_prefs!.notificationPreferences.appUpdatesEnabled)) {
      return;
    }
    if (type == PushMessageTypes.dataUpdated ||
        type == PushMessageTypes.quizWithdrawn) {
      return;
    }
    final route = PushDeepLink.resolveFromData(message.data);
    if (route == null && message.notification == null) return;
    _onNavigateRoute?.call(route ?? '/notifications');
  }

  Future<void> dispose() async {
    _disposed = true;
    await _onMessageSub?.cancel();
    await _onOpenedAppSub?.cancel();
    await _onTokenRefreshSub?.cancel();
  }
}
