import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart';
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
class RoutineWeekGrid extends StatefulWidget {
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

  static const double _minZoom = 1.0;
  static const double _maxZoom = 2.5;
  static const double _zoomStep = 0.25;
  static const double _doubleTapZoom = 1.75;
  static const double _snapToMinThreshold = 1.05;

  static const double _baseHourHeight = 80.0;
  static const double _axisWidth = 40.0;
  static const double _axisGap = 6.0;
  static const double _baseColGap = 4.0;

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

  static String _formatHour(int hour24) {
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
  State<RoutineWeekGrid> createState() => _RoutineWeekGridState();
}

class _RoutineWeekGridState extends State<RoutineWeekGrid>
    with SingleTickerProviderStateMixin {
  double _zoom = RoutineWeekGrid._minZoom;
  double _pinchStartZoom = RoutineWeekGrid._minZoom;
  double _lastViewportGridWidth = 0.0;
  double _lastTotalZoomAreaHeight = 0.0;
  Offset? _doubleTapLocalPosition;
  double _pendingVerticalScrollDelta = 0.0;
  bool _verticalScrollScheduled = false;

  late final _ZoomScrollController _bodyScrollController;
  late final _ZoomScrollController _headerScrollController;
  late final AnimationController _zoomAnimController;

  double _animStartZoom = RoutineWeekGrid._minZoom;
  double _animEndZoom = RoutineWeekGrid._minZoom;
  double _animStartHOffset = 0.0;
  double _animEndHOffset = 0.0;

  @override
  void initState() {
    super.initState();
    _bodyScrollController = _ZoomScrollController();
    _headerScrollController = _ZoomScrollController();
    _bodyScrollController.addListener(_syncHeaderScroll);
    _zoomAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    )..addListener(_onZoomTick);
  }

  @override
  void dispose() {
    _bodyScrollController.removeListener(_syncHeaderScroll);
    _bodyScrollController.dispose();
    _headerScrollController.dispose();
    _zoomAnimController
      ..removeListener(_onZoomTick)
      ..dispose();
    super.dispose();
  }

  void _syncHeaderScroll() {
    if (!_bodyScrollController.hasClients ||
        !_headerScrollController.hasClients) {
      return;
    }
    final headerPos = _headerScrollController.position;
    if (!headerPos.hasContentDimensions) return;
    final target = _bodyScrollController.offset.clamp(
      headerPos.minScrollExtent,
      headerPos.maxScrollExtent,
    );
    if ((headerPos.pixels - target).abs() > 0.01) {
      _headerScrollController.jumpTo(target.toDouble());
    }
  }

  void _onZoomTick() {
    final isFinal = _zoomAnimController.value >= 1.0;
    final t = Curves.easeOutCubic.transform(_zoomAnimController.value);
    final rawZoom = isFinal
        ? _animEndZoom
        : lerpDouble(_animStartZoom, _animEndZoom, t)!;
    final nextZoom = rawZoom
        .clamp(RoutineWeekGrid._minZoom, RoutineWeekGrid._maxZoom)
        .toDouble();
    final nextH = isFinal
        ? _animEndHOffset
        : lerpDouble(_animStartHOffset, _animEndHOffset, t)!;
    final maxH = math.max(0.0, _lastViewportGridWidth * (nextZoom - 1.0));
    final clampedH = nextH.clamp(0.0, maxH).toDouble();

    if ((nextZoom - _zoom).abs() > 1e-4 || (isFinal && nextZoom != _zoom)) {
      _bodyScrollController.setPendingOffset(clampedH);
      _headerScrollController.setPendingOffset(clampedH);
      setState(() => _zoom = nextZoom);
    } else if (_bodyScrollController.hasClients &&
        _bodyScrollController.position.hasContentDimensions) {
      final target = clampedH
          .clamp(0.0, _bodyScrollController.position.maxScrollExtent)
          .toDouble();
      if ((_bodyScrollController.offset - target).abs() > 0.01) {
        _bodyScrollController.jumpTo(target);
      }
    }
  }

