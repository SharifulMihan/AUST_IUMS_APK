import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/errors/app_failure.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/components/state_views.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../clubs/domain/club_models.dart';
import '../../clubs/presentation/clubs_providers.dart';
import '../../exams/domain/exam_models.dart';
import '../../holidays/domain/holiday_models.dart';
import '../../notifications/presentation/notifications_providers.dart';
import '../../portal/presentation/iums_portal_screen.dart';
import '../../shared/data/cached_iums_repository.dart';
import '../../shared/domain/models/routine_models.dart';
import '../../shared/domain/models/student_profile.dart';
import '../../update/presentation/app_update_sheet.dart';
import 'cgpa_pin_dialog.dart';
import 'home_banner_carousel.dart';

BuildContext? _activeHomeUnlockContext;
int _activeHomeUnlockToken = 0;

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _refreshAll(WidgetRef ref) async {
    final repo = ref.read(iumsRepositoryProvider);
    final wasExpired =
        ref.read(iumsSessionStateProvider) == IumsSessionState.expired;
    if (!repo.isDemo) {
      ref.read(iumsSessionStateProvider.notifier).state =
          IumsSessionState.syncing;
    }
    if (repo is CachedIumsRepository) {
      repo.requestForceRefresh();
    }
    ref.read(userSectionCoordinatorProvider).clearServerConfirmation();
    ref.invalidate(sectionSharedQuizzesProvider);
    ref.invalidate(clubPostsProvider);
    ref.invalidate(clubsListProvider);
    ref.invalidate(profileProvider);
    ref.invalidate(profilePhotoProvider);
    ref.invalidate(resultsProvider);
    ref.invalidate(routineProvider);
    ref.invalidate(paymentsProvider);
    ref.invalidate(noticesProvider);
    try {
      await Future.wait([
        ref.read(profileProvider.future),
        ref.read(paymentsProvider.future),
        ref.read(noticesProvider.future),
      ]);
      if (!repo.isDemo &&
          ref.read(iumsSessionStateProvider) == IumsSessionState.syncing) {
        ref.read(iumsSessionStateProvider.notifier).state = wasExpired &&
                !ref.read(iumsApiClientProvider).hasToken
            ? IumsSessionState.expired
            : IumsSessionState.active;
      }
    } catch (_) {
      if (!repo.isDemo &&
          ref.read(iumsSessionStateProvider) == IumsSessionState.syncing) {
        ref.read(iumsSessionStateProvider.notifier).state =
            ref.read(iumsApiClientProvider).hasToken
                ? IumsSessionState.active
                : IumsSessionState.expired;
      }
    }
  }

  Future<void> _onSyncChipTap(
    BuildContext context,
    WidgetRef ref, {
    String? studentId,
  }) async {
    final sessionState = ref.read(iumsSessionStateProvider);
    final client = ref.read(iumsApiClientProvider);

    if (sessionState == IumsSessionState.expired || !client.hasToken) {
      if (ref.read(autoSyncEnabledProvider)) {
        ref.read(iumsSessionStateProvider.notifier).state =
            IumsSessionState.syncing;
        final loggedIn = await client.silentLogin();
        if (loggedIn) {
          await _refreshAll(ref);
          return;
        }
        ref.read(iumsSessionStateProvider.notifier).state =
            IumsSessionState.expired;
      }
      if (!context.mounted) return;
      final reauthed = await showReauthModalSheet(
        context,
        studentId: studentId ??
            ref.read(appSessionProvider).studentId ??
            ref.read(appPreferencesProvider)?.lastStudentId,
      );
      if (reauthed) {
        await _refreshAll(ref);
      }
      return;
    }

    await _refreshAll(ref);
  }

  Future<void> _onCgpaCardTap(
    BuildContext context,
    WidgetRef ref,
    String studentId,
  ) async {
    final isUnlocked = ref.read(cgpaUnlockedProvider);
    if (isUnlocked) {
      context.go('/results');
      return;
    }
    if (_activeHomeUnlockContext != null &&
        _activeHomeUnlockContext!.mounted) {
      return;
    }
    final token = ++_activeHomeUnlockToken;
    _activeHomeUnlockContext = context;
    try {
      final resolvedId =
          await resolveCgpaAccountId(ref, preferredId: studentId);
      if (!context.mounted) return;

      final store = ref.read(cgpaPinStoreProvider);
      final biometrics = ref.read(biometricAuthServiceProvider);
      final unlocked = await showCgpaPinModal(
        context: context,
        store: store,
        biometrics: biometrics,
        studentId: resolvedId,
        onForgotPinReset: () async {
          await store.clearPin(resolvedId);
          await ref.read(appSessionProvider.notifier).signOut();
          if (context.mounted) {
            context.go('/login');
          }
        },
      );
      if (unlocked) {
        ref.read(cgpaUnlockedProvider.notifier).state = true;
      }
    } finally {
      if (_activeHomeUnlockToken == token) {
        _activeHomeUnlockContext = null;
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);
    final photoBytes = ref.watch(profilePhotoProvider).valueOrNull;
    final paymentsAsync = ref.watch(paymentsProvider);
    final routineAsync = ref.watch(routineProvider);
    final holidaysAsync = ref.watch(holidaysProvider);
    final unreadCount = ref.watch(totalUnreadNotificationsProvider);
    final followedPosters = ref.watch(followedPosterPostsProvider);
    final clubsMap = ref.watch(clubsMapProvider);
    final scheduledQuizzes = ref.watch(homeQuizzesProvider);
    final calendar = ref.watch(academicCalendarProvider).valueOrNull ??
        AustAcademicCalendar.defaultCalendar;
    final isCgpaUnlocked = ref.watch(cgpaUnlockedProvider);
    final availableUpdate = ref.watch(availableAppUpdateProvider);
    final session = ref.watch(appSessionProvider);
    final syncState = ref.watch(iumsSessionStateProvider);
    final lastSyncedAt = ref.watch(lastSyncedAtProvider);
    final now = ref.watch(routineClockProvider)();

    final isTablet = context.isTablet;
    final isLargeTablet = context.isLargeTablet;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => _refreshAll(ref),
          child: profileAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) {
              final expired = err is SessionExpiredFailure;
              return ListView(
                children: [
                  const SizedBox(height: 80),
                  ErrorStateView(
                    title: expired
                        ? 'Session Expired'
                        : 'Could not load dashboard',
                    message: err.toString(),
                    onRetry: () async {
                      if (expired) {
                        await _onSyncChipTap(context, ref);
                      } else {
                        await _refreshAll(ref);
                      }
                    },
                    onOpenPortal: () => context.push('/portal'),
                  ),
                ],
              );
            },
            data: (profile) {
              final payments = paymentsAsync.valueOrNull;
              final allClasses =
                  routineAsync.valueOrNull ?? const <RoutineClass>[];
              final holidayCalendar =
                  holidaysAsync.valueOrNull ?? HolidayCalendar.empty;

              final ongoingExam = calendar.majorExams
                  .where((e) => e.statusAt(now) == ExamStatus.ongoing)
                  .firstOrNull;
              final isExamWeek = ongoingExam != null;

              final ongoingHoliday = holidayCalendar.holidays
                  .where((h) => h.isOngoingOn(now))
                  .firstOrNull;

              final hasUrgentPayment = payments != null &&
                  payments.hasDues &&
                  payments.isNextPaymentUrgentAt(now);

              final paymentSlide = (payments != null && payments.hasDues)
                  ? HomeBannerSlide(
                      id: 'next_payment',
                      semanticLabel:
                          'Tuition payment due, tap to view payments',
                      onTap: () => context.push('/payments'),
                      builder: (_) => HomePaymentBannerContent(
                        payments: payments,
                        now: now,
                        onTap: () => context.push('/payments'),
                        reserveDotSpace: followedPosters.isNotEmpty,
                      ),
                    )
                  : null;

              final posterSlides = <HomeBannerSlide>[
                for (final poster in followedPosters)
                  () {
                    final posterClub = clubsMap[poster.clubId] ??
                        ClubInfo.fallbackForId(poster.clubId);
                    return HomeBannerSlide(
                      id: 'club_poster_${poster.id}',
                      semanticLabel: '${posterClub.name}: ${poster.title}',
                      lightDots: true,
                      onTap: () => context.push(
                        '/clubs/${poster.clubId}/posts/${poster.id}',
                        extra: poster,
                      ),
                      builder: (_) => HomeClubPosterBannerContent(
                        post: poster,
                        club: posterClub,
                        onTap: () => context.push(
                          '/clubs/${poster.clubId}/posts/${poster.id}',
                          extra: poster,
                        ),
                      ),
                    );
                  }(),
              ];

              final bannerSlides = <HomeBannerSlide>[
                if (hasUrgentPayment) ...[
                  ?paymentSlide,
                  ...posterSlides,
                ] else ...[
                  ...posterSlides,
                  ?paymentSlide,
                ],
              ];

              final statusBanners = <Widget>[
                if (!session.isDemo &&
                    syncState == IumsSessionState.expired) ...[
                  _HomeStatusBanner(
                    iconName: 'cloud-off',
                    title: 'Your IUMS session ended',
                    subtitle: _formatStaleSubtitle(lastSyncedAt, now),
                    onTap: () => _onSyncChipTap(
                      context,
                      ref,
                      studentId: profile.id,
                    ),
                  ),
                ] else if (!session.isDemo &&
                    syncState == IumsSessionState.syncing) ...[
                  const _HomeStatusBanner(
                    iconName: 'sync',
                    title: 'Syncing with IUMS...',
                    subtitle: 'Checking for your latest updates',
                  ),
                ],
                if (availableUpdate != null)
                  _HomeStatusBanner(
                    iconName: 'download',
                    title:
                        'Update Available (${availableUpdate.version.displayLabel})',
                    subtitle: 'Tap to download and install the latest version',
                    onTap: () => showAppUpdateSheet(
                      context: context,
                      service: ref.read(appUpdateServiceProvider),
                      update: availableUpdate,
                    ),
                  ),
              ];

              final cgpaCard = _CgpaCreditsCard(
                profile: profile,
                isUnlocked: isCgpaUnlocked,
                margin: EdgeInsets.zero,
                onTap: () => _onCgpaCardTap(context, ref, profile.id),
                onHideTap: () {
                  ref.read(cgpaUnlockedProvider.notifier).state = false;
                },
              );

              final bannerWidget = bannerSlides.isEmpty
                  ? null
                  : HomeBannerCarousel(
                      slides: bannerSlides,
                      margin: EdgeInsets.zero,
                    );

              final greetingWidget = _HomeGreetingHeader(
                profile: profile,
                photoBytes: photoBytes,
                unreadCount: unreadCount,
                now: now,
                isExamWeek: isExamWeek,
                isLargeTablet: isLargeTablet,
                onNoticesTap: () => context.push('/notifications'),
                onProfileTap: () => context.push('/profile'),
              );

              if (isExamWeek) {
                final nextMajorAfter = calendar.majorExams
                    .where(
                      (e) =>
                          e.id != ongoingExam.id &&
                          e.statusAt(now) == ExamStatus.upcoming,
                    )
                    .firstOrNull;
                final examWeekHero = _ExamWeekHeroCard(
                  exam: ongoingExam,
                  now: now,
                  onTap: () => context.push('/exams'),
                );
                final afterExamCard = nextMajorAfter != null
                    ? _AfterExamCard(
                        ongoingExam: ongoingExam,
                        nextExam: nextMajorAfter,
                        now: now,
                        onTap: () => context.push('/exams'),
                      )
                    : null;

                return _buildResponsiveBody(
                  isTablet: isTablet,
                  isLargeTablet: isLargeTablet,
                  header: greetingWidget,
                  phoneChildren: [
                    for (var i = 0; i < statusBanners.length; i++) ...[
                      statusBanners[i],
                      const SizedBox(height: AmraustSpacing.betweenCards),
                    ],
                    if (hasUrgentPayment && bannerWidget != null) ...[
                      bannerWidget,
                      const SizedBox(height: AmraustSpacing.betweenCards),
                    ],
                    examWeekHero,
                    if (afterExamCard != null) ...[
                      const SizedBox(height: AmraustSpacing.betweenCards),
                      afterExamCard,
                    ],
                    if (!hasUrgentPayment && bannerWidget != null) ...[
                      const SizedBox(height: AmraustSpacing.betweenCards),
                      bannerWidget,
                    ],
                    const SizedBox(height: AmraustSpacing.betweenCards),
                    cgpaCard,
                  ],
                  tabletLeftChildren: [
                    for (var i = 0; i < statusBanners.length; i++) ...[
                      statusBanners[i],
                      const SizedBox(height: AmraustSpacing.betweenCards),
                    ],
                    examWeekHero,
                    if (afterExamCard != null) ...[
                      const SizedBox(height: AmraustSpacing.betweenCards),
                      afterExamCard,
                    ],
                  ],
                  tabletRightChildren: [
                    if (bannerWidget != null) ...[
                      bannerWidget,
                      const SizedBox(height: AmraustSpacing.betweenCards),
                    ],
                    cgpaCard,
                  ],
                );
              }

              // Normal day calculations
              final todayDayIndex = RoutineClass.dayIndexFromDateTime(now);
              final todayClasses = allClasses
                  .where((c) => c.dayIndex == todayDayIndex)
                  .toList()
                ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
              final nowMinutes = now.hour * 60 + now.minute;

              final currentClass = todayClasses
                  .where(
                    (c) =>
                        nowMinutes >= c.startMinutes &&
                        nowMinutes < c.endMinutes,
                  )
                  .firstOrNull;
              final upcomingToday = todayClasses
                  .where((c) => c.startMinutes > nowMinutes)
                  .toList(growable: false);
              final doneToday = todayClasses
                  .where((c) => c.endMinutes <= nowMinutes)
                  .toList(growable: false);

              final nextClassHint = _findNextClassHint(allClasses, now);

              final heroCard = _TodayHeroCard(
                ongoingHoliday: ongoingHoliday,
                currentClass: currentClass,
                nextClassToday: upcomingToday.firstOrNull,
                hasClassesToday: todayClasses.isNotEmpty,
                isRoutineLoading:
                    routineAsync.isLoading && !routineAsync.hasValue,
                nowMinutes: nowMinutes,
                nextClassHint: nextClassHint,
                onRoutineTap: () => context.go('/routine'),
                onHolidayTap: () => context.push('/holidays'),
              );

              final listUpcoming = currentClass != null
                  ? upcomingToday
                  : (upcomingToday.length > 1
                      ? upcomingToday.sublist(1)
                      : const <RoutineClass>[]);
              final listDone = isLargeTablet ? doneToday : const <RoutineClass>[];

              final todayListSection = (ongoingHoliday == null &&
                      (listDone.isNotEmpty || listUpcoming.isNotEmpty))
                  ? _TodayClassesList(
                      title: isLargeTablet ? 'Today' : 'Later today',
                      doneClasses: listDone,
                      upcomingClasses: listUpcoming,
                      onRoutineTap: () => context.go('/routine'),
                    )
                  : null;

              final nextQuiz = scheduledQuizzes
                  .where((q) => q.isUpcomingAt(now))
                  .toList()
                ..sort((a, b) => a.dateTime.compareTo(b.dateTime));
              final nextMajorExam = calendar.nextMajorExam(now);

              final countdownRow = _CountdownPairRow(
                now: now,
                nextQuiz: nextQuiz.firstOrNull,
                totalUpcomingQuizzes: nextQuiz.length,
                nextExam: nextMajorExam,
                onTap: () => context.push('/exams'),
              );

              return _buildResponsiveBody(
                isTablet: isTablet,
                isLargeTablet: isLargeTablet,
                header: greetingWidget,
                phoneChildren: [
                  for (var i = 0; i < statusBanners.length; i++) ...[
                    statusBanners[i],
                    const SizedBox(height: AmraustSpacing.betweenCards),
                  ],
                  if (hasUrgentPayment && bannerWidget != null) ...[
                    bannerWidget,
                    const SizedBox(height: AmraustSpacing.betweenCards),
                  ],
                  heroCard,
                  ?todayListSection,
                  const SizedBox(height: 20),
                  countdownRow,
                  if (!hasUrgentPayment && bannerWidget != null) ...[
                    const SizedBox(height: AmraustSpacing.betweenCards),
                    bannerWidget,
                  ],
                  const SizedBox(height: AmraustSpacing.betweenCards),
                  cgpaCard,
                ],
                tabletLeftChildren: [
                  for (var i = 0; i < statusBanners.length; i++) ...[
                    statusBanners[i],
                    const SizedBox(height: AmraustSpacing.betweenCards),
                  ],
                  heroCard,
                  ?todayListSection,
                ],
                tabletRightChildren: [
                  countdownRow,
                  if (bannerWidget != null) ...[
                    const SizedBox(height: AmraustSpacing.betweenCards),
                    bannerWidget,
                  ],
                  const SizedBox(height: AmraustSpacing.betweenCards),
                  cgpaCard,
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildResponsiveBody({
    required bool isTablet,
    required bool isLargeTablet,
    required Widget header,
    required List<Widget> phoneChildren,
    required List<Widget> tabletLeftChildren,
    required List<Widget> tabletRightChildren,
  }) {
    if (isLargeTablet) {
      return SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AmraustSpacing.pageSide,
          12,
          AmraustSpacing.pageSide,
          28,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: tabletLeftChildren,
                  ),
                ),
                const SizedBox(width: AmraustSpacing.betweenCards),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: tabletRightChildren,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    final scrollView = SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        AmraustSpacing.pageSide,
        10,
        AmraustSpacing.pageSide,
        24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          const SizedBox(height: 14),
          ...phoneChildren,
        ],
      ),
    );

    if (!isTablet) return scrollView;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: scrollView,
      ),
    );
  }

  String _formatStaleSubtitle(DateTime? lastSyncedAt, DateTime now) {
    if (lastSyncedAt == null) {
      return 'Tap to sync your latest data.';
    }
    final diff = now.difference(lastSyncedAt);
    if (diff.inDays >= 2) {
      return 'Data is ${diff.inDays} days old. Tap to sync.';
    }
    if (diff.inDays == 1) {
      return 'Data is 1 day old. Tap to sync.';
    }
    if (diff.inHours >= 1) {
      final h = diff.inHours;
      return 'Data is $h ${h == 1 ? 'hour' : 'hours'} old. Tap to sync.';
    }
    return 'Tap to sync your latest data.';
  }

  String? _findNextClassHint(List<RoutineClass> allClasses, DateTime now) {
    if (allClasses.isEmpty) return null;
    final todayIdx = RoutineClass.dayIndexFromDateTime(now);
    for (var offset = 1; offset <= 7; offset++) {
      final targetIdx = (todayIdx + offset) % 7;
      final dayClasses = allClasses
          .where((c) => c.dayIndex == targetIdx)
          .toList()
        ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
      if (dayClasses.isNotEmpty) {
        final dayName = offset == 1
            ? 'Tomorrow'
            : RoutineClass.dayFullNames[targetIdx];
        final first = dayClasses.first;
        return 'Next: $dayName at ${first.startTimeLabel}';
      }
    }
    return null;
  }
}

