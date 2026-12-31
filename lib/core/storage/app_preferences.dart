import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../features/clubs/domain/club_models.dart';
import '../../features/quizzes/domain/shared_quiz.dart';
import '../../features/shared/domain/models/notice_models.dart';
import '../identity/app_identity.dart';

/// User notification category preferences editable in More → Notifications.
@immutable
class NotificationPreferences {
  const NotificationPreferences({
    required this.noticesEnabled,
    required this.quizzesEnabled,
    required this.paymentsEnabled,
    required this.syncUpdatesEnabled,
    this.clubsEnabled = true,
    this.routineEnabled = true,
    this.studentMessagesEnabled = true,
    this.studentAnnouncementsEnabled = true,
    this.appUpdatesEnabled = true,
  });

  const NotificationPreferences.defaults()
      : noticesEnabled = true,
        quizzesEnabled = true,
        paymentsEnabled = true,
        syncUpdatesEnabled = true,
        clubsEnabled = true,
        routineEnabled = true,
        studentMessagesEnabled = true,
        studentAnnouncementsEnabled = true,
        appUpdatesEnabled = true;

  final bool noticesEnabled;
  final bool quizzesEnabled;
  final bool paymentsEnabled;
  final bool syncUpdatesEnabled;
  final bool clubsEnabled;
  final bool routineEnabled;
  final bool studentMessagesEnabled;
  final bool studentAnnouncementsEnabled;
  final bool appUpdatesEnabled;

  NotificationPreferences copyWith({
    bool? noticesEnabled,
    bool? quizzesEnabled,
    bool? paymentsEnabled,
    bool? syncUpdatesEnabled,
    bool? clubsEnabled,
    bool? routineEnabled,
    bool? studentMessagesEnabled,
    bool? studentAnnouncementsEnabled,
    bool? appUpdatesEnabled,
  }) {
    return NotificationPreferences(
      noticesEnabled: noticesEnabled ?? this.noticesEnabled,
      quizzesEnabled: quizzesEnabled ?? this.quizzesEnabled,
      paymentsEnabled: paymentsEnabled ?? this.paymentsEnabled,
      syncUpdatesEnabled: syncUpdatesEnabled ?? this.syncUpdatesEnabled,
      clubsEnabled: clubsEnabled ?? this.clubsEnabled,
      routineEnabled: routineEnabled ?? this.routineEnabled,
      studentMessagesEnabled: studentMessagesEnabled ?? this.studentMessagesEnabled,
      studentAnnouncementsEnabled:
          studentAnnouncementsEnabled ?? this.studentAnnouncementsEnabled,
      appUpdatesEnabled: appUpdatesEnabled ?? this.appUpdatesEnabled,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is NotificationPreferences &&
            other.noticesEnabled == noticesEnabled &&
            other.quizzesEnabled == quizzesEnabled &&
            other.paymentsEnabled == paymentsEnabled &&
            other.syncUpdatesEnabled == syncUpdatesEnabled &&
            other.clubsEnabled == clubsEnabled &&
            other.routineEnabled == routineEnabled &&
            other.studentMessagesEnabled == studentMessagesEnabled &&
            other.studentAnnouncementsEnabled == studentAnnouncementsEnabled &&
            other.appUpdatesEnabled == appUpdatesEnabled);
  }

  @override
  int get hashCode => Object.hash(
        noticesEnabled,
        quizzesEnabled,
        paymentsEnabled,
        syncUpdatesEnabled,
        clubsEnabled,
        routineEnabled,
        studentMessagesEnabled,
        studentAnnouncementsEnabled,
        appUpdatesEnabled,
      );
}

/// Lightweight local-only preferences for session flags, persistent identity,
/// notification read state, and per-student-account scheduled quiz countdowns.
///
/// Stored strictly in the app's private local storage (deleted automatically on
/// uninstall; never uploaded to any cloud service).
class AppPreferences {
  AppPreferences(this._prefs);

  String? get cachedMessageFeed =>
      _prefs.getString('student_message_feed_v2') ??
      _prefs.getString('student_message_feed_v1');

  String? get cachedMessageFeedEtag =>
      _prefs.getString('student_message_feed_etag_v2');

  Future<bool> saveMessageFeed(String raw, {String? etag}) async {
    final saved = await _prefs.setString('student_message_feed_v2', raw);
    final cleanEtag = etag?.trim();
    if (cleanEtag != null && cleanEtag.isNotEmpty) {
      await _prefs.setString('student_message_feed_etag_v2', cleanEtag);
    } else {
      await _prefs.remove('student_message_feed_etag_v2');
    }
    return saved;
  }

