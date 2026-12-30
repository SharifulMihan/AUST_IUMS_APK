import 'dart:async';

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
import '../domain/coordinator_models.dart';
import 'club_widgets.dart';
import 'clubs_providers.dart';
import 'coordinator_providers.dart';

/// Student Clubs feed (`26-clubs`) and coordinator state (`33-clubs-admin`).
class ClubsScreen extends ConsumerStatefulWidget {
  const ClubsScreen({super.key, this.isTab = false, this.initialClubId});

  final bool isTab;
  final String? initialClubId;

  @override
  ConsumerState<ClubsScreen> createState() => _ClubsScreenState();
}

class _ClubsScreenState extends ConsumerState<ClubsScreen> {
  String? _selectedClubId;

  @override
  void initState() {
    super.initState();
    final clubId = widget.initialClubId?.trim().toLowerCase();
    _selectedClubId = clubId == null || clubId.isEmpty ? null : clubId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final notifier = ref.read(myCoordinatedClubsProvider.notifier);
      unawaited(notifier.recoverIfNeeded(forceRefresh: true));
    });
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final isLargeTablet = context.isLargeTablet;
    final clubsAsync = ref.watch(clubsListProvider);
    final postsAsync = ref.watch(clubPostsProvider);
    final clubsMap = ref.watch(clubsMapProvider);
    final followedIds = ref.watch(followedClubIdsProvider);
    final coordinated =
        ref.watch(myCoordinatedClubsProvider).valueOrNull ??
            const <CoordinatedClub>[];
    final isCoordinator = coordinated.isNotEmpty;
    final now = ref.watch(routineClockProvider)();
    final clubs = clubsAsync.valueOrNull ?? ClubInfo.defaults;
    final selectedId = _selectedClubId;
    final selectedClub = selectedId == null
        ? null
        : clubsMap[selectedId] ?? ClubInfo.fallbackForId(selectedId);

    final header = Padding(
      padding: EdgeInsets.fromLTRB(
        widget.isTab ? AmraustSpacing.pageSide : 10,
        isLargeTablet ? 20 : 10,
        AmraustSpacing.pageSide,
        10,
      ),
      child: Row(
        children: [
          if (!widget.isTab) ...[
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
          ],
          Expanded(
            child: Text(
              selectedClub?.name ?? 'Clubs',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: widget.isTab
                  ? AmraustText.tabTitle(
                      isTablet: isLargeTablet,
                      color: semantic.ink,
                    )
                  : AmraustText.pageTitle(
                      isTablet: isLargeTablet,
                      color: semantic.ink,
                    ),
            ),
          ),
          const SizedBox(width: 8),
          if (isCoordinator)
            _HeaderPrimaryPill(
              label: '+ Post',
              onTap: () => context.push('/clubs/post/new'),
            ),
        ],
      ),
    );

    final coordinatorBanner = isCoordinator
        ? _CoordinatorBannerCard(
            clubs: coordinated,
            onTap: () => context.push('/clubs/coordinator'),
          )
        : null;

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

    final joinCard = !isCoordinator
        ? _JoinCoordinatorCard(
            onTap: () => context.push('/clubs/join'),
          )
        : null;

    return Scaffold(
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: _FollowClubsFab(
        onTap: () => context.push('/clubs/follow'),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            if (coordinatorBanner != null) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AmraustSpacing.pageSide,
                  0,
                  AmraustSpacing.pageSide,
                  10,
                ),
                child: coordinatorBanner,
              ),
            ],
            filterStrip,
            const SizedBox(height: 12),
            Expanded(
              child: postsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AmraustSpacing.pageSide,
                    12,
                    AmraustSpacing.pageSide,
                    108,
                  ),
                  children: [
                    ErrorStateView(
                      title: 'Could not load club posts',
                      message: err.toString(),
                      onRetry: () => ref.invalidate(clubPostsProvider),
                    ),
                    if (joinCard != null) ...[
                      const SizedBox(height: 20),
                      joinCard,
                    ],
                  ],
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
                    final emptyWidget =
                        (_selectedClubId == null && followedIds.isEmpty)
                            ? EmptyStateView(
                                icon: Icons.flag_outlined,
                                title: 'You are not following any clubs',
                                message:
                                    'Follow AUSTPIC, AUSTIDC or AUSTRC to see posters and updates here.',
                                actionLabel: 'Follow clubs',
                                onAction: () => context.push('/clubs/follow'),
                              )
                            : EmptyStateView(
                                icon: Icons.flag_outlined,
                                title: 'No club posts yet',
                                message:
                                    'New posters and event announcements will show up here.',
                                actionLabel: 'Follow clubs',
                                onAction: () => context.push('/clubs/follow'),
                              );

                    return ListView(
                      padding: const EdgeInsets.fromLTRB(
                        AmraustSpacing.pageSide,
                        12,
                        AmraustSpacing.pageSide,
                        108,
                      ),
                      children: [
                        emptyWidget,
                        if (joinCard != null) ...[
                          const SizedBox(height: 12),
                          joinCard,
                        ],
                      ],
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
                      final showJoinRight = right == null && joinCard != null;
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
                                    : (showJoinRight
                                        ? joinCard
                                        : const SizedBox.shrink()),
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    if (joinCard != null && filtered.length.isEven) {
                      rows.add(
                        Align(
                          alignment: Alignment.centerLeft,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 460),
                            child: joinCard,
                          ),
                        ),
                      );
                    }
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(
                        AmraustSpacing.pageSide,
                        6,
                        AmraustSpacing.pageSide,
                        108,
                      ),
                      children: rows,
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                      AmraustSpacing.pageSide,
                      6,
                      AmraustSpacing.pageSide,
                      108,
                    ),
                    itemCount: filtered.length + (joinCard != null ? 1 : 0),
                    separatorBuilder: (_, _) => const SizedBox(height: 24),
                    itemBuilder: (context, index) {
                      if (joinCard != null && index == filtered.length) {
                        return joinCard;
                      }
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

class _FollowClubsFab extends StatelessWidget {
  const _FollowClubsFab({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return Semantics(
      button: true,
      label: 'Follow clubs',
      child: Material(
        key: const Key('clubs_follow_fab'),
        color: semantic.highlight,
        elevation: 3,
        shadowColor: Colors.black26,
        borderRadius: BorderRadius.circular(AmraustRadii.pill),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AmraustRadii.pill),
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AmraustIcon(
                  'flag',
                  size: 18,
                  color: AmraustPalette.onHighlight,
                ),
                const SizedBox(width: 8),
                Text(
                  'Follow clubs',
                  maxLines: 1,
                  style: AmraustText.chip(color: AmraustPalette.onHighlight),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderPrimaryPill extends StatelessWidget {
  const _HeaderPrimaryPill({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return Material(
      color: semantic.fill,
      borderRadius: BorderRadius.circular(AmraustRadii.pill),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AmraustRadii.pill),
        child: Container(
          height: AmraustSizes.smallButtonHeight,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            style: AmraustText.chip(color: Colors.white),
          ),
        ),
      ),
    );
  }
}

class _CoordinatorBannerCard extends StatelessWidget {
  const _CoordinatorBannerCard({
    required this.clubs,
    required this.onTap,
  });

  final List<CoordinatedClub> clubs;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final count = clubs.length;
    final title = count == 1
        ? 'You coordinate ${clubs.first.club.name}'
        : 'You coordinate $count clubs';
    final names = clubs.map((c) => c.club.name).toList(growable: false);
    final subtitle = count == 1
        ? '${clubs.first.club.followerCount} ${clubs.first.club.followerCount == 1 ? 'follower' : 'followers'}'
        : (names.length <= 2
            ? names.join(' and ')
            : '${names.take(names.length - 1).join(', ')} and ${names.last}');

    return AmraustCard(
      color: semantic.card,
      radius: AmraustRadii.card,
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: onTap,
      child: Row(
        children: [
          SizedBox(
            width: clubs.length > 1 ? 66 : 42,
            height: 42,
            child: Stack(
              children: [
                for (var i = 0; i < clubs.length.clamp(0, 2); i++)
                  Positioned(
                    left: i * 24.0,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: semantic.card, width: 2),
                      ),
                      child: ClubBrandIconTile(
                        club: clubs[i].club,
                        size: 38,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AmraustText.rowTitle(color: semantic.ink),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AmraustText.rowSubtitle(color: semantic.inkMuted),
                ),
              ],
            ),
          ),
          AmraustIcon('chevron-right', size: 22, color: semantic.inkMuted),
        ],
      ),
    );
  }
}

class _JoinCoordinatorCard extends StatelessWidget {
  const _JoinCoordinatorCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final isDark = context.isDarkMode;
    return AmraustCard(
      key: const Key('clubs_join_coordinator_card'),
      color: semantic.card,
      radius: AmraustRadii.card,
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: isDark ? semantic.raisedTile : semantic.surface,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: AmraustIcon(
              'announcement',
              size: 18,
              color: semantic.ink,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Join as club coordinator',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AmraustText.style(
                    size: 14.5,
                    weight: FontWeight.w700,
                    height: 1.2,
                    color: semantic.ink,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  'Post updates and posters for your club',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AmraustText.style(
                    size: 12.5,
                    weight: FontWeight.w400,
                    height: 1.25,
                    color: semantic.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          AmraustIcon('chevron-right', size: 18, color: semantic.inkMuted),
        ],
      ),
    );
  }
}