  void _handlePinchStart() {
    _zoomAnimController.stop();
    _pinchStartZoom = _zoom;
  }

  void _handlePinchUpdate(_PinchUpdateDetails details) {
    final oldZoom = _zoom;
    final targetZoom = (_pinchStartZoom * details.scale)
        .clamp(RoutineWeekGrid._minZoom, RoutineWeekGrid._maxZoom)
        .toDouble();
    final viewportW = _lastViewportGridWidth;
    final viewportX = (details.localFocalPoint.dx -
            (RoutineWeekGrid._axisWidth + RoutineWeekGrid._axisGap))
        .clamp(0.0, viewportW)
        .toDouble();
    final hBefore =
        _bodyScrollController.hasClients ? _bodyScrollController.offset : 0.0;
    final scaleRatio = oldZoom > 0 ? targetZoom / oldZoom : 1.0;
    final maxH = math.max(0.0, viewportW * (targetZoom - 1.0));
    final targetH = ((hBefore + viewportX) * scaleRatio -
            viewportX -
            details.focalPointDelta.dx)
        .clamp(0.0, maxH)
        .toDouble();

    if ((targetZoom - oldZoom).abs() > 1e-4) {
      _bodyScrollController.setPendingOffset(targetH);
      _headerScrollController.setPendingOffset(targetH);
      setState(() => _zoom = targetZoom);
    } else if (details.focalPointDelta.dx.abs() > 0 &&
        _bodyScrollController.hasClients &&
        _bodyScrollController.position.hasContentDimensions) {
      final clamped = targetH
          .clamp(0.0, _bodyScrollController.position.maxScrollExtent)
          .toDouble();
      _bodyScrollController.jumpTo(clamped);
    }

    final localY = details.localFocalPoint.dy
        .clamp(0.0, _lastTotalZoomAreaHeight)
        .toDouble();
    final deltaY = localY * (scaleRatio - 1.0) - details.focalPointDelta.dy;
    _queueParentVerticalScrollDelta(deltaY);
  }

  void _handlePinchEnd() {
    if (_zoom > RoutineWeekGrid._minZoom &&
        _zoom < RoutineWeekGrid._snapToMinThreshold) {
      _animateZoomTo(RoutineWeekGrid._minZoom, resetScroll: true);
    }
  }