  Set<String> get seenScheduledMessageKeys {
    final list =
        _prefs.getStringList(_keySeenScheduledMessageKeys) ?? const <String>[];
    return list.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
  }

  Future<Set<String>> markScheduledMessagesSeen(Iterable<String> keys) async {
    final existing =
        (_prefs.getStringList(_keySeenScheduledMessageKeys) ?? const <String>[])
            .toList();
    final set = existing.toSet();
    for (final key in keys) {
      final clean = key.trim();
      if (clean.isNotEmpty && set.add(clean)) {
        existing.add(clean);
      }
    }
    final trimmed = existing.length > 150
        ? existing.sublist(existing.length - 150)
        : existing;
    await _prefs.setStringList(_keySeenScheduledMessageKeys, trimmed);
    return trimmed.toSet();
  }

  static const String _keyIsDemoMode = 'is_demo_mode';
  static const String _keyIsSignedIn = 'is_signed_in';
  static const String _keyLastStudentId = 'last_student_id_v1';
  static const String _keyAppIdentity = 'app_identity_v1';
  static const String _keyAutoSyncEnabled = 'auto_sync_enabled_v1';
  static const String _keySeenNoticeIds = 'seen_notice_ids_v1';
  static const String _seenNoticeKeyPrefix = 'seen_notice_ids_v2_';
  static const String _quizKeyPrefix = 'quiz_schedules_v1_';
  static const String _hiddenQuizKeyPrefix = 'hidden_quiz_ids_v1_';
  static const String _pinnedQuizKeyPrefix = 'pinned_quizzes_v1_';
  static const String _createdQuizKeyPrefix = 'created_quiz_ids_v1_';
  static const String _keyLastUpdateCheckMs = 'last_update_check_ms_v1';
  static const String _keySnoozedUpdateTag = 'snoozed_update_tag_v1';
  static const String _keySnoozedUpdateAtMs = 'snoozed_update_at_ms_v1';
  static const String _keyCachedUpdateJson = 'cached_update_manifest_json_v1';
  static const String _keyLastManifestFetchMs = 'last_manifest_fetch_ms_v1';
  static const String _keyCachedCurrentTermId = 'cached_current_term_id_v1';
  static const String _keyNotificationPromptShown =
      'notification_prompt_shown_v1';
  static const String _keyNotificationOsPromptAttempted =
      'notification_os_prompt_attempted_v1';
  static const String _keyNotifNotices = 'notif_notices_enabled_v1';
  static const String _keyNotifQuizzes = 'notif_quizzes_enabled_v1';
  static const String _keyNotifPayments = 'notif_payments_enabled_v1';
  static const String _keyNotifSync = 'notif_sync_enabled_v1';
  static const String _keyNotifClubs = 'notif_clubs_enabled_v1';
  static const String _keyNotifRoutine = 'notif_routine_enabled_v1';
  static const String _keyNotifStudentMessages = 'notif_student_messages_v1';
  static const String _keyNotifStudentAnnouncements =
      'notif_student_announcements_v1';
  static const String _keySeenScheduledMessageKeys =
      'seen_scheduled_msg_keys_v1';
  static const String _keyNotifAppUpdates = 'notif_app_updates_enabled_v1';
  static const String _keyDesiredSectionTopic = 'desired_section_topic_v1';
  static const String _keySubscribedSectionTopic =
      'fcm_subscribed_section_topic_v1';
  static const String _keySubscribedClubTopics =
      'fcm_subscribed_club_topics_v1';
  static const String _keyFollowedClubIds = 'followed_club_ids_v1';
  static const String _keySeenClubPostIds = 'seen_club_post_ids_v1';
  static const String _keySeenWhatsNewVersion = 'seen_whats_new_version_v1';
  static const String _keyClubRemindersJson = 'club_event_reminders_v1';
  static const String busRemindersKey = 'bus_departure_reminders_v1';
  static const String _keyVisitedMoreSections = 'visited_more_sections_v1';
  static const String _keyThemeMode = 'theme_mode_v1';
  static const String _keyFirebaseUidOwnerStudentId =
      'firebase_uid_owner_student_id_v1';
  static const String _keyInstallId = 'device_install_id_v1';
  static const String _keyPendingSignedOutUid = 'pending_signed_out_uid_v1';
  static final RegExp _validInstallIdPattern =
      RegExp(r'^[a-zA-Z0-9_-]{16,64}$');
  static const String _keyCoordinatorRecoveredKey =
      'clubs_coordinator_recovered_v1';
  static const String _keyHasUserCustomizedClubs =
      'followed_clubs_user_customized_v1';
  static const String _cachedSharedQuizKeyPrefix = 'cached_shared_quizzes_v1_';
  static const String _keyCachedClubs = 'cached_clubs_v1';
  static const String _keyCachedClubPosts = 'cached_club_posts_v1';
  static const String _keyCachedNotices = 'cached_notices_v1';
  static const String _keyNoticesSyncedAt = 'notices_synced_ms_v1';

