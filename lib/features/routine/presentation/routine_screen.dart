import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/remote_config/data_manifest_service.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/components/class_timeline_tile.dart';
import '../../../design/components/state_views.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../exams/domain/exam_models.dart';
import '../../shared/data/cached_iums_repository.dart';
import '../../shared/data/routine_catalog_service.dart';
import '../../shared/domain/models/routine_models.dart';
import '../../shared/domain/models/student_profile.dart';

class RoutineScreen extends ConsumerStatefulWidget {
  const RoutineScreen({super.key});

  @override
  ConsumerState<RoutineScreen> createState() => _RoutineScreenState();
}

class _RoutineScreenState extends ConsumerState<RoutineScreen> {
  late int _selectedDayIndex;
  bool _showWeekView = false;

  @override
  void initState() {
    super.initState();
    _selectedDayIndex = RoutineClass.dayIndexFromDateTime(
      ref.read(routineClockProvider)(),
    );
  }

  Future<void> _onRefresh() async {
    final refresh =
        await ref.read(dataManifestServiceProvider).refresh(force: true);
    ref.read(routineCatalogServiceProvider).clearMemoryCache();
    if (refresh.updatedKeys.contains(DataManifestService.keyRoutine) ||
        !ref.read(iumsApiClientProvider).hasToken) {
      await ref.read(snapshotCacheProvider).clearRoutine();
    }
    requestForceRefreshScopes(
      ref,
      const <String>[
        CachedIumsRepository.scopeProfile,
        CachedIumsRepository.scopeRoutine,
      ],
    );
    ref.invalidate(profileProvider);
    ref.invalidate(routineProvider);
    await ref.read(routineProvider.future);
  }

  String? _profileSubtitle(StudentProfile? profile) {
    if (profile == null) return null;
    final dept = RoutineCatalog.detectDepartmentCode(profile);
    final sec = RoutineCatalog.detectTheorySection(profile);
    final parts = <String>[];
    if (dept != null && dept.isNotEmpty) {
      if (profile.year > 0 && profile.academicSemester > 0) {
        parts.add('$dept ${profile.year}.${profile.academicSemester}');
      } else {
        parts.add(dept);
      }
    } else if (profile.year > 0 && profile.academicSemester > 0) {
      parts.add('${profile.year}.${profile.academicSemester}');
    }
    if (sec != null && sec.isNotEmpty) {
      parts.add('section $sec');
    }
    return parts.isEmpty ? null : parts.join(', ');
  }

  String _dayCountLabel(int total, int labs) {
    final clsWord = total == 1 ? 'class' : 'classes';
    if (labs <= 0) return '$total $clsWord';
    final labWord = labs == 1 ? 'lab' : 'labs';
    return '$total $clsWord, $labs $labWord';
  }

  @override
  Widget build(BuildContext context) {
    final routineAsync = ref.watch(routineProvider);
    final profile = ref.watch(profileProvider).valueOrNull;
    final scheduledQuizzes = ref.watch(homeQuizzesProvider);
    final now = ref.watch(routineClockProvider)();
    final todayIndex = RoutineClass.dayIndexFromDateTime(now);
    final currentMinutes = now.hour * 60 + now.minute;
    final isTablet = context.isTablet;
    final isLargeTablet = context.isLargeTablet;
    final semantic = context.semantic;
    final subtitle = _profileSubtitle(profile);
    final labGroup =
        profile != null ? RoutineCatalog.detectLabGroup(profile) : null;

    final todayDate = DateTime(now.year, now.month, now.day);
    final weekStartSat = todayDate.subtract(Duration(days: todayIndex));

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: routineAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => ErrorStateView(
            title: 'Could not load class routine',
            message: err.toString(),
            onRetry: () => ref.invalidate(routineProvider),
            onOpenPortal: () => context.push('/portal'),
          ),
          data: (allClasses) {
            final dayClasses = allClasses
                .where((c) => c.dayIndex == _selectedDayIndex)
                .toList()
              ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
            final labCount = dayClasses.where((c) => c.isLab).length;
            final spotlight = _selectedDayIndex == todayIndex
                ? findHighlightClass(
                    dayClasses,
                    currentMinutes: currentMinutes,
                  )
                : null;

            final hasFriday = todayIndex == 6 ||
                allClasses.any((c) => c.dayIndex == 6);
            final stripDays = hasFriday
                ? const <int>[0, 1, 2, 3, 4, 5, 6]
                : const <int>[0, 1, 2, 3, 4, 5];

            final header = Padding(
              padding: EdgeInsets.fromLTRB(
                AmraustSpacing.pageSide,
                isLargeTablet ? 18 : 12,
                AmraustSpacing.pageSide,
                14,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Routine',
                          style: AmraustText.tabTitle(
                            isTablet: isLargeTablet,
                            color: semantic.ink,
                          ),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AmraustText.style(
                              size: 15,
                              weight: FontWeight.w400,
                              height: 1.3,
                              color: semantic.inkMuted,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 164),
                    child: SizedBox(
                      width: 156,
                      child: AmraustTwoWaySwitch(
                        firstLabel: 'Day',
                        secondLabel: 'Week',
                        height: 44,
                        selectedIndex: _showWeekView ? 1 : 0,
                        onChanged: (idx) =>
                            setState(() => _showWeekView = idx == 1),
                      ),
                    ),
                  ),
                ],
              ),
            );

