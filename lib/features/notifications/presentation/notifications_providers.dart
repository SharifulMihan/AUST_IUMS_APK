import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/identity/section_key.dart';
import '../../clubs/presentation/clubs_providers.dart';
import '../data/message_feed.dart';
import '../domain/student_messages.dart';

final studentMessagesProvider = FutureProvider<StudentMessages>((ref) async {
  final cached = ref.watch(appPreferencesProvider)?.cachedMessageFeed;
  return MessageFeed.parse(cached) ?? await loadBundledStudentMessages();
});

final messageFeedProvider = Provider<MessageFeed?>((ref) {
  final prefs = ref.watch(appPreferencesProvider);
  return prefs == null ? null : MessageFeed(prefs);
});

final messageRefreshProvider = Provider.autoDispose<void>((ref) {
  final live = ref.watch(appSessionProvider.select(
    (s) => s.isAuthenticated && !s.isDemo,
  ));
  final feed = ref.watch(messageFeedProvider);
  if (!live || feed == null) return;
  var disposed = false;
  Future<void> refresh() async {
    if (await feed.refresh() && !disposed) {
      ref.invalidate(studentMessagesProvider);
    }
  }
  unawaited(refresh());
  final timer = Timer.periodic(const Duration(minutes: 10), (_) => refresh());
  ref.onDispose(() {
    disposed = true;
    timer.cancel();
  });
});

// Refresh class status and today's message even if the tab stays open.
final todayClockProvider = Provider.autoDispose<DateTime>((ref) {
  final now = ref.watch(routineClockProvider)();
  final timer = Timer(
    Duration(milliseconds: 60000 - now.second * 1000 - now.millisecond),
    ref.invalidateSelf,
  );
  ref.onDispose(timer.cancel);
  return now;
});

final studentScheduleProvider = Provider<StudentSchedule?>((ref) {
  final messages = ref.watch(studentMessagesProvider).valueOrNull;
  final holidays = ref.watch(holidaysProvider).valueOrNull;
  final calendar = ref.watch(academicCalendarProvider).valueOrNull;
  if (messages == null || holidays == null || calendar == null) return null;
  final identity = ref.watch(appIdentityProvider);
  final departmentCode = identity == null
      ? null
      : SectionKey.resolveDepartmentCode(
          departmentCode: identity.departmentCode,
          department: identity.department,
        );
  return StudentSchedule(
    messages,
    holidays,
    calendar,
    departmentCode: departmentCode,
  );
});

final studentAlarmsProvider = Provider.autoDispose<void>((ref) {
  final session = ref.watch(appSessionProvider);
  if (!session.isAuthenticated ||
      session.isDemo ||
      ref.watch(appPreferencesProvider)?.isSignedIn != true) {
    return;
  }
  ref.watch(notificationPermissionRevisionProvider);
  final evergreenEnabled = ref.watch(
    notificationPrefsProvider.select((p) => p.studentMessagesEnabled),
  );
  final announcementsEnabled = ref.watch(
    notificationPrefsProvider.select((p) => p.studentAnnouncementsEnabled),
  );
  final anyEnabled = evergreenEnabled || announcementsEnabled;
  final schedule = anyEnabled ? ref.watch(studentScheduleProvider) : null;
  if (anyEnabled && schedule == null) return;
  unawaited(
    ref.watch(examNotificationServiceProvider).syncStudentMessages(
          schedule,
          evergreenEnabled: evergreenEnabled,
          announcementsEnabled: announcementsEnabled,
        ),
  );
});

final activeHomeStudentNoticeProvider = Provider.autoDispose<StudentNotice?>((ref) {
  if (!ref.watch(notificationPrefsProvider).studentMessagesEnabled) return null;
  final now = ref.watch(todayClockProvider);
  final notice = ref.watch(studentScheduleProvider)?.noticeOn(now);
  if (notice == null || !notice.showsOnHomeCard || notice.at.isAfter(now)) {
    return null;
  }
  return notice;
});

final activeScheduledHomeCardsProvider =
    Provider.autoDispose<List<ResolvedScheduledMessage>>((ref) {
  final now = ref.watch(todayClockProvider);
  return ref.watch(studentScheduleProvider)?.scheduledHomeCardsAt(now) ??
      const <ResolvedScheduledMessage>[];
});