  void _queueParentVerticalScrollDelta(double delta) {
    if (delta.abs() < 0.01) return;
    _pendingVerticalScrollDelta += delta;
    if (_verticalScrollScheduled) return;
    _verticalScrollScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _verticalScrollScheduled = false;
      final totalDelta = _pendingVerticalScrollDelta;
      _pendingVerticalScrollDelta = 0.0;
      if (!mounted || totalDelta.abs() < 0.01) return;
      final scrollable = Scrollable.maybeOf(context);
      if (scrollable == null) return;
      final pos = scrollable.position;
      if (pos.axis != Axis.vertical || !pos.hasContentDimensions) return;
      final target = (pos.pixels + totalDelta)
          .clamp(pos.minScrollExtent, pos.maxScrollExtent)
          .toDouble();
      if ((pos.pixels - target).abs() > 0.01) {
        pos.jumpTo(target);
      }
    });
  }

  void _animateZoomTo(
    double targetZoom, {
    double? focalViewportX,
    bool resetScroll = false,
  }) {
    final clampedTarget = targetZoom
        .clamp(RoutineWeekGrid._minZoom, RoutineWeekGrid._maxZoom)
        .toDouble();
    final startZoom = _zoom;
    final startH =
        _bodyScrollController.hasClients ? _bodyScrollController.offset : 0.0;
    final anchorX = (focalViewportX ?? (_lastViewportGridWidth / 2))
        .clamp(0.0, _lastViewportGridWidth)
        .toDouble();
    final endH = (resetScroll || clampedTarget <= 1.001)
        ? 0.0
        : ((startH + anchorX) * (clampedTarget / startZoom) - anchorX)
            .clamp(
              0.0,
              math.max(0.0, _lastViewportGridWidth * (clampedTarget - 1.0)),
            )
            .toDouble();

    if (MediaQuery.disableAnimationsOf(context)) {
      _zoomAnimController.stop();
      if ((clampedTarget - startZoom).abs() > 1e-4) {
        _bodyScrollController.setPendingOffset(endH);
        _headerScrollController.setPendingOffset(endH);
        setState(() => _zoom = clampedTarget);
      } else if (_bodyScrollController.hasClients &&
          _bodyScrollController.position.hasContentDimensions) {
        final target = endH
            .clamp(0.0, _bodyScrollController.position.maxScrollExtent)
            .toDouble();
        if ((_bodyScrollController.offset - target).abs() > 0.01) {
          _bodyScrollController.jumpTo(target);
        }
      }
      return;
    }

    _animStartZoom = startZoom;
    _animEndZoom = clampedTarget;
    _animStartHOffset = startH;
    _animEndHOffset = endH;
    _zoomAnimController.forward(from: 0.0);
  }

  void _zoomIn() {
    final next = (((_zoom / RoutineWeekGrid._zoomStep) + 1e-6).floor() + 1) *
        RoutineWeekGrid._zoomStep;
    _animateZoomTo(
      next.clamp(RoutineWeekGrid._minZoom, RoutineWeekGrid._maxZoom).toDouble(),
    );
  }

  void _zoomOut() {
    final next = (((_zoom / RoutineWeekGrid._zoomStep) - 1e-6).ceil() - 1) *
        RoutineWeekGrid._zoomStep;
    final clamped = next
        .clamp(RoutineWeekGrid._minZoom, RoutineWeekGrid._maxZoom)
        .toDouble();
    _animateZoomTo(
      clamped,
      resetScroll: clamped <= RoutineWeekGrid._minZoom + 1e-6,
    );
  }

  void _resetZoom() {
    _animateZoomTo(RoutineWeekGrid._minZoom, resetScroll: true);
  }

  void _handleDoubleTap() {
    if (_zoom > RoutineWeekGrid._snapToMinThreshold) {
      _resetZoom();
    } else {
      _animateZoomTo(
        RoutineWeekGrid._doubleTapZoom,
        focalViewportX: _doubleTapLocalPosition?.dx,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final allClasses = const RoutineSelection().apply(widget.allClasses);
    final quizzes = widget.quizzes;
    final weekStartSat = widget.weekStartSat;
    final todayIndex = widget.todayIndex;
    final currentMinutes = widget.currentMinutes;
    final onSelectDay = widget.onSelectDay;
    final onTapSlot = widget.onTapSlot;
    final showNowLegend = widget.showNowLegend;
    final showQuizLegend = widget.showQuizLegend;

    final hasSat = allClasses.any((c) => c.dayIndex == 0) ||
        (weekStartSat != null &&
            quizzes.any(
              (q) => RoutineWeekGrid._sameLocalDay(q.dateTime, weekStartSat),
            ));
    final hasFri = allClasses.any((c) => c.dayIndex == 6) ||
        (weekStartSat != null &&
            quizzes.any(
              (q) => RoutineWeekGrid._sameLocalDay(
                q.dateTime,
                weekStartSat.add(const Duration(days: 6)),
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
              .where((q) => RoutineWeekGrid._sameLocalDay(q.dateTime, dayDate))
              .toList(growable: false);
      final matched = RoutineWeekGrid._matchQuizzesForDay(slots, dayQuizzes);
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

    final isZoomed = _zoom > RoutineWeekGrid._minZoom + 0.001;
    final canZoomOut = isZoomed;
    final canZoomIn = _zoom < RoutineWeekGrid._maxZoom - 0.001;
    final zoomPercent = (_zoom * 100).round();

    final hourHeight = RoutineWeekGrid._baseHourHeight * _zoom;
    final colGap = RoutineWeekGrid._baseColGap * (1.0 + (_zoom - 1.0) * 0.35);
    final gridHeight = (endHour - startHour) * hourHeight + 22.0;
    final textFactor = 1.0 + (_zoom - 1.0) * 0.55;
    final paddingFactor = 1.0 + (_zoom - 1.0) * 0.4;
    final zoomT = ((_zoom - 1.0) / 1.0).clamp(0.0, 1.0).toDouble();
    final roomFontWidth = lerpDouble(82, 94, zoomT)!;
    final timeFontWidth = lerpDouble(78, 92, zoomT)!;
    final codeFontWidth = lerpDouble(75, 92, zoomT)!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Compact zoom bar
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AmraustSpacing.pageSide,
            0,
            8,
            8,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  isZoomed ? 'Pinch or drag to pan' : 'Pinch to zoom',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AmraustText.style(
                    size: 13,
                    weight: FontWeight.w400,
                    height: 1.2,
                    color: semantic.inkMuted,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: semantic.tint,
                borderRadius: BorderRadius.circular(AmraustRadii.pill),
                clipBehavior: Clip.antiAlias,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(
                      button: true,
                      enabled: canZoomOut,
                      label: 'Zoom out',
                      child: Tooltip(
                        message: 'Zoom out',
                        child: InkWell(
                          key: const Key('week_zoom_out_button'),
                          onTap: canZoomOut ? _zoomOut : null,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minWidth: 38,
                              minHeight: 36,
                            ),
                            child: Center(
                              child: AmraustIcon(
                                'minus',
                                size: 16,
                                color: canZoomOut
                                    ? semantic.ink
                                    : semantic.inkMuted.withValues(alpha: 0.4),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Semantics(
                      button: isZoomed,
                      label: isZoomed
                          ? 'Zoom $zoomPercent%, tap to reset'
                          : 'Zoom 100%',
                      child: Tooltip(
                        message: isZoomed ? 'Reset zoom' : 'Zoom level',
                        child: InkWell(
                          key: const Key('week_zoom_reset_button'),
                          onTap: isZoomed ? _resetZoom : null,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 36,
                            ),
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 6),
                              child: Center(
                                child: Text(
                                  '$zoomPercent%',
                                  maxLines: 1,
                                  style: AmraustText.style(
                                    size: 13.5,
                                    weight: FontWeight.w600,
                                    height: 1.0,
                                    color: isZoomed
                                        ? semantic.action
                                        : semantic.ink,
                                    tabular: true,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Semantics(
                      button: true,
                      enabled: canZoomIn,
                      label: 'Zoom in',
                      child: Tooltip(
                        message: 'Zoom in',
                        child: InkWell(
                          key: const Key('week_zoom_in_button'),
                          onTap: canZoomIn ? _zoomIn : null,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minWidth: 38,
                              minHeight: 36,
                            ),
                            child: Center(
                              child: AmraustIcon(
                                'plus',
                                size: 16,
                                color: canZoomIn
                                    ? semantic.ink
                                    : semantic.inkMuted.withValues(alpha: 0.4),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Zoomable day headers + pinned time axis + grid body
        LayoutBuilder(
          builder: (context, constraints) {
            final viewportGridWidth = math.max(
              0.0,
              constraints.maxWidth -
                  RoutineWeekGrid._axisWidth -
                  RoutineWeekGrid._axisGap,
            );
            _lastViewportGridWidth = viewportGridWidth;
            final zoomedGridWidth = viewportGridWidth * _zoom;
            final colWidth = days.isEmpty
                ? 0.0
                : (zoomedGridWidth - colGap * (days.length - 1)) / days.length;
            _lastTotalZoomAreaHeight = gridHeight + 60.0;

            return RawGestureDetector(
              behavior: HitTestBehavior.translucent,
              gestures: <Type, GestureRecognizerFactory>{
                _PinchZoomRecognizer:
                    GestureRecognizerFactoryWithHandlers<_PinchZoomRecognizer>(
                  _PinchZoomRecognizer.new,
                  (instance) {
                    instance
                      ..onPinchStart = _handlePinchStart
                      ..onPinchUpdate = _handlePinchUpdate
                      ..onPinchEnd = _handlePinchEnd;
                  },
                ),
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Synchronized day column headers
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        const SizedBox(
                          width: RoutineWeekGrid._axisWidth +
                              RoutineWeekGrid._axisGap,
                        ),
                        Expanded(
                          child: SingleChildScrollView(
                            controller: _headerScrollController,
                            scrollDirection: Axis.horizontal,
                            physics: const NeverScrollableScrollPhysics(),
                            child: SizedBox(
                              width: zoomedGridWidth,
                              child: Row(
                                children: [
                                  for (var i = 0; i < days.length; i++) ...[
                                    SizedBox(
                                      width: colWidth,
                                      child: _WeekHeaderCell(
                                        shortName:
                                            RoutineClass.dayShortNames[days[i]],
                                        dayNumber: weekStartSat
                                            ?.add(Duration(days: days[i]))
                                            .day,
                                        isToday: todayIndex != null &&
                                            days[i] == todayIndex,
                                        onTap: onSelectDay != null
                                            ? () => onSelectDay(days[i])
                                            : null,
                                      ),
                                    ),
                                    if (i < days.length - 1)
                                      SizedBox(width: colGap),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Pinned time axis + horizontally scrollable positioned blocks
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: RoutineWeekGrid._axisWidth +
                            RoutineWeekGrid._axisGap,
                        height: gridHeight,
                        child: Stack(
                          children: [
                            for (var h = startHour; h <= endHour; h++)
                              Positioned(
                                left: 0,
                                width: RoutineWeekGrid._axisWidth,
                                top: (h - startHour) * hourHeight,
                                child: Text(
                                  RoutineWeekGrid._formatHour(h),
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
                          ],
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          key: const Key('week_grid_horizontal_scroll'),
                          controller: _bodyScrollController,
                          scrollDirection: Axis.horizontal,
                          physics: isZoomed
                              ? const ClampingScrollPhysics()
                              : const NeverScrollableScrollPhysics(),
                          child: SizedBox(
                            width: zoomedGridWidth,
                            height: gridHeight,
                            child: Stack(
                              children: [
                                // Background double-tap layer behind blocks
                                // so block taps never wait for double-tap timeout.
                                Positioned.fill(
                                  child: GestureDetector(
                                    key: const Key(
                                      'week_grid_double_tap_surface',
                                    ),
                                    behavior: HitTestBehavior.translucent,
                                    onDoubleTapDown: (d) =>
                                        _doubleTapLocalPosition =
                                            d.localPosition,
                                    onDoubleTap: _handleDoubleTap,
                                  ),
                                ),
                                for (var colIdx = 0;
                                    colIdx < days.length;
                                    colIdx++) ...[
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
                                          currentMinutes >= slot.startMinutes &&
                                          currentMinutes < slot.endMinutes;
                                      final hasQuiz = matchedByDay[day]
                                              ?.contains(slotIdx) ??
                                          false;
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

                                      final top = ((slot.startMinutes -
                                                  startHour * 60) /
                                              60.0) *
                                          hourHeight;
                                      final durationHeight =
                                          ((slot.endMinutes -
                                                      slot.startMinutes) /
                                                  60.0) *
                                              hourHeight;
                                      final height = math.max(
                                        1.0,
                                        durationHeight - 4.0,
                                      );
                                      final (cleanCode, _) =
                                          ClassTimelineTile.parseCourseCode(
                                        slot.courseCode,
                                      );
                                      final roomShort =
                                          ClassTimelineTile.compactRoomOf(
                                        slot.room,
                                      );
                                      final radius = BorderRadius.circular(12);
                                      final tapHandler = onTapSlot != null
                                          ? () => onTapSlot(slot)
                                          : (onSelectDay != null
                                              ? () => onSelectDay(slot.dayIndex)
                                              : null);
                                      final slotCol = columns[slot]!;

                                      return Positioned(
                                        left: colIdx * (colWidth + colGap) +
                                            slotCol.column *
                                                colWidth /
                                                slotCol.count,
                                        width: colWidth / slotCol.count,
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
                                                  5 * paddingFactor,
                                                  (height < 56 ? 3 : 5) *
                                                      paddingFactor,
                                                  4 * paddingFactor,
                                                  (height < 56 ? 3 : 4) *
                                                      paddingFactor,
                                                ),
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  mainAxisAlignment:
                                                      MainAxisAlignment
                                                          .spaceBetween,
                                                  children: [
                                                    Flexible(
                                                      child: FittedBox(
                                                        fit: BoxFit.scaleDown,
                                                        alignment: Alignment
                                                            .centerLeft,
                                                        child: Text(
                                                          roomShort,
                                                          maxLines: 1,
                                                          style:
                                                              AmraustText.style(
                                                            size: 15 *
                                                                textFactor,
                                                            weight:
                                                                FontWeight.w800,
                                                            width:
                                                                roomFontWidth,
                                                            height: 1.0,
                                                            color: roomFg,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                    Flexible(
                                                      child: FittedBox(
                                                        fit: BoxFit.scaleDown,
                                                        alignment: Alignment
                                                            .centerLeft,
                                                        child: ClassTimeBadge(
                                                          label: slot
                                                              .compactTimeRange,
                                                          size:
                                                              ClassTimeBadgeSize
                                                                  .grid,
                                                          onGreen: isLive,
                                                          scale: textFactor,
                                                        ),
                                                      ),
                                                    ),
                                                    Flexible(
                                                      child: FittedBox(
                                                        fit: BoxFit.scaleDown,
                                                        alignment: Alignment
                                                            .centerLeft,
                                                        child: Text(
                                                          cleanCode,
                                                          maxLines: 1,
                                                          style:
                                                              AmraustText.style(
                                                            size: 11.5 *
                                                                textFactor,
                                                            weight:
                                                                FontWeight.w600,
                                                            width:
                                                                codeFontWidth,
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
                                      final qMinutes =
                                          qLocal.hour * 60 + qLocal.minute;
                                      final timeLabel =
                                          DateFormat('h:mm a').format(qLocal);
                                      final top = math.max(
                                        0.0,
                                        ((qMinutes - startHour * 60) / 60.0) *
                                            hourHeight,
                                      );
                                      final height = math.max(
                                        48.0 * _zoom,
                                        (50 / 60.0) * hourHeight - 4.0,
                                      );
                                      final radius = BorderRadius.circular(12);
                                      final tapHandler = onSelectDay != null
                                          ? () => onSelectDay(day)
                                          : null;
                                      final quizCol = columns[q]!;
                                      return Positioned(
                                        left: colIdx * (colWidth + colGap) +
                                            quizCol.column *
                                                colWidth /
                                                quizCol.count,
                                        width: colWidth / quizCol.count,
                                        top: top,
                                        height: height,
                                        child: Semantics(
                                          button: tapHandler != null,
                                          label:
                                              'Quiz: ${q.subjectName}, $timeLabel',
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
                                                  5 * paddingFactor,
                                                  (height < 56 ? 3 : 5) *
                                                      paddingFactor,
                                                  4 * paddingFactor,
                                                  (height < 56 ? 3 : 4) *
                                                      paddingFactor,
                                                ),
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  mainAxisAlignment:
                                                      MainAxisAlignment
                                                          .spaceBetween,
                                                  children: [
                                                    Flexible(
                                                      child: FittedBox(
                                                        fit: BoxFit.scaleDown,
                                                        alignment: Alignment
                                                            .centerLeft,
                                                        child: Text(
                                                          'QUIZ',
                                                          maxLines: 1,
                                                          style:
                                                              AmraustText.style(
                                                            size: 14 *
                                                                textFactor,
                                                            weight:
                                                                FontWeight.w800,
                                                            width:
                                                                roomFontWidth,
                                                            height: 1.0,
                                                            color:
                                                                AmraustPalette
                                                                    .onHighlight,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                    Flexible(
                                                      child: FittedBox(
                                                        fit: BoxFit.scaleDown,
                                                        alignment: Alignment
                                                            .centerLeft,
                                                        child: Text(
                                                          timeLabel,
                                                          maxLines: 1,
                                                          style:
                                                              AmraustText.style(
                                                            size: 10.5 *
                                                                textFactor,
                                                            weight:
                                                                FontWeight.w600,
                                                            width:
                                                                timeFontWidth,
                                                            height: 1.05,
                                                            color: AmraustPalette
                                                                .onHighlight
                                                                .withValues(
                                                              alpha: 0.85,
                                                            ),
                                                          ).copyWith(
                                                            fontFeatures: const <FontFeature>[
                                                              FontFeature
                                                                  .tabularFigures(),
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                    Flexible(
                                                      child: FittedBox(
                                                        fit: BoxFit.scaleDown,
                                                        alignment: Alignment
                                                            .centerLeft,
                                                        child: Text(
                                                          q.subjectName.trim(),
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style:
                                                              AmraustText.style(
                                                            size: 11.5 *
                                                                textFactor,
                                                            weight:
                                                                FontWeight.w600,
                                                            width:
                                                                codeFontWidth,
                                                            height: 1.05,
                                                            color:
                                                                AmraustPalette
                                                                    .onHighlight,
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
                          ),
                        ),
                      ),
                    ],
                  ),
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

/// Horizontal scroll controller that applies a target offset atomically during
/// `correctForNewDimensions` when layout width changes during zoom, avoiding
/// one-frame horizontal flicker.
class _ZoomScrollController extends ScrollController {
  double? _pendingTargetPixels;

  void setPendingOffset(double offset) {
    _pendingTargetPixels = offset;
    for (final position in positions) {
      if (position is _ZoomScrollPosition) {
        position.pendingTargetPixels = offset;
      }
    }
  }

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) {
    final position = _ZoomScrollPosition(
      physics: physics,
      context: context,
      initialPixels: initialScrollOffset,
      keepScrollOffset: keepScrollOffset,
      oldPosition: oldPosition,
      debugLabel: debugLabel,
    );
    if (_pendingTargetPixels != null) {
      position.pendingTargetPixels = _pendingTargetPixels;
    }
    return position;
  }
}

class _ZoomScrollPosition extends ScrollPositionWithSingleContext {
  _ZoomScrollPosition({
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
  });

  double? pendingTargetPixels;

  @override
  bool correctForNewDimensions(
    ScrollMetrics oldPosition,
    ScrollMetrics newPosition,
  ) {
    final target = pendingTargetPixels;
    if (target != null) {
      pendingTargetPixels = null;
      final clamped = target
          .clamp(newPosition.minScrollExtent, newPosition.maxScrollExtent)
          .toDouble();
      if (clamped != pixels) {
        correctPixels(clamped);
        return false;
      }
      return true;
    }
    return super.correctForNewDimensions(oldPosition, newPosition);
  }
}

class _PinchUpdateDetails {
  const _PinchUpdateDetails({
    required this.scale,
    required this.localFocalPoint,
    required this.focalPointDelta,
  });

  final double scale;
  final Offset localFocalPoint;
  final Offset focalPointDelta;
}

/// Recognizes only 2+ finger pinch/zoom gestures (or trackpad pinch-zoom),
/// never competing with single-finger taps, vertical/horizontal scrolling, or
/// pull-to-refresh.
class _PinchZoomRecognizer extends OneSequenceGestureRecognizer {
  VoidCallback? onPinchStart;
  void Function(_PinchUpdateDetails details)? onPinchUpdate;
  VoidCallback? onPinchEnd;

  final Map<int, Offset> _pointers = <int, Offset>{};
  final Map<int, Matrix4?> _transforms = <int, Matrix4?>{};
  bool _isPinching = false;
  double _initialSpan = 0.0;
  Offset? _lastLocalFocalPoint;
  int? _panZoomPointer;

  @override
  bool isPointerPanZoomAllowed(PointerPanZoomStartEvent event) => true;

  @override
  void addAllowedPointerPanZoom(PointerPanZoomStartEvent event) {
    super.addAllowedPointerPanZoom(event);
    startTrackingPointer(event.pointer, event.transform);
  }

  double _computeSpan() {
    if (_pointers.length < 2) return 0.0;
    var centroid = Offset.zero;
    for (final pos in _pointers.values) {
      centroid += pos;
    }
    centroid /= _pointers.length.toDouble();
    var totalDeviation = 0.0;
    for (final pos in _pointers.values) {
      totalDeviation += (centroid - pos).distance;
    }
    return totalDeviation / _pointers.length;
  }

  Offset _computeLocalFocalPoint() {
    if (_pointers.isEmpty) return Offset.zero;
    var centroid = Offset.zero;
    for (final pos in _pointers.values) {
      centroid += pos;
    }
    centroid /= _pointers.length.toDouble();
    final transform = _transforms.values.first;
    return PointerEvent.transformPosition(transform, centroid);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerDownEvent) {
      _pointers[event.pointer] = event.position;
      _transforms[event.pointer] = event.transform;
      if (_pointers.length >= 2) {
        _initialSpan = _computeSpan();
        _lastLocalFocalPoint = _computeLocalFocalPoint();
        resolve(GestureDisposition.accepted);
        if (!_isPinching) {
          _isPinching = true;
          onPinchStart?.call();
        }
      }
    } else if (event is PointerMoveEvent) {
      if (!_pointers.containsKey(event.pointer)) return;
      _pointers[event.pointer] = event.position;
      _transforms[event.pointer] = event.transform;
      if (_isPinching && _pointers.length >= 2) {
        final currentSpan = _computeSpan();
        final localFocal = _computeLocalFocalPoint();
        final delta = _lastLocalFocalPoint == null
            ? Offset.zero
            : localFocal - _lastLocalFocalPoint!;
        _lastLocalFocalPoint = localFocal;
        if (_initialSpan > 1.0 && currentSpan > 1.0) {
          onPinchUpdate?.call(
            _PinchUpdateDetails(
              scale: currentSpan / _initialSpan,
              localFocalPoint: localFocal,
              focalPointDelta: delta,
            ),
          );
        } else if (_initialSpan <= 1.0 && currentSpan > 1.0) {
          _initialSpan = currentSpan;
        }
      }
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      _pointers.remove(event.pointer);
      _transforms.remove(event.pointer);
      if (!_isPinching) {
        resolvePointer(event.pointer, GestureDisposition.rejected);
      } else if (_pointers.length < 2) {
        _isPinching = false;
        _initialSpan = 0.0;
        _lastLocalFocalPoint = null;
        onPinchEnd?.call();
      }
      stopTrackingIfPointerNoLongerDown(event);
    } else if (event is PointerPanZoomStartEvent) {
      _panZoomPointer = event.pointer;
    } else if (event is PointerPanZoomUpdateEvent) {
      if (_panZoomPointer != event.pointer) return;
      if (_isPinching || (event.scale - 1.0).abs() > 0.02) {
        if (!_isPinching) {
          _isPinching = true;
          resolve(GestureDisposition.accepted);
          onPinchStart?.call();
        }
        onPinchUpdate?.call(
          _PinchUpdateDetails(
            scale: event.scale,
            localFocalPoint: event.localPosition,
            focalPointDelta: event.panDelta,
          ),
        );
      }
    } else if (event is PointerPanZoomEndEvent) {
      if (_panZoomPointer == event.pointer) {
        _panZoomPointer = null;
        if (_isPinching) {
          _isPinching = false;
          onPinchEnd?.call();
        }
      }
      stopTrackingIfPointerNoLongerDown(event);
    }
  }

  @override
  void rejectGesture(int pointer) {
    _pointers.remove(pointer);
    _transforms.remove(pointer);
    if (_panZoomPointer == pointer) {
      _panZoomPointer = null;
    }
    stopTrackingPointer(pointer);
    if (_isPinching && _pointers.length < 2 && _panZoomPointer == null) {
      _isPinching = false;
      _initialSpan = 0.0;
      _lastLocalFocalPoint = null;
      onPinchEnd?.call();
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    if (_isPinching) {
      _isPinching = false;
      onPinchEnd?.call();
    }
    _pointers.clear();
    _transforms.clear();
    _panZoomPointer = null;
    _initialSpan = 0.0;
    _lastLocalFocalPoint = null;
  }

  @override
  String get debugDescription => 'pinch zoom';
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
