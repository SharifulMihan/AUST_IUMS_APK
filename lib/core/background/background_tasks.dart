import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../../features/shared/domain/models/notice_models.dart';
import '../network/aust_notice_service.dart';
import '../notifications/exam_notification_service.dart';
import '../notifications/notification_channels.dart';
import '../storage/app_preferences.dart';

const String noticeFallbackTaskName = 'aust_notice_poll_fallback_v1';
const String noticeFallbackUniqueName = 'aust_notice_poll_fallback_periodic';

/// Top-level WorkManager background dispatcher.
///
/// **Disabled by default** — only scheduled on Android devices where FCM token
/// retrieval fails (e.g. devices without Google Play Services).
@pragma('vm:entry-point')
void backgroundTaskDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    if (task != noticeFallbackTaskName) return true;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.reload();
      final prefs = AppPreferences(sp);
      if (!prefs.isSignedIn ||
          prefs.isDemoMode ||
          !prefs.notificationPreferences.noticesEnabled) {
        return true;
      }

      final service = AustNoticeService();
      final rawNotices = await service.fetchOfficialNotices();
      final recent = AustNoticeService.filterRecent(rawNotices, DateTime.now());
      final accountId = BackgroundTasks.resolveAccountId(prefs);
      await sp.reload();
      if (!prefs.isSignedIn ||
          prefs.isDemoMode ||
          !prefs.notificationPreferences.noticesEnabled ||
          BackgroundTasks.resolveAccountId(prefs) != accountId) {
        return true;
      }
      final unseen = BackgroundTasks.findUnseenRecentNotices(
        recentNotices: recent,
        seenIds: prefs.seenNoticeIdsFor(accountId),
      );

      if (unseen.isEmpty) return true;

      final notifications = ExamNotificationService();
      await notifications.initialize();

      if (unseen.length <= 3) {
        for (final notice in unseen) {
          await notifications.showImmediate(
            id: ('bg_notice_${notice.id}'.hashCode) & 0x7FFFFFFF,
            channelId: NotificationChannels.noticesId,
            title: 'New AUST Notice',
            body: notice.title,
            payload: 'route:/notices',
          );
        }
      } else {
        await notifications.showImmediate(
          id: ('bg_notice_batch_${unseen.first.id}'.hashCode) & 0x7FFFFFFF,
          channelId: NotificationChannels.noticesId,
          title: '${unseen.length} New AUST Notices',
          body: unseen.first.title,
          payload: 'route:/notices',
        );
      }

      await prefs.markNoticesSeenFor(accountId, unseen.map((n) => n.id));
    } catch (_) {
      // Never crash WorkManager; let Android retry on the next 6h window.
    }
    return true;
  });
}

abstract final class BackgroundTasks {
  static bool _initialized = false;

  /// Resolves the active student account ID used to scope `seen_notice_ids_v2_*`
  /// storage keys consistently with the foreground notices screen.
  static String? resolveAccountId(AppPreferences prefs) =>
      prefs.appIdentity?.studentId ?? prefs.lastStudentId;

  /// Pure filter identifying recent notices not yet recorded in [seenIds].
  static List<NoticeItem> findUnseenRecentNotices({
    required List<NoticeItem> recentNotices,
    required Set<String> seenIds,
  }) {
    return recentNotices
        .where((n) => n.id.trim().isNotEmpty && !seenIds.contains(n.id.trim()))
        .toList(growable: false);
  }

  /// Registers the 6-hour periodic notice fallback worker on Android ONLY when
  /// FCM is unavailable (no Play Services).
  static Future<void> enableNoticeFallbackPolling() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      if (!_initialized) {
        await Workmanager().initialize(backgroundTaskDispatcher);
        _initialized = true;
      }
      await Workmanager().registerPeriodicTask(
        noticeFallbackUniqueName,
        noticeFallbackTaskName,
        frequency: const Duration(hours: 6),
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
    } catch (_) {}
  }

  static Future<void> disableNoticeFallbackPolling() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await Workmanager().cancelByUniqueName(noticeFallbackUniqueName);
    } catch (_) {}
  }
}
