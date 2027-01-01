import 'dart:async';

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
import '../../bus/presentation/bus_more_tile.dart';
import '../../clubs/presentation/clubs_providers.dart';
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
    final unreadClubs = ref.watch(unreadClubPostCountProvider);
    final payments = ref.watch(paymentsProvider).valueOrNull;
    final visitedSections = ref.watch(visitedMoreSectionsProvider);
    final holidayCalendar = ref.watch(holidaysProvider).valueOrNull ??
        HolidayCalendar.empty;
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

    final guestSignInCard = session.isDemo
        ? AmraustCard(
            key: const Key('more_guest_sign_in_card'),
            color: semantic.card,
            radius: AmraustRadii.card,
            margin: const EdgeInsets.fromLTRB(
              AmraustSpacing.pageSide,
              12,
              AmraustSpacing.pageSide,
              0,
            ),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Exploring as Saber',
                  style: AmraustText.style(
                    size: 17.5,
                    weight: FontWeight.w700,
                    height: 1.25,
                    color: semantic.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Sign in with your IUMS ID to load your real routine, CGPA and dues.',
                  style: AmraustText.rowSubtitle(color: semantic.inkMuted),
                ),
                const SizedBox(height: 12),
                AmraustButton(
                  key: const Key('more_guest_sign_in_button'),
                  label: 'Sign in with your IUMS ID',
                  variant: AmraustButtonVariant.primary,
                  onPressed: () =>
                      ref.read(appSessionProvider.notifier).signOut(),
                ),
              ],
            ),
          )
        : null;

    final onCampusSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AmraustSectionTitle(title: 'On campus'),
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
        AmraustRow(
          leading: AmraustIconTile(
            iconName: 'flag',
            backgroundColor: semantic.highlight,
            iconColor: semantic.onHighlight,
          ),
          title: 'Clubs',
          subtitle: 'AUSTPIC, AUSTIDC and AUSTRC',
          trailing: _RowTrailing(
            badge: unreadClubs > 0
                ? AmraustHighlighterLabel(
                    label: '$unreadClubs new',
                    style: AmraustText.style(
                      size: 14.5,
                      weight: FontWeight.w700,
                      height: 1.2,
                      color: semantic.onHighlight,
                    ),
                  )
                : null,
            showDot: isUnvisited(MoreExplorationSections.clubs),
            dotSectionId: MoreExplorationSections.clubs,
          ),
          onTap: () {
            markVisited(MoreExplorationSections.clubs);
            context.push('/clubs');
          },
        ),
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
        BusMoreTile(onTap: () => context.push('/bus')),
      ],
    );

    final toolsSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AmraustSectionTitle(title: 'Tools'),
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
          title: 'About amraust',
          trailing: _RowTrailing(
            showDot: isUnvisited(MoreExplorationSections.about),
            dotSectionId: MoreExplorationSections.about,
          ),
          onTap: () {
            markVisited(MoreExplorationSections.about);
            context.push('/about');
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
                            ?guestSignInCard,
                            onCampusSection,
                            toolsSection,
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
                    ?guestSignInCard,
                    onCampusSection,
                    toolsSection,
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
  static const Duration _uiCheckTimeout = Duration(seconds: 15);

  bool _checking = false;
  String? _statusSubtitle;

  Future<void> _checkNow() async {
    ref
        .read(visitedMoreSectionsProvider.notifier)
        .markVisited(MoreExplorationSections.updates);
    if (_checking) return;
    setState(() {
      _checking = true;
      _statusSubtitle = 'Checking for updates...';
    });

    final service = ref.read(appUpdateServiceProvider);
    AppUpdateCheckResult result;
    try {
      result = await service
          .checkForUpdate(force: true)
          .timeout(_uiCheckTimeout);
    } on TimeoutException {
      result = const AppUpdateCheckResult.error(
        'Update check timed out. Please try again.',
      );
    } catch (_) {
      result = const AppUpdateCheckResult.error(
        'Could not check for updates. Please try again.',
      );
    } finally {
      if (mounted) {
        setState(() => _checking = false);
      }
    }
    if (!mounted) return;

    final messenger = ScaffoldMessenger.maybeOf(context);
    void showMessage(String message) {
      messenger?.removeCurrentSnackBar();
      messenger?.showSnackBar(SnackBar(content: Text(message)));
    }

    switch (result.status) {
      case AppUpdateCheckStatus.updateAvailable:
        final update = result.update;
        if (update != null) {
          setState(() => _statusSubtitle = null);
          ref.read(availableAppUpdateProvider.notifier).state = update;
          await showAppUpdateSheet(
            context: context,
            service: service,
            update: update,
          );
        } else {
          setState(() => _statusSubtitle = 'Could not check for updates');
          showMessage('Could not check for updates. Please try again.');
        }
      case AppUpdateCheckStatus.upToDate:
        final versionLabel = result.currentVersion?.displayLabel ?? 'v1.0.0';
        ref.read(availableAppUpdateProvider.notifier).state = null;
        setState(() => _statusSubtitle = 'Up to date ($versionLabel)');
        showMessage("You're on the latest version ($versionLabel).");
      case AppUpdateCheckStatus.unsupportedPlatform:
        setState(() => _statusSubtitle = 'Available on Android devices');
        showMessage('In-app updates are available on Android devices.');
      case AppUpdateCheckStatus.error:
        final message = result.errorMessage ??
            'Could not check for updates. Please try again.';
        setState(() => _statusSubtitle = 'Could not check for updates');
        showMessage(message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final availableUpdate = ref.watch(availableAppUpdateProvider);
    final visited = ref.watch(visitedMoreSectionsProvider);
    final showExploreDot = !visited.contains(MoreExplorationSections.updates);
    final semantic = context.semantic;
    final subtitle = _checking
        ? 'Checking for updates...'
        : availableUpdate != null
            ? 'Version ${availableUpdate.version.displayLabel} available'
            : _statusSubtitle;

    return AmraustRow(
      leading: const AmraustIconTile(iconName: 'download'),
      title: 'Check for updates',
      subtitle: subtitle,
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
