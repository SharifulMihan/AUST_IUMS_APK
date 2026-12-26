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

/// Detail page for a club poster or announcement (`27-club-post`).
/// Shows a calm "This post was removed" state when deleted or withdrawn.
class ClubPostDetailScreen extends ConsumerStatefulWidget {
  const ClubPostDetailScreen({
    required this.clubId,
    required this.postId,
    super.key,
    this.initialPost,
  });

  final String clubId;
  final String postId;
  final ClubPost? initialPost;

  @override
  ConsumerState<ClubPostDetailScreen> createState() =>
      _ClubPostDetailScreenState();
}

class _ClubPostDetailScreenState extends ConsumerState<ClubPostDetailScreen> {
  ClubPost? _post;
  bool _loading = true;
  bool _wasRemoved = false;
  String? _error;
  bool _busyReminder = false;
  bool _busyRemove = false;

  @override
  void initState() {
    super.initState();
    _post = widget.initialPost;
    _loading = widget.initialPost == null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        ref.read(seenClubPostIdsProvider.notifier).markSeen(<String>[
          widget.postId,
        ]),
      );
      unawaited(_refresh());
    });
  }

  Future<void> _refresh() async {
    try {
      final result = await ref
          .read(clubsRepositoryProvider)
          .fetchPost(widget.clubId, widget.postId);
      if (!mounted) return;
      if (result.wasRemoved || result.post == null) {
        unawaited(
          ref
              .read(clubRemindersProvider.notifier)
              .cancelReminder(widget.postId),
        );
        setState(() {
          _post = null;
          _wasRemoved = true;
          _loading = false;
          _error = null;
        });
        return;
      }

      final post = result.post!;
      final savedReminder = ref.read(clubRemindersProvider)[post.id];
      if (savedReminder != null &&
          (!post.hasTime ||
              post.eventAt == null ||
              post.eventAt!.millisecondsSinceEpoch !=
                  savedReminder.eventAt.millisecondsSinceEpoch)) {
        unawaited(
          ref.read(clubRemindersProvider.notifier).cancelReminder(post.id),
        );
      }

      setState(() {
        _post = post;
        _wasRemoved = false;
        _loading = false;
        _error = null;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_post == null) {
          _error = err.toString();
        }
      });
    }
  }

  Future<void> _toggleReminder(ClubPost post, ClubInfo club) async {
    if (_busyReminder) return;
    setState(() => _busyReminder = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final now = ref.read(routineClockProvider)();
      final enabled = await ref
          .read(clubRemindersProvider.notifier)
          .toggleReminder(post: post, club: club, now: now);
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            enabled
                ? 'We will remind you an hour before.'
                : 'Event reminder removed.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busyReminder = false);
    }
  }

  Future<void> _showManageSheet(ClubPost post, ClubInfo club) async {
    await showAmraustSheetOrDialog<void>(
      context: context,
      builder: (ctx) {
        final semantic = ctx.semantic;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              post.title,
              style: AmraustText.style(
                size: 20,
                weight: FontWeight.w700,
                height: 1.2,
                color: semantic.ink,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Coordinator options for ${club.name}',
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
              leading: const AmraustIconTile(iconName: 'trash', danger: true),
              title: 'Remove for everyone',
              titleColor: semantic.danger,
              subtitle: 'It leaves Clubs and Home right away',
              onTap: () {
                Navigator.of(ctx).pop();
                unawaited(_confirmAndRemovePost(post));
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> _confirmAndRemovePost(ClubPost post) async {
    if (_busyRemove) return;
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
    if (confirmed != true || !mounted) return;

    setState(() => _busyRemove = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(clubCoordinatorApiProvider).removePost(
            clubId: post.clubId,
            postId: post.id,
          );
      unawaited(
        ref.read(clubRemindersProvider.notifier).cancelReminder(post.id),
      );
      ref.invalidate(clubPostsProvider);
      await ref.read(myCoordinatedClubsProvider.notifier).refresh();
      if (!mounted) return;
      messenger.showSnackBar(const SnackBar(content: Text('Post removed.')));
      final router = GoRouter.maybeOf(context);
      if (router != null && router.canPop()) {
        router.pop();
      } else if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      } else {
        setState(() {
          _post = null;
          _wasRemoved = true;
        });
      }
    } on CoordinatorAccessRevokedException catch (e) {
      await ref.read(myCoordinatedClubsProvider.notifier).refresh();
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _busyRemove = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final isLargeTablet = context.isLargeTablet;
    final clubsMap = ref.watch(clubsMapProvider);
    final club = clubsMap[widget.clubId.toLowerCase()] ??
        ClubInfo.fallbackForId(widget.clubId);
    final followed = ref.watch(followedClubIdsProvider).contains(club.id);
    final coordinated = ref.watch(myCoordinatedClubsProvider).valueOrNull ??
        const <CoordinatedClub>[];
    final isClubCoordinator = coordinated.any(
      (cc) => cc.club.id.toLowerCase() == club.id.toLowerCase(),
    );
    final reminders = ref.watch(clubRemindersProvider);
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
              'Announcement',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AmraustText.pageTitle(
                isTablet: isLargeTablet,
                color: semantic.ink,
              ),
            ),
          ),
          if (isClubCoordinator && _post != null && !_wasRemoved)
            IconButton(
              tooltip: 'Manage post',
              icon: Icon(Icons.more_vert_rounded, color: semantic.ink),
              onPressed: _busyRemove
                  ? null
                  : () => _showManageSheet(_post!, club),
            ),
        ],
      ),
    );

    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_wasRemoved) {
      body = EmptyStateView(
        icon: Icons.flag_outlined,
        title: 'This post was removed',
        message: 'The club removed this announcement.',
        actionLabel: 'Back to Clubs',
        onAction: () {
          if (context.canPop()) {
            context.pop();
          } else {
            context.go('/clubs');
          }
        },
      );
    } else if (_post == null && _error != null) {
      body = ErrorStateView(
        title: 'Could not load post',
        message: _error!,
        onRetry: () {
          setState(() {
            _loading = true;
            _error = null;
          });
          unawaited(_refresh());
        },
      );
    } else {
      final post = _post!;
      final isReminded = reminders.containsKey(post.id);
      final showReminderButton =
          post.hasTime && post.eventAt != null && (isReminded || post.canRemindAt(now));
      final isToday =
          post.eventAt != null && isSameCalendarDay(post.eventAt!, now);

      final artwork = ClubPostArtwork(post: post, club: club);
      final clubRow = Row(
        children: [
          ClubBrandIconTile(club: club),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  club.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AmraustText.rowTitle(color: semantic.ink),
                ),
                Text(
                  post.kind == ClubPostKind.poster ? 'Poster' : 'Announcement',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AmraustText.rowSubtitle(color: semantic.inkMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ClubFollowPill(
            following: followed,
            onTap: () => unawaited(
              ref.read(followedClubIdsProvider.notifier).toggle(club.id),
            ),
          ),
        ],
      );

      final infoSection = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            post.title,
            style: AmraustText.style(
              size: isLargeTablet ? 32 : 28,
              weight: FontWeight.w800,
              width: 88,
              height: 1.15,
              color: semantic.ink,
            ),
          ),
          if (post.details.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              post.details.trim(),
              style: AmraustText.style(
                size: 17,
                weight: FontWeight.w400,
                height: 1.5,
                color: semantic.inkMuted,
              ),
            ),
          ],
          const SizedBox(height: 18),
          if (post.eventAt != null) ...[
            AmraustRow(
              padding: const EdgeInsets.symmetric(vertical: 8),
              leading: AmraustLeadTile(
                primaryText: '${post.eventAt!.day}',
                secondaryText: DateFormat('MMM').format(post.eventAt!),
                highlighted: isToday,
              ),
              title: isToday
                  ? 'Today, ${DateFormat('EEEE').format(post.eventAt!)}'
                  : DateFormat('EEEE d MMMM').format(post.eventAt!),
              subtitle: post.hasTime
                  ? DateFormat('h:mm a').format(post.eventAt!)
                  : 'Time to be announced',
            ),
          ],
          if (post.place.trim().isNotEmpty)
            AmraustRow(
              padding: const EdgeInsets.symmetric(vertical: 8),
              leading: const AmraustIconTile(iconName: 'place'),
              title: post.place.trim(),
              subtitle: 'Location',
            ),
          if (showReminderButton) ...[
            const SizedBox(height: 22),
            AmraustButton(
              label: isReminded
                  ? 'Reminder set · Cancel'
                  : 'Remind me an hour before',
              iconName: isReminded ? 'check' : 'bell',
              variant: isReminded
                  ? AmraustButtonVariant.secondary
                  : AmraustButtonVariant.primary,
              onPressed:
                  _busyReminder ? null : () => _toggleReminder(post, club),
            ),
          ],
          if (isClubCoordinator) ...[
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: AmraustButton(
                    label: 'Edit post',
                    iconName: 'edit',
                    variant: AmraustButtonVariant.secondary,
                    onPressed: _busyRemove
                        ? null
                        : () => context.push('/clubs/post/edit', extra: post),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AmraustButton(
                    label: 'Remove for everyone',
                    iconName: 'trash',
                    variant: AmraustButtonVariant.danger,
                    onPressed:
                        _busyRemove ? null : () => _confirmAndRemovePost(post),
                  ),
                ),
              ],
            ),
          ],
        ],
      );

      if (isLargeTablet) {
        body = SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AmraustSpacing.pageSide,
            8,
            AmraustSpacing.pageSide,
            28,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 6,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    artwork,
                    const SizedBox(height: 18),
                    clubRow,
                  ],
                ),
              ),
              const SizedBox(width: 28),
              Expanded(
                flex: 5,
                child: infoSection,
              ),
            ],
          ),
        );
      } else {
        body = SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AmraustSpacing.pageSide,
            8,
            AmraustSpacing.pageSide,
            28,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              artwork,
              const SizedBox(height: 18),
              clubRow,
              const SizedBox(height: 20),
              infoSection,
            ],
          ),
        );
      }
    }

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            header,
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}
