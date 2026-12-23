import 'package:material_ui/material_ui.dart';

import '../theme/app_semantic_colors.dart';
import '../theme/app_theme.dart';
import '../tokens/app_tokens.dart';

enum ClassTimingStatus { done, liveNow, upNext, upcoming }

/// Rich deep-colored editorial class schedule card with a frosted left time
/// rail and crisp high-contrast typography.
///
/// - Theory classes: Deep AUST Forest Emerald gradient
/// - Lab / Sessional classes: Deep Midnight Ocean-Teal gradient
class ClassTimelineTile extends StatelessWidget {
  const ClassTimelineTile({
    required this.startTime,
    required this.endTime,
    required this.courseCode,
    required this.courseTitle,
    required this.room,
    required this.instructor,
    required this.classType,
    required this.colorIndex,
    super.key,
    this.status = ClassTimingStatus.upcoming,
    this.compact = false,
    this.onTap,
  });

  final String startTime;
  final String endTime;
  final String courseCode;
  final String courseTitle;
  final String room;
  final String instructor;
  final String classType;
  final int colorIndex;
  final ClassTimingStatus status;
  final bool compact;
  final VoidCallback? onTap;

  static (String, String) _splitClock(String label) {
    final parts = label.trim().split(' ');
    if (parts.length >= 2) {
      return (parts.first, parts.last.toUpperCase());
    }
    return (label.trim(), '');
  }