final activeScheduledNotificationsProvider =
    Provider.autoDispose<List<ResolvedScheduledMessage>>((ref) {
  if (!ref.watch(notificationPrefsProvider).studentAnnouncementsEnabled) {
    return const <ResolvedScheduledMessage>[];
  }
  final now = ref.watch(todayClockProvider);
  return ref
          .watch(studentScheduleProvider)
          ?.activeScheduledNotificationsAt(now) ??
      const <ResolvedScheduledMessage>[];
});

class SeenScheduledMessagesNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    return ref.watch(appPreferencesProvider)?.seenScheduledMessageKeys ??
        const <String>{};
  }

  Future<void> markSeen(Iterable<String> keys) async {
    final prefs = ref.read(appPreferencesProvider);
    final next = <String>{
      ...state,
      ...keys.map((k) => k.trim()).where((k) => k.isNotEmpty),
    };
    if (next.length == state.length) return;
    state = next;
    await prefs?.markScheduledMessagesSeen(keys);
  }
}

final seenScheduledMessageKeysProvider =
    NotifierProvider<SeenScheduledMessagesNotifier, Set<String>>(
  SeenScheduledMessagesNotifier.new,
);

final unreadScheduledAnnouncementsCountProvider = Provider<int>((ref) {
  final active = ref.watch(activeScheduledNotificationsProvider);
  if (active.isEmpty) return 0;
  final seen = ref.watch(seenScheduledMessageKeysProvider);
  return active.where((item) => !seen.contains(item.occurrenceKey)).length;
});

final installedAppVersionProvider = FutureProvider<String>((ref) async {
  try {
    final platform = ref.watch(appUpdatePlatformProvider);
    if (!platform.isSupported) return '3.2.0';
    final env = await platform.getEnvironment();
    final v = env.appVersion;
    return '${v.major}.${v.minor}.${v.patch}';
  } catch (_) {
    return '3.2.0';
  }
});

class SeenWhatsNewNotifier extends Notifier<String?> {
  @override
  String? build() {
    return ref.watch(appPreferencesProvider)?.seenWhatsNewVersion;
  }

  Future<void> markSeen(String version) async {
    final clean = version.trim();
    if (clean.isEmpty || state == clean) return;
    state = clean;
    await ref.read(appPreferencesProvider)?.setSeenWhatsNewVersion(clean);
  }
}

final seenWhatsNewVersionProvider =
    NotifierProvider<SeenWhatsNewNotifier, String?>(
  SeenWhatsNewNotifier.new,
);

/// Current app-update label used to decide unread status for the App updates section.
final activeWhatsNewVersionKeyProvider = Provider<String>((ref) {
  final availableUpdate = ref.watch(availableAppUpdateProvider);
  if (availableUpdate != null) {
    final v = availableUpdate.version;
    return '${v.major}.${v.minor}.${v.patch}';
  }
  return ref.watch(installedAppVersionProvider).valueOrNull ?? '3.2.0';
});

final hasUnreadWhatsNewProvider = Provider<bool>((ref) {
  final targetVersion = ref.watch(activeWhatsNewVersionKeyProvider);
  final seenVersion = ref.watch(seenWhatsNewVersionProvider);
  return seenVersion != targetVersion;
});

final totalUnreadNotificationsProvider = Provider<int>((ref) {
  final notices = ref.watch(unreadNoticeCountProvider);
  final clubPosts = ref.watch(unreadClubPostCountProvider);
  final scheduled = ref.watch(unreadScheduledAnnouncementsCountProvider);
  final appUpdate = ref.watch(hasUnreadWhatsNewProvider) ? 1 : 0;
  return notices + clubPosts + scheduled + appUpdate;
});

Future<void> markAllNotificationsRead(WidgetRef ref) async {
  final scheduled = ref.read(activeScheduledNotificationsProvider);
  if (scheduled.isNotEmpty) {
    await ref
        .read(seenScheduledMessageKeysProvider.notifier)
        .markSeen(scheduled.map((s) => s.occurrenceKey));
  }
  final notices = ref.read(noticesProvider).valueOrNull ?? const [];
  if (notices.isNotEmpty) {
    await ref
        .read(seenNoticeIdsProvider.notifier)
        .markSeen(notices.map((n) => n.id));
  }
  final clubPosts = ref.read(followedClubPostsProvider);
  if (clubPosts.isNotEmpty) {
    await ref
        .read(seenClubPostIdsProvider.notifier)
        .markSeen(clubPosts.map((p) => p.id));
  }
  final versionKey = ref.read(activeWhatsNewVersionKeyProvider);
  await ref.read(seenWhatsNewVersionProvider.notifier).markSeen(versionKey);
}