  static const Set<String> defaultFollowedClubIds = <String>{
    'austpic',
    'austidc',
    'austrc',
  };

  final SharedPreferences _prefs;

  SharedPreferences get rawPreferences => _prefs;

  static bool _isInvalidStudentId(String value) {
    final lower = value.toLowerCase();
    return value.isEmpty ||
        lower == 'n/a' ||
        lower == 'na' ||
        lower == 'null' ||
        lower == 'unknown';
  }

  bool get isDemoMode => _prefs.getBool(_keyIsDemoMode) ?? false;

  Future<void> setIsDemoMode(bool value) async {
    await _prefs.setBool(_keyIsDemoMode, value);
  }

  bool get isSignedIn => _prefs.getBool(_keyIsSignedIn) ?? false;

  // Older installs can have a saved session without this preference.
  bool get isExplicitlySignedOut => _prefs.getBool(_keyIsSignedIn) == false;

  Future<void> setIsSignedIn(bool value) async {
    await _prefs.setBool(_keyIsSignedIn, value);
  }

  String? get lastStudentId {
    final val = _prefs.getString(_keyLastStudentId)?.trim() ?? '';
    if (_isInvalidStudentId(val)) return null;
    return val;
  }

  Future<void> setLastStudentId(String? studentId) async {
    final clean = studentId?.trim() ?? '';
    if (_isInvalidStudentId(clean)) {
      await _prefs.remove(_keyLastStudentId);
      return;
    }
    await _setIfChanged(_keyLastStudentId, clean);
  }

  AppIdentity? get appIdentity =>
      AppIdentity.tryDecode(_prefs.getString(_keyAppIdentity));

  Future<void> _setIfChanged(String key, String value) async {
    if (_prefs.getString(key) != value) await _prefs.setString(key, value);
  }

  Future<void> saveAppIdentity(AppIdentity identity) async {
    if (!identity.isValid) return;
    await Future.wait([
      _setIfChanged(_keyAppIdentity, identity.encode()),
      setLastStudentId(identity.studentId),
    ]);
  }

  Future<void> clearAppIdentity() async {
    await _prefs.remove(_keyAppIdentity);
  }

  bool get autoSyncEnabled => _prefs.getBool(_keyAutoSyncEnabled) ?? false;

  Future<void> setAutoSyncEnabled(bool value) async {
    await _prefs.setBool(_keyAutoSyncEnabled, value);
  }

  Future<void> clearSession() async {
    await _prefs.setBool(_keyIsSignedIn, false);
    await _prefs.setBool(_keyIsDemoMode, false);
    await _prefs.setBool(_keyAutoSyncEnabled, false);
    await _prefs.remove(_keyLastStudentId);
    await _prefs.remove(_keyAppIdentity);
    await _prefs.remove(_keyCoordinatorRecoveredKey);
    await clearAccountNotificationData();
  }

  List<String> routineFilters(String key) =>
      _prefs.getStringList('routine_filters_$key') ?? const [];
  Future<void> saveRoutineFilters(String key, List<String> filters) async {
    await _prefs.setStringList('routine_filters_$key', filters);
  }

  Future<void> recordBackgroundChange(String key) async {
    await _prefs.setBool('background_change_$key', true);
  }

  Future<Set<String>> consumeBackgroundChanges() async {
    await _prefs.reload();
    final changes = <String>{};
    for (final key in _prefs.getKeys().where(
      (k) => k.startsWith('background_change_'),
    )) {
      changes.add(key.substring('background_change_'.length));
      await _prefs.remove(key);
    }
    return changes;
  }