  static String _cleanRoom(String raw) {
    final trimmed = raw.trim();
    if (trimmed.toLowerCase().startsWith('room ')) {
      return trimmed.substring(5).trim();
    }
    return trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final isLab = classType.toLowerCase().contains('lab') ||
        classType.toLowerCase().contains('sessional');
    final isDone = status == ClassTimingStatus.done;
    final isLive = status == ClassTimingStatus.liveNow;

    final List<Color> gradientColors = isLab
        ? const <Color>[Color(0xFF0B3540), Color(0xFF0F4C5C), Color(0xFF13606E)]
        : const <Color>[Color(0xFF053B2C), Color(0xFF06563F), Color(0xFF047052)];

    final Color highlightTint =
        isLab ? const Color(0xFF99F6E4) : const Color(0xFFA7F3D0);
    final Color subtleText =
        isLab ? const Color(0xFFCCFBF1) : const Color(0xFFD1FAE5);
    final Color shadowColor =
        isLab ? const Color(0xFF0B3540) : const Color(0xFF053B2C);

    final (startClock, startPeriod) = _splitClock(startTime);
    final cleanRoom = _cleanRoom(room);
    final normalizedTitle = courseTitle.trim().toUpperCase();
    final normalizedCode = courseCode.trim().toUpperCase();
    final baseCodeOnly = normalizedCode.split('(').first.trim();
    final hasDistinctTitle = normalizedTitle.isNotEmpty &&
        normalizedTitle != normalizedCode &&
        normalizedTitle != baseCodeOnly;

    return Opacity(
      opacity: isDone ? 0.66 : 1.0,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gradientColors,
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isLive
                ? highlightTint.withValues(alpha: 0.9)
                : Colors.white.withValues(alpha: 0.14),
            width: isLive ? 1.6 : 1.0,
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: shadowColor.withValues(alpha: isLive ? 0.30 : 0.18),
              blurRadius: isLive ? 18 : 13,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            splashColor: Colors.white.withValues(alpha: 0.12),
            child: Stack(
              children: [
                // Subtle decorative highlight orb
                Positioned(
                  right: -20,
                  top: -22,
                  child: Container(
                    width: 82,
                    height: 82,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.06),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(11),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Left frosted glass architectural time rail
                        Container(
                          width: 78,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.13),
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.18),
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.baseline,
                                  textBaseline: TextBaseline.alphabetic,
                                  children: [
                                    Text(
                                      startClock,
                                      style: AppTheme.tabularNumbersStyle(
                                        context.textTheme.titleMedium!.copyWith(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 16,
                                          height: 1.0,
                                        ),
                                      ),
                                    ),
                                    if (startPeriod.isNotEmpty) ...[
                                      const SizedBox(width: 2),
                                      Text(
                                        startPeriod,
                                        style: context.textTheme.labelSmall
                                            ?.copyWith(
                                          color: highlightTint,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 9.5,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 5),
                                child: Container(
                                  width: 14,
                                  height: 2,
                                  decoration: BoxDecoration(
                                    color: highlightTint.withValues(alpha: 0.5),
                                    borderRadius:
                                        BorderRadius.circular(AppRadius.pill),
                                  ),
                                ),
                              ),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  endTime,
                                  style: AppTheme.tabularNumbersStyle(
                                    context.textTheme.labelSmall!.copyWith(
                                      color: subtleText.withValues(alpha: 0.90),
                                      fontWeight: FontWeight.w600,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(width: 12),

                        // Right editorial content column
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          if (hasDistinctTitle)
                                            Text(
                                              courseCode,
                                              style: context
                                                  .textTheme.labelMedium
                                                  ?.copyWith(
                                                color: highlightTint,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 0.3,
                                              ),
                                            ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 1.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.white
                                                  .withValues(alpha: 0.14),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              border: Border.all(
                                                color: Colors.white
                                                    .withValues(alpha: 0.22),
                                              ),
                                            ),
                                            child: Text(
                                              isLab ? 'LAB' : 'THEORY',
                                              style: context
                                                  .textTheme.labelSmall
                                                  ?.copyWith(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 9.5,
                                                letterSpacing: 0.5,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (status !=
                                        ClassTimingStatus.upcoming) ...[
                                      const SizedBox(width: 6),
                                      _ContextualStatusBadge(status: status),
                                    ],
                                  ],
                                ),

                                const SizedBox(height: 6),

                                Text(
                                  hasDistinctTitle ? courseTitle : courseCode,
                                  style:
                                      context.textTheme.titleSmall?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                    height: 1.24,
                                    letterSpacing: -0.1,
                                  ),
                                  maxLines: compact ? 1 : 2,
                                  overflow: TextOverflow.ellipsis,
                                ),

                                const SizedBox(height: 8),

                                Row(
                                  children: [
                                    Flexible(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white
                                              .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.location_on_outlined,
                                              size: 13,
                                              color: highlightTint,
                                            ),
                                            const SizedBox(width: 3),
                                            Flexible(
                                              child: Text(
                                                cleanRoom,
                                                style: context
                                                    .textTheme.labelSmall
                                                    ?.copyWith(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (!compact && instructor.isNotEmpty) ...[
                                      const SizedBox(width: 8),
                                      Icon(
                                        Icons.person_outline_rounded,
                                        size: 14,
                                        color:
                                            subtleText.withValues(alpha: 0.85),
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          instructor,
                                          style: context.textTheme.bodySmall
                                              ?.copyWith(
                                            color: subtleText.withValues(
                                              alpha: 0.92,
                                            ),
                                            fontWeight: FontWeight.w500,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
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

class _ContextualStatusBadge extends StatelessWidget {
  const _ContextualStatusBadge({required this.status});

  final ClassTimingStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, fg, bg, showDot) = switch (status) {
      ClassTimingStatus.liveNow => (
          'LIVE',
          Colors.white,
          const Color(0xFFDC2626),
          true,
        ),
      ClassTimingStatus.upNext => (
          'NEXT',
          const Color(0xFFFEF3C7),
          const Color(0xFFD97706).withValues(alpha: 0.85),
          false,
        ),
      ClassTimingStatus.done => (
          'DONE',
          const Color(0xFFD1FAE5),
          Colors.white.withValues(alpha: 0.18),
          false,
        ),
      ClassTimingStatus.upcoming => (
          '',
          Colors.transparent,
          Colors.transparent,
          false,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 5.5,
              height: 5.5,
              decoration: BoxDecoration(
                color: fg,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: context.textTheme.labelSmall?.copyWith(
              color: fg,
              fontWeight: FontWeight.w800,
              fontSize: 9.5,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}
