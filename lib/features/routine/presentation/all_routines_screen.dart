import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/components/class_timeline_tile.dart';
import '../../../design/components/state_views.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../shared/data/routine_catalog_service.dart';
import '../../shared/domain/models/routine_models.dart';

/// Filterable explorer for all AUST department routines (Department ->
/// Semester -> Section -> Day).
class AllRoutinesScreen extends ConsumerStatefulWidget {
  const AllRoutinesScreen({super.key});

  @override
  ConsumerState<AllRoutinesScreen> createState() => _AllRoutinesScreenState();
}

class _AllRoutinesScreenState extends ConsumerState<AllRoutinesScreen> {
  String? _selectedDeptCode;
  String? _selectedSemId;
  String? _selectedSection;
  late int _selectedDayIndex;
  bool _initializedFromProfile = false;

  @override
  void initState() {
    super.initState();
    final today = RoutineClass.dayIndexFromDateTime(
      ref.read(routineClockProvider)(),
    );
    // Default to Sunday if today is Saturday (0) or Friday (6) so the user
    // immediately sees classes when browsing schedules on weekends.
    _selectedDayIndex = (today == 0 || today == 6) ? 1 : today;
  }

  void _syncSelections(RoutineCatalog catalog) {
    if (catalog.departments.isEmpty) return;

    if (!_initializedFromProfile) {
      _initializedFromProfile = true;
      final profile = ref.read(profileProvider).valueOrNull;
      if (profile != null) {
        final detectedDept = RoutineCatalog.detectDepartmentCode(profile);
        if (detectedDept != null &&
            catalog.findDepartment(detectedDept) != null) {
          _selectedDeptCode = detectedDept;
          final dept = catalog.findDepartment(detectedDept)!;
          final sem = dept.findSemester(profile.year, profile.academicSemester);
          if (sem != null) {
            _selectedSemId = sem.id;
            final sec = RoutineCatalog.detectTheorySection(profile);
            if (sec != null && sem.sections.containsKey(sec)) {
              _selectedSection = sec;
            }
          }
        }
      }
    }

    final dept = (_selectedDeptCode != null
            ? catalog.findDepartment(_selectedDeptCode!)
            : null) ??
        catalog.departments.first;
    _selectedDeptCode = dept.code;

    final sem = dept.semesters.firstWhere(
      (s) => s.id == _selectedSemId,
      orElse: () => dept.semesters.first,
    );
    _selectedSemId = sem.id;

    final sections = sem.sectionNames;
    if (sections.isEmpty) {
      _selectedSection = null;
    } else if (_selectedSection == null ||
        !sections.contains(_selectedSection)) {
      _selectedSection = sections.first;
    }
  }

