import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/components/amraust_components.dart';
import '../../../design/components/class_timeline_tile.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../exams/domain/exam_models.dart';
import '../../shared/domain/models/routine_models.dart';

/// Calm, flat, borderless weekly timetable grid shared by `RoutineScreen`
/// and `AllRoutinesScreen`.
class RoutineWeekGrid extends StatelessWidget {
  const RoutineWeekGrid({
    required this.allClasses,
    super.key,
    this.quizzes = const <ScheduledQuiz>[],
    this.weekStartSat,
    this.todayIndex,
    this.currentMinutes,
    this.onSelectDay,
    this.onTapSlot,
    this.showNowLegend = true,
    this.showQuizLegend = true,
  });

  final List<RoutineClass> allClasses;
  final List<ScheduledQuiz> quizzes;
  final DateTime? weekStartSat;
  final int? todayIndex;
  final int? currentMinutes;
  final ValueChanged<int>? onSelectDay;
  final ValueChanged<RoutineClass>? onTapSlot;
  final bool showNowLegend;
  final bool showQuizLegend;

  static const double _hourHeight = 80.0;
  static const double _axisWidth = 40.0;
  static const double _axisGap = 6.0;
  static const double _colGap = 4.0;

  static const Set<String> _quizStopWords = <String>{
    'quiz',
    'exam',
    'test',
    'class',
    'lab',
    'theory',
    'course',
    'part',
    'section',
    'intro',
    'introduction',
    'engineering',
    'science',
    'topic',
    'chapter',
    'syllabus',
    'mid',
    'final',
    'ct',
    'assignment',
  };

  String _formatHour(int hour24) {
    final suffix = hour24 >= 12 ? 'PM' : 'AM';
    final h = hour24 == 0
        ? 12
        : hour24 > 12
            ? hour24 - 12
            : hour24;
    return '$h $suffix';
  }

  static bool _sameLocalDay(DateTime a, DateTime b) {
    final local = a.toLocal();
    return local.year == b.year &&
        local.month == b.month &&
        local.day == b.day;
  }

