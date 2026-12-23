import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../design/components/app_card.dart';
import '../../../design/components/class_timeline_tile.dart';
import '../../../design/components/state_views.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../shared/data/routine_catalog_service.dart';
import '../../shared/domain/models/routine_models.dart';

/// Filterable explorer for all 6 AUST department routines (Department ->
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
    final today = RoutineClass.dayIndexFromDateTime(DateTime.now());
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
    } else if (_selectedSection == null || !sections.contains(_selectedSection)) {
      _selectedSection = sections.first;
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalogAsync = ref.watch(routineCatalogProvider);
    final semantic = context.semantic;

    return Scaffold(
      appBar: AppBar(
        title: const Text('All Department Routines'),
      ),
      body: catalogAsync.when(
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
          final sem = dept.semesters.firstWhere((s) => s.id == _selectedSemId);
          final sections = sem.sectionNames;
          final activeSection = _selectedSection ?? '';
          final allSlots = activeSection.isEmpty
              ? const <RoutineClass>[]
              : sem.slotsForSection(activeSection);

          final daySlots = allSlots
              .where((c) => c.dayIndex == _selectedDayIndex)
              .toList(growable: false);
          final labCount = daySlots
              .where((c) => c.classType.toLowerCase() == 'lab')
              .length;

          return AdaptiveContent(
            maxWidth: 1040,
            child: Column(
              children: [
              // Filter card: Department, Semester, Section
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.xs,
                  AppSpacing.md,
                  AppSpacing.xs,
                ),
                child: AppCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Department header + term pill
                      Row(
                        children: [
                          Text(
                            'Department',
                            style: context.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: semantic.successContainer,
                              borderRadius: BorderRadius.circular(
                                AppRadius.pill,
                              ),
                            ),
                            child: Text(
                              dept.term,
                              style: context.textTheme.labelSmall?.copyWith(
                                color: semantic.success,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final d in catalog.departments) ...[
                              ChoiceChip(
                                label: Text(d.code),
                                selected: d.code == dept.code,
                                onSelected: (_) {
                                  setState(() {
                                    _selectedDeptCode = d.code;
                                    final nextSem = d.semesters.first;
                                    _selectedSemId = nextSem.id;
                                    _selectedSection =
                                        nextSem.sectionNames.firstOrNull;
                                  });
                                },
                              ),
                              const SizedBox(width: AppSpacing.xs),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),

                      // Semester & Section selectors
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: DropdownButtonFormField<String>(
                              key: ValueKey<String>('sem_${dept.code}_${sem.id}'),
                              initialValue: sem.id,
                              isExpanded: true,
                              isDense: true,
                              decoration: const InputDecoration(
                                labelText: 'Semester',
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                              ),
                              items: dept.semesters
                                  .map(
                                    (s) => DropdownMenuItem<String>(
                                      value: s.id,
                                      child: Text(
                                        '${s.shortLabel} (${s.year}Y ${s.semester}S)',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(growable: false),
                              onChanged: (val) {
                                if (val == null) return;
                                final nextSem = dept.semesters
                                    .firstWhere((s) => s.id == val);
                                setState(() {
                                  _selectedSemId = nextSem.id;
                                  _selectedSection =
                                      nextSem.sectionNames.firstOrNull;
                                });
                              },
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            flex: 2,
                            child: DropdownButtonFormField<String>(
                              key: ValueKey<String>(
                                'sec_${dept.code}_${sem.id}_$activeSection',
                              ),
                              initialValue: activeSection.isEmpty
                                  ? null
                                  : activeSection,
                              isExpanded: true,
                              isDense: true,
                              decoration: const InputDecoration(
                                labelText: 'Section',
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                              ),
                              items: sections
                                  .map(
                                    (sec) => DropdownMenuItem<String>(
                                      value: sec,
                                      child: Text(
                                        'Sec $sec',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(growable: false),
                              onChanged: (val) {
                                if (val == null) return;
                                setState(() => _selectedSection = val);
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              // Day selector chips (Sat -> Thu)
              SizedBox(
                height: 54,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                  itemCount: 6, // Sat .. Thu
                  separatorBuilder: (_, _) =>
                      const SizedBox(width: AppSpacing.xs),
                  itemBuilder: (context, index) {
                    final selected = index == _selectedDayIndex;
                    final count =
                        allSlots.where((c) => c.dayIndex == index).length;
                    return ChoiceChip(
                      selected: selected,
                      onSelected: (_) =>
                          setState(() => _selectedDayIndex = index),
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(RoutineClass.dayShortNames[index]),
                          if (count > 0) ...[
                            const SizedBox(width: 4),
                            Text(
                              '($count)',
                              style: context.textTheme.labelSmall,
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ),

              // Summary banner
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: AppCard(
                  color: semantic.subtleSurface,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.event_note_rounded,
                        size: 18,
                        color: context.colors.primary,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          '${dept.code} ${sem.shortLabel} · Sec $activeSection · ${RoutineClass.dayFullNames[_selectedDayIndex]}',
                          style: context.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '${daySlots.length} classes'
                        '${labCount > 0 ? ' · $labCount lab' : ''}',
                        style: context.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),

              // Class schedule list (2-column grid on tablet)
              Expanded(
                child: daySlots.isEmpty
                    ? const EmptyStateView(
                        icon: Icons.weekend_outlined,
                        title: 'No classes on this day',
                        message:
                            'Select another day or section to view scheduled classes.',
                      )
                    : SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.md,
                          AppSpacing.xxs,
                          AppSpacing.md,
                          AppSpacing.xxl,
                        ),
                        child: AdaptiveTwoColumnList(
                          spacing: AppSpacing.sm,
                          children: [
                            for (final slot in daySlots)
                              ClassTimelineTile(
                                startTime: slot.startTimeLabel,
                                endTime: slot.endTimeLabel,
                                courseCode: slot.courseCode,
                                courseTitle: slot.courseTitle,
                                room: slot.room,
                                instructor: slot.instructor,
                                classType: slot.classType,
                                colorIndex: slot.colorIndex,
                                status: ClassTimingStatus.upcoming,
                              ),
                          ],
                        ),
                      ),
              ),
            ],
            ),
          );
        },
      ),
    );
  }
}
