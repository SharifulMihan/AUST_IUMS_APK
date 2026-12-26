import 'package:material_ui/material_ui.dart';

import '../theme/app_semantic_colors.dart';
import '../theme/app_typography.dart';
import '../tokens/app_tokens.dart';
import 'amraust_highlighter_label.dart';
import 'amraust_lead_tile.dart';

enum ClassTimingStatus { done, liveNow, upNext, upcoming }

/// Flat Amraust class schedule row with the room number leading in a 66 × 52
/// rounded tile. Highlights the class happening right now in a solid green
/// block with a white room tile and yellow `"Now, X min left"` label.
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
    this.remainingMinutes,
    this.labGroupLabel,
    this.timeRangeLabel,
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
  final int? remainingMinutes;
  final String? labGroupLabel;
  final String? timeRangeLabel;

  static String compactRoomOf(String raw) {
    final stripped = raw
        .trim()
        .replaceFirst(RegExp(r'^room\s+', caseSensitive: false), '')
        .trim();
    if (stripped.length > 8) {
      final parenMatch =
          RegExp(r'\(([A-Za-z0-9-]+)\)').firstMatch(stripped);
      if (parenMatch != null) {
        return parenMatch.group(1)!;
      }
    }
    return stripped;
  }

  static (String cleanCode, String? extractedGroup) parseCourseCode(
    String rawCode,
  ) {
    final trimmed = rawCode.trim();
    final match = RegExp(
      r'\(([A-Z][12](?:/[A-Z][12])?)\)',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (match == null) return (trimmed, null);
    final group = match.group(1)!.toUpperCase();
    final clean = trimmed
        .replaceRange(match.start, match.end, '')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    return (clean, group);
  }

  static String _formatRange(String start, String end) {
    final startTrim = start.trim();
    final endTrim = end.trim();
    final startMeridiem =
        RegExp(r'\s*(AM|PM)$', caseSensitive: false).firstMatch(startTrim);
    final endMeridiem =
        RegExp(r'\s*(AM|PM)$', caseSensitive: false).firstMatch(endTrim);
    if (startMeridiem != null &&
        endMeridiem != null &&
        startMeridiem.group(1)!.toUpperCase() ==
            endMeridiem.group(1)!.toUpperCase()) {
      final startNoMer = startTrim.substring(0, startMeridiem.start).trim();
      return '$startNoMer to $endTrim';
    }
    return '$startTrim to $endTrim';
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final lowerType = classType.toLowerCase();
    final isLab =
        lowerType.contains('lab') || lowerType.contains('sessional');
    final isDone = status == ClassTimingStatus.done;
    final isLive = status == ClassTimingStatus.liveNow;

    final compactRoom = compactRoomOf(room);
    final (cleanCode, extractedGroup) = parseCourseCode(courseCode);
    final effectiveGroup =
        extractedGroup ?? (labGroupLabel?.trim().isNotEmpty == true ? labGroupLabel!.trim() : null);
    final labLabel = effectiveGroup != null ? 'Lab, group $effectiveGroup' : 'Lab';
    final displayRange = timeRangeLabel ?? _formatRange(startTime, endTime);

    final titleColor = isLive
        ? Colors.white
        : (isDone ? semantic.inkMuted : semantic.ink);
    final timeColor = isLive
        ? Colors.white
        : (isDone ? semantic.inkMuted : semantic.ink);
    final secondaryColor = isLive ? semantic.onFillMuted : semantic.inkMuted;
    final labColor = isLive
        ? semantic.onFillMuted
        : (isDone ? semantic.inkMuted : semantic.labAccent);

    final leadTile = isLive
        ? AmraustLeadTile(
            primaryText: compactRoom,
            backgroundColor: Colors.white,
            foregroundColor: AmraustPalette.actionLight,
          )
        : isLab
            ? AmraustLeadTile(
                primaryText: compactRoom,
                backgroundColor:
                    semantic.labTile.withValues(alpha: isDone ? 0.55 : 1.0),
                foregroundColor: isDone ? semantic.inkMuted : semantic.labAccent,
              )
            : AmraustLeadTile(
                primaryText: compactRoom,
                muted: isDone,
              );

    final hasDistinctCode =
        cleanCode.isNotEmpty &&
        cleanCode.toUpperCase() != courseTitle.trim().toUpperCase();

    final radius = BorderRadius.circular(AmraustRadii.rowHighlight);
    final rowBgColor = isLive
        ? semantic.fill
        : (isLab
            ? semantic.lab.withValues(alpha: isDone ? 0.55 : 1.0)
            : Colors.transparent);

    final rowContent = Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          leadTile,
          const SizedBox(width: AmraustSpacing.rowGap),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: displayRange,
                        style: AmraustText.style(
                          size: 15,
                          weight: FontWeight.w600,
                          height: 1.25,
                          color: timeColor,
                        ).copyWith(
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                      if (hasDistinctCode)
                        TextSpan(
                          text: '  $cleanCode',
                          style: AmraustText.style(
                            size: 14,
                            weight: FontWeight.w400,
                            height: 1.25,
                            color: secondaryColor,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  courseTitle.trim().isNotEmpty ? courseTitle : cleanCode,
                  maxLines: compact ? 1 : null,
                  overflow: compact ? TextOverflow.ellipsis : null,
                  style: AmraustText.style(
                    size: 17.5,
                    weight: FontWeight.w600,
                    height: 1.22,
                    color: titleColor,
                  ),
                ),
                if (instructor.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    instructor.trim(),
                    maxLines: compact ? 1 : null,
                    overflow: compact ? TextOverflow.ellipsis : null,
                    style: AmraustText.style(
                      size: 14.5,
                      weight: FontWeight.w400,
                      height: 1.32,
                      color: secondaryColor,
                    ),
                  ),
                ],
                if (isLab) ...[
                  const SizedBox(height: 2),
                  Text(
                    labLabel,
                    style: AmraustText.style(
                      size: 13.5,
                      weight: FontWeight.w600,
                      height: 1.3,
                      color: labColor,
                    ),
                  ),
                ],
                if (isLive) ...[
                  const SizedBox(height: 7),
                  AmraustHighlighterLabel(
                    label: remainingMinutes != null
                        ? 'Now, $remainingMinutes min left'
                        : 'Now',
                    style: AmraustText.style(
                      size: 14.5,
                      weight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                ] else if (status == ClassTimingStatus.upNext) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Up next',
                    style: AmraustText.style(
                      size: 13.5,
                      weight: FontWeight.w600,
                      height: 1.25,
                      color: semantic.action,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8),
      child: Material(
        color: rowBgColor,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: onTap != null
            ? InkWell(onTap: onTap, borderRadius: radius, child: rowContent)
            : rowContent,
      ),
    );
  }
}
