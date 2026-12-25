import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/storage/app_preferences.dart';
import '../data/clubs_repository.dart';
import '../domain/club_models.dart';

final clubsRepositoryProvider = Provider<ClubsRepository>((ref) {
  final session = ref.watch(appSessionProvider);
  return FirestoreClubsRepository(isDemo: session.isDemo);
});

final clubsListProvider = StreamProvider<List<ClubInfo>>((ref) {
  return ref.watch(clubsRepositoryProvider).watchClubs();
});

final clubsMapProvider = Provider<Map<String, ClubInfo>>((ref) {
  final clubs = ref.watch(clubsListProvider).valueOrNull ?? ClubInfo.defaults;
  return <String, ClubInfo>{
    for (final club in clubs) club.id: club,
  };
});

final clubPostsProvider = StreamProvider<List<ClubPost>>((ref) {
  return ref.watch(clubsRepositoryProvider).watchRecentPosts(limit: 30);
});

class FollowedClubsNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    final prefs = ref.watch(appPreferencesProvider);
    return prefs?.followedClubIds ??
        Set<String>.from(AppPreferences.defaultFollowedClubIds);
  }

  Future<void> toggle(String clubId) async {
    final clean = clubId.trim().toLowerCase();
    if (clean.isEmpty) return;
    final next = Set<String>.from(state);
    if (next.contains(clean)) {
      next.remove(clean);
    } else {
      next.add(clean);
    }
    state = next;
    await ref.read(appPreferencesProvider)?.setFollowedClubIds(next);
    await ref.read(pushServiceProvider).syncTopics(
          prefs: ref.read(notificationPrefsProvider),
          sectionKey: ref.read(sectionKeyProvider),
          followedClubIds: next,
        );
  }

  Future<void> setFollowing(String clubId, bool following) async {
    final clean = clubId.trim().toLowerCase();
    if (clean.isEmpty) return;
    final next = Set<String>.from(state);
    final changed = following ? next.add(clean) : next.remove(clean);
    if (!changed) return;
    state = next;
    await ref.read(appPreferencesProvider)?.setFollowedClubIds(next);
    await ref.read(pushServiceProvider).syncTopics(
          prefs: ref.read(notificationPrefsProvider),
          sectionKey: ref.read(sectionKeyProvider),
          followedClubIds: next,
        );
  }
}

final followedClubIdsProvider =
    NotifierProvider<FollowedClubsNotifier, Set<String>>(
  FollowedClubsNotifier.new,
);

final followedClubPostsProvider = Provider<List<ClubPost>>((ref) {
  final posts = ref.watch(clubPostsProvider).valueOrNull ?? const <ClubPost>[];
  final followed = ref.watch(followedClubIdsProvider);
  if (followed.isEmpty) return const <ClubPost>[];
  return posts
      .where((p) => !p.isRemoved && followed.contains(p.clubId))
      .toList(growable: false);
});

final latestFollowedPosterProvider = Provider<ClubPost?>((ref) {
  final posts = ref.watch(followedClubPostsProvider);
  for (final post in posts) {
    if (post.hasPosterImage) return post;
  }
  return null;
});

class SeenClubPostsNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    final prefs = ref.watch(appPreferencesProvider);
    return prefs?.seenClubPostIds ?? const <String>{};
  }

  Future<void> markSeen(Iterable<String> postIds) async {
    final clean = postIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toList(growable: false);
    if (clean.isEmpty) return;
    final next = <String>{...state, ...clean};
    if (next.length == state.length) return;
    state = next;
    await ref.read(appPreferencesProvider)?.markClubPostsSeen(clean);
  }
}

final seenClubPostIdsProvider =
    NotifierProvider<SeenClubPostsNotifier, Set<String>>(
  SeenClubPostsNotifier.new,
);

final unreadClubPostCountProvider = Provider<int>((ref) {
  final posts = ref.watch(followedClubPostsProvider);
  final seen = ref.watch(seenClubPostIdsProvider);
  return posts.where((p) => !seen.contains(p.id)).length;
});

class ClubRemindersNotifier
    extends Notifier<Map<String, ClubReminderRecord>> {
  @override
  Map<String, ClubReminderRecord> build() {
    final prefs = ref.watch(appPreferencesProvider);
    return ClubReminderRecord.decodeMap(prefs?.clubRemindersJson);
  }

  bool isReminded(String postId) => state.containsKey(postId);

  Future<void> _persist(Map<String, ClubReminderRecord> next) async {
    state = next;
    await ref
        .read(appPreferencesProvider)
        ?.saveClubRemindersJson(ClubReminderRecord.encodeMap(next));
  }

  /// Toggles the local 1-hour-before reminder for [post]. Returns `true` if
  /// a reminder is now scheduled, `false` if cancelled or unavailable.
  Future<bool> toggleReminder({
    required ClubPost post,
    required ClubInfo club,
    DateTime? now,
  }) async {
    final notifier = ref.read(examNotificationServiceProvider);
    if (state.containsKey(post.id)) {
      await notifier.cancelClubEventReminder(post.id);
      final next = Map<String, ClubReminderRecord>.from(state)
        ..remove(post.id);
      await _persist(next);
      return false;
    }

    if (!post.hasTime || post.eventAt == null) return false;
    await notifier.requestPermission();
    final scheduled = await notifier.scheduleClubEventReminder(
      clubId: club.id,
      clubName: club.name,
      postId: post.id,
      title: post.title,
      eventAt: post.eventAt!,
      place: post.place,
      now: now,
    );
    if (!scheduled) return false;

    final next = Map<String, ClubReminderRecord>.from(state);
    next[post.id] = ClubReminderRecord(
      clubId: club.id,
      postId: post.id,
      title: post.title,
      eventAt: post.eventAt!,
    );
    await _persist(next);
    return true;
  }

  Future<void> cancelReminder(String postId) async {
    if (!state.containsKey(postId)) return;
    await ref
        .read(examNotificationServiceProvider)
        .cancelClubEventReminder(postId);
    final next = Map<String, ClubReminderRecord>.from(state)..remove(postId);
    await _persist(next);
  }

  /// Cancels any saved local reminder whose post was removed, no longer has a
  /// time, or had its `eventAt` time changed.
  Future<void> reconcileWithActivePosts(List<ClubPost> activePosts) async {
    if (state.isEmpty) return;
    final byId = <String, ClubPost>{
      for (final p in activePosts)
        if (!p.isRemoved) p.id: p,
    };
    final toCancel = <String>[];
    for (final entry in state.entries) {
      final post = byId[entry.key];
      final saved = entry.value;
      if (post == null ||
          !post.hasTime ||
          post.eventAt == null ||
          post.eventAt!.millisecondsSinceEpoch !=
              saved.eventAt.millisecondsSinceEpoch) {
        toCancel.add(entry.key);
      }
    }
    if (toCancel.isEmpty) return;

    final next = Map<String, ClubReminderRecord>.from(state);
    final service = ref.read(examNotificationServiceProvider);
    for (final postId in toCancel) {
      next.remove(postId);
      unawaited(service.cancelClubEventReminder(postId));
    }
    await _persist(next);
  }
}

final clubRemindersProvider = NotifierProvider<ClubRemindersNotifier,
    Map<String, ClubReminderRecord>>(
  ClubRemindersNotifier.new,
);
