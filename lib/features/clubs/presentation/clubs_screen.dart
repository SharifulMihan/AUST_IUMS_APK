import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/components/state_views.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../domain/club_models.dart';
import 'club_widgets.dart';
import 'clubs_providers.dart';

/// Student Clubs feed (`26-clubs`).
/// Coordinator join card is intentionally omitted until Phase 11.
class ClubsScreen extends ConsumerStatefulWidget {
  const ClubsScreen({super.key});

  @override
  ConsumerState<ClubsScreen> createState() => _ClubsScreenState();
}

class _ClubsScreenState extends ConsumerState<ClubsScreen> {
  String? _selectedClubId;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final isLargeTablet = context.isLargeTablet;
    final clubsAsync = ref.watch(clubsListProvider);
    final postsAsync = ref.watch(clubPostsProvider);
    final clubsMap = ref.watch(clubsMapProvider);
    final followedIds = ref.watch(followedClubIdsProvider);
    final now = ref.watch(routineClockProvider)();
    final clubs = clubsAsync.valueOrNull ?? ClubInfo.defaults;

    final header = Padding(
      padding: EdgeInsets.fromLTRB(
        10,
        isLargeTablet ? 20 : 10,
        AmraustSpacing.pageSide,
        10,
      ),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: 'Back',
            child: Tooltip(
              message: 'Back',
              child: InkWell(
                onTap: () => Navigator.of(context).maybePop(),
                customBorder: const CircleBorder(),
                child: SizedBox(
                  width: AmraustSizes.touchMin,
                  height: AmraustSizes.touchMin,
                  child: Center(
                    child: AmraustIcon('back', size: 24, color: semantic.ink),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              'Clubs',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AmraustText.pageTitle(
                isTablet: isLargeTablet,
                color: semantic.ink,
              ),
            ),
          ),
          const SizedBox(width: 8),
          ClubFollowPill(
            following: true,
            labelOverride: 'Following',
            onTap: () => context.push('/clubs/follow'),
          ),
        ],
      ),
    );

    final filterStrip = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(
        horizontal: AmraustSpacing.pageSide,
        vertical: 4,
      ),
      child: Row(
        children: [
          AmraustChip(
            label: 'All',
            selected: _selectedClubId == null,
            onTap: () => setState(() => _selectedClubId = null),
          ),
          for (final club in clubs) ...[
            const SizedBox(width: 8),
            AmraustChip(
              label: club.name,
              selected: _selectedClubId == club.id,
              onTap: () => setState(() => _selectedClubId = club.id),
            ),
          ],
        ],
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            filterStrip,
            const SizedBox(height: 12),
            Expanded(
              child: postsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => ErrorStateView(
                  title: 'Could not load club posts',
                  message: err.toString(),
                  onRetry: () => ref.invalidate(clubPostsProvider),
                ),
                data: (allPosts) {
                  final filtered = allPosts.where((post) {
                    if (post.isRemoved) return false;
                    if (_selectedClubId != null) {
                      return post.clubId == _selectedClubId;
                    }
                    return followedIds.contains(post.clubId);
                  }).toList(growable: false);

                  if (filtered.isEmpty) {
                    if (_selectedClubId == null && followedIds.isEmpty) {
                      return EmptyStateView(
                        icon: Icons.flag_outlined,
                        title: 'You are not following any clubs',
                        message:
                            'Follow AUSTPIC, AUSTIDC or AUSTRC to see posters and updates here.',
                        actionLabel: 'Follow clubs',
                        onAction: () => context.push('/clubs/follow'),
                      );
                    }
                    return EmptyStateView(
                      icon: Icons.flag_outlined,
                      title: 'No club posts yet',
                      message:
                          'New posters and event announcements will show up here.',
                      actionLabel: 'Follow clubs',
                      onAction: () => context.push('/clubs/follow'),
                    );
                  }

                  void openPost(ClubPost post) {
                    ref
                        .read(seenClubPostIdsProvider.notifier)
                        .markSeen(<String>[post.id]);
                    context.push(
                      '/clubs/${post.clubId}/posts/${post.id}',
                      extra: post,
                    );
                  }

                  if (isLargeTablet) {
                    final rows = <Widget>[];
                    for (var i = 0; i < filtered.length; i += 2) {
                      final left = filtered[i];
                      final right =
                          i + 1 < filtered.length ? filtered[i + 1] : null;
                      rows.add(
                        Padding(
                          padding: const EdgeInsets.only(bottom: 24),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: ClubPostCard(
                                  post: left,
                                  club: clubsMap[left.clubId] ??
                                      ClubInfo.fallbackForId(left.clubId),
                                  now: now,
                                  onTap: () => openPost(left),
                                ),
                              ),
                              const SizedBox(width: 20),
                              Expanded(
                                child: right != null
                                    ? ClubPostCard(
                                        post: right,
                                        club: clubsMap[right.clubId] ??
                                            ClubInfo.fallbackForId(
                                              right.clubId,
                                            ),
                                        now: now,
                                        onTap: () => openPost(right),
                                      )
                                    : const SizedBox.shrink(),
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(
                        AmraustSpacing.pageSide,
                        6,
                        AmraustSpacing.pageSide,
                        28,
                      ),
                      children: rows,
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                      AmraustSpacing.pageSide,
                      6,
                      AmraustSpacing.pageSide,
                      28,
                    ),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 24),
                    itemBuilder: (context, index) {
                      final post = filtered[index];
                      return ClubPostCard(
                        post: post,
                        club: clubsMap[post.clubId] ??
                            ClubInfo.fallbackForId(post.clubId),
                        now: now,
                        onTap: () => openPost(post),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
