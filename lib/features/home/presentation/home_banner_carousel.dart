import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/components/amraust_components.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../clubs/domain/club_models.dart';
import '../../clubs/presentation/club_widgets.dart';
import '../../shared/domain/models/payment_models.dart';

/// One slide inside [HomeBannerCarousel].
class HomeBannerSlide {
  const HomeBannerSlide({
    required this.id,
    required this.semanticLabel,
    required this.builder,
    this.onTap,
    this.lightDots = false,
  });

  final String id;
  final String semanticLabel;
  final WidgetBuilder builder;
  final VoidCallback? onTap;

  /// When true, active/inactive indicator dots render white regardless of theme
  /// (used for dark club poster artwork).
  final bool lightDots;
}

/// Auto-advancing Home banner carousel (178dp tall on phone, radius 22).
///
/// Rules (DESIGN.md):
/// - Advances every 2s in 450ms (`Curves.ease`).
/// - Pauses while pointer is held down and resumes on release.
/// - Permanently stops auto-advancing after a manual swipe or dot tap.
/// - Disables auto-advance when system reduced motion is enabled.
/// - Hides dots when `slides.length <= 1`.
/// - Renders nothing when `slides.isEmpty`.
class HomeBannerCarousel extends StatefulWidget {
  const HomeBannerCarousel({
    required this.slides,
    super.key,
    this.height = AmraustSizes.bannerHeight,
    this.margin =
        const EdgeInsets.symmetric(horizontal: AmraustSpacing.pageSide),
    this.autoAdvanceInterval = AmraustMotion.bannerEvery,
    this.transitionDuration = AmraustMotion.bannerSlide,
  });

  final List<HomeBannerSlide> slides;
  final double height;
  final EdgeInsetsGeometry margin;
  final Duration autoAdvanceInterval;
  final Duration transitionDuration;

  @override
  State<HomeBannerCarousel> createState() => _HomeBannerCarouselState();
}

