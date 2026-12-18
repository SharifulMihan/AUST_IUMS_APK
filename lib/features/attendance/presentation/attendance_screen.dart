import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../design/components/app_card.dart';
import '../../../design/components/attendance_ring.dart';
import '../../../design/components/section_header.dart';
import '../../../design/components/state_views.dart';
import '../../../design/components/status_banner.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_theme.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../shared/domain/models/attendance_models.dart';

class AttendanceScreen extends ConsumerWidget {
  const AttendanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attendanceAsync = ref.watch(attendanceProvider);
    final semantic = context.semantic;

    return Scaffold(
      appBar: AppBar(title: const Text('Attendance Tracker')),
      body: attendanceAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => ErrorStateView(
          title: 'Could not load attendance',
          message: err.toString(),
          onRetry: () => ref.invalidate(attendanceProvider),
          onOpenPortal: () => context.push('/portal'),
        ),
        data: (courses) {
          if (courses.isEmpty) {
            return EmptyStateView(
              icon: Icons.fact_check_outlined,
              title: 'No attendance records yet',
              message:
                  'AUST IUMS does not publish live student attendance percentages here yet. You can check the official portal anytime.',
              actionLabel: 'Open IUMS Portal',
              onAction: () => context.push('/portal'),
            );
          }

          final sorted = List<CourseAttendance>.from(courses)
            ..sort((a, b) => a.percentage.compareTo(b.percentage));

          final belowThreshold = sorted.where((c) => !c.isEligible).length;
          final totalAttended = sorted.fold<int>(0, (s, c) => s + c.attended);
          final totalClasses = sorted.fold<int>(0, (s, c) => s + c.total);
          final overallPct = totalClasses <= 0
              ? 100.0
              : (totalAttended / totalClasses) * 100.0;

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(attendanceProvider);
              await ref.read(attendanceProvider.future);
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                AppSpacing.xxl,
              ),
              children: [
                AppCard(
                  child: Row(
                    children: [
                      AttendanceRing(percentage: overallPct, size: 78),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Overall Semester Attendance',
                              style: context.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '$totalAttended of $totalClasses classes attended',
                              style: AppTheme.tabularNumbersStyle(
                                context.textTheme.bodyMedium!,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Minimum 75% required for final exams',
                              style: context.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                if (belowThreshold > 0) ...[
                  StatusBanner(
                    tone: BannerTone.warning,
                    title:
                        '$belowThreshold course${belowThreshold > 1 ? 's' : ''} below 75% eligibility',
                    subtitle:
                        'Sorted lowest-first so you know which classes to prioritize.',
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],

                SectionHeader(
                  title: 'Courses',
                  countLabel: '${sorted.length}',
                ),
                const SizedBox(height: AppSpacing.xs),

                LayoutBuilder(
                  builder: (context, constraints) {
                    final crossAxisCount = constraints.maxWidth >= 560 ? 3 : 2;
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: sorted.length,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: crossAxisCount,
                        crossAxisSpacing: AppSpacing.sm,
                        mainAxisSpacing: AppSpacing.sm,
                        childAspectRatio: 0.78,
                      ),
                      itemBuilder: (context, index) {
                        final item = sorted[index];
                        final needed = item.classesNeededFor75Percent;
                        return AppCard(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      item.courseCode,
                                      style: context.textTheme.labelMedium
                                          ?.copyWith(
                                        color: context.colors.primary,
                                        fontWeight: FontWeight.w800,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  Icon(
                                    item.isEligible
                                        ? Icons.check_circle_outline_rounded
                                        : Icons.warning_amber_rounded,
                                    size: 16,
                                    color: item.isEligible
                                        ? semantic.success
                                        : item.percentage >= 60
                                            ? semantic.warning
                                            : semantic.danger,
                                  ),
                                ],
                              ),
                              AttendanceRing(
                                percentage: item.percentage,
                                size: 74,
                              ),
                              Column(
                                children: [
                                  Text(
                                    item.courseTitle,
                                    textAlign: TextAlign.center,
                                    style:
                                        context.textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: context.textTheme.bodyLarge?.color,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    needed > 0
                                        ? 'Attend next $needed for 75%'
                                        : '${item.attended}/${item.total} attended',
                                    textAlign: TextAlign.center,
                                    style: AppTheme.tabularNumbersStyle(
                                      context.textTheme.labelSmall!.copyWith(
                                        color: needed > 0
                                            ? semantic.warning
                                            : semantic.success,
                                      ),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