  Future<bool> claimAlert(String kind, String event, DateTime now) async {
    await _prefs.reload();
    if (!isSignedIn || isDemoMode) return false;
    final key = 'alert_$kind';
    if (_prefs.getString(key) == event) return false;
    if (kind == 'sync') {
      final last = _prefs.getInt('alert_sync_ms');
      if (last != null &&
          now.millisecondsSinceEpoch - last <
              const Duration(hours: 24).inMilliseconds) {
        return false;
      }
      await _prefs.setInt('alert_sync_ms', now.millisecondsSinceEpoch);
    }
    return _prefs.setString(key, event);
  }

  Future<void> clearAccountNotificationData() async {
    final keys = <String>[
      'alert_sync',
      'alert_sync_ms',
      'alert_update',
      _keyDesiredSectionTopic,
      _keyFollowedClubIds,
      _keyHasUserCustomizedClubs,
      _keySeenClubPostIds,
      _keyClubRemindersJson,
      busRemindersKey,
      _keyVisitedMoreSections,
      _keyCachedClubs,
      _keyCachedClubPosts,
      _keyCachedNotices,
      _keyNoticesSyncedAt,
      ..._prefs.getKeys().where(
        (key) => key.startsWith(_cachedSharedQuizKeyPrefix) || key.startsWith('withdrawn_ids_'),
      ),
    ];
    for (final key in keys) {
      await _prefs.remove(key);
    }
  }

