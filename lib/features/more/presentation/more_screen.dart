import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/update/app_update_models.dart';
import '../../../design/components/app_card.dart';
import '../../../design/components/section_header.dart';
import '../../../design/components/student_avatar.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../holidays/domain/holiday_models.dart';
import '../../update/presentation/app_update_sheet.dart';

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

  void _showAboutDialog(BuildContext context) {
    final primary = context.colors.primary;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: primary.withValues(alpha: 0.2),
                ),
              ),
              child: Image.asset(
                'assets/app-icon/app-icon-1024.png',
                fit: BoxFit.contain,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Amraust',
                    style: context.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Student companion for AUST',
                    style: context.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Connects directly to iums.aust.edu & aust.edu over HTTPS.',
              style: context.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Personal data stays encrypted on your device.',
              style: context.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            const Divider(),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Developed by Aust CSE 55',
              style: context.textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(appSessionProvider);
    final profile = ref.watch(profileProvider).valueOrNull;
    final photoBytes = ref.watch(profilePhotoProvider).valueOrNull;
    final unreadNotices = ref.watch(unreadNoticeCountProvider);
    final payments = ref.watch(paymentsProvider).valueOrNull;
    final visitedSections = ref.watch(visitedMoreSectionsProvider);

    bool isUnvisited(String sectionId) => !visitedSections.contains(sectionId);
    void markVisited(String sectionId) {
      ref.read(visitedMoreSectionsProvider.notifier).markVisited(sectionId);
    }

    final now = DateTime.now();
    final holidayCalendar = ref.watch(holidaysProvider).valueOrNull ??
        AustHolidayCalendar.defaultCalendar;
    final nextHoliday = holidayCalendar.nextHoliday(now);
    final currencyFmt = NumberFormat('#,##0', 'en_US');
    final semantic = context.semantic;
    final primary = context.colors.primary;

    return Scaffold(
      appBar: AppBar(
        title: const Text('More & Services'),
      ),
      body: AdaptiveContent(
        maxWidth: 780,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
            AppSpacing.xxl,
          ),
          children: [
            // Student identity header
            AppCard(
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
                    radius: 26,
                    borderColor: primary.withValues(alpha: 0.25),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          profile?.name ?? 'AUST Student',
                          style: context.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'ID: ${profile?.id ?? session.studentId ?? 'Portal'}',
                          style: context.textTheme.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          formatCompactYearSemester(profile?.yearSemester),
                          style: context.textTheme.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (isUnvisited(MoreExplorationSections.profile)) ...[
                    const _ExplorationRedDot(
                      sectionId: MoreExplorationSections.profile,
                    ),
                    const SizedBox(width: 6),
                  ],
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // Slightly highlighted Upcoming Holidays section
            Container(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[
                    Color(0xFFECFDF5),
                    Color(0xFFD1FAE5),
                  ],
                ),
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(
                  color: primary.withValues(alpha: 0.32),
                  width: 1.2,
                ),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: primary.withValues(alpha: 0.08),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: primary,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.celebration_outlined,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    'Upcoming Holidays',
                    style: context.textTheme.titleSmall?.copyWith(
                      color: const Color(0xFF064E3B),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (nextHoliday != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.90),
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            border: Border.all(
                              color: primary.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Text(
                            '${nextHoliday.dayBadge} ${nextHoliday.monthShort}',
                            style: context.textTheme.labelSmall?.copyWith(
                              color: primary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      if (isUnvisited(MoreExplorationSections.holidays)) ...[
                        const SizedBox(width: 6),
                        const _ExplorationRedDot(
                          sectionId: MoreExplorationSections.holidays,
                        ),
                      ],
                      const SizedBox(width: 4),
                      Icon(Icons.chevron_right_rounded, color: primary),
                    ],
                  ),
                  onTap: () {
                    markVisited(MoreExplorationSections.holidays);
                    context.push('/holidays');
                  },
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            const SectionHeader(title: 'Academics & Finance'),
            const SizedBox(height: AppSpacing.xs),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(
                      Icons.calendar_view_week_outlined,
                      color: primary,
                    ),
                    title: const Text('All Department Routines'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isUnvisited(MoreExplorationSections.allRoutines)) ...[
                          const _ExplorationRedDot(
                            sectionId: MoreExplorationSections.allRoutines,
                          ),
                          const SizedBox(width: 4),
                        ],
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                    onTap: () {
                      markVisited(MoreExplorationSections.allRoutines);
                      context.push('/all-routines');
                    },
                  ),
                  const Divider(),
                  ListTile(
                    leading: Icon(
                      Icons.timer_outlined,
                      color: primary,
                    ),
                    title: const Text('Exam & Quiz Countdown'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isUnvisited(MoreExplorationSections.exams)) ...[
                          const _ExplorationRedDot(
                            sectionId: MoreExplorationSections.exams,
                          ),
                          const SizedBox(width: 4),
                        ],
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                    onTap: () {
                      markVisited(MoreExplorationSections.exams);
                      context.push('/exams');
                    },
                  ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.account_balance_wallet_outlined),
                    title: const Text('Tuition & Payments'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (payments != null && payments.hasDues)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: semantic.dangerContainer,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.pill),
                            ),
                            child: Text(
                              '৳${currencyFmt.format(payments.totalDueBdt)}',
                              style: context.textTheme.labelSmall?.copyWith(
                                color: semantic.danger,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        if (isUnvisited(MoreExplorationSections.payments)) ...[
                          const SizedBox(width: 6),
                          const _ExplorationRedDot(
                            sectionId: MoreExplorationSections.payments,
                          ),
                        ],
                        const SizedBox(width: 4),
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                    onTap: () {
                      markVisited(MoreExplorationSections.payments);
                      context.push('/payments');
                    },
                  ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.campaign_outlined),
                    title: const Text('Notice Board'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (unreadNotices > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: semantic.infoContainer,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.pill),
                            ),
                            child: Text(
                              '$unreadNotices new',
                              style: context.textTheme.labelSmall?.copyWith(
                                color: semantic.info,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        if (isUnvisited(MoreExplorationSections.notices)) ...[
                          const SizedBox(width: 6),
                          const _ExplorationRedDot(
                            sectionId: MoreExplorationSections.notices,
                          ),
                        ],
                        const SizedBox(width: 4),
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                    onTap: () {
                      markVisited(MoreExplorationSections.notices);
                      context.push('/notices');
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            const SectionHeader(title: 'Official IUMS Portal'),
            const SizedBox(height: AppSpacing.xs),
            AppCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: Icon(Icons.public_rounded, color: primary),
                title: const Text('Open Live IUMS Website'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isUnvisited(MoreExplorationSections.portal)) ...[
                      const _ExplorationRedDot(
                        sectionId: MoreExplorationSections.portal,
                      ),
                      const SizedBox(width: 6),
                    ],
                    const Icon(Icons.open_in_new_rounded, size: 20),
                  ],
                ),
                onTap: () {
                  markVisited(MoreExplorationSections.portal);
                  context.push('/portal');
                },
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            const SectionHeader(title: 'App & Support'),
            const SizedBox(height: AppSpacing.xs),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(
                      Icons.settings_outlined,
                      color: primary,
                    ),
                    title: const Text('Settings'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isUnvisited(MoreExplorationSections.settings)) ...[
                          const _ExplorationRedDot(
                            sectionId: MoreExplorationSections.settings,
                          ),
                          const SizedBox(width: 4),
                        ],
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                    onTap: () {
                      markVisited(MoreExplorationSections.settings);
                      context.push('/settings');
                    },
                  ),
                  const Divider(),
                  ListTile(
                    leading: Icon(
                      Icons.feedback_outlined,
                      color: primary,
                    ),
                    title: const Text('Send Feedback'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isUnvisited(MoreExplorationSections.feedback)) ...[
                          const _ExplorationRedDot(
                            sectionId: MoreExplorationSections.feedback,
                          ),
                          const SizedBox(width: 4),
                        ],
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                    onTap: () {
                      markVisited(MoreExplorationSections.feedback);
                      context.push('/feedback');
                    },
                  ),
                  const Divider(),
                  const _CheckForUpdatesTile(),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.info_outline_rounded),
                    title: const Text('About App'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isUnvisited(MoreExplorationSections.about)) ...[
                          const _ExplorationRedDot(
                            sectionId: MoreExplorationSections.about,
                          ),
                          const SizedBox(width: 4),
                        ],
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                    onTap: () {
                      markVisited(MoreExplorationSections.about);
                      _showAboutDialog(context);
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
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
    final primary = context.colors.primary;

    return ListTile(
      leading: Icon(
        Icons.system_update_outlined,
        color: primary,
      ),
      title: const Text('Check for Updates'),
      trailing: _checking
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (availableUpdate != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: semantic.successContainer,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      'Update',
                      style: context.textTheme.labelSmall?.copyWith(
                        color: primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                if (showExploreDot) ...[
                  const SizedBox(width: 6),
                  const _ExplorationRedDot(
                    sectionId: MoreExplorationSections.updates,
                  ),
                ],
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
      onTap: _checking ? null : _checkNow,
    );
  }
}

class _ExplorationRedDot extends StatelessWidget {
  const _ExplorationRedDot({required this.sectionId});

  final String sectionId;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: Key('more_explore_dot_$sectionId'),
      width: 8,
      height: 8,
      decoration: const BoxDecoration(
        color: Color(0xFFEF4444),
        shape: BoxShape.circle,
      ),
    );
  }
}
