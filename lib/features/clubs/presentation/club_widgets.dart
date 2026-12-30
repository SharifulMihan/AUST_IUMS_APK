import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/cache/media_disk_cache.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../domain/club_models.dart';

const Set<String> kValidClubIconNames = <String>{
  'austpic-code',
  'austidc-bulb',
  'austrc-robot',
  'flag',
  'globe',
  'picture',
  'users',
  'announcement',
  'results-cap',
  'calculator',
  'gift',
  'settings',
};

/// Renders a club poster or logo using [MediaDiskCache] (instant memory hit ->
/// disk cache -> network) with graceful fallback to [fallback].
class CachedMediaImage extends StatefulWidget {
  const CachedMediaImage({
    required this.url,
    required this.fallback,
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
  });

  final String url;
  final Widget fallback;
  final double? width;
  final double? height;
  final BoxFit fit;

  @override
  State<CachedMediaImage> createState() => _CachedMediaImageState();
}

class _CachedMediaImageState extends State<CachedMediaImage> {
  Uint8List? _bytes;
  bool _resolved = false;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant CachedMediaImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _bytes = null;
      _resolved = false;
      _resolve();
    }
  }

  void _resolve() {
    final mem = MediaDiskCache.instance.getFromMemory(widget.url);
    if (mem != null) {
      _bytes = mem;
      _resolved = true;
      return;
    }
    final url = widget.url;
    MediaDiskCache.instance.getOrFetch(url).then((fetched) {
      if (!mounted || url != widget.url) return;
      setState(() {
        _bytes = fetched;
        _resolved = true;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes != null && bytes.isNotEmpty) {
      final width = widget.width;
      return Image.memory(
        bytes,
        cacheWidth: width != null && width.isFinite && width > 0
            ? (width * MediaQuery.devicePixelRatioOf(context)).ceil()
            : null,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => widget.fallback,
      );
    }
    if (!_resolved) {
      return widget.fallback;
    }
    return Image.network(
      widget.url,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      errorBuilder: (_, _, _) => widget.fallback,
    );
  }
}

/// Square rounded-14 icon tile filled with the club's official brand colour.
class ClubBrandIconTile extends StatelessWidget {
  const ClubBrandIconTile({
    required this.club,
    super.key,
    this.size = AmraustSizes.iconTile,
  });

  final ClubInfo club;
  final double size;

  @override
  Widget build(BuildContext context) {
    final safeIcon = kValidClubIconNames.contains(club.iconName.trim())
        ? club.iconName.trim()
        : 'flag';
    final fallbackTile = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: club.brandColor,
        borderRadius: BorderRadius.circular(AmraustRadii.tile),
      ),
      alignment: Alignment.center,
      child: AmraustIcon(
        safeIcon,
        size: size * 0.52,
        color: Colors.white,
      ),
    );
    if (!club.hasLogo) return fallbackTile;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AmraustRadii.tile),
      child: CachedMediaImage(
        url: club.logoUrl!.trim(),
        width: size,
        height: size,
        fit: BoxFit.cover,
        fallback: fallbackTile,
      ),
    );
  }
}

/// Interactive pill toggle ("✓ Following" / "Follow") used on Clubs screens.
class ClubFollowPill extends StatelessWidget {
  const ClubFollowPill({
    required this.following,
    required this.onTap,
    super.key,
    this.labelOverride,
  });

  final bool following;
  final VoidCallback onTap;
  final String? labelOverride;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final bg = following ? semantic.tint : semantic.fill;
    final fg = following ? semantic.action : Colors.white;
    final label = labelOverride ?? (following ? 'Following' : 'Follow');