            final dayStrip = Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Row(
                children: [
                  for (final dayIdx in stripDays)
                    Expanded(
                      child: _DayStripButton(
                        shortName: RoutineClass.dayShortNames[dayIdx],
                        dayNumber: weekStartSat
                            .add(Duration(days: dayIdx))
                            .day,
                        selected: dayIdx == _selectedDayIndex,
                        isToday: dayIdx == todayIndex,
                        onTap: () =>
                            setState(() => _selectedDayIndex = dayIdx),
                      ),
                    ),
                ],
              ),
            );

            final dayHeading = Padding(
              padding: const EdgeInsets.fromLTRB(
                AmraustSpacing.pageSide,
                18,
                AmraustSpacing.pageSide,
                6,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(
                    child: Text(
                      '${RoutineClass.dayFullNames[_selectedDayIndex]}'
                      '${_selectedDayIndex == todayIndex ? ', today' : ''}',
                      style: AmraustText.sectionTitle(color: semantic.ink),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      _dayCountLabel(dayClasses.length, labCount),
                      textAlign: TextAlign.end,
                      style: AmraustText.style(
                        size: 15,
                        weight: FontWeight.w400,
                        height: 1.3,
                        color: semantic.inkMuted,
                      ),
                    ),
                  ),
                ],
              ),
            );

            final dayListContent = dayClasses.isEmpty
                ? Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: AmraustCard(
                      color: semantic.card,
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'No classes scheduled',
                            style: AmraustText.rowTitle(color: semantic.ink),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Nothing on the timetable for this day.',
                            style: AmraustText.rowSubtitle(
                              color: semantic.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < dayClasses.length; i++) ...[
                        () {
                          final slot = dayClasses[i];
                          final status = _selectedDayIndex != todayIndex
                              ? ClassTimingStatus.upcoming
                              : _statusFor(slot, currentMinutes, spotlight);
                          final isLive = status == ClassTimingStatus.liveNow;
                          return ClassTimelineTile(
                            startTime: slot.startTimeLabel,
                            endTime: slot.endTimeLabel,
                            timeRangeLabel: slot.timeRangeLabel,
                            courseCode: slot.courseCode,
                            courseTitle: slot.courseTitle,
                            room: slot.room,
                            instructor: slot.instructor,
                            classType: slot.classType,
                            colorIndex: slot.colorIndex,
                            status: status,
                            remainingMinutes: isLive
                                ? (slot.endMinutes - currentMinutes)
                                    .clamp(0, 999)
                                : null,
                            labGroupLabel: labGroup,
                          );
                        }(),
                        if (i < dayClasses.length - 1)
                          const SizedBox(height: 4),
                      ],
                    ],
                  );

            final weekGrid = _RoutineWeekGrid(
              allClasses: allClasses,
              quizzes: scheduledQuizzes,
              weekStartSat: weekStartSat,
              todayIndex: todayIndex,
              currentMinutes: currentMinutes,
              onSelectDay: (dayIdx) {
                setState(() {
                  _selectedDayIndex = dayIdx;
                  if (!isLargeTablet) {
                    _showWeekView = false;
                  }
                });
              },
            );

            Widget scrollBody;
            if (isLargeTablet) {
              scrollBody = SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    if (_showWeekView)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AmraustSpacing.pageSide,
                        ),
                        child: weekGrid,
                      )
                    else
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                dayStrip,
                                dayHeading,
                                const SizedBox(height: 4),
                                dayListContent,
                              ],
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            flex: 5,
                            child: Padding(
                              padding: const EdgeInsets.only(right: 16),
                              child: weekGrid,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              );
            } else {
              final singleCol = SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    if (_showWeekView)
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: weekGrid,
                      )
                    else ...[
                      dayStrip,
                      dayHeading,
                      const SizedBox(height: 4),
                      AnimatedSwitcher(
                        duration: AppDurations.fast,
                        child: KeyedSubtree(
                          key: ValueKey<int>(_selectedDayIndex),
                          child: dayListContent,
                        ),
                      ),
                    ],
                  ],
                ),
              );
              scrollBody = isTablet
                  ? Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 640),
                        child: singleCol,
                      ),
                    )
                  : singleCol;
            }

            return RefreshIndicator(
              onRefresh: _onRefresh,
              child: scrollBody,
            );
          },
        ),
      ),
    );
  }

  ClassTimingStatus _statusFor(
    RoutineClass slot,
    int currentMinutes,
    RoutineClass? spotlight,
  ) {
    if (currentMinutes >= slot.endMinutes) return ClassTimingStatus.done;
    if (currentMinutes >= slot.startMinutes &&
        currentMinutes < slot.endMinutes) {
      return ClassTimingStatus.liveNow;
    }
    if (spotlight != null &&
        spotlight.courseCode == slot.courseCode &&
        spotlight.startMinutes == slot.startMinutes) {
      return ClassTimingStatus.upNext;
    }
    return ClassTimingStatus.upcoming;
  }
}

