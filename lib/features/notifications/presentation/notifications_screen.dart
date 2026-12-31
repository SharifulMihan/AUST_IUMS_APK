import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../clubs/domain/club_models.dart';
import '../../clubs/presentation/club_widgets.dart';
import '../../clubs/presentation/clubs_providers.dart';
import '../../notices/presentation/notice_detail_screen.dart';
import '../../shared/domain/models/notice_models.dart';
import 'notifications_providers.dart';
import 'student_notice_card.dart';

/// Unified three-section Notifications hub (`14-notifications`).
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final semantic = context.semantic;
    final isDark = context.isDarkMode;
    final isLargeTablet = context.isLargeTablet;

    final notices =
        ref.watch(noticesProvider).valueOrNull ?? const <NoticeItem>[];
    final seenNoticeIds = ref.watch(seenNoticeIdsProvider);
    final followedPosts = ref.watch(followedClubPostsProvider);
    final seenPostIds = ref.watch(seenClubPostIdsProvider);
    final clubsMap = ref.watch(clubsMapProvider);
    final availableUpdate = ref.watch(availableAppUpdateProvider);
    final versionKey = ref.watch(activeWhatsNewVersionKeyProvider);
    final hasUnreadUpdate = ref.watch(hasUnreadWhatsNewProvider);
    final studentNotice = ref.watch(todaysStudentNoticeProvider);
    final scheduledAnnouncements =
        ref.watch(activeScheduledNotificationsProvider);
    final seenScheduledKeys = ref.watch(seenScheduledMessageKeysProvider);

    final recentNotices = notices.take(3).toList(growable: false);
    final recentPosts = followedPosts.take(3).toList(growable: false);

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
              'Notifications',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AmraustText.pageTitle(
                isTablet: isLargeTablet,
                color: semantic.ink,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: TextButton(
              onPressed: () => unawaited(markAllNotificationsRead(ref)),
              style: TextButton.styleFrom(
                foregroundColor: semantic.action,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                minimumSize: const Size(0, AmraustSizes.touchMin),
              ),
              child: Text(
                'Mark all read',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AmraustText.style(
                size: 15.5,
                weight: FontWeight.w600,
                height: 1.2,
                color: semantic.action,
              ),
              ),
            ),
          ),
        ],
      ),
    );

    final noticesSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final announcement in scheduledAnnouncements) ...[
          ScheduledAnnouncementCard(
            announcement,
            isUnread: !seenScheduledKeys.contains(announcement.occurrenceKey),
            onTap: () {
              unawaited(
                ref
                    .read(seenScheduledMessageKeysProvider.notifier)
                    .markSeen(<String>[announcement.occurrenceKey]),
              );
              if (announcement.action != null) {
                openStudentMessageRoute(context, announcement.action!);
              } else {
                unawaited(showScheduledMessageSheet(context, announcement));
              }
            },
          ),
          const SizedBox(height: 12),
        ],
        if (scheduledAnnouncements.isNotEmpty && studentNotice == null)
          const SizedBox(height: 8),
        if (studentNotice != null) ...[
          StudentNoticeCard(studentNotice),
          const SizedBox(height: 20),
        ],
        _SectionHeaderWithAction(
          title: 'AUST notices',
          subtitle: 'Official, from aust.edu',
          actionLabel: 'See all',
          onAction: () => context.push('/notices'),
        ),
        const SizedBox(height: 10),
        AmraustCard(
          color: semantic.card,
          radius: AmraustRadii.card,
          margin: EdgeInsets.zero,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: recentNotices.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    'No notices loaded yet.',
                    style: AmraustText.rowSubtitle(color: semantic.inkMuted),
                  ),
                )
              : Column(
                  children: [
                    for (final notice in recentNotices)
                      () {
                        final (day, month) = noticeLeadDateParts(notice);
                        final unread = notice.isUnread &&
                            !seenNoticeIds.contains(notice.id.trim());
                        return AmraustRow(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          leading: AmraustLeadTile(
                            primaryText: day,
                            secondaryText: month,
                            onDarkCard: isDark,
                          ),
                          title: notice.title,
                          subtitle: notice.categoryLabel,
                          trailing: unread ? const _UnreadDot() : null,
                          onTap: () {
                            unawaited(
                              ref
                                  .read(seenNoticeIdsProvider.notifier)
                                  .markSeen(<String>[notice.id]),
                            );
                            if (context.isLargeTablet) {
                              context.push('/notices');
                            } else {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      NoticeDetailScreen(notice: notice),
                                ),
                              );
                            }
                          },
                        );
                      }(),
                  ],
                ),
        ),
      ],
    );

    final clubsSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SectionHeaderWithAction(
          title: 'Clubs',
          subtitle: 'From clubs you follow',
          actionLabel: 'See all',
          onAction: () => context.push('/clubs'),
        ),
        const SizedBox(height: 10),
        AmraustCard(
          color: semantic.card,
          radius: AmraustRadii.card,
          margin: EdgeInsets.zero,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: recentPosts.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    'No club posts yet.',
                    style: AmraustText.rowSubtitle(color: semantic.inkMuted),
                  ),
                )
              : Column(
                  children: [
                    for (final post in recentPosts)
                      () {
                        final club = clubsMap[post.clubId] ??
                            ClubInfo.fallbackForId(post.clubId);
                        final unread = !seenPostIds.contains(post.id);
                        return AmraustRow(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          leading: ClubBrandIconTile(club: club),
                          title: post.title,
                          subtitle: club.name,
                          trailing: unread ? const _UnreadDot() : null,
                          onTap: () {
                            unawaited(
                              ref
                                  .read(seenClubPostIdsProvider.notifier)
                                  .markSeen(<String>[post.id]),
                            );
                            context.push(
                              '/clubs/${post.clubId}/posts/${post.id}',
                              extra: post,
                            );
                          },
                        );
                      }(),
                  ],
                ),
        ),
      ],
    );

    final updatesSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionHeaderWithAction(
          title: 'App updates',
          subtitle: 'From the amraust developers',
        ),
        const SizedBox(height: 10),
        AmraustCard(
          color: semantic.card,
          radius: AmraustRadii.card,
          margin: EdgeInsets.zero,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: AmraustRow(
            padding: const EdgeInsets.symmetric(vertical: 10),
            leading: const AmraustAppIcon(size: 50, borderRadius: 14),
            title: availableUpdate != null
                ? 'New: version $versionKey is ready'
                : 'New: club posts and reminders',
            subtitle: 'Version $versionKey',
            trailing: hasUnreadUpdate ? const _UnreadDot() : null,
            onTap: () => context.push('/whats-new'),
          ),
        ),
      ],
    );

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            header,
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  final feed = ref.read(messageFeedProvider);
                  Future<void>? messageRefresh;
                  if (feed != null) {
                    messageRefresh = feed
                        .refresh(force: true)
                        .timeout(const Duration(seconds: 4))
                        .then((changed) {
                      if (changed && context.mounted) {
                        ref.invalidate(studentMessagesProvider);
                      }
                    }).catchError((_) {});
                  }
                  ref.invalidate(noticesProvider);
                  ref.invalidate(clubPostsProvider);
                  try {
                    await Future.wait([
                      ?messageRefresh,
                      ref.read(noticesProvider.future),
                    ]);
                  } catch (_) {}
                },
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
                            Expanded(child: noticesSection),
                            const SizedBox(width: 24),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  clubsSection,
                                  const SizedBox(height: 24),
                                  updatesSection,
                                ],
                              ),
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            noticesSection,
                            const SizedBox(height: 24),
                            clubsSection,
                            const SizedBox(height: 24),
                            updatesSection,
                          ],
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeaderWithAction extends StatelessWidget {
  const _SectionHeaderWithAction({
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AmraustText.sectionTitle(color: semantic.ink),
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
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(width: 8),
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              foregroundColor: semantic.action,
              minimumSize: const Size(0, AmraustSizes.touchMin),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            ),
            child: Text(
              actionLabel!,
              style: AmraustText.style(
                size: 15.5,
                weight: FontWeight.w600,
                height: 1.2,
                color: semantic.action,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _UnreadDot extends StatelessWidget {
  const _UnreadDot();

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return Container(
      width: 11,
      height: 11,
      decoration: BoxDecoration(
        color: semantic.highlight,
        shape: BoxShape.circle,
        border: Border.all(
          color: semantic.onHighlight.withValues(alpha: 0.35),
          width: 1.5,
        ),
      ),
    );
  }
}
