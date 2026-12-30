import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../app/schedule_sync.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/components/class_timeline_tile.dart';
import '../../../design/components/state_views.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../shared/data/routine_catalog_service.dart';
import '../../shared/domain/models/routine_models.dart';
import 'routine_week_grid.dart';

/// Filterable weekly explorer for all AUST department routines
/// (Department -> Semester -> Section -> Full Week Grid).
class AllRoutinesScreen extends ConsumerStatefulWidget {
  const AllRoutinesScreen({super.key});

  @override
  ConsumerState<AllRoutinesScreen> createState() => _AllRoutinesScreenState();
}

class _AllRoutinesScreenState extends ConsumerState<AllRoutinesScreen> {
  String? _selectedDeptCode;
  String? _selectedSemId;
  String? _selectedSection;
  bool _initializedFromProfile = false;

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

  Future<void> _showSlotDetailSheet(BuildContext context, RoutineClass slot) {
    final (cleanCode, groupTag) =
        ClassTimelineTile.parseCourseCode(slot.courseCode);
    final roomShort = ClassTimelineTile.compactRoomOf(slot.room);
    final dayName = RoutineClass.dayFullNames[slot.dayIndex];
    final typeLabel = slot.isLab
        ? (groupTag != null ? 'Lab, group $groupTag' : 'Lab')
        : slot.classType;

    return showAmraustSheetOrDialog<void>(
      context: context,
      title: slot.courseTitle.trim().isNotEmpty ? slot.courseTitle : cleanCode,
      builder: (ctx) {
        final semantic = ctx.semantic;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                AmraustLeadTile(
                  primaryText: roomShort,
                  backgroundColor: slot.isLab ? semantic.labTile : null,
                  foregroundColor: slot.isLab ? semantic.labAccent : null,
                ),
                const SizedBox(width: AmraustSpacing.rowGap),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$dayName · ${slot.timeRangeLabel}',
                        style: AmraustText.style(
                          size: 16,
                          weight: FontWeight.w700,
                          height: 1.25,
                          color: semantic.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          if (cleanCode.isNotEmpty) cleanCode,
                          typeLabel,
                        ].join(' · '),
                        style: AmraustText.style(
                          size: 14.5,
                          weight: FontWeight.w600,
                          height: 1.25,
                          color: slot.isLab
                              ? semantic.labAccent
                              : semantic.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (slot.instructor.trim().isNotEmpty) ...[
              const SizedBox(height: 16),
              AmraustRow(
                padding: const EdgeInsets.symmetric(vertical: 4),
                leading: const AmraustIconTile(iconName: 'user'),
                title: slot.instructor.trim(),
                subtitle: 'Instructor',
              ),
            ],
            const SizedBox(height: 14),
            AmraustButton(
              label: 'Done',
              variant: AmraustButtonVariant.secondary,
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ],
        );
      },
    );
  }

  String _weekCountLabel(int total, int labs) {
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
              return ErrorStateView(
                title: 'Download routines',
                message: 'Connect once to save all departments for offline use.',
                onRetry: () => syncSchedules(context, ref),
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
            final labCount = allSlots.where((c) => c.isLab).length;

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
                const SizedBox(height: 16),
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
              ],
            );

            final headingText = activeSection.isNotEmpty
                ? '${dept.code} ${sem.shortLabel} · Section $activeSection'
                : '${dept.code} ${sem.shortLabel}';

            final weeklySection = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AmraustSpacing.pageSide,
                    18,
                    AmraustSpacing.pageSide,
                    10,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Expanded(
                        child: Text(
                          headingText,
                          style: AmraustText.sectionTitle(color: semantic.ink),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          _weekCountLabel(allSlots.length, labCount),
                          textAlign: TextAlign.end,
                          style: AmraustText.style(
                            size: 14.5,
                            weight: FontWeight.w400,
                            height: 1.3,
                            color: semantic.inkMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (allSlots.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AmraustSpacing.pageSide,
                    ),
                    child: AmraustCard(
                      color: semantic.card,
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'No classes scheduled for this section',
                            style: AmraustText.rowTitle(color: semantic.ink),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Select another department, semester, or section to view the weekly routine.',
                            style: AmraustText.rowSubtitle(
                              color: semantic.inkMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: RoutineWeekGrid(
                      allClasses: allSlots,
                      weekStartSat: null,
                      showNowLegend: false,
                      showQuizLegend: false,
                      onTapSlot: (slot) => _showSlotDetailSheet(context, slot),
                    ),
                  ),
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
                          flex: 7,
                          child: weeklySection,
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
                  weeklySection,
                ],
              ),
            );

            if (!isTablet) return singleCol;
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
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