class _DayStripButton extends StatelessWidget {
  const _DayStripButton({
    required this.shortName,
    required this.dayNumber,
    required this.selected,
    required this.isToday,
    required this.onTap,
  });

  final String shortName;
  final int dayNumber;
  final bool selected;
  final bool isToday;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final radius = BorderRadius.circular(18);

    return Semantics(
      button: true,
      selected: selected,
      label: isToday ? '$shortName $dayNumber, today' : '$shortName $dayNumber',
      child: Material(
        color: selected ? semantic.fill : Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 66),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      shortName,
                      maxLines: 1,
                      style: AmraustText.style(
                        size: 14,
                        weight: FontWeight.w500,
                        height: 1.1,
                        color: selected
                            ? semantic.onFillMuted
                            : semantic.inkMuted,
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: isToday
                        ? AmraustHighlighterLabel(
                            label: '$dayNumber',
                            padding: const EdgeInsets.fromLTRB(7, 2, 7, 1),
                            style: AmraustText.style(
                              size: 19,
                              weight: FontWeight.w700,
                              height: 1.2,
                            ),
                          )
                        : Text(
                            '$dayNumber',
                            maxLines: 1,
                            style: AmraustText.style(
                              size: 20,
                              weight: FontWeight.w700,
                              height: 1.3,
                              color: selected ? Colors.white : semantic.ink,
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
  }
}

class _RoutineWeekGrid extends StatelessWidget {
  const _RoutineWeekGrid({
    required this.allClasses,
    required this.quizzes,
    required this.weekStartSat,
    required this.todayIndex,
    required this.currentMinutes,
    required this.onSelectDay,
  });

  final List<RoutineClass> allClasses;
  final List<ScheduledQuiz> quizzes;
  final DateTime weekStartSat;
  final int todayIndex;
  final int currentMinutes;
  final ValueChanged<int> onSelectDay;

  static const double _hourHeight = 64.0;
  static const double _axisWidth = 40.0;
  static const double _axisGap = 6.0;
  static const double _colGap = 4.0;

  String _formatHour(int hour24) {
    final suffix = hour24 >= 12 ? 'PM' : 'AM';
    final h = hour24 == 0
        ? 12
        : hour24 > 12
            ? hour24 - 12
            : hour24;
    return '$h $suffix';
  }

  bool _slotHasQuiz(RoutineClass slot, DateTime dayDate) {
    if (quizzes.isEmpty) return false;
    final (cleanCode, _) = ClassTimelineTile.parseCourseCode(slot.courseCode);
    final normCode = cleanCode.replaceAll(RegExp(r'\s+'), '').toLowerCase();
    final titleWords = slot.courseTitle
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((w) => w.length >= 4)
        .toSet();

    for (final q in quizzes) {
      if (q.dateTime.year != dayDate.year ||
          q.dateTime.month != dayDate.month ||
          q.dateTime.day != dayDate.day) {
        continue;
      }
      final qSubj = q.subjectName.toLowerCase();
      final qNorm = qSubj.replaceAll(RegExp(r'\s+'), '');
      if (normCode.isNotEmpty && qNorm.contains(normCode)) {
        return true;
      }
      if (titleWords.isNotEmpty) {
        final qWords = qSubj.split(RegExp(r'[^a-z0-9]+')).toSet();
        if (titleWords.intersection(qWords).length >= 2) {
          return true;
        }
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final hasSat = allClasses.any((c) => c.dayIndex == 0);
    final hasFri = allClasses.any((c) => c.dayIndex == 6);
    final days = <int>[
      if (hasSat) 0,
      1,
      2,
      3,
      4,
      5,
      if (hasFri) 6,
    ];

    var startHour = 8;
    var endHour = 17;
    for (final c in allClasses) {
      if (!days.contains(c.dayIndex)) continue;
      startHour = math.min(startHour, c.startMinutes ~/ 60);
      endHour = math.max(endHour, (c.endMinutes + 59) ~/ 60);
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
                        .add(Duration(days: days[i]))
                        .day,
                    isToday: days[i] == todayIndex,
                    onTap: () => onSelectDay(days[i]),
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
                    for (final slot in allClasses.where(
                      (c) => c.dayIndex == days[colIdx],
                    ))
                      () {
                        final dayDate = weekStartSat
                            .add(Duration(days: days[colIdx]));
                        final isLive = days[colIdx] == todayIndex &&
                            currentMinutes >= slot.startMinutes &&
                            currentMinutes < slot.endMinutes;
                        final hasQuiz = _slotHasQuiz(slot, dayDate);
                        final Color bg;
                        final Color fg;
                        if (isLive) {
                          bg = semantic.fill;
                          fg = Colors.white;
                        } else if (hasQuiz) {
                          bg = semantic.highlight;
                          fg = AmraustPalette.onHighlight;
                        } else if (slot.isLab) {
                          bg = semantic.lab;
                          fg = semantic.ink;
                        } else {
                          bg = semantic.tint;
                          fg = semantic.ink;
                        }

                        final top = ((slot.startMinutes - startHour * 60) /
                                60.0) *
                            _hourHeight;
                        final durationHeight =
                            ((slot.endMinutes - slot.startMinutes) / 60.0) *
                                _hourHeight;
                        final height = math.max(36.0, durationHeight - 4.0);
                        final (cleanCode, _) =
                            ClassTimelineTile.parseCourseCode(slot.courseCode);
                        final roomShort =
                            ClassTimelineTile.compactRoomOf(slot.room);

                        return Positioned(
                          left: _axisWidth +
                              _axisGap +
                              colIdx * (colWidth + _colGap),
                          width: colWidth,
                          top: top,
                          height: height,
                          child: Semantics(
                            button: true,
                            label:
                                '${slot.courseTitle}, room $roomShort',
                            child: Material(
                              color: bg,
                              borderRadius: BorderRadius.circular(12),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () => onSelectDay(slot.dayIndex),
                                borderRadius: BorderRadius.circular(12),
                                child: Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    6,
                                    height < 48 ? 3 : 5,
                                    4,
                                    height < 48 ? 3 : 4,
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
                                              size: 17,
                                              weight: FontWeight.w800,
                                              width: 82,
                                              height: 1.0,
                                              color: fg,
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
                                              size: 13,
                                              weight: FontWeight.w500,
                                              width: 75,
                                              height: 1.1,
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
              _LegendSwatch(color: semantic.fill, label: 'Now'),
              _LegendSwatch(color: semantic.tint, label: 'Theory'),
              _LegendSwatch(color: semantic.lab, label: 'Lab'),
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
    required this.onTap,
  });

  final String shortName;
  final int dayNumber;
  final bool isToday;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return Semantics(
      button: true,
      label: isToday ? '$shortName $dayNumber, today' : '$shortName $dayNumber',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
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
                    size: 14,
                    weight: FontWeight.w500,
                    height: 1.2,
                    color: semantic.inkMuted,
                  ),
                ),
              ),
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
          ),
        ),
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
