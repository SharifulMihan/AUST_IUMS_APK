import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/update/app_update_models.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/components/student_avatar.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../exams/domain/exam_models.dart';
import '../../holidays/domain/holiday_models.dart';
import '../../update/presentation/app_update_sheet.dart';

/// Flat Amraust More screen matching `13-more` (omitting `Clubs` until
/// Phase 9).
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  /// Formats `'2nd Year · 1st Semester'` into `'2nd Year 1st Sem'` for the
  /// compact student card underneath the ID line.
  static String formatCompactYearSemester(String? raw) {
    final cleaned = raw?.trim() ?? '';
    if (cleaned.isEmpty) return 'View Profile';
    return cleaned
        .replaceAll(RegExp(r'\s*·\s*'), ' ')
        .replaceAll(RegExp(r'\bSemester\b', caseSensitive: false), 'Sem')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  void _showAboutSheet(BuildContext context) {
    showAmraustSheetOrDialog<void>(
      context: context,
      builder: (ctx) {
        final semantic = ctx.semantic;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const AmraustAppIcon(size: 52, borderRadius: 14),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Amraust',
                        style: AmraustText.sheetTitle(color: semantic.ink),
                      ),
                      Text(
                        'Student companion for AUST',
                        style: AmraustText.rowSubtitle(
                          color: semantic.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              'Connects directly to iums.aust.edu & aust.edu over HTTPS.',
              style: AmraustText.body(color: semantic.ink),
            ),
            const SizedBox(height: 8),
            Text(
              'Personal data stays encrypted on your device.',
              style: AmraustText.body(color: semantic.ink),
            ),
            const SizedBox(height: 14),
            Text(
              'Developed by Aust CSE 55',
              style: AmraustText.rowSubtitle(color: semantic.inkMuted),
            ),
            const SizedBox(height: 20),
            AmraustButton(
              label: 'OK',
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ],
        );
      },
    );
  }

  String _nextExamSubtitle(
    List<ScheduledQuiz> quizzes,
    AcademicCalendar calendar,
    DateTime now,
  ) {
    final upcomingQuizzes = quizzes
        .where((q) => q.isUpcomingAt(now))
        .toList(growable: false)
      ..sort((a, b) => a.dateTime.compareTo(b.dateTime));
    if (upcomingQuizzes.isNotEmpty) {
      final rem = upcomingQuizzes.first.remainingAt(now);
      if (rem.inDays >= 1) {
        return 'Next quiz in ${rem.inDays} ${rem.inDays == 1 ? "day" : "days"}';
      }
      if (rem.inHours >= 1) {
        return 'Next quiz in ${rem.inHours} ${rem.inHours == 1 ? "hr" : "hrs"}';
      }
      return 'Next quiz soon';
    }
    final nextMajor = calendar.nextMajorExam(now);
    if (nextMajor != null) {
      if (nextMajor.statusAt(now) == ExamStatus.ongoing) {
        return '${nextMajor.shortTitle} going on';
      }
      final days = nextMajor.remainingBeforeStart(now).inDays;
      return '${nextMajor.shortTitle} in $days ${days == 1 ? "day" : "days"}';
    }
    return 'Exam dates and quizzes';
  }

  String _holidaySubtitle(AustHoliday? next, DateTime now) {
    if (next == null) return 'Academic holidays';
    if (next.isOngoingOn(now) || next.daysUntil(now) == 0) {
      return '${next.name} today';
    }
    final days = next.daysUntil(now);
    if (days == 1) return '${next.name} tomorrow';
    return '${next.name} in $days days';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(appSessionProvider);
    final profile = ref.watch(profileProvider).valueOrNull;
    final photoBytes = ref.watch(profilePhotoProvider).valueOrNull;
    final unreadNotices = ref.watch(unreadNoticeCountProvider);
    final payments = ref.watch(paymentsProvider).valueOrNull;
    final visitedSections = ref.watch(visitedMoreSectionsProvider);
    final quizzes = ref.watch(homeQuizzesProvider);
    final calendar = ref.watch(academicCalendarProvider).valueOrNull ??
        AustAcademicCalendar.defaultCalendar;
    final holidayCalendar = ref.watch(holidaysProvider).valueOrNull ??
        AustHolidayCalendar.defaultCalendar;
    final catalog = ref.watch(routineCatalogProvider).valueOrNull;

    bool isUnvisited(String sectionId) => !visitedSections.contains(sectionId);
    void markVisited(String sectionId) {
      ref.read(visitedMoreSectionsProvider.notifier).markVisited(sectionId);
    }

    final now = DateTime.now();
    final nextHoliday = holidayCalendar.nextHoliday(now);
    final currencyFmt = NumberFormat('#,##0', 'en_US');
    final semantic = context.semantic;
    final isDark = context.isDarkMode;
    final isLargeTablet = context.isLargeTablet;

    final profileCard = AmraustCard(
      color: isDark ? semantic.card : semantic.tint,
      radius: AmraustRadii.hero,
      margin: const EdgeInsets.symmetric(horizontal: AmraustSpacing.pageSide),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      onTap: () {
        markVisited(MoreExplorationSections.profile);
        context.push('/profile');
      },
      child: Row(
        children: [
          StudentAvatar(
            initials: profile?.initials ?? 'ST',
            seed: profile?.id ?? session.studentId,
            photoBytes: photoBytes,
            radius: 28,
            borderColor: Colors.transparent,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  profile?.name ?? 'AUST Student',
                  style: AmraustText.style(
                    size: 20,
                    weight: FontWeight.w700,
                    height: 1.2,
                    color: semantic.ink,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  'ID: ${profile?.id ?? session.studentId ?? 'Portal'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AmraustText.style(
                    size: 14.5,
                    weight: FontWeight.w400,
                    height: 1.3,
                    color: semantic.inkMuted,
                  ),
                ),
                Text(
                  formatCompactYearSemester(profile?.yearSemester),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AmraustText.style(
                    size: 14.5,
                    weight: FontWeight.w400,
                    height: 1.3,
                    color: semantic.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          if (isUnvisited(MoreExplorationSections.profile)) ...[
            const _ExplorationDot(sectionId: MoreExplorationSections.profile),
            const SizedBox(width: 8),
          ],
          AmraustIcon('chevron-right', size: 18, color: semantic.inkMuted),
        ],
      ),
    );

    final onCampusSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AmraustSectionTitle(title: 'On campus'),
        AmraustRow(
          leading: const AmraustIconTile(iconName: 'timer'),
          title: 'Exams and quizzes',
          subtitle: _nextExamSubtitle(quizzes, calendar, now),
          trailing: _RowTrailing(
            showDot: isUnvisited(MoreExplorationSections.exams),
            dotSectionId: MoreExplorationSections.exams,
          ),
          onTap: () {
            markVisited(MoreExplorationSections.exams);
            context.push('/exams');
          },
        ),
        AmraustRow(
          leading: const AmraustIconTile(iconName: 'announcement'),
          title: 'Notices',
          subtitle: 'From aust.edu',
          trailing: _RowTrailing(
            badge: unreadNotices > 0
                ? AmraustHighlighterLabel(
                    label: '$unreadNotices new',
                    style: AmraustText.style(
                      size: 14.5,
                      weight: FontWeight.w700,
                      height: 1.2,
                      color: semantic.onHighlight,
                    ),
                  )
                : null,
            showDot: isUnvisited(MoreExplorationSections.notices),
            dotSectionId: MoreExplorationSections.notices,
          ),
          onTap: () {
            markVisited(MoreExplorationSections.notices);
            context.push('/notices');
          },
        ),
        // Clubs row intentionally omitted until Phase 9.
        AmraustRow(
          leading: const AmraustIconTile(iconName: 'sun'),
          title: 'Holidays',
          subtitle: _holidaySubtitle(nextHoliday, now),
          trailing: _RowTrailing(
            showDot: isUnvisited(MoreExplorationSections.holidays),
            dotSectionId: MoreExplorationSections.holidays,
          ),
          onTap: () {
            markVisited(MoreExplorationSections.holidays);
            context.push('/holidays');
          },
        ),
        AmraustRow(
          leading: const AmraustIconTile(iconName: 'all-routines'),
          title: 'All department routines',
          subtitle: catalog != null && catalog.departments.isNotEmpty
              ? '${catalog.departments.length} departments'
              : 'Browse timetables',
          trailing: _RowTrailing(
            showDot: isUnvisited(MoreExplorationSections.allRoutines),
            dotSectionId: MoreExplorationSections.allRoutines,
          ),
          onTap: () {
            markVisited(MoreExplorationSections.allRoutines);
            context.push('/all-routines');
          },
        ),
      ],
    );

    final accountSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AmraustSectionTitle(
          title: 'Your account',
          topPadding: isLargeTablet ? 0 : AmraustSpacing.sectionTop,
        ),
        AmraustRow(
          leading: const AmraustIconTile(iconName: 'wallet'),
          title: 'Tuition and payments',
          subtitle: payments == null
              ? 'View dues and payment history'
              : (payments.hasDues
                  ? '৳${currencyFmt.format(payments.totalDueBdt)} due'
                  : 'Nothing due'),
          trailing: _RowTrailing(
            badge: payments != null && payments.hasDues
                ? AmraustHighlighterLabel(
                    label: 'Due',
                    style: AmraustText.style(
                      size: 14,
                      weight: FontWeight.w700,
                      height: 1.2,
                      color: semantic.onHighlight,
                    ),
                  )
                : null,
            showDot: isUnvisited(MoreExplorationSections.payments),
            dotSectionId: MoreExplorationSections.payments,
          ),
          onTap: () {
            markVisited(MoreExplorationSections.payments);
            context.push('/payments');
          },
        ),
        AmraustRow(
          leading: const AmraustIconTile(iconName: 'globe'),
          title: 'IUMS website',
          subtitle: 'iums.aust.edu',
          trailing: _RowTrailing(
            showDot: isUnvisited(MoreExplorationSections.portal),
            dotSectionId: MoreExplorationSections.portal,
          ),
          onTap: () {
            markVisited(MoreExplorationSections.portal);
            context.push('/portal');
          },
        ),
      ],
    );

    final appSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AmraustSectionTitle(title: 'App'),
        AmraustRow(
          leading: const AmraustIconTile(iconName: 'settings'),
          title: 'Settings',
          trailing: _RowTrailing(
            showDot: isUnvisited(MoreExplorationSections.settings),
            dotSectionId: MoreExplorationSections.settings,
          ),
          onTap: () {
            markVisited(MoreExplorationSections.settings);
            context.push('/settings');
          },
        ),
        AmraustRow(
          leading: const AmraustIconTile(iconName: 'feedback'),
          title: 'Send feedback',
          trailing: _RowTrailing(
            showDot: isUnvisited(MoreExplorationSections.feedback),
            dotSectionId: MoreExplorationSections.feedback,
          ),
          onTap: () {
            markVisited(MoreExplorationSections.feedback);
            context.push('/feedback');
          },
        ),
        const _CheckForUpdatesTile(),
        AmraustRow(
          leading: const AmraustIconTile(iconName: 'info'),
          title: 'About Amraust',
          trailing: _RowTrailing(
            showDot: isUnvisited(MoreExplorationSections.about),
            dotSectionId: MoreExplorationSections.about,
          ),
          onTap: () {
            markVisited(MoreExplorationSections.about);
            _showAboutSheet(context);
          },
        ),
      ],
    );

    final header = Padding(
      padding: EdgeInsets.fromLTRB(
        AmraustSpacing.pageSide,
        isLargeTablet ? 20 : 14,
        AmraustSpacing.pageSide,
        14,
      ),
      child: Text(
        'More',
        style: AmraustText.tabTitle(
          isTablet: isLargeTablet,
          color: semantic.ink,
        ),
      ),
    );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: isLargeTablet
            ? ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  header,
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            profileCard,
                            onCampusSection,
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            accountSection,
                            appSection,
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              )
            : AdaptiveContent(
                maxWidth: 640,
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 32),
                  children: [
                    header,
                    profileCard,
                    onCampusSection,
                    accountSection,
                    appSection,
                  ],
                ),
              ),
      ),
    );
  }
}