  static String _sanitizeAccount(String studentId) {
    final safe = studentId
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]'), '_');
    return safe;
  }

  // ── Notification Read State ───────────────────────────────────────────────

  String _seenKeyForAccount(String? studentId) {
    if (studentId == null) return _keySeenNoticeIds;
    final clean = studentId.trim();
    if (clean.isEmpty || clean == 'N/A' || clean == 'guest') {
      return _keySeenNoticeIds;
    }
    final safe = _sanitizeAccount(clean);
    return safe.isEmpty ? _keySeenNoticeIds : '$_seenNoticeKeyPrefix$safe';
  }

  Set<String> get seenNoticeIds => seenNoticeIdsFor(null);

  // Notification delivery must not mark the notice as read in the app.
  String? get noticeAccount => appIdentity?.studentId ?? lastStudentId;

  String _deliveryKey(String? account) =>
      'delivered_${_seenKeyForAccount(account)}';

  Set<String>? deliveredNoticeIds(String? account) =>
      _prefs.getStringList(_deliveryKey(account))?.toSet();

  Future<void> recordNoticeDelivery(String? account, Iterable<String> ids) async {
    await _prefs.reload();
    if (!isSignedIn || isDemoMode || noticeAccount != account) return;
    final known = {
      ...(deliveredNoticeIds(account) ?? getCachedNotices().map((n) => n.id)),
      ...ids,
    };
    await _prefs.setStringList(
      _deliveryKey(account),
      known.skip(known.length > 250 ? known.length - 250 : 0).toList(),
    );
  }

  Set<String> seenNoticeIdsFor(String? studentId) {
    final key = _seenKeyForAccount(studentId);
    final list = _prefs.getStringList(key) ?? const <String>[];
    return list.toSet();
  }

  Future<Set<String>> markNoticesSeen(Iterable<String> ids) =>
      markNoticesSeenFor(null, ids);

  Future<Set<String>> markNoticesSeenFor(
    String? studentId,
    Iterable<String> ids,
  ) async {
    final key = _seenKeyForAccount(studentId);
    final existing = (_prefs.getStringList(key) ?? const <String>[]).toList();
    final set = existing.toSet();
    for (final id in ids) {
      final clean = id.trim();
      if (clean.isNotEmpty && set.add(clean)) {
        existing.add(clean);
      }
    }
    // Keep bounded to the most recent 250 notice IDs.
    final trimmed = existing.length > 250
        ? existing.sublist(existing.length - 250)
        : existing;
    await _prefs.setStringList(key, trimmed);
    return trimmed.toSet();
  }

  // ── Per-Account Local Quiz Countdowns ─────────────────────────────────────

  static String _quizKeyForAccount(String studentId) {
    final safe = _sanitizeAccount(studentId);
    return '$_quizKeyPrefix${safe.isEmpty ? 'guest' : safe}';
  }

  String? getScheduledQuizzesJson(String studentId) {
    return _prefs.getString(_quizKeyForAccount(studentId));
  }

  Future<void> saveScheduledQuizzesJson(String studentId, String json) async {
    await _prefs.setString(_quizKeyForAccount(studentId), json);
  }

  static String _scopedQuizKey(String prefix, String studentId) {
    final safe = _sanitizeAccount(studentId);
    return '$prefix${safe.isEmpty ? 'guest' : safe}';
  }

  Set<String> hiddenQuizIdsFor(String studentId) {
    final list = _prefs.getStringList(
          _scopedQuizKey(_hiddenQuizKeyPrefix, studentId),
        ) ??
        const <String>[];
    return list.toSet();
  }

  Future<void> saveHiddenQuizIdsFor(String studentId, Set<String> ids) async {
    final trimmed = ids.toList(growable: false);
    await _prefs.setStringList(
      _scopedQuizKey(_hiddenQuizKeyPrefix, studentId),
      trimmed.length > 200 ? trimmed.sublist(trimmed.length - 200) : trimmed,
    );
  }

  String? getPinnedQuizzesJson(String studentId) {
    return _prefs.getString(_scopedQuizKey(_pinnedQuizKeyPrefix, studentId));
  }

  Future<void> savePinnedQuizzesJson(String studentId, String json) async {
    await _prefs.setString(
      _scopedQuizKey(_pinnedQuizKeyPrefix, studentId),
      json,
    );
  }

  Set<String> myCreatedQuizIdsFor(String studentId) {
    final list = _prefs.getStringList(
          _scopedQuizKey(_createdQuizKeyPrefix, studentId),
        ) ??
        const <String>[];
    return list.toSet();
  }

  Future<void> saveMyCreatedQuizIdsFor(
    String studentId,
    Set<String> ids,
  ) async {
    final trimmed = ids.toList(growable: false);
    await _prefs.setStringList(
      _scopedQuizKey(_createdQuizKeyPrefix, studentId),
      trimmed.length > 200 ? trimmed.sublist(trimmed.length - 200) : trimmed,
    );
  }

  // ── App-Level In-App Update State ─────────────────────────────────────────

  DateTime? get lastUpdateCheckAt {
    final ms = _prefs.getInt(_keyLastUpdateCheckMs);
    if (ms == null || ms <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> setLastUpdateCheckAt(DateTime at) async {
    await _prefs.setInt(_keyLastUpdateCheckMs, at.millisecondsSinceEpoch);
  }

  String? get snoozedUpdateTag {
    final tag = _prefs.getString(_keySnoozedUpdateTag)?.trim();
    if (tag == null || tag.isEmpty) return null;
    return tag;
  }

  DateTime? get snoozedUpdateAt {
    final ms = _prefs.getInt(_keySnoozedUpdateAtMs);
    if (ms == null || ms <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> snoozeUpdateTag(String tag, DateTime at) async {
    final clean = tag.trim();
    if (clean.isEmpty) return;
    await _prefs.setString(_keySnoozedUpdateTag, clean);
    await _prefs.setInt(_keySnoozedUpdateAtMs, at.millisecondsSinceEpoch);
  }

  Future<void> clearSnoozedUpdate() async {
    await _prefs.remove(_keySnoozedUpdateTag);
    await _prefs.remove(_keySnoozedUpdateAtMs);
  }

  String? get cachedUpdateJson {
    final raw = _prefs.getString(_keyCachedUpdateJson)?.trim();
    if (raw == null || raw.isEmpty) return null;
    return raw;
  }

  Future<void> setCachedUpdateJson(String json) async {
    await _prefs.setString(_keyCachedUpdateJson, json);
  }

  Future<void> clearCachedUpdateJson() async {
    await _prefs.remove(_keyCachedUpdateJson);
  }

  // ── Remote Data Manifest Throttle ─────────────────────────────────────────

  DateTime? get lastManifestFetchAt {
    final ms = _prefs.getInt(_keyLastManifestFetchMs);
    if (ms == null || ms <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }

  Future<void> setLastManifestFetchAt(DateTime? at) async {
    if (at == null) {
      await _prefs.remove(_keyLastManifestFetchMs);
      return;
    }
    await _prefs.setInt(
      _keyLastManifestFetchMs,
      at.toUtc().millisecondsSinceEpoch,
    );
  }

  String? get cachedCurrentTermId {
    final val = _prefs.getString(_keyCachedCurrentTermId)?.trim() ?? '';
    return val.isEmpty ? null : val;
  }

  Future<void> setCachedCurrentTermId(String? termId) async {
    final clean = termId?.trim() ?? '';
    if (clean.isEmpty) {
      await _prefs.remove(_keyCachedCurrentTermId);
    } else {
      await _setIfChanged(_keyCachedCurrentTermId, clean);
    }
  }

  // ── Notification Permission Prompt ────────────────────────────────────────

  bool get notificationPromptShown =>
      _prefs.getBool(_keyNotificationPromptShown) ?? false;

  Future<void> setNotificationPromptShown(bool shown) async {
    await _prefs.setBool(_keyNotificationPromptShown, shown);
  }

  bool get notificationOsPromptAttempted =>
      _prefs.getBool(_keyNotificationOsPromptAttempted) ?? false;

  Future<void> setNotificationOsPromptAttempted(bool attempted) async {
    await _prefs.setBool(_keyNotificationOsPromptAttempted, attempted);
  }

  // ── Notification Category Preferences & FCM Topic State ───────────────────

  NotificationPreferences get notificationPreferences => NotificationPreferences(
        noticesEnabled: _prefs.getBool(_keyNotifNotices) ?? true,
        quizzesEnabled: _prefs.getBool(_keyNotifQuizzes) ?? true,
        paymentsEnabled: _prefs.getBool(_keyNotifPayments) ?? true,
        syncUpdatesEnabled: _prefs.getBool(_keyNotifSync) ?? true,
        clubsEnabled: _prefs.getBool(_keyNotifClubs) ?? true,
        routineEnabled: _prefs.getBool(_keyNotifRoutine) ?? true,
        studentMessagesEnabled: _prefs.getBool(_keyNotifStudentMessages) ?? true,
        studentAnnouncementsEnabled:
            _prefs.getBool(_keyNotifStudentAnnouncements) ?? true,
        appUpdatesEnabled: _prefs.getBool(_keyNotifAppUpdates) ?? true,
      );

  Future<void> saveNotificationPreferences(
    NotificationPreferences value,
  ) async {
    await _prefs.setBool(_keyNotifNotices, value.noticesEnabled);
    await _prefs.setBool(_keyNotifQuizzes, value.quizzesEnabled);
    await _prefs.setBool(_keyNotifPayments, value.paymentsEnabled);
    await _prefs.setBool(_keyNotifSync, value.syncUpdatesEnabled);
    await _prefs.setBool(_keyNotifClubs, value.clubsEnabled);
    await _prefs.setBool(_keyNotifRoutine, value.routineEnabled);
    await _prefs.setBool(_keyNotifStudentMessages, value.studentMessagesEnabled);
    await _prefs.setBool(
      _keyNotifStudentAnnouncements,
      value.studentAnnouncementsEnabled,
    );
    await _prefs.setBool(_keyNotifAppUpdates, value.appUpdatesEnabled);
  }

  String? get desiredSectionTopic => _prefs.getString(_keyDesiredSectionTopic);

  Future<void> setDesiredSectionTopic(String? topic) async {
    if (topic == null) {
      await _prefs.remove(_keyDesiredSectionTopic);
    } else {
      await _prefs.setString(_keyDesiredSectionTopic, topic);
    }
  }

  String? get subscribedSectionTopic {
    final val = _prefs.getString(_keySubscribedSectionTopic)?.trim();
    return (val == null || val.isEmpty) ? null : val;
  }

  Future<void> setSubscribedSectionTopic(String? topic) async {
    final clean = topic?.trim();
    if (clean == null || clean.isEmpty) {
      await _prefs.remove(_keySubscribedSectionTopic);
    } else {
      await _prefs.setString(_keySubscribedSectionTopic, clean);
    }
  }

  // ── Followed Clubs, Club Alerts & What's New ──────────────────────────────

  Set<String> get followedClubIds {
    final stored = _prefs.getStringList(_keyFollowedClubIds);
    if (stored == null) {
      return Set<String>.from(defaultFollowedClubIds);
    }
    return stored
        .map((id) => id.trim().toLowerCase())
        .where((id) => id.isNotEmpty)
        .toSet();
  }

  bool get hasUserCustomizedFollowedClubs =>
      _prefs.getBool(_keyHasUserCustomizedClubs) ?? false;

  Future<void> setFollowedClubIds(
    Set<String> ids, {
    bool markUserCustomized = true,
  }) async {
    final clean = ids
        .map((id) => id.trim().toLowerCase())
        .where((id) => id.isNotEmpty)
        .toList(growable: false);
    await _prefs.setStringList(_keyFollowedClubIds, clean);
    if (markUserCustomized) {
      await _prefs.setBool(_keyHasUserCustomizedClubs, true);
    }
  }

  Set<String> get subscribedClubTopics {
    final stored =
        _prefs.getStringList(_keySubscribedClubTopics) ?? const <String>[];
    return stored
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toSet();
  }

  Future<void> setSubscribedClubTopics(Set<String> topics) async {
    final clean = topics
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList(growable: false);
    await _prefs.setStringList(_keySubscribedClubTopics, clean);
  }

  Set<String> get seenClubPostIds {
    final list = _prefs.getStringList(_keySeenClubPostIds) ?? const <String>[];
    return list.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
  }

  Future<Set<String>> markClubPostsSeen(Iterable<String> ids) async {
    final existing =
        (_prefs.getStringList(_keySeenClubPostIds) ?? const <String>[]).toList();
    final set = existing.toSet();
    for (final id in ids) {
      final clean = id.trim();
      if (clean.isNotEmpty && set.add(clean)) {
        existing.add(clean);
      }
    }
    final trimmed = existing.length > 250
        ? existing.sublist(existing.length - 250)
        : existing;
    await _prefs.setStringList(_keySeenClubPostIds, trimmed);
    return trimmed.toSet();
  }

  String? get seenWhatsNewVersion {
    final val = _prefs.getString(_keySeenWhatsNewVersion)?.trim();
    return (val == null || val.isEmpty) ? null : val;
  }

  Future<void> setSeenWhatsNewVersion(String version) async {
    final clean = version.trim();
    if (clean.isEmpty) return;
    await _prefs.setString(_keySeenWhatsNewVersion, clean);
  }

  String? get clubRemindersJson {
    final val = _prefs.getString(_keyClubRemindersJson)?.trim();
    return (val == null || val.isEmpty) ? null : val;
  }

  Future<void> saveClubRemindersJson(String json) async {
    await _prefs.setString(_keyClubRemindersJson, json);
  }

  // ── First-Time More Tab Exploration Dots ──────────────────────────────────

  Set<String> get visitedMoreSections {
    final list =
        _prefs.getStringList(_keyVisitedMoreSections) ?? const <String>[];
    return list.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
  }

  Future<Set<String>> markMoreSectionVisited(String sectionId) async {
    final clean = sectionId.trim();
    if (clean.isEmpty) return visitedMoreSections;
    final next = visitedMoreSections..add(clean);
    await _prefs.setStringList(_keyVisitedMoreSections, next.toList());
    return next;
  }

  // ── Saved Theme Preference (Auto / Light / Dark) ──────────────────────────

  ThemeMode get themeMode {
    final raw = _prefs.getString(_keyThemeMode)?.trim().toLowerCase();
    return switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await _prefs.setString(_keyThemeMode, value);
  }

  // ── Firebase Anonymous UID Ownership (persisted across logout/login) ────

  String? get firebaseUidOwnerStudentId {
    final val = _prefs.getString(_keyFirebaseUidOwnerStudentId)?.trim() ?? '';
    if (_isInvalidStudentId(val)) return null;
    return val;
  }

  Future<void> setFirebaseUidOwnerStudentId(String? studentId) async {
    final clean = studentId?.trim() ?? '';
    if (_isInvalidStudentId(clean)) {
      await _prefs.remove(_keyFirebaseUidOwnerStudentId);
      return;
    }
    await _prefs.setString(_keyFirebaseUidOwnerStudentId, clean);
  }

  // ── Stable Install ID & Offline Sign-Out Retry (persisted across logout) ──

  String? get installId {
    final val = _prefs.getString(_keyInstallId)?.trim() ?? '';
    if (!_validInstallIdPattern.hasMatch(val)) return null;
    return val;
  }

  Future<String> getOrCreateInstallId({String Function()? idGenerator}) async {
    final existing = installId;
    if (existing != null) return existing;
    final generated = (idGenerator?.call() ?? const Uuid().v4()).trim();
    if (!_validInstallIdPattern.hasMatch(generated)) {
      throw ArgumentError.value(generated, 'installId', 'Invalid install ID.');
    }
    await _prefs.setString(_keyInstallId, generated);
    return generated;
  }

  String? get pendingSignedOutUid {
    final val = _prefs.getString(_keyPendingSignedOutUid)?.trim() ?? '';
    return val.isEmpty ? null : val;
  }

  Future<void> setPendingSignedOutUid(String? uid) async {
    final clean = uid?.trim() ?? '';
    if (clean.isEmpty) {
      await _prefs.remove(_keyPendingSignedOutUid);
      return;
    }
    await _prefs.setString(_keyPendingSignedOutUid, clean);
  }

  String? get coordinatorRecoveredKey {
    final val = _prefs.getString(_keyCoordinatorRecoveredKey)?.trim() ?? '';
    return val.isEmpty ? null : val;
  }

  Future<void> setCoordinatorRecoveredKey(String? value) async {
    final clean = value?.trim() ?? '';
    if (clean.isEmpty) {
      await _prefs.remove(_keyCoordinatorRecoveredKey);
      return;
    }
    await _prefs.setString(_keyCoordinatorRecoveredKey, clean);
  }

  // ── Lightweight Local Feed Caches (instant cold-start loading) ───────────

  String _sharedQuizCacheKey(String sectionKey) =>
      '$_cachedSharedQuizKeyPrefix${_sanitizeAccount(sectionKey)}';

  Set<String> withdrawnQuizIds(String section) =>
      (_prefs.getStringList('withdrawn_ids_$section') ?? const <String>[]).toSet();

  Future<void> markWithdrawal(String section, String id) async {
    final ids = withdrawnQuizIds(section);
    await _prefs.setStringList('withdrawn_ids_$section', {id, ...ids}.take(100).toList());
    await removeCachedSharedQuiz(section, id);
  }

  Future<void> confirmActiveQuizzes(String section, Iterable<String> active) async {
    final ids = withdrawnQuizIds(section);
    final before = ids.length;
    ids.removeAll(active);
    if (ids.length != before) {
      await _prefs.setStringList('withdrawn_ids_$section', ids.toList());
    }
  }

  List<SharedQuizDoc> getCachedSharedQuizzes(String sectionKey) {
    if (sectionKey.trim().isEmpty) return const <SharedQuizDoc>[];
    return SharedQuizDoc.decodeList(
      _prefs.getString(_sharedQuizCacheKey(sectionKey)),
    );
  }

  Future<void> saveCachedSharedQuizzes(
    String sectionKey,
    List<SharedQuizDoc> items,
  ) async {
    if (sectionKey.trim().isEmpty) return;
    final trimmed = items.length > 30 ? items.sublist(0, 30) : items;
    await _setIfChanged(
      _sharedQuizCacheKey(sectionKey),
      SharedQuizDoc.encodeList(trimmed),
    );
  }

  Future<void> removeCachedSharedQuiz(String sectionKey, String quizId) async {
    final cleanId = quizId.trim();
    if (sectionKey.trim().isEmpty || cleanId.isEmpty) return;
    final existing = getCachedSharedQuizzes(sectionKey);
    final next =
        existing.where((q) => q.id != cleanId).toList(growable: false);
    if (next.length == existing.length) return;
    await saveCachedSharedQuizzes(sectionKey, next);
  }

  List<ClubInfo> getCachedClubs() =>
      ClubInfo.decodeList(_prefs.getString(_keyCachedClubs));

  Future<void> saveCachedClubs(List<ClubInfo> clubs) async {
    if (clubs.isEmpty) return;
    await _setIfChanged(_keyCachedClubs, ClubInfo.encodeList(clubs));
  }

  List<ClubPost> getCachedClubPosts() =>
      ClubPost.decodeList(_prefs.getString(_keyCachedClubPosts));

  Future<void> saveCachedClubPosts(List<ClubPost> posts) async {
    final trimmed = posts.length > 30 ? posts.sublist(0, 30) : posts;
    await _setIfChanged(_keyCachedClubPosts, ClubPost.encodeList(trimmed));
  }

  List<NoticeItem> getCachedNotices() =>
      NoticeItem.decodeList(_prefs.getString(_keyCachedNotices));

  DateTime? get noticesSyncedAt {
    final ms = _prefs.getInt(_keyNoticesSyncedAt);
    return ms == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }

  Future<void> saveCachedNotices(
    List<NoticeItem> notices, {
    DateTime? syncedAt,
  }) async {
    final trimmed = notices.length > 40 ? notices.sublist(0, 40) : notices;
    if (await _prefs.setString(
      _keyCachedNotices,
      NoticeItem.encodeList(trimmed),
    )) {
      await _prefs.setInt(
        _keyNoticesSyncedAt,
        (syncedAt ?? DateTime.now()).millisecondsSinceEpoch,
      );
    }
  }
}
