import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../core/remote_config/data_manifest_service.dart';
import '../../shared/data/cached_iums_repository.dart';
import '../../../design/components/app_card.dart';
import '../../../design/components/class_timeline_tile.dart';
import '../../../design/components/state_views.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../shared/domain/models/routine_models.dart';

class RoutineScreen extends ConsumerStatefulWidget {
  const RoutineScreen({super.key});

  @override
  ConsumerState<RoutineScreen> createState() => _RoutineScreenState();
}

class _RoutineScreenState extends ConsumerState<RoutineScreen> {
  late int _selectedDayIndex;

  @override
  void initState() {
    super.initState();
    _selectedDayIndex = RoutineClass.dayIndexFromDateTime(
      ref.read(routineClockProvider)(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final routineAsync = ref.watch(routineProvider);
    final now = ref.watch(routineClockProvider)();
    final todayIndex = RoutineClass.dayIndexFromDateTime(now);
    final currentMinutes = now.hour * 60 + now.minute;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Class Routine'),
      ),
      body: routineAsync.when(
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
          final labCount = dayClasses
              .where((c) => c.classType.toLowerCase() == 'lab')
              .length;
          final spotlight = _selectedDayIndex == todayIndex
              ? findHighlightClass(dayClasses, currentMinutes: currentMinutes)
              : null;

          return AdaptiveContent(
            maxWidth: 1040,
            child: Column(
              children: [
                // Day selector chips (Sat -> Fri)
                SizedBox(
                  height: 58,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.xs,
                    ),
                    itemCount: RoutineClass.dayShortNames.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(width: AppSpacing.xs),
                    itemBuilder: (context, index) {
                      final selected = index == _selectedDayIndex;
                      final isToday = index == todayIndex;
                      final dayClassCount =
                          allClasses.where((c) => c.dayIndex == index).length;
                      return ChoiceChip(
                        selected: selected,
                        onSelected: (_) =>
                            setState(() => _selectedDayIndex = index),
                        label: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(RoutineClass.dayShortNames[index]),
                            if (isToday) ...[
                              const SizedBox(width: 5),
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: selected
                                      ? context.colors.primary
                                      : context.colors.tertiary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ] else if (dayClassCount > 0) ...[
                              const SizedBox(width: 4),
                              Text(
                                '($dayClassCount)',
                                style: context.textTheme.labelSmall,
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ),

                // Day summary card
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                  child: AppCard(
                    color: context.semantic.subtleSurface,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.calendar_today_rounded,
                          size: 18,
                          color: context.colors.primary,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          flex: 3,
                          child: Text(
                            '${RoutineClass.dayFullNames[_selectedDayIndex]}'
                            '${_selectedDayIndex == todayIndex ? ' (Today)' : ''}',
                            style: context.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Flexible(
                          flex: 2,
                          child: Text(
                            '${dayClasses.length} classes'
                            '${labCount > 0 ? ' · $labCount lab' : ''}',
                            textAlign: TextAlign.end,
                            style: context.textTheme.bodySmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),

                // Class list (1-col on phone, 2-col grid on tablet)
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () async {
                      final refresh = await ref
                          .read(dataManifestServiceProvider)
                          .refresh(force: true);
                      ref.read(routineCatalogServiceProvider).clearMemoryCache();
                      if (refresh.updatedKeys
                              .contains(DataManifestService.keyRoutine) ||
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
                    },
                    child: dayClasses.isEmpty
                        ? ListView(
                            children: const [
                              SizedBox(height: 48),
                              EmptyStateView(
                                icon: Icons.weekend_outlined,
                                title: 'No classes scheduled',
                                message:
                                    'Nothing on the timetable for this day. Take time to catch up on labs or rest.',
                              ),
                            ],
                          )
                        : AnimatedSwitcher(
                            duration: AppDurations.fast,
                            child: SingleChildScrollView(
                              key: ValueKey<int>(_selectedDayIndex),
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(
                                AppSpacing.md,
                                AppSpacing.xxs,
                                AppSpacing.md,
                                AppSpacing.xxl,
                              ),
                              child: AdaptiveTwoColumnList(
                                spacing: AppSpacing.sm,
                                children: [
                                  for (final slot in dayClasses)
                                    ClassTimelineTile(
                                      startTime: slot.startTimeLabel,
                                      endTime: slot.endTimeLabel,
                                      courseCode: slot.courseCode,
                                      courseTitle: slot.courseTitle,
                                      room: slot.room,
                                      instructor: slot.instructor,
                                      classType: slot.classType,
                                      colorIndex: slot.colorIndex,
                                      status: _selectedDayIndex != todayIndex
                                          ? ClassTimingStatus.upcoming
                                          : _statusFor(
                                              slot,
                                              currentMinutes,
                                              spotlight,
                                            ),
                                    ),
                                ],
                              ),
                            ),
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