class _HomeGreetingHeader extends StatelessWidget {
  const _HomeGreetingHeader({
    required this.profile,
    required this.photoBytes,
    required this.unreadCount,
    required this.now,
    required this.isExamWeek,
    required this.isLargeTablet,
    required this.onNoticesTap,
    required this.onProfileTap,
  });

  final StudentProfile profile;
  final Uint8List? photoBytes;
  final int unreadCount;
  final DateTime now;
  final bool isExamWeek;
  final bool isLargeTablet;
  final VoidCallback onNoticesTap;
  final VoidCallback onProfileTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final shortName =
        profile.shortName.trim().isNotEmpty ? profile.shortName.trim() : profile.name;
    final title = isExamWeek
        ? DateFormat('EEEE').format(now)
        : 'Hi, $shortName';
    final subtitle = isExamWeek
        ? DateFormat('d MMMM').format(now)
        : DateFormat('EEEE d MMMM').format(now);
    final avatarSize = isLargeTablet ? 44.0 : 40.0;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AmraustText.tabTitle(
                  isTablet: isLargeTablet,
                  color: semantic.ink,
                ).copyWith(fontSize: isLargeTablet ? 36 : 30),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AmraustText.style(
                  size: isLargeTablet ? 16 : 15,
                  weight: FontWeight.w400,
                  height: 1.3,
                  color: semantic.inkMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        Semantics(
          button: true,
          label: unreadCount > 0
              ? 'Notifications, $unreadCount new'
              : 'Notifications',
          child: Tooltip(
            message: 'Notifications',
            child: InkWell(
              onTap: onNoticesTap,
              customBorder: const CircleBorder(),
              child: SizedBox(
                width: 48,
                height: AmraustSizes.touchMin,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.center,
                  children: [
                    AmraustIcon('bell', size: 25, color: semantic.ink),
                    if (unreadCount > 0)
                      Positioned(
                        right: 10,
                        top: 6,
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: semantic.highlight,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: semantic.canvas,
                              width: 2,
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
        Semantics(
          button: true,
          label: 'Your profile',
          child: Tooltip(
            message: 'Your profile',
            child: InkWell(
              onTap: onProfileTap,
              customBorder: const CircleBorder(),
              child: SizedBox(
                width: AmraustSizes.touchMin,
                height: AmraustSizes.touchMin,
                child: Center(
                  child: Container(
                    width: avatarSize,
                    height: avatarSize,
                    decoration: BoxDecoration(
                      color: semantic.tint,
                      shape: BoxShape.circle,
                    ),
                    clipBehavior: Clip.antiAlias,
                    alignment: Alignment.center,
                    child: photoBytes != null && photoBytes!.isNotEmpty
                        ? Image.memory(
                            photoBytes!,
                            width: avatarSize,
                            height: avatarSize,
                            fit: BoxFit.cover,
                          )
                        : Text(
                            profile.initials,
                            style: AmraustText.style(
                              size: isLargeTablet ? 18 : 16,
                              weight: FontWeight.w700,
                              height: 1.0,
                              color: semantic.action,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HomeStatusBanner extends StatelessWidget {
  const _HomeStatusBanner({
    required this.iconName,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final String iconName;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final radius = BorderRadius.circular(18);

    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AmraustSizes.touchMin),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            AmraustIcon(iconName, size: 24, color: semantic.action),
            const SizedBox(width: AmraustSpacing.rowGap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: AmraustText.style(
                      size: 16.5,
                      weight: FontWeight.w600,
                      height: 1.3,
                      color: semantic.ink,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: AmraustText.style(
                      size: 14.5,
                      weight: FontWeight.w400,
                      height: 1.35,
                      color: semantic.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 8),
              AmraustIcon(
                'chevron-right',
                size: 18,
                color: semantic.inkMuted,
              ),
            ],
          ],
        ),
      ),
    );

    return Material(
      color: semantic.tint,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: onTap != null
          ? InkWell(onTap: onTap, borderRadius: radius, child: content)
          : content,
    );
  }
}

class _TodayHeroCard extends StatelessWidget {
  const _TodayHeroCard({
    required this.ongoingHoliday,
    required this.currentClass,
    required this.nextClassToday,
    required this.hasClassesToday,
    required this.isRoutineLoading,
    required this.nowMinutes,
    required this.nextClassHint,
    required this.onRoutineTap,
    required this.onHolidayTap,
  });

  final AustHoliday? ongoingHoliday;
  final RoutineClass? currentClass;
  final RoutineClass? nextClassToday;
  final bool hasClassesToday;
  final bool isRoutineLoading;
  final int nowMinutes;
  final String? nextClassHint;
  final VoidCallback onRoutineTap;
  final VoidCallback onHolidayTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final radius = BorderRadius.circular(AmraustRadii.hero);

    if (ongoingHoliday != null) {
      final holiday = ongoingHoliday!;
      return AmraustCard(
        color: semantic.card,
        radius: AmraustRadii.hero,
        margin: EdgeInsets.zero,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        onTap: onHolidayTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AmraustHighlighterLabel(label: 'Holiday'),
            const SizedBox(height: 12),
            Text(
              holiday.name,
              style: AmraustText.style(
                size: 24,
                weight: FontWeight.w700,
                height: 1.15,
                color: semantic.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${holiday.dateLabel} · No regular classes today',
              style: AmraustText.style(
                size: 15,
                weight: FontWeight.w500,
                height: 1.35,
                color: semantic.inkMuted,
              ),
            ),
          ],
        ),
      );
    }

    if (currentClass != null) {
      final slot = currentClass!;
      final minsLeft = (slot.endMinutes - nowMinutes).clamp(0, 999);
      return Material(
        color: semantic.fill,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onRoutineTap,
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const AmraustHighlighterLabel(label: 'Now'),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        '$minsLeft min left',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AmraustText.style(
                          size: 16,
                          weight: FontWeight.w600,
                          height: 1.3,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  slot.courseTitle,
                  style: AmraustText.style(
                    size: 25,
                    weight: FontWeight.w700,
                    height: 1.14,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Text(
                        slot.timeRangeLabel,
                        maxLines: 2,
                        style: AmraustText.style(
                          size: 16,
                          weight: FontWeight.w500,
                          height: 1.2,
                          color: semantic.onFillMuted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.bottomRight,
                        child: Text(
                          slot.compactRoom,
                          maxLines: 1,
                          style: AmraustText.roomNow(color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (nextClassToday != null) {
      final slot = nextClassToday!;
      final minsUntil = (slot.startMinutes - nowMinutes).clamp(0, 999);
      final isSoon = minsUntil <= 15;
      return AmraustCard(
        color: semantic.card,
        radius: AmraustRadii.hero,
        margin: EdgeInsets.zero,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        onTap: onRoutineTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (isSoon)
                  const AmraustHighlighterLabel(label: 'Soon')
                else
                  Text(
                    'Up next',
                    style: AmraustText.style(
                      size: 15.5,
                      weight: FontWeight.w600,
                      height: 1.3,
                      color: semantic.action,
                    ),
                  ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    minsUntil <= 60
                        ? 'In $minsUntil min'
                        : 'Starts ${slot.startTimeLabel}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AmraustText.style(
                      size: 15.5,
                      weight: FontWeight.w600,
                      height: 1.3,
                      color: semantic.inkMuted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              slot.courseTitle,
              style: AmraustText.style(
                size: 24,
                weight: FontWeight.w700,
                height: 1.15,
                color: semantic.ink,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    slot.timeRangeLabel,
                    maxLines: 2,
                    style: AmraustText.style(
                      size: 16,
                      weight: FontWeight.w500,
                      height: 1.2,
                      color: semantic.inkMuted,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.bottomRight,
                    child: Text(
                      slot.compactRoom,
                      maxLines: 1,
                      style: AmraustText.roomNow(color: semantic.action),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    final headline = isRoutineLoading
        ? "Loading today's classes..."
        : (hasClassesToday ? 'All done for today' : 'No classes today');
    final subtitle = isRoutineLoading
        ? 'Checking your routine'
        : (nextClassHint ??
            (hasClassesToday
                ? 'Enjoy the rest of your day.'
                : 'Open Routine to view the full week.'));

    return AmraustCard(
      color: semantic.card,
      radius: AmraustRadii.hero,
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      onTap: onRoutineTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Today',
            style: AmraustText.style(
              size: 15,
              weight: FontWeight.w600,
              height: 1.3,
              color: semantic.inkMuted,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            headline,
            style: AmraustText.style(
              size: 24,
              weight: FontWeight.w700,
              height: 1.15,
              color: semantic.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: AmraustText.style(
              size: 15,
              weight: FontWeight.w400,
              height: 1.35,
              color: semantic.inkMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _TodayClassesList extends StatelessWidget {
  const _TodayClassesList({
    required this.title,
    required this.doneClasses,
    required this.upcomingClasses,
    required this.onRoutineTap,
  });

  final String title;
  final List<RoutineClass> doneClasses;
  final List<RoutineClass> upcomingClasses;
  final VoidCallback onRoutineTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AmraustSectionTitle(
          title: title,
          actionLabel: 'Routine',
          onActionTap: onRoutineTap,
          horizontalPadding: 0,
        ),
        for (final slot in doneClasses)
          AmraustRow(
            title: slot.courseTitle,
            subtitle: 'Done at ${slot.endTimeLabel}',
            titleColor: semantic.inkMuted,
            subtitleColor: semantic.inkMuted,
            padding: const EdgeInsets.symmetric(vertical: 9),
            borderRadius: BorderRadius.circular(AmraustRadii.tile),
            leading: AmraustLeadTile(
              primaryText: slot.compactRoom,
              muted: true,
            ),
            onTap: onRoutineTap,
          ),
        for (final slot in upcomingClasses)
          AmraustRow(
            title: slot.courseTitle,
            subtitle: slot.timeRangeLabel,
            padding: const EdgeInsets.symmetric(vertical: 9),
            borderRadius: BorderRadius.circular(AmraustRadii.tile),
            leading: AmraustLeadTile(primaryText: slot.compactRoom),
            onTap: onRoutineTap,
          ),
      ],
    );
  }
}

class _CountdownPairRow extends StatelessWidget {
  const _CountdownPairRow({
    required this.now,
    required this.nextQuiz,
    required this.nextExam,
    required this.onTap,
    this.totalUpcomingQuizzes = 0,
  });

  final DateTime now;
  final ScheduledQuiz? nextQuiz;
  final int totalUpcomingQuizzes;
  final AcademicExamEvent? nextExam;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _QuizCountdownTile(
              now: now,
              quiz: nextQuiz,
              totalQuizzes: totalUpcomingQuizzes,
              onTap: onTap,
            ),
          ),
          const SizedBox(width: AmraustSpacing.betweenCards),
          Expanded(
            child: _ExamCountdownTile(
              now: now,
              exam: nextExam,
              onTap: onTap,
            ),
          ),
        ],
      ),
    );
  }
}

int _calendarDaysUntil(DateTime target, DateTime now) {
  final start = DateTime(now.year, now.month, now.day);
  final end = DateTime(target.year, target.month, target.day);
  final diff = end.difference(start).inDays;
  return diff < 0 ? 0 : diff;
}

String _countdownLabel(int days) {
  if (days == 0) return 'Today';
  if (days == 1) return '1 day';
  return '$days days';
}

class _QuizCountdownTile extends StatelessWidget {
  const _QuizCountdownTile({
    required this.now,
    required this.quiz,
    required this.onTap,
    this.totalQuizzes = 0,
  });

  final DateTime now;
  final ScheduledQuiz? quiz;
  final int totalQuizzes;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final item = quiz;
    if (item == null) {
      return AmraustCard(
        color: semantic.card,
        radius: AmraustRadii.card,
        margin: EdgeInsets.zero,
        padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Quiz',
              style: AmraustText.style(
                size: 15,
                weight: FontWeight.w500,
                height: 1.3,
                color: semantic.inkMuted,
              ),
            ),
            const SizedBox(height: 7),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 5, 0, 2),
                child: Text(
                  'None',
                  style: AmraustText.style(
                    size: 28,
                    weight: FontWeight.w700,
                    width: 88,
                    height: 1.0,
                    color: semantic.inkMuted,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 9),
            Text(
              'Add a quiz',
              style: AmraustText.style(
                size: 16,
                weight: FontWeight.w600,
                height: 1.25,
                color: semantic.action,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              'Tap to schedule',
              style: AmraustText.style(
                size: 14.5,
                weight: FontWeight.w400,
                height: 1.35,
                color: semantic.inkMuted,
              ),
            ),
          ],
        ),
      );
    }

    final days = _calendarDaysUntil(item.dateTime, now);
    final urgent = days <= 7;
    return AmraustCard(
      color: semantic.card,
      radius: AmraustRadii.card,
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Quiz',
            style: AmraustText.style(
              size: 15,
              weight: FontWeight.w500,
              height: 1.3,
              color: semantic.inkMuted,
            ),
          ),
          const SizedBox(height: 7),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: urgent
                ? AmraustHighlighterLabel(
                    label: _countdownLabel(days),
                    large: true,
                  )
                : Padding(
                    padding: const EdgeInsets.fromLTRB(0, 5, 0, 2),
                    child: Text(
                      _countdownLabel(days),
                      style: AmraustText.countdownHome(color: semantic.ink),
                    ),
                  ),
          ),
          const SizedBox(height: 9),
          Text(
            item.subjectName,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AmraustText.style(
              size: 16,
              weight: FontWeight.w600,
              height: 1.25,
              color: semantic.ink,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            DateFormat('EEE d MMM').format(item.dateTime),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AmraustText.style(
              size: 14.5,
              weight: FontWeight.w400,
              height: 1.35,
              color: semantic.inkMuted,
            ),
          ),
          if (totalQuizzes > 1) ...[
            const Spacer(),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.bottomRight,
              child: Semantics(
                label: '$totalQuizzes upcoming quizzes total',
                child: Container(
                  key: const Key('home_quiz_total_badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: context.isDarkMode
                        ? semantic.raisedTile
                        : semantic.tint,
                    borderRadius: BorderRadius.circular(AmraustRadii.pill),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '$totalQuizzes quizzes',
                      maxLines: 1,
                      style: AmraustText.style(
                        size: 12.5,
                        weight: FontWeight.w700,
                        height: 1.2,
                        color: semantic.action,
                      ).copyWith(
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ExamCountdownTile extends StatelessWidget {
  const _ExamCountdownTile({
    required this.now,
    required this.exam,
    required this.onTap,
  });

  final DateTime now;
  final AcademicExamEvent? exam;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final item = exam;
    if (item == null) {
      return AmraustCard(
        color: semantic.card,
        radius: AmraustRadii.card,
        margin: EdgeInsets.zero,
        padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Exam',
              style: AmraustText.style(
                size: 15,
                weight: FontWeight.w500,
                height: 1.3,
                color: semantic.inkMuted,
              ),
            ),
            const SizedBox(height: 7),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 5, 0, 2),
                child: Text(
                  'None',
                  style: AmraustText.style(
                    size: 28,
                    weight: FontWeight.w700,
                    width: 88,
                    height: 1.0,
                    color: semantic.inkMuted,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 9),
            Text(
              'No exam dates',
              style: AmraustText.style(
                size: 16,
                weight: FontWeight.w600,
                height: 1.25,
                color: semantic.ink,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              'Check academic calendar',
              style: AmraustText.style(
                size: 14.5,
                weight: FontWeight.w400,
                height: 1.35,
                color: semantic.inkMuted,
              ),
            ),
          ],
        ),
      );
    }

    final days = _calendarDaysUntil(item.startDate, now);
    final urgent = days <= 7;
    return AmraustCard(
      color: semantic.card,
      radius: AmraustRadii.card,
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Exam',
            style: AmraustText.style(
              size: 15,
              weight: FontWeight.w500,
              height: 1.3,
              color: semantic.inkMuted,
            ),
          ),
          const SizedBox(height: 7),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: urgent
                ? AmraustHighlighterLabel(
                    label: _countdownLabel(days),
                    large: true,
                  )
                : Padding(
                    padding: const EdgeInsets.fromLTRB(0, 5, 0, 2),
                    child: Text(
                      _countdownLabel(days),
                      style: AmraustText.countdownHome(color: semantic.ink),
                    ),
                  ),
          ),
          const SizedBox(height: 9),
          Text(
            item.shortTitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AmraustText.style(
              size: 16,
              weight: FontWeight.w600,
              height: 1.25,
              color: semantic.ink,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            item.dateRangeLabel,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AmraustText.style(
              size: 14.5,
              weight: FontWeight.w400,
              height: 1.35,
              color: semantic.inkMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _ExamWeekHeroCard extends StatelessWidget {
  const _ExamWeekHeroCard({
    required this.exam,
    required this.now,
    required this.onTap,
  });

  final AcademicExamEvent exam;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final lower = exam.shortTitle.toLowerCase();
    final badgeLabel = lower.contains('final')
        ? 'Finals week'
        : (lower.contains('midterm') ? 'Midterm week' : 'Exam week');
    final totalDays = exam.totalSpanDays.clamp(1, 365);
    final currentDay = exam.currentOngoingDay(now).clamp(1, totalDays);
    final radius = BorderRadius.circular(AmraustRadii.hero);

    return Material(
      color: semantic.fill,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AmraustHighlighterLabel(label: badgeLabel),
              const SizedBox(height: 14),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'Day $currentDay of $totalDays',
                  maxLines: 1,
                  style: AmraustText.style(
                    size: 46,
                    weight: FontWeight.w800,
                    width: 86,
                    height: 1.0,
                    letterSpacing: -1.0,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Ends ${DateFormat('EEE d MMMM').format(exam.endDate)}. Good luck.',
                style: AmraustText.style(
                  size: 16,
                  weight: FontWeight.w500,
                  height: 1.3,
                  color: semantic.onFillMuted,
                ),
              ),
              const SizedBox(height: 14),
              if (totalDays <= 14)
                Row(
                  children: [
                    for (var i = 0; i < totalDays; i++) ...[
                      Expanded(
                        child: Container(
                          height: 8,
                          decoration: BoxDecoration(
                            color: i < currentDay
                                ? semantic.highlight
                                : Colors.white.withValues(alpha: 0.26),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                      if (i < totalDays - 1) const SizedBox(width: 6),
                    ],
                  ],
                )
              else
                Container(
                  height: 8,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.26),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: (currentDay / totalDays).clamp(0.0, 1.0),
                    child: Container(
                      height: 8,
                      decoration: BoxDecoration(
                        color: semantic.highlight,
                        borderRadius: BorderRadius.circular(4),
                      ),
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

class _AfterExamCard extends StatelessWidget {
  const _AfterExamCard({
    required this.ongoingExam,
    required this.nextExam,
    required this.now,
    required this.onTap,
  });

  final AcademicExamEvent ongoingExam;
  final AcademicExamEvent nextExam;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final days = _calendarDaysUntil(nextExam.startDate, now);
    final urgent = days <= 7;
    final afterLabel = ongoingExam.shortTitle.toLowerCase().contains('midterm')
        ? 'After midterms'
        : 'After exams';

    return AmraustCard(
      color: semantic.card,
      radius: AmraustRadii.card,
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            afterLabel,
            style: AmraustText.style(
              size: 15,
              weight: FontWeight.w500,
              height: 1.3,
              color: semantic.inkMuted,
            ),
          ),
          const SizedBox(height: 7),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: urgent
                ? AmraustHighlighterLabel(
                    label: _countdownLabel(days),
                    large: true,
                  )
                : Padding(
                    padding: const EdgeInsets.fromLTRB(0, 5, 0, 2),
                    child: Text(
                      _countdownLabel(days),
                      style: AmraustText.countdownHome(color: semantic.ink),
                    ),
                  ),
          ),
          const SizedBox(height: 9),
          Text(
            nextExam.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AmraustText.style(
              size: 16,
              weight: FontWeight.w600,
              height: 1.25,
              color: semantic.ink,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            nextExam.dateRangeLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AmraustText.style(
              size: 14.5,
              weight: FontWeight.w400,
              height: 1.35,
              color: semantic.inkMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _CgpaCreditsCard extends StatelessWidget {
  const _CgpaCreditsCard({
    required this.profile,
    required this.isUnlocked,
    required this.margin,
    required this.onTap,
    required this.onHideTap,
  });

  final StudentProfile profile;
  final bool isUnlocked;
  final EdgeInsetsGeometry margin;
  final VoidCallback onTap;
  final VoidCallback onHideTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final isDark = context.isDarkMode;
    final pillBg = isDark ? semantic.raisedTile : semantic.tint;
    final progressFill = isDark ? semantic.action : semantic.fill;

    return AmraustCard(
      color: semantic.card,
      radius: AmraustRadii.card,
      margin: margin,
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 17),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final pill = !isUnlocked
                  ? Material(
                      color: pillBg,
                      borderRadius: BorderRadius.circular(AmraustRadii.pill),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: onTap,
                        borderRadius: BorderRadius.circular(AmraustRadii.pill),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: AmraustSizes.smallButtonHeight,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(13, 0, 16, 0),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AmraustIcon(
                                  'lock',
                                  size: 19,
                                  color: semantic.action,
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  'Unlock',
                                  style: AmraustText.chip(
                                    color: semantic.action,
                                  ).copyWith(fontSize: 16),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    )
                  : Tooltip(
                      message: 'Hide CGPA',
                      child: Material(
                        color: pillBg,
                        borderRadius: BorderRadius.circular(AmraustRadii.pill),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: onHideTap,
                          borderRadius:
                              BorderRadius.circular(AmraustRadii.pill),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              minHeight: AmraustSizes.smallButtonHeight,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(13, 0, 16, 0),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AmraustIcon(
                                    'eye-off',
                                    size: 19,
                                    color: semantic.action,
                                  ),
                                  const SizedBox(width: 7),
                                  Text(
                                    'Hide',
                                    style: AmraustText.chip(
                                      color: semantic.action,
                                    ).copyWith(fontSize: 16),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );

              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'CGPA',
                            style: AmraustText.style(
                              size: 15,
                              weight: FontWeight.w500,
                              height: 1.3,
                              color: semantic.inkMuted,
                            ),
                          ),
                        ),
                        if (!isUnlocked)
                          Semantics(
                            key: const Key('home_cgpa_hidden_dots'),
                            label: 'Hidden',
                            child: SizedBox(
                              height: 37,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      for (var i = 0; i < 4; i++) ...[
                                        Container(
                                          width: 12,
                                          height: 12,
                                          decoration: BoxDecoration(
                                            color: semantic.ink,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        if (i < 3) const SizedBox(width: 7),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          )
                        else
                          SizedBox(
                            height: 37,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  profile.cgpa > 0
                                      ? profile.cgpa.toStringAsFixed(2)
                                      : '—',
                                  style: AmraustText.countdownHome(
                                    color: semantic.action,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: constraints.maxWidth * 0.62,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: pill,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Container(
            height: 8,
            decoration: BoxDecoration(
              color: semantic.progressTrack,
              borderRadius: BorderRadius.circular(4),
            ),
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: profile.creditCompletionRatio,
              child: Container(
                height: 8,
                decoration: BoxDecoration(
                  color: progressFill,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: profile.completedCredits.toStringAsFixed(1),
                  style: AmraustText.style(
                    size: 15,
                    weight: FontWeight.w600,
                    height: 1.3,
                    color: semantic.ink,
                  ),
                ),
                TextSpan(
                  text:
                      ' of ${profile.totalCredits.toStringAsFixed(0)} credits done',
                  style: AmraustText.style(
                    size: 15,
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
  }
}