  static ({Set<int> matchedSlotIndices, List<ScheduledQuiz> unmatchedQuizzes})
      _matchQuizzesForDay(
    List<RoutineClass> daySlots,
    List<ScheduledQuiz> dayQuizzes,
  ) {
    final matchedSlotIndices = <int>{};
    final unmatchedQuizzes = <ScheduledQuiz>[];
    if (dayQuizzes.isEmpty) {
      return (
        matchedSlotIndices: matchedSlotIndices,
        unmatchedQuizzes: unmatchedQuizzes,
      );
    }

    final slotMeta = daySlots.map((slot) {
      final (cleanCode, _) = ClassTimelineTile.parseCourseCode(slot.courseCode);
      final normCode = cleanCode.replaceAll(RegExp(r'\s+'), '').toLowerCase();
      final prefixMatch = RegExp(r'^[a-z]+').firstMatch(normCode);
      final deptPrefix = prefixMatch?.group(0) ?? '';
      final numMatch = RegExp(r'\d{3,4}').firstMatch(normCode);
      final courseNumber = numMatch?.group(0) ?? '';
      final titleWords = slot.courseTitle
          .toLowerCase()
          .split(RegExp(r'[^a-z0-9]+'))
          .where((w) => w.length >= 3 && !_quizStopWords.contains(w))
          .toSet();
      return (
        slot: slot,
        normCode: normCode,
        deptPrefix: deptPrefix,
        courseNumber: courseNumber,
        titleWords: titleWords,
      );
    }).toList(growable: false);

    for (final q in dayQuizzes) {
      final qLocal = q.dateTime.toLocal();
      final qMinutes = qLocal.hour * 60 + qLocal.minute;
      final qSubj = q.subjectName.toLowerCase();
      final qNorm = qSubj.replaceAll(RegExp(r'[^a-z0-9]+'), '');
      final qTokens = qSubj
          .split(RegExp(r'[^a-z0-9]+'))
          .where((w) => w.isNotEmpty)
          .toList(growable: false);

      // Tier 1: Course code or 3-4 digit course number match.
      var candidates = <int>[];
      for (var i = 0; i < slotMeta.length; i++) {
        final m = slotMeta[i];
        final codeMatch = m.normCode.isNotEmpty &&
            (qNorm.contains(m.normCode) ||
                (qNorm.length >= 4 && m.normCode.contains(qNorm)));
        final numMatch =
            m.courseNumber.isNotEmpty && qTokens.contains(m.courseNumber);
        if (codeMatch || numMatch) {
          candidates.add(i);
        }
      }

      // Tier 2: Title words (2+ exact or 1+ 4-char stem/prefix) or unique dept prefix.
      if (candidates.isEmpty) {
        final qWords = qTokens
            .where((w) => w.length >= 3 && !_quizStopWords.contains(w))
            .toSet();
        if (qWords.isNotEmpty) {
          for (var i = 0; i < slotMeta.length; i++) {
            final titleWords = slotMeta[i].titleWords;
            if (titleWords.isEmpty) continue;
            if (titleWords.intersection(qWords).length >= 2) {
              candidates.add(i);
              continue;
            }
            var stemHit = false;
            for (final qw in qWords) {
              if (qw.length < 4) continue;
              for (final tw in titleWords) {
                if (tw.length < 4) continue;
                if (tw == qw || tw.startsWith(qw) || qw.startsWith(tw)) {
                  stemHit = true;
                  break;
                }
              }
              if (stemHit) break;
            }
            if (stemHit) {
              candidates.add(i);
            }
          }
        }
      }
      if (candidates.isEmpty) {
        final deptHits = <int>{};
        for (final token in qTokens) {
          if (token.length < 2) continue;
          final matchingIndices = <int>[];
          for (var i = 0; i < slotMeta.length; i++) {
            if (slotMeta[i].deptPrefix == token) {
              matchingIndices.add(i);
            }
          }
          if (matchingIndices.length == 1) {
            deptHits.add(matchingIndices.first);
          }
        }
        if (deptHits.length == 1) {
          candidates.add(deptHits.first);
        }
      }

      // Tier 3: Time overlap (within 15 min before start through end of class).
      if (candidates.isEmpty) {
        int? bestIdx;
        var bestDist = 1 << 30;
        for (var i = 0; i < slotMeta.length; i++) {
          final slot = slotMeta[i].slot;
          if (qMinutes >= slot.startMinutes - 15 &&
              qMinutes < slot.endMinutes) {
            final dist = (qMinutes - slot.startMinutes).abs();
            if (dist < bestDist) {
              bestDist = dist;
              bestIdx = i;
            }
          }
        }
        if (bestIdx != null) {
          candidates.add(bestIdx);
        }
      }

      if (candidates.isEmpty) {
        unmatchedQuizzes.add(q);
      } else if (candidates.length == 1) {
        matchedSlotIndices.add(candidates.first);
      } else {
        final overlapping = candidates.where((i) {
          final slot = slotMeta[i].slot;
          return qMinutes >= slot.startMinutes - 15 &&
              qMinutes < slot.endMinutes;
        }).toList(growable: false);
        if (overlapping.isNotEmpty) {
          matchedSlotIndices.addAll(overlapping);
        } else {
          matchedSlotIndices.addAll(candidates);
        }
      }
    }

    return (
      matchedSlotIndices: matchedSlotIndices,
      unmatchedQuizzes: unmatchedQuizzes,
    );
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final allClasses = const RoutineSelection().apply(this.allClasses);
    final hasSat =
        allClasses.any((c) => c.dayIndex == 0) ||
        (weekStartSat != null &&
            quizzes.any((q) => _sameLocalDay(q.dateTime, weekStartSat!)));
    final hasFri = allClasses.any((c) => c.dayIndex == 6) ||
        (weekStartSat != null &&
            quizzes.any(
              (q) => _sameLocalDay(
                q.dateTime,
                weekStartSat!.add(const Duration(days: 6)),
              ),
            ));
    final days = <int>[
      if (hasSat) 0,
      1,
      2,
      3,
      4,
      5,
      if (hasFri) 6,
    ];

    final daySlotsByDay = <int, List<RoutineClass>>{};
    final matchedByDay = <int, Set<int>>{};
    final unmatchedByDay = <int, List<ScheduledQuiz>>{};

    for (final day in days) {
      final slots = allClasses
          .where((c) => c.dayIndex == day)
          .toList(growable: false);
      daySlotsByDay[day] = slots;
      final dayDate = weekStartSat?.add(Duration(days: day));
      final dayQuizzes = dayDate == null
          ? const <ScheduledQuiz>[]
          : quizzes
              .where((q) => _sameLocalDay(q.dateTime, dayDate))
              .toList(growable: false);
      final matched = _matchQuizzesForDay(slots, dayQuizzes);
      matchedByDay[day] = matched.matchedSlotIndices;
      unmatchedByDay[day] = matched.unmatchedQuizzes;
    }

    final columns = <Object, ({int column, int count})>{};
    for (final day in days) {
      columns.addAll(
        splitRoutineOverlaps([
          for (final slot in daySlotsByDay[day]!)
            (id: slot, start: slot.startMinutes, end: slot.endMinutes),
          for (final quiz in unmatchedByDay[day]!)
            (
              id: quiz,
              start:
                  quiz.dateTime.toLocal().hour * 60 +
                  quiz.dateTime.toLocal().minute,
              end:
                  quiz.dateTime.toLocal().hour * 60 +
                  quiz.dateTime.toLocal().minute +
                  50,
            ),
        ]),
      );
    }
    var startHour = 8;
    var endHour = 17;
    for (final c in allClasses) {
      if (!days.contains(c.dayIndex)) continue;
      startHour = math.min(startHour, c.startMinutes ~/ 60);
      endHour = math.max(endHour, (c.endMinutes + 59) ~/ 60);
    }
    for (final day in days) {
      for (final q in unmatchedByDay[day] ?? const <ScheduledQuiz>[]) {
        final qLocal = q.dateTime.toLocal();
        final qMinutes = qLocal.hour * 60 + qLocal.minute;
        startHour = math.max(0, math.min(startHour, qMinutes ~/ 60));
        endHour = math.min(24, math.max(endHour, (qMinutes + 50 + 59) ~/ 60));
      }
    }
    final gridHeight = (endHour - startHour) * _hourHeight + 22;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Day column headers
        Padding(
          padding: const EdgeInsets.only(
            left: _axisWidth + _axisGap,
            bottom: 10,
          ),
          child: Row(
            children: [
              for (var i = 0; i < days.length; i++) ...[
                Expanded(
                  child: _WeekHeaderCell(
                    shortName: RoutineClass.dayShortNames[days[i]],
                    dayNumber: weekStartSat
                        ?.add(Duration(days: days[i]))
                        .day,
                    isToday: todayIndex != null && days[i] == todayIndex,
                    onTap: onSelectDay != null
                        ? () => onSelectDay!(days[i])
                        : null,
                  ),
                ),
                if (i < days.length - 1) const SizedBox(width: _colGap),
              ],
            ],
          ),
        ),

        // Time axis + positioned blocks
        LayoutBuilder(
          builder: (context, constraints) {
            final gridAreaWidth = math.max(
              0.0,
              constraints.maxWidth - _axisWidth - _axisGap,
            );
            final colWidth = days.isEmpty
                ? 0.0
                : (gridAreaWidth - _colGap * (days.length - 1)) / days.length;

            return SizedBox(
              height: gridHeight,
              child: Stack(
                children: [
                  for (var h = startHour; h <= endHour; h++)
                    Positioned(
                      left: 0,
                      width: _axisWidth,
                      top: (h - startHour) * _hourHeight,
                      child: Text(
                        _formatHour(h),
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        style: AmraustText.style(
                          size: 12.5,
                          weight: FontWeight.w400,
                          width: 88,
                          height: 1.2,
                          color: semantic.inkMuted,
                        ),
                      ),
                    ),
                  for (var colIdx = 0; colIdx < days.length; colIdx++) ...[
                    for (var slotIdx = 0;
                        slotIdx <
                            (daySlotsByDay[days[colIdx]] ??
                                    const <RoutineClass>[])
                                .length;
                        slotIdx++)
                      () {
                        final day = days[colIdx];
                        final slot = daySlotsByDay[day]![slotIdx];
                        final isLive = todayIndex != null &&
                            currentMinutes != null &&
                            day == todayIndex &&
                            currentMinutes! >= slot.startMinutes &&
                            currentMinutes! < slot.endMinutes;
                        final hasQuiz =
                            matchedByDay[day]?.contains(slotIdx) ?? false;
                        final Color bg;
                        final Color roomFg;
                        final Color fg;
                        if (isLive) {
                          bg = semantic.fill;
                          roomFg = Colors.white;
                          fg = Colors.white;
                        } else if (hasQuiz) {
                          bg = semantic.highlight;
                          roomFg = AmraustPalette.onHighlight;
                          fg = AmraustPalette.onHighlight;
                        } else if (slot.isLab) {
                          bg = semantic.lab;
                          roomFg = semantic.labAccent;
                          fg = semantic.ink;
                        } else {
                          bg = semantic.tint;
                          roomFg = semantic.ink;
                          fg = semantic.ink;
                        }

                        final top = ((slot.startMinutes - startHour * 60) /
                                60.0) *
                            _hourHeight;
                        final durationHeight =
                            ((slot.endMinutes - slot.startMinutes) / 60.0) *
                            _hourHeight;
                        final height = math.max(1.0, durationHeight - 4.0);
                        final (cleanCode, _) =
                            ClassTimelineTile.parseCourseCode(slot.courseCode);
                        final roomShort =
                            ClassTimelineTile.compactRoomOf(slot.room);
                        final radius = BorderRadius.circular(12);
                        final tapHandler = onTapSlot != null
                            ? () => onTapSlot!(slot)
                            : (onSelectDay != null
                                ? () => onSelectDay!(slot.dayIndex)
                                : null);

                        return Positioned(
                          left: _axisWidth +
                              _axisGap +
                              colIdx * (colWidth + _colGap) +
                              columns[slot]!.column *
                                  colWidth /
                                  columns[slot]!.count,
                          width: colWidth / columns[slot]!.count,
                          top: top,
                          height: height,
                          child: Semantics(
                            button: tapHandler != null,
                            label:
                                '${slot.courseTitle}, ${slot.timeRangeLabel}, room $roomShort',
                            child: Material(
                              color: bg,
                              borderRadius: radius,
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: tapHandler,
                                borderRadius: radius,
                                child: Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    5,
                                    height < 56 ? 3 : 5,
                                    4,
                                    height < 56 ? 3 : 4,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Flexible(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            roomShort,
                                            maxLines: 1,
                                            style: AmraustText.style(
                                              size: 15,
                                              weight: FontWeight.w800,
                                              width: 82,
                                              height: 1.0,
                                              color: roomFg,
                                            ),
                                          ),
                                        ),
                                      ),
                                      Flexible(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            slot.compactTimeRange,
                                            maxLines: 1,
                                            style: AmraustText.style(
                                              size: 11,
                                              weight: FontWeight.w600,
                                              width: 78,
                                              height: 1.05,
                                              color: fg.withValues(alpha: 0.85),
                                            ).copyWith(
                                              fontFeatures: const <FontFeature>[
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      Flexible(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            cleanCode,
                                            maxLines: 1,
                                            style: AmraustText.style(
                                              size: 11.5,
                                              weight: FontWeight.w600,
                                              width: 75,
                                              height: 1.05,
                                              color: fg,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }(),
                    for (final q in unmatchedByDay[days[colIdx]] ??
                        const <ScheduledQuiz>[])
                      () {
                        final day = days[colIdx];
                        final qLocal = q.dateTime.toLocal();
                        final qMinutes = qLocal.hour * 60 + qLocal.minute;
                        final timeLabel = DateFormat('h:mm a').format(qLocal);
                        final top = math.max(
                          0.0,
                          ((qMinutes - startHour * 60) / 60.0) * _hourHeight,
                        );
                        final height = math.max(
                          48.0,
                          (50 / 60.0) * _hourHeight - 4.0,
                        );
                        final radius = BorderRadius.circular(12);
                        final tapHandler = onSelectDay != null
                            ? () => onSelectDay!(day)
                            : null;
                        return Positioned(
                          left: _axisWidth +
                              _axisGap +
                              colIdx * (colWidth + _colGap) +
                              columns[q]!.column * colWidth / columns[q]!.count,
                          width: colWidth / columns[q]!.count,
                          top: top,
                          height: height,
                          child: Semantics(
                            button: tapHandler != null,
                            label: 'Quiz: ${q.subjectName}, $timeLabel',
                            child: Material(
                              key: Key('week_quiz_block_${q.id}'),
                              color: semantic.highlight,
                              borderRadius: radius,
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: tapHandler,
                                borderRadius: radius,
                                child: Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    5,
                                    height < 56 ? 3 : 5,
                                    4,
                                    height < 56 ? 3 : 4,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Flexible(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            'QUIZ',
                                            maxLines: 1,
                                            style: AmraustText.style(
                                              size: 14,
                                              weight: FontWeight.w800,
                                              width: 82,
                                              height: 1.0,
                                              color:
                                                  AmraustPalette.onHighlight,
                                            ),
                                          ),
                                        ),
                                      ),
                                      Flexible(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            timeLabel,
                                            maxLines: 1,
                                            style: AmraustText.style(
                                              size: 10.5,
                                              weight: FontWeight.w600,
                                              width: 78,
                                              height: 1.05,
                                              color: AmraustPalette
                                                  .onHighlight
                                                  .withValues(alpha: 0.85),
                                            ).copyWith(
                                              fontFeatures: const <FontFeature>[
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      Flexible(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            q.subjectName.trim(),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AmraustText.style(
                                              size: 11.5,
                                              weight: FontWeight.w600,
                                              width: 75,
                                              height: 1.05,
                                              color:
                                                  AmraustPalette.onHighlight,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }(),
                  ],
                ],
              ),
            );
          },
        ),

        // Legend
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AmraustSpacing.pageSide,
            12,
            AmraustSpacing.pageSide,
            8,
          ),
          child: Wrap(
            spacing: 18,
            runSpacing: 8,
            children: [
              if (showNowLegend)
                _LegendSwatch(color: semantic.fill, label: 'Now'),
              _LegendSwatch(color: semantic.tint, label: 'Theory'),
              _LegendSwatch(color: semantic.lab, label: 'Lab'),
              if (showQuizLegend)
                _LegendSwatch(color: semantic.highlight, label: 'Quiz'),
            ],
          ),
        ),
      ],
    );
  }
}

class _WeekHeaderCell extends StatelessWidget {
  const _WeekHeaderCell({
    required this.shortName,
    required this.dayNumber,
    required this.isToday,
    this.onTap,
  });

  final String shortName;
  final int? dayNumber;
  final bool isToday;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final hasDayNum = dayNumber != null;

    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              shortName,
              maxLines: 1,
              style: AmraustText.style(
                size: hasDayNum ? 14 : 15,
                weight: hasDayNum ? FontWeight.w500 : FontWeight.w700,
                height: 1.2,
                color: hasDayNum ? semantic.inkMuted : semantic.ink,
              ),
            ),
          ),
          if (hasDayNum) ...[
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: isToday
                  ? AmraustHighlighterLabel(
                      label: '$dayNumber',
                      padding: const EdgeInsets.fromLTRB(7, 2, 7, 1),
                      style: AmraustText.style(
                        size: 18,
                        weight: FontWeight.w700,
                        height: 1.2,
                      ),
                    )
                  : Text(
                      '$dayNumber',
                      maxLines: 1,
                      style: AmraustText.style(
                        size: 19,
                        weight: FontWeight.w700,
                        height: 1.3,
                        color: semantic.ink,
                      ),
                    ),
            ),
          ],
        ],
      ),
    );

    if (onTap == null) return content;

    return Semantics(
      button: true,
      label: hasDayNum
          ? (isToday ? '$shortName $dayNumber, today' : '$shortName $dayNumber')
          : shortName,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: content,
      ),
    );
  }
}

class _LegendSwatch extends StatelessWidget {
  const _LegendSwatch({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(6),
          ),
        ),
        const SizedBox(width: 7),
        Text(
          label,
          style: AmraustText.style(
            size: 14.5,
            weight: FontWeight.w400,
            height: 1.3,
            color: semantic.inkMuted,
          ),
        ),
      ],
    );
  }
}