class _RowTrailing extends StatelessWidget {
  const _RowTrailing({
    required this.showDot,
    required this.dotSectionId,
    this.badge,
  });

  final bool showDot;
  final String dotSectionId;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (badge != null) ...[
          badge!,
          const SizedBox(width: 8),
        ],
        if (showDot) ...[
          _ExplorationDot(sectionId: dotSectionId),
          const SizedBox(width: 8),
        ],
        AmraustIcon('chevron-right', size: 18, color: semantic.inkMuted),
      ],
    );
  }
}

class _CheckForUpdatesTile extends ConsumerStatefulWidget {
  const _CheckForUpdatesTile();

  @override
  ConsumerState<_CheckForUpdatesTile> createState() =>
      _CheckForUpdatesTileState();
}

class _CheckForUpdatesTileState extends ConsumerState<_CheckForUpdatesTile> {
  bool _checking = false;

  Future<void> _checkNow() async {
    ref
        .read(visitedMoreSectionsProvider.notifier)
        .markVisited(MoreExplorationSections.updates);
    if (_checking) return;
    setState(() => _checking = true);
    final service = ref.read(appUpdateServiceProvider);
    final result = await service.checkForUpdate(force: true);
    if (!mounted) return;
    setState(() => _checking = false);

    final messenger = ScaffoldMessenger.of(context);
    switch (result.status) {
      case AppUpdateCheckStatus.updateAvailable:
        final update = result.update;
        if (update != null) {
          ref.read(availableAppUpdateProvider.notifier).state = update;
          await showAppUpdateSheet(
            context: context,
            service: service,
            update: update,
          );
        }
      case AppUpdateCheckStatus.upToDate:
        ref.read(availableAppUpdateProvider.notifier).state = null;
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              "You're on the latest version (${result.currentVersion?.displayLabel ?? 'v1.0.0'}).",
            ),
          ),
        );
      case AppUpdateCheckStatus.unsupportedPlatform:
        messenger.showSnackBar(
          const SnackBar(
            content: Text('In-app updates are available on Android devices.'),
          ),
        );
      case AppUpdateCheckStatus.error:
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              result.errorMessage ??
                  'Could not check for updates. Please try again.',
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final availableUpdate = ref.watch(availableAppUpdateProvider);
    final visited = ref.watch(visitedMoreSectionsProvider);
    final showExploreDot = !visited.contains(MoreExplorationSections.updates);
    final semantic = context.semantic;

    return AmraustRow(
      leading: const AmraustIconTile(iconName: 'download'),
      title: 'Check for updates',
      subtitle: availableUpdate != null
          ? 'Version ${availableUpdate.version.displayLabel} available'
          : null,
      trailing: _checking
          ? SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: semantic.action,
              ),
            )
          : _RowTrailing(
              badge: availableUpdate != null
                  ? AmraustHighlighterLabel(
                      label: 'Update',
                      style: AmraustText.style(
                        size: 14,
                        weight: FontWeight.w700,
                        height: 1.2,
                        color: semantic.onHighlight,
                      ),
                    )
                  : null,
              showDot: showExploreDot,
              dotSectionId: MoreExplorationSections.updates,
            ),
      onTap: _checking ? null : _checkNow,
    );
  }
}

class _ExplorationDot extends StatelessWidget {
  const _ExplorationDot({required this.sectionId});

  final String sectionId;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: Key('more_explore_dot_$sectionId'),
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: context.semantic.danger,
        shape: BoxShape.circle,
      ),
    );
  }
}