    return Semantics(
      button: true,
      selected: following,
      label: label,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(AmraustRadii.pill),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AmraustRadii.pill),
          child: Container(
            height: AmraustSizes.smallButtonHeight,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (following) ...[
                  AmraustIcon('check', size: 17, color: fg),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  maxLines: 1,
                  style: AmraustText.chip(color: fg),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

bool isSameCalendarDay(DateTime a, DateTime b) {
  return a.year == b.year && a.month == b.month && a.day == b.day;
}

/// Artwork banner for a poster or announcement post (2:1 wide aspect ratio).
class ClubPostArtwork extends StatelessWidget {
  const ClubPostArtwork({
    required this.post,
    required this.club,
    super.key,
    this.borderRadius = AmraustRadii.card,
  });

  final ClubPost post;
  final ClubInfo club;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: AspectRatio(
        aspectRatio: 2 / 1,
        child: post.hasPosterImage
            ? CachedMediaImage(
                url: post.posterUrl!,
                fit: BoxFit.cover,
                fallback: _AnnouncementArtwork(
                  post: post,
                  club: club,
                ),
              )
            : _AnnouncementArtwork(post: post, club: club),
      ),
    );
  }
}

class _AnnouncementArtwork extends StatelessWidget {
  const _AnnouncementArtwork({
    required this.post,
    required this.club,
  });

  final ClubPost post;
  final ClubInfo club;

  @override
  Widget build(BuildContext context) {
    final subtitle = post.details.trim().isNotEmpty
        ? post.details.trim()
        : (post.eventAt == null
            ? 'Date coming soon'
            : DateFormat(post.hasTime ? 'EEE d MMM · h:mm a' : 'EEE d MMM')
                .format(post.eventAt!));

    return Container(
      color: club.brandColor,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  club.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AmraustText.style(
                    size: 14,
                    weight: FontWeight.w700,
                    height: 1.15,
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                ),
              ),
              if (club.hasLogo)
                ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: CachedMediaImage(
                    url: club.logoUrl!.trim(),
                    width: 26,
                    height: 26,
                    fit: BoxFit.cover,
                    fallback: AmraustIcon(
                      kValidClubIconNames.contains(club.iconName.trim())
                          ? club.iconName.trim()
                          : 'flag',
                      size: 22,
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  ),
                )
              else
                AmraustIcon(
                  kValidClubIconNames.contains(club.iconName.trim())
                      ? club.iconName.trim()
                      : 'flag',
                  size: 22,
                  color: Colors.white.withValues(alpha: 0.85),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    post.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AmraustText.style(
                      size: 22,
                      weight: FontWeight.w800,
                      width: 88,
                      height: 1.08,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AmraustText.style(
                    size: 13.5,
                    weight: FontWeight.w500,
                    height: 1.2,
                    color: Colors.white.withValues(alpha: 0.86),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Feed card matching `26-clubs` (poster or club-colored announcement + row below).
class ClubPostCard extends StatelessWidget {
  const ClubPostCard({
    required this.post,
    required this.club,
    required this.now,
    required this.onTap,
    super.key,
  });

  final ClubPost post;
  final ClubInfo club;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final isToday = post.eventAt != null && isSameCalendarDay(post.eventAt!, now);
    final leadPrimary = post.eventAt != null ? '${post.eventAt!.day}' : 'Soon';
    final leadSecondary = post.eventAt != null
        ? DateFormat('MMM').format(post.eventAt!)
        : null;
    final subtitleParts = <String>[
      club.name,
      if (post.place.trim().isNotEmpty) post.place.trim(),
    ];

    return Semantics(
      button: true,
      label: '${club.name}: ${post.title}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AmraustRadii.card),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClubPostArtwork(post: post, club: club),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                AmraustLeadTile(
                  primaryText: leadPrimary,
                  secondaryText: leadSecondary,
                  highlighted: isToday,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        post.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AmraustText.rowTitle(color: semantic.ink),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitleParts.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            AmraustText.rowSubtitle(color: semantic.inkMuted),
                      ),
                    ],
                  ),
                ),
                if (isToday) ...[
                  const SizedBox(width: 10),
                  AmraustHighlighterLabel(
                    label: 'Today',
                    style: AmraustText.style(
                      size: 14.5,
                      weight: FontWeight.w700,
                      height: 1.2,
                      color: semantic.onHighlight,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
