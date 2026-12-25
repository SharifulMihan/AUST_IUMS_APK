import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../clubs/presentation/clubs_providers.dart';

final installedAppVersionProvider = FutureProvider<String>((ref) async {
  try {
    final platform = ref.watch(appUpdatePlatformProvider);
    if (!platform.isSupported) return '3.1.0';
    final env = await platform.getEnvironment();
    final v = env.appVersion;
    return '${v.major}.${v.minor}.${v.patch}';
  } catch (_) {
    return '3.1.0';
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
  return ref.watch(installedAppVersionProvider).valueOrNull ?? '3.1.0';
});

final hasUnreadWhatsNewProvider = Provider<bool>((ref) {
  final targetVersion = ref.watch(activeWhatsNewVersionKeyProvider);
  final seenVersion = ref.watch(seenWhatsNewVersionProvider);
  return seenVersion != targetVersion;
});

final totalUnreadNotificationsProvider = Provider<int>((ref) {
  final notices = ref.watch(unreadNoticeCountProvider);
  final clubPosts = ref.watch(unreadClubPostCountProvider);
  final appUpdate = ref.watch(hasUnreadWhatsNewProvider) ? 1 : 0;
  return notices + clubPosts + appUpdate;
});

Future<void> markAllNotificationsRead(WidgetRef ref) async {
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