class _HomeBannerCarouselState extends State<HomeBannerCarousel> {
  late final PageController _pageController;
  Timer? _autoTimer;
  int _currentIndex = 0;
  bool _isHolding = false;
  bool _userStopped = false;
  bool _disableAnimations = false;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion != _disableAnimations) {
      _disableAnimations = reduceMotion;
      _syncTimer();
    } else if (_autoTimer == null) {
      _syncTimer();
    }
  }

  @override
  void didUpdateWidget(covariant HomeBannerCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.slides.isEmpty) {
      _currentIndex = 0;
      _stopTimer();
      return;
    }
    if (_currentIndex >= widget.slides.length) {
      _currentIndex = widget.slides.length - 1;
      if (_pageController.hasClients) {
        _pageController.jumpToPage(_currentIndex);
      }
    }
    final prevIds = oldWidget.slides.map((s) => s.id).join('|');
    final nextIds = widget.slides.map((s) => s.id).join('|');
    if (prevIds != nextIds ||
        oldWidget.autoAdvanceInterval != widget.autoAdvanceInterval) {
      if (widget.slides.length <= 1) {
        _currentIndex = 0;
        if (_pageController.hasClients) {
          _pageController.jumpToPage(0);
        }
        _stopTimer();
      } else {
        _syncTimer();
      }
    }
  }

  @override
  void dispose() {
    _stopTimer();
    _pageController.dispose();
    super.dispose();
  }

  bool get _canAutoAdvance =>
      widget.slides.length > 1 &&
      !_userStopped &&
      !_isHolding &&
      !_disableAnimations;

  void _syncTimer() {
    _stopTimer();
    if (!_canAutoAdvance) return;
    _autoTimer = Timer.periodic(widget.autoAdvanceInterval, (_) {
      if (!mounted || !_canAutoAdvance || !_pageController.hasClients) {
        return;
      }
      final nextIndex = (_currentIndex + 1) % widget.slides.length;
      _pageController.animateToPage(
        nextIndex,
        duration: widget.transitionDuration,
        curve: AmraustMotion.curve,
      );
    });
  }

  void _stopTimer() {
    _autoTimer?.cancel();
    _autoTimer = null;
  }

  void _stopPermanently() {
    if (_userStopped) return;
    _userStopped = true;
    _stopTimer();
  }

  void _onPointerDown(PointerDownEvent _) {
    _isHolding = true;
    _stopTimer();
  }

  void _onPointerEnd(PointerEvent _) {
    if (!_isHolding) return;
    _isHolding = false;
    _syncTimer();
  }

  void _onDotTap(int index) {
    _stopPermanently();
    if (!_pageController.hasClients || index == _currentIndex) return;
    _pageController.animateToPage(
      index,
      duration: widget.transitionDuration,
      curve: AmraustMotion.curve,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.slides.isEmpty) {
      return const SizedBox.shrink();
    }

    final semantic = context.semantic;
    final isDark = context.isDarkMode;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.35);
    final effectiveHeight = widget.height * textScale;
    final activeSlide = widget.slides[_currentIndex.clamp(0, widget.slides.length - 1)];
    final dotColor = (activeSlide.lightDots || isDark)
        ? Colors.white
        : semantic.ink;

    return Padding(
      padding: widget.margin,
      child: Semantics(
        container: true,
        label: 'Updates',
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AmraustRadii.card),
          child: SizedBox(
            height: effectiveHeight,
            child: Stack(
              children: [
                Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: _onPointerDown,
                  onPointerUp: _onPointerEnd,
                  onPointerCancel: _onPointerEnd,
                  child: NotificationListener<ScrollUpdateNotification>(
                    onNotification: (notification) {
                      if (notification.dragDetails != null &&
                          (notification.scrollDelta?.abs() ?? 0) > 1.0) {
                        _stopPermanently();
                      }
                      return false;
                    },
                    child: PageView.builder(
                      controller: _pageController,
                      physics: widget.slides.length > 1
                          ? const PageScrollPhysics()
                          : const NeverScrollableScrollPhysics(),
                      itemCount: widget.slides.length,
                      onPageChanged: (index) {
                        if (!mounted) return;
                        setState(() => _currentIndex = index);
                      },
                      itemBuilder: (context, index) {
                        final slide = widget.slides[index];
                        return KeyedSubtree(
                          key: ValueKey<String>(slide.id),
                          child: Semantics(
                            button: slide.onTap != null,
                            label: slide.semanticLabel,
                            child: slide.builder(context),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                if (widget.slides.length > 1)
                  Positioned(
                    right: 14,
                    bottom: 0,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.sizeOf(context).width * 0.55,
                      ),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        reverse: true,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < widget.slides.length; i++)
                              Semantics(
                                button: true,
                                selected: i == _currentIndex,
                                label:
                                    'Show slide ${i + 1} of ${widget.slides.length}',
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => _onDotTap(i),
                                  child: SizedBox(
                                    height: AmraustSizes.touchMin,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 3,
                                      ),
                                      child: Center(
                                        child: AnimatedContainer(
                                          duration: AmraustMotion.bannerDot,
                                          curve: Curves.easeOut,
                                          height: 6,
                                          width: i == _currentIndex ? 18 : 6,
                                          decoration: BoxDecoration(
                                            color: dotColor.withValues(
                                              alpha: i == _currentIndex
                                                  ? 1.0
                                                  : 0.55,
                                            ),
                                            borderRadius:
                                                BorderRadius.circular(4),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Payment slide rendered inside [HomeBannerCarousel].
///
/// Turns red (`dangerTint` + yellow highlighter pill) when due in <= 7 days
/// or overdue, and stays calm (`card`) when further away.
class HomePaymentBannerContent extends StatelessWidget {
  const HomePaymentBannerContent({
    required this.payments,
    required this.now,
    required this.onTap,
    super.key,
    this.reserveDotSpace = false,
  });

  final PaymentSummary payments;
  final DateTime now;
  final VoidCallback onTap;
  final bool reserveDotSpace;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final fmt = NumberFormat('#,##0', 'en_US');
    final nextRec = payments.nextDueRecord(now);
    final isUrgent = payments.isNextPaymentUrgentAt(now);

    final int? days = nextRec?.daysUntilDue(now) ??
        () {
          final parsed =
              PaymentRecord.tryParseDate(payments.nextDeadlineLabel ?? '');
          if (parsed == null) return null;
          final today = DateTime(now.year, now.month, now.day);
          final target = DateTime(parsed.year, parsed.month, parsed.day);
          return target.difference(today).inDays;
        }();

    final amount = payments.totalDueBdt;
    final title = (nextRec != null && nextRec.title.trim().isNotEmpty)
        ? nextRec.title.trim()
        : 'Tuition due';
    final dueDate = nextRec?.dueDate ??
        PaymentRecord.tryParseDate(payments.nextDeadlineLabel ?? '');
    final dateText = dueDate != null
        ? DateFormat('EEE d MMMM').format(dueDate)
        : (payments.nextDeadlineLabel?.trim().isNotEmpty == true
            ? payments.nextDeadlineLabel!.trim()
            : 'Open payments for details');

    final bg = isUrgent ? semantic.dangerTint : semantic.card;
    final amountColor = isUrgent ? semantic.danger : semantic.ink;

    final String urgentBadgeLabel;
    if (days != null && days < 0) {
      urgentBadgeLabel = 'Overdue';
    } else if (days == 0) {
      urgentBadgeLabel = 'Due today';
    } else if (days == 1) {
      urgentBadgeLabel = '1 day left';
    } else if (days != null) {
      urgentBadgeLabel = '$days days left';
    } else {
      urgentBadgeLabel = 'Overdue';
    }

    return Material(
      color: bg,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      isUrgent ? 'Payment due' : 'Next payment',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AmraustText.style(
                        size: 15.5,
                        weight: FontWeight.w600,
                        height: 1.3,
                        color: isUrgent ? semantic.danger : semantic.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (isUrgent)
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: AmraustHighlighterLabel(
                          label: urgentBadgeLabel,
                          style: AmraustText.style(
                            size: 15,
                            weight: FontWeight.w700,
                            height: 1.25,
                          ),
                        ),
                      ),
                    )
                  else if (days != null && days > 0)
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          'in $days ${days == 1 ? 'day' : 'days'}',
                          style: AmraustText.style(
                            size: 15.5,
                            weight: FontWeight.w500,
                            height: 1.3,
                            color: semantic.inkMuted,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '৳${fmt.format(amount)}',
                    maxLines: 1,
                    style: AmraustText.moneyHero(color: amountColor),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: EdgeInsets.only(right: reserveDotSpace ? 56 : 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AmraustText.style(
                        size: 16,
                        weight: FontWeight.w700,
                        height: 1.25,
                        color: semantic.ink,
                      ),
                    ),
                    Text(
                      dateText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AmraustText.style(
                        size: 14.5,
                        weight: FontWeight.w500,
                        height: 1.35,
                        color: semantic.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full-bleed club poster slide rendered inside [HomeBannerCarousel].
class HomeClubPosterBannerContent extends StatelessWidget {
  const HomeClubPosterBannerContent({
    required this.post,
    required this.club,
    required this.onTap,
    super.key,
  });

  final ClubPost post;
  final ClubInfo club;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: club.brandColor,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (post.hasPosterImage)
              CachedMediaImage(
                url: post.posterUrl!,
                fit: BoxFit.cover,
                fallback: _ClubPosterFallback(
                  post: post,
                  club: club,
                ),
              )
            else
              _ClubPosterFallback(post: post, club: club),
          ],
        ),
      ),
    );
  }
}

class _ClubPosterFallback extends StatelessWidget {
  const _ClubPosterFallback({
    required this.post,
    required this.club,
  });

  final ClubPost post;
  final ClubInfo club;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: club.brandColor,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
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
                    height: 1.2,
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
                      size: 24,
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  ),
                )
              else
                AmraustIcon(
                  kValidClubIconNames.contains(club.iconName.trim())
                      ? club.iconName.trim()
                      : 'flag',
                  size: 24,
                  color: Colors.white.withValues(alpha: 0.85),
                ),
            ],
          ),
          Flexible(
            child: Text(
              post.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AmraustText.style(
                size: 24,
                weight: FontWeight.w800,
                width: 88,
                height: 1.12,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
