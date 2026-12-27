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
import '../../shared/data/cached_iums_repository.dart';
import '../../shared/data/routine_catalog_service.dart';
import '../../shared/domain/models/routine_models.dart';
import '../../shared/domain/models/student_profile.dart';
import 'routine_week_grid.dart';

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
    final routineAsync = ref.watch(selectedRoutineProvider);
    final raw =
        ref.watch(routineProvider).valueOrNull ?? const <RoutineClass>[];
    final selection = ref.watch(routineFiltersProvider);
    final labs =
        raw.map((s) => s.subgroup).where((g) => g.isNotEmpty).toSet().toList()
          ..sort();
    final tracks =
        raw.map((s) => s.track).where((g) => g.isNotEmpty).toSet().toList()
          ..sort();
    final filters = Wrap(
      spacing: 8,
      children: [
        if (labs.isNotEmpty)
          PopupMenuButton<String>(
            tooltip: 'Lab subgroup',
            onSelected: (lab) => ref
                .read(routineFiltersProvider.notifier)
                .select(
                  RoutineSelection(
                    lab: lab == 'auto' ? null : lab,
                    tracks: selection.tracks,
                  ),
                ),
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'auto', child: Text('Use profile')),
              const PopupMenuItem(value: '', child: Text('All labs')),
              for (final lab in labs)
                PopupMenuItem(value: lab, child: Text(lab)),
            ],
            child: Chip(
              label: Text(
                'Lab · ${selection.lab == null
                    ? "Auto"
                    : selection.lab!.isEmpty
                    ? "All"
                    : selection.lab}',
              ),
            ),
          ),
        for (final track in tracks)
          FilterChip(
            label: Text(track),
            selected: selection.tracks.contains(track),
            onSelected: (enabled) {
              final next = {...selection.tracks};
              if (enabled) {
                next.add(track);
              } else {
                next.remove(track);
              }
              ref
                  .read(routineFiltersProvider.notifier)
                  .select(RoutineSelection(lab: selection.lab, tracks: next));
            },
          ),
      ],
    );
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
        selection.lab ??
        (profile != null ? RoutineCatalog.detectLabGroup(profile) : null);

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

            final weekGrid = RoutineWeekGrid(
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
                    if (labs.isNotEmpty || tracks.isNotEmpty) filters,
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
                    if (labs.isNotEmpty || tracks.isNotEmpty) filters,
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