  Future<void> _pickSemester(
    BuildContext context,
    DepartmentRoutine dept,
    SemesterSchedule currentSem,
  ) async {
    final chosen = await showAmraustSheetOrDialog<SemesterSchedule>(
      context: context,
      title: 'Semester',
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final s in dept.semesters)
            AmraustRow(
              title: '${s.shortLabel} (${s.year}Y ${s.semester}S)',
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
              borderRadius: BorderRadius.circular(AmraustRadii.tile),
              trailing: s.id == currentSem.id
                  ? AmraustIcon(
                      'check',
                      size: 20,
                      color: ctx.semantic.action,
                    )
                  : null,
              onTap: () => Navigator.of(ctx).pop(s),
            ),
        ],
      ),
    );
    if (chosen == null || !mounted) return;
    setState(() {
      _selectedSemId = chosen.id;
      _selectedSection = chosen.sectionNames.firstOrNull;
    });
  }

  Future<void> _pickSection(
    BuildContext context,
    List<String> sections,
    String activeSection,
  ) async {
    if (sections.isEmpty) return;
    final chosen = await showAmraustSheetOrDialog<String>(
      context: context,
      title: 'Section',
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final sec in sections)
            AmraustRow(
              title: 'Section $sec',
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
              borderRadius: BorderRadius.circular(AmraustRadii.tile),
              trailing: sec == activeSection
                  ? AmraustIcon(
                      'check',
                      size: 20,
                      color: ctx.semantic.action,
                    )
                  : null,
              onTap: () => Navigator.of(ctx).pop(sec),
            ),
        ],
      ),
    );
    if (chosen == null || !mounted) return;
    setState(() => _selectedSection = chosen);
  }

  String _dayCountLabel(int total, int labs) {
    final clsWord = total == 1 ? 'class' : 'classes';
    if (labs <= 0) return '$total $clsWord';
    final labWord = labs == 1 ? 'lab' : 'labs';
    return '$total $clsWord, $labs $labWord';
  }

  @override
  Widget build(BuildContext context) {
    final catalogAsync = ref.watch(routineCatalogProvider);
    final semantic = context.semantic;
    final isTablet = context.isTablet;
    final isLargeTablet = context.isLargeTablet;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: catalogAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => ErrorStateView(
            title: 'Could not load routine catalog',
            message: err.toString(),
            onRetry: () => ref.invalidate(routineCatalogProvider),
          ),
          data: (catalog) {
            if (catalog.departments.isEmpty) {
              return const EmptyStateView(
                icon: Icons.calendar_month_outlined,
                title: 'No routines available',
                message: 'The department routine database is currently empty.',
              );
            }

            _syncSelections(catalog);

            final dept = catalog.findDepartment(_selectedDeptCode!)!;
            final sem =
                dept.semesters.firstWhere((s) => s.id == _selectedSemId);
            final sections = sem.sectionNames;
            final activeSection = _selectedSection ?? '';
            final allSlots = activeSection.isEmpty
                ? const <RoutineClass>[]
                : sem.slotsForSection(activeSection);

            final daySlots = allSlots
                .where((c) => c.dayIndex == _selectedDayIndex)
                .toList(growable: false);
            final labCount = daySlots.where((c) => c.isLab).length;

            final header = Padding(
              padding: EdgeInsets.fromLTRB(
                10,
                isLargeTablet ? 14 : 8,
                AmraustSpacing.pageSide,
                10,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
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
                            child: AmraustIcon(
                              'back',
                              size: 24,
                              color: semantic.ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'All routines',
                          style: AmraustText.pageTitle(
                            isTablet: isLargeTablet,
                            color: semantic.ink,
                          ),
                        ),
                        if (dept.term.trim().isNotEmpty)
                          Text(
                            dept.term,
                            style: AmraustText.style(
                              size: 14,
                              weight: FontWeight.w400,
                              height: 1.3,
                              color: semantic.inkMuted,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            );

            final controls = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AmraustSpacing.pageSide,
                  ),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final d in catalog.departments)
                        AmraustChip(
                          label: d.code,
                          selected: d.code == dept.code,
                          onTap: () {
                            setState(() {
                              _selectedDeptCode = d.code;
                              final nextSem = d.semesters.first;
                              _selectedSemId = nextSem.id;
                              _selectedSection =
                                  nextSem.sectionNames.firstOrNull;
                            });
                          },
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AmraustSpacing.pageSide,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _PickerButton(
                          label: 'Semester',
                          value: sem.shortLabel,
                          onTap: () => _pickSemester(context, dept, sem),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _PickerButton(
                          label: 'Section',
                          value: activeSection.isEmpty ? '—' : activeSection,
                          onTap: () =>
                              _pickSection(context, sections, activeSection),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      for (var index = 0; index < 6; index++)
                        Expanded(
                          child: _AllRoutinesDayButton(
                            dayShort: RoutineClass.dayShortNames[index],
                            count: allSlots
                                .where((c) => c.dayIndex == index)
                                .length,
                            selected: index == _selectedDayIndex,
                            onTap: () =>
                                setState(() => _selectedDayIndex = index),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );

            final scheduleList = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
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
                          RoutineClass.dayFullNames[_selectedDayIndex],
                          style: AmraustText.sectionTitle(color: semantic.ink),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          _dayCountLabel(daySlots.length, labCount),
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
                ),
                if (daySlots.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: AmraustCard(
                      color: semantic.card,
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'No classes on this day',
                            style: AmraustText.rowTitle(color: semantic.ink),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Select another day or section to view scheduled classes.',
                            style: AmraustText.rowSubtitle(
                              color: semantic.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else ...[
                  for (var i = 0; i < daySlots.length; i++) ...[
                    ClassTimelineTile(
                      startTime: daySlots[i].startTimeLabel,
                      endTime: daySlots[i].endTimeLabel,
                      timeRangeLabel: daySlots[i].timeRangeLabel,
                      courseCode: daySlots[i].courseCode,
                      courseTitle: daySlots[i].courseTitle,
                      room: daySlots[i].room,
                      instructor: daySlots[i].instructor,
                      classType: daySlots[i].classType,
                      colorIndex: daySlots[i].colorIndex,
                      status: ClassTimingStatus.upcoming,
                    ),
                    if (i < daySlots.length - 1) const SizedBox(height: 4),
                  ],
                ],
              ],
            );

            if (isLargeTablet) {
              return SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 4, child: controls),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 6,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 12),
                            child: scheduleList,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }

            final singleCol = SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  const SizedBox(height: 4),
                  controls,
                  scheduleList,
                ],
              ),
            );

            if (!isTablet) return singleCol;
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: singleCol,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _PickerButton extends StatelessWidget {
  const _PickerButton({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final radius = BorderRadius.circular(AmraustRadii.field);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Text(
            label,
            style: AmraustText.style(
              size: 15,
              weight: FontWeight.w600,
              height: 1.3,
              color: semantic.ink,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Material(
          color: semantic.tint,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AmraustSizes.fieldHeight,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 14, 0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AmraustText.style(
                          size: 17,
                          weight: FontWeight.w600,
                          height: 1.0,
                          color: semantic.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    AmraustIcon(
                      'chevron-down',
                      size: 18,
                      color: semantic.action,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _AllRoutinesDayButton extends StatelessWidget {
  const _AllRoutinesDayButton({
    required this.dayShort,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String dayShort;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final radius = BorderRadius.circular(16);
    final fg = selected
        ? Colors.white
        : (count == 0 ? semantic.inkMuted : semantic.ink);

    return Semantics(
      button: true,
      selected: selected,
      label: count == 0 ? '$dayShort, no classes' : '$dayShort, $count classes',
      child: Material(
        color: selected ? semantic.fill : Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 58),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      dayShort,
                      maxLines: 1,
                      style: AmraustText.style(
                        size: 16,
                        weight: FontWeight.w700,
                        height: 1.25,
                        color: fg,
                      ),
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      count == 0 ? 'none' : '$count',
                      maxLines: 1,
                      style: AmraustText.style(
                        size: 13.5,
                        weight: FontWeight.w500,
                        height: 1.2,
                        color: fg,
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
