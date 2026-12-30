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
/// A valid FCM token doesn't guarantee delivery to a stopped process.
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

      final accountId = BackgroundTasks.resolveAccountId(prefs);
      final notifications = ExamNotificationService();
      if (await notifications.areNotificationsEnabled() != true) return true;
      final service = AustNoticeService();
      final rawNotices = await service.fetchOfficialNotices();
      final recent = AustNoticeService.filterRecent(rawNotices, DateTime.now());
      await sp.reload();
      if (!prefs.isSignedIn ||
          prefs.isDemoMode ||
          !prefs.notificationPreferences.noticesEnabled ||
          BackgroundTasks.resolveAccountId(prefs) != accountId) {
        return true;
      }
      final known = prefs.deliveredNoticeIds(accountId);
      if (known == null) {
        // On first install establish a baseline without replaying the archive.
        final cached = prefs.getCachedNotices();
        final baseline = cached.isEmpty ? recent : cached;
        await prefs.recordNoticeDelivery(accountId, baseline.map((n) => n.id));
        if (cached.isEmpty) return true;
      }
      final unseen = BackgroundTasks.findUnseenRecentNotices(
        recentNotices: recent,
        seenIds: {
          ...prefs.seenNoticeIdsFor(accountId),
          ...?prefs.deliveredNoticeIds(accountId),
        },
      );

      if (unseen.isEmpty) return true;

      if (unseen.length <= 3) {
        for (final notice in unseen) {
          await BackgroundTasks.postNotice(
            prefs,
            notifications,
            accountId,
            [notice.id],
            title: 'New AUST Notice',
            body: notice.title,
          );
        }
      } else {
        await BackgroundTasks.postNotice(
          prefs,
          notifications,
          accountId,
          unseen.map((n) => n.id).toList(),
          title: '${unseen.length} New AUST Notices',
          body: unseen.first.title,
        );
      }
    } catch (_) {
      // The next connected periodic run can retry without a busy loop.
    }
    return true;
  });
}

abstract final class BackgroundTasks {
  static bool _initialized = false;
  static Future<void> _pollingChanges = Future.value();

  static Future<void> setNoticePolling(bool enabled) {
    return _pollingChanges = _pollingChanges.then(
      (_) => enabled
          ? enableNoticeFallbackPolling()
          : disableNoticeFallbackPolling(),
    );
  }

  /// Resolves the active student account ID used to scope `seen_notice_ids_v2_*`
  /// storage keys consistently with the foreground notices screen.
  static String? resolveAccountId(AppPreferences prefs) => prefs.noticeAccount;

  static Future<void> postNotice(
    AppPreferences prefs,
    ExamNotificationService service,
    String? account,
    List<String> ids, {
    required String title,
    required String body,
  }) async {
    if (ids.isEmpty || await service.areNotificationsEnabled() != true) return;
    await prefs.rawPreferences.reload();
    if (!prefs.isSignedIn ||
        prefs.isDemoMode ||
        prefs.noticeAccount != account ||
        !prefs.notificationPreferences.noticesEnabled ||
        prefs.seenNoticeIdsFor(account).contains(ids.first) ||
        (prefs.deliveredNoticeIds(account)?.contains(ids.first) ?? false)) {
      return;
    }
    // A simultaneous push and poll replace the same tray item.
    final posted = await service.showImmediate(
      id: 6000000 + (ids.first.hashCode % 1000000),
      channelId: NotificationChannels.noticesId,
      title: title,
      body: body,
      payload: 'route:/notices',
    );
    if (posted) await prefs.recordNoticeDelivery(account, ids);
  }

  /// Pure filter identifying recent notices not yet recorded in [seenIds].
  static List<NoticeItem> findUnseenRecentNotices({
    required List<NoticeItem> recentNotices,
    required Set<String> seenIds,
  }) {
    return recentNotices
        .where((n) => n.id.trim().isNotEmpty && !seenIds.contains(n.id.trim()))
        .toList(growable: false);
  }

  /// Keep one connected job even when FCM registration succeeded.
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
        frequency: const Duration(hours: 1),
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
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
