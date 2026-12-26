import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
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

/// Coordinator hub (`32-coordinator`, `38-manage-post`, `39-leave-club`).
class CoordinatorHubScreen extends ConsumerWidget {
  const CoordinatorHubScreen({super.key});

  Future<void> _showLeaveSheet(
    BuildContext context,
    WidgetRef ref,
    ClubInfo club,
  ) async {
    final confirmed = await showAmraustSheetOrDialog<bool>(
      context: context,
      builder: (ctx) {
        final semantic = ctx.semantic;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: ClubBrandIconTile(club: club, size: 60),
            ),
            const SizedBox(height: 16),
            Text(
              'Stop coordinating ${club.name}?',
              style: AmraustText.style(
                size: 25,
                weight: FontWeight.w800,
                width: 88,
                height: 1.15,
                color: semantic.ink,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'You will not be able to post for ${club.name}. Posts already up stay up. '
              'To come back, enter the club’s code again.',
              style: AmraustText.body(color: semantic.inkMuted),
            ),
            const SizedBox(height: 22),
            AmraustButton(
              label: 'Stop coordinating',
              variant: AmraustButtonVariant.danger,
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
            const SizedBox(height: 6),
            AmraustButton(
              label: 'Keep ${club.name}',
              variant: AmraustButtonVariant.text,
              onPressed: () => Navigator.of(ctx).pop(false),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(clubCoordinatorApiProvider).leaveClub(club.id);
      await ref.read(myCoordinatedClubsProvider.notifier).refresh();
      if (!context.mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Stopped coordinating ${club.name}.')),
      );
      final remaining =
          ref.read(myCoordinatedClubsProvider).valueOrNull ?? const [];
      if (remaining.isEmpty && context.canPop()) {
        context.pop();
      }
    } catch (e) {
      if (context.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _showManagePostSheet(
    BuildContext context,
    WidgetRef ref,
    CoordinatedClub itemClub,
    CoordinatorPost item,
  ) async {
    final post = item.post;
    final club = itemClub.club;
    final kindLabel =
        post.kind == ClubPostKind.poster ? 'poster' : 'announcement';
    final subtitle =
        '${club.name} $kindLabel${item.mine ? ', posted by you' : ''}';

    await showAmraustSheetOrDialog<void>(
      context: context,
      builder: (ctx) {
        final semantic = ctx.semantic;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClubPostArtwork(post: post, club: club, borderRadius: 18),
            const SizedBox(height: 14),
            Text(
              post.title,
              style: AmraustText.style(
                size: 21,
                weight: FontWeight.w700,
                height: 1.2,
                color: semantic.ink,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: AmraustText.rowSubtitle(color: semantic.inkMuted),
            ),
            const SizedBox(height: 14),
            AmraustRow(
              padding: const EdgeInsets.symmetric(vertical: 8),
              leading: const AmraustIconTile(iconName: 'edit'),
              title: 'Edit post',
              subtitle: 'Followers are not notified again',
              onTap: () {
                Navigator.of(ctx).pop();
                context.push('/clubs/post/edit', extra: post);
              },
            ),
            AmraustRow(
              padding: const EdgeInsets.symmetric(vertical: 8),
              leading: const AmraustIconTile(iconName: 'eye'),
              title: 'See it as a student',
              onTap: () {
                Navigator.of(ctx).pop();
                context.push('/clubs/${post.clubId}/posts/${post.id}', extra: post);
              },
            ),
            AmraustRow(
              padding: const EdgeInsets.symmetric(vertical: 8),
              leading: const AmraustIconTile(iconName: 'trash', danger: true),
              title: 'Remove for everyone',
              titleColor: semantic.danger,
              subtitle: 'It leaves Clubs and Home right away',
              onTap: () async {
                Navigator.of(ctx).pop();
                await _confirmAndRemovePost(context, ref, post);
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> _confirmAndRemovePost(
    BuildContext context,
    WidgetRef ref,
    ClubPost post,
  ) async {
    final confirmed = await showAmraustSheetOrDialog<bool>(
      context: context,
      title: 'Remove post?',
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '"${post.title}" will leave Clubs and Home right away.',
            style: AmraustText.body(color: ctx.semantic.inkMuted),
          ),
          const SizedBox(height: 20),
          AmraustButton(
            label: 'Remove for everyone',
            variant: AmraustButtonVariant.danger,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
          const SizedBox(height: 6),
          AmraustButton(
            label: 'Keep post',
            variant: AmraustButtonVariant.text,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(clubCoordinatorApiProvider).removePost(
            clubId: post.clubId,
            postId: post.id,
          );
      ref.invalidate(clubPostsProvider);
      await ref.read(myCoordinatedClubsProvider.notifier).refresh();
      if (context.mounted) {
        messenger.showSnackBar(const SnackBar(content: Text('Post removed.')));
      }
    } on CoordinatorAccessRevokedException catch (e) {
      await ref.read(myCoordinatedClubsProvider.notifier).refresh();
      if (context.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (e) {
      if (context.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final semantic = context.semantic;
    final isLargeTablet = context.isLargeTablet;
    final clubsAsync = ref.watch(myCoordinatedClubsProvider);
    final now = ref.watch(routineClockProvider)();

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
              'Your clubs',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AmraustText.pageTitle(
                isTablet: isLargeTablet,
                color: semantic.ink,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: semantic.fill,
            borderRadius: BorderRadius.circular(AmraustRadii.pill),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => context.push('/clubs/post/new'),
              borderRadius: BorderRadius.circular(AmraustRadii.pill),
              child: Container(
                height: AmraustSizes.smallButtonHeight,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                alignment: Alignment.center,
                child: Text(
                  '+ Post',
                  maxLines: 1,
                  style: AmraustText.chip(color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            header,
            Expanded(
              child: clubsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => ErrorStateView(
                  title: 'Could not load your clubs',
                  message: err.toString(),
                  onRetry: () =>
                      ref.read(myCoordinatedClubsProvider.notifier).refresh(),
                ),
                data: (coordClubs) {
                  if (coordClubs.isEmpty) {
                    return EmptyStateView(
                      icon: Icons.groups_outlined,
                      title: 'No clubs yet',
                      message: 'Enter a club’s coordinator code to post updates.',
                      actionLabel: 'Join as club coordinator',
                      onAction: () => context.push('/clubs/join'),
                    );
                  }

                  final allPosts = <(CoordinatedClub, CoordinatorPost)>[
                    for (final cc in coordClubs)
                      for (final p in cc.posts) (cc, p),
                  ]..sort((a, b) => b.$2.post.createdAt.compareTo(a.$2.post.createdAt));

                  final clubsSection = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const AmraustSectionTitle(
                        title: 'You coordinate',
                        topPadding: 4,
                        horizontalPadding: 0,
                      ),
                      for (final cc in coordClubs)
                        AmraustRow(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          leading: ClubBrandIconTile(club: cc.club),
                          title: cc.club.name,
                          subtitle:
                              '${cc.club.followerCount} ${cc.club.followerCount == 1 ? 'follower' : 'followers'} · '
                              '${cc.posts.length} ${cc.posts.length == 1 ? 'post' : 'posts'} up',
                          trailing: IconButton(
                            tooltip: 'Options for ${cc.club.name}',
                            icon: Icon(
                              Icons.more_vert_rounded,
                              color: semantic.inkMuted,
                            ),
                            onPressed: () =>
                                _showLeaveSheet(context, ref, cc.club),
                          ),
                        ),
                      AmraustRow(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        leading: const AmraustIconTile(iconName: 'plus'),
                        title: 'Add another club',
                        subtitle: 'With that club’s code',
                        onTap: () => context.push('/clubs/join'),
                      ),
                    ],
                  );

                  final postsSection = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: AmraustSectionTitle(
                              title: 'Club posts',
                              topPadding:
                                  isLargeTablet ? 4 : AmraustSpacing.sectionTop,
                              horizontalPadding: 0,
                            ),
                          ),
                          Text(
                            '${allPosts.length} up',
                            style: AmraustText.rowSubtitle(
                              color: semantic.inkMuted,
                            ),
                          ),
                        ],
                      ),
                      if (allPosts.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            'No active posts yet. Tap + Post to share your first update.',
                            style: AmraustText.rowSubtitle(
                              color: semantic.inkMuted,
                            ),
                          ),
                        )
                      else
                        for (final (cc, item) in allPosts)
                          () {
                            final post = item.post;
                            final isToday = post.eventAt != null &&
                                isSameCalendarDay(post.eventAt!, now);
                            final Widget leading;
                            if (post.kind == ClubPostKind.poster) {
                              leading = AmraustLeadTile(
                                primaryText: post.eventAt != null
                                    ? '${post.eventAt!.day}'
                                    : 'Soon',
                                secondaryText: post.eventAt != null
                                    ? DateFormat('MMM').format(post.eventAt!)
                                    : null,
                                highlighted: isToday,
                              );
                            } else {
                              leading = const AmraustIconTile(
                                iconName: 'announcement',
                              );
                            }
                            final kindLabel = post.kind == ClubPostKind.poster
                                ? 'poster'
                                : 'announcement';
                            final extra = isToday
                                ? ', today'
                                : (post.eventAt == null &&
                                        post.kind == ClubPostKind.poster
                                    ? ', no date yet'
                                    : '');

                            return AmraustRow(
                              padding: const EdgeInsets.symmetric(vertical: 9),
                              leading: leading,
                              title: post.title,
                              subtitle: '${cc.club.name} $kindLabel$extra',
                              trailing: IconButton(
                                tooltip: 'Manage ${post.title}',
                                icon: Icon(
                                  Icons.more_vert_rounded,
                                  color: semantic.inkMuted,
                                ),
                                onPressed: () => _showManagePostSheet(
                                  context,
                                  ref,
                                  cc,
                                  item,
                                ),
                              ),
                              onTap: () =>
                                  _showManagePostSheet(context, ref, cc, item),
                            );
                          }(),
                    ],
                  );

                  return RefreshIndicator(
                    onRefresh: () =>
                        ref.read(myCoordinatedClubsProvider.notifier).refresh(),
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(
                        AmraustSpacing.pageSide,
                        8,
                        AmraustSpacing.pageSide,
                        28,
                      ),
                      child: isLargeTablet
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: clubsSection),
                                const SizedBox(width: 28),
                                Expanded(child: postsSection),
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                clubsSection,
                                postsSection,
                              ],
                            ),
                    ),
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
