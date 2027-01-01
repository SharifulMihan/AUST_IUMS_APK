import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/storage/cgpa_pin_store.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../clubs/domain/club_models.dart';
import '../../clubs/presentation/clubs_providers.dart';
import '../../exams/domain/exam_models.dart';
import '../../holidays/domain/holiday_models.dart';
import '../../notifications/domain/student_messages.dart';
import '../../notifications/presentation/notifications_providers.dart';
import '../../notifications/presentation/student_notice_card.dart';
import '../../portal/presentation/iums_portal_screen.dart';
import '../../profile/presentation/profile_cgpa_card.dart';
import '../../shared/data/cached_iums_repository.dart';
import '../../shared/domain/models/routine_models.dart';
import '../../shared/domain/models/student_profile.dart';
import '../../update/presentation/app_update_sheet.dart';
import 'cgpa_pin_dialog.dart';
import 'home_banner_carousel.dart';


class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _refreshAll(WidgetRef ref) async {
    final repo = ref.read(iumsRepositoryProvider);
    final wasExpired =
        ref.read(iumsSessionStateProvider) == IumsSessionState.expired;
    Future<void>? messageRefreshFuture;
    if (!repo.isDemo) {
      final feed = ref.read(messageFeedProvider);
      if (feed != null) {
        messageRefreshFuture = feed
            .refresh(force: true)
            .timeout(const Duration(seconds: 3))
            .then((changed) {
          if (changed && ref.context.mounted) {
            ref.invalidate(studentMessagesProvider);
          }
        }).catchError((_) {});
      }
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
        ?messageRefreshFuture,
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

  Future<void> _unlockGuestCgpa(
    BuildContext context,
    WidgetRef ref,
    String studentId,
  ) async {
    if (ref.read(cgpaUnlockedProvider)) {
      context.push('/results');
      return;
    }
    final store = ref.read(cgpaPinStoreProvider);
    final demoPinHint =
        store is DemoCgpaPinStore ? store.currentDemoPin : null;
    final unlocked = await showCgpaPinModal(
      context: context,
      store: store,
      biometrics: ref.read(biometricAuthServiceProvider),
      studentId: studentId,
      demoPinHint: demoPinHint,
    );
    if (unlocked && context.mounted) {
      ref.read(cgpaUnlockedProvider.notifier).state = true;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visitedSections = ref.watch(visitedMoreSectionsProvider);
    final profileAsync = ref.watch(profileProvider);
    final photoBytes = ref.watch(profilePhotoProvider).valueOrNull;
    final paymentsAsync = ref.watch(paymentsProvider);
    final routineAsync = ref.watch(selectedRoutineProvider);
    final holidaysAsync = ref.watch(holidaysProvider);
    final unreadCount = ref.watch(totalUnreadNotificationsProvider);
    final followedPosters = ref.watch(followedPosterPostsProvider);
    final clubsMap = ref.watch(clubsMapProvider);
    final scheduledQuizzes = ref.watch(homeQuizzesProvider);
    final calendar = ref.watch(academicCalendarProvider).valueOrNull ??
        AcademicCalendar.empty;
    final availableUpdate = ref.watch(availableAppUpdateProvider);
    final session = ref.watch(appSessionProvider);
    final cgpaUnlocked = ref.watch(cgpaUnlockedProvider);
    final pinStore = ref.watch(cgpaPinStoreProvider);
    final demoPinHint =
        pinStore is DemoCgpaPinStore ? pinStore.currentDemoPin : null;
    final syncState = ref.watch(iumsSessionStateProvider);
    final lastSyncedAt = ref.watch(lastSyncedAtProvider);
    final now = ref.watch(todayClockProvider);
    final schedule = ref.watch(studentScheduleProvider);
    final homeNotice =
        session.isDemo ? null : ref.watch(activeHomeStudentNoticeProvider);
    final studentCards = <Widget>[
      if (homeNotice != null) ...[
        StudentNoticeCard(homeNotice),
        const SizedBox(height: AmraustSpacing.betweenCards),
      ],
    ];
    final scheduledHomeCards = ref.watch(activeScheduledHomeCardsProvider);

    final isTablet = context.isTablet;
    final isLargeTablet = context.isLargeTablet;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => _refreshAll(ref),
          child: Builder(
            builder: (context) {
              final profile = profileAsync.valueOrNull;
              final studentId = profile?.id ?? session.studentId;
              final payments = paymentsAsync.valueOrNull;
              final allClasses =
                  routineAsync.valueOrNull ?? const <RoutineClass>[];
              final holidayCalendar =
                  holidaysAsync.valueOrNull ?? HolidayCalendar.empty;

              final ongoingExam = calendar.majorExams
                  .where((e) => e.statusAt(now) == ExamStatus.ongoing)
                  .firstOrNull;
              final isExamWeek = !session.isDemo && ongoingExam != null;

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
                    final clubLocation = Uri(
                      path: '/clubs',
                      queryParameters: {'club': poster.clubId},
                    ).toString();
                    void openClub() => context.push(clubLocation);

                    return HomeBannerSlide(
                      id: 'club_poster_${poster.id}',
                      semanticLabel: '${poster.title}. Open ${posterClub.name}',
                      lightDots: true,
                      onTap: openClub,
                      builder: (_) => HomeClubPosterBannerContent(
                        post: poster,
                        club: posterClub,
                        onTap: openClub,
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
                    (syncState == IumsSessionState.expired ||
                     profileAsync.error is SessionExpiredFailure)) ...[
                  _HomeStatusBanner(
                    iconName: 'cloud-off',
                    title: 'Your IUMS session ended',
                    subtitle: _formatStaleSubtitle(lastSyncedAt, now),
                    onTap: () => _onSyncChipTap(
                      context,
                      ref,
                      studentId: studentId,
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
                if (profileAsync.hasError &&
                    profileAsync.error is! SessionExpiredFailure &&
                    syncState != IumsSessionState.expired)
                  _HomeStatusBanner(
                    iconName: 'cloud-off',
                    title: 'Could not load profile',
                    subtitle: 'Tap to retry.',
                    onTap: () => ref.invalidate(profileProvider),
                  ),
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

              final bannerWidget = bannerSlides.isEmpty
                  ? null
                  : HomeBannerCarousel(
                      slides: bannerSlides,
                      margin: EdgeInsets.zero,
                    );

              final guestCgpaCard = (session.isDemo && profile != null)
                  ? ProfileCgpaCard(
                      cardKey: const Key('home_guest_cgpa_card'),
                      profile: profile,
                      unlocked: cgpaUnlocked,
                      demoPinHint: demoPinHint,
                      onTap: () => _unlockGuestCgpa(context, ref, profile.id),
                      onHide: () =>
                          ref.read(cgpaUnlockedProvider.notifier).state = false,
                    )
                  : null;

              final greetingWidget = _HomeGreetingHeader(
                profile: profile,
                savedName: session.identity?.name,
                photoBytes: photoBytes,
                unreadCount: unreadCount,
                now: now,
                isExamWeek: isExamWeek,
                isLargeTablet: isLargeTablet,
                showProfileHint: studentId != null && !visitedSections.contains(
                  MoreExplorationSections.profileForStudent(studentId),
                ),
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
                    ...studentCards,
                    examWeekHero,
                    if (scheduledHomeCards.isNotEmpty) ...[
                      const SizedBox(height: AmraustSpacing.betweenCards),
                      ScheduledAnnouncementCard(
                        scheduledHomeCards.first,
                        onTap: () {
                          final top = scheduledHomeCards.first;
                          if (top.action != null) {
                            openStudentMessageRoute(context, top.action!);
                          } else {
                            unawaited(showScheduledMessageSheet(context, top));
                          }
                        },
                      ),
                    ],
                    if (afterExamCard != null) ...[
                      const SizedBox(height: AmraustSpacing.betweenCards),
                      afterExamCard,
                    ],
                    if (guestCgpaCard != null) ...[
                      const SizedBox(height: AmraustSpacing.betweenCards),
                      guestCgpaCard,
                    ],
                    if (!hasUrgentPayment && bannerWidget != null) ...[
                      const SizedBox(height: AmraustSpacing.betweenCards),
                      bannerWidget,
                    ],
                  ],
                  tabletLeftChildren: [
                    for (var i = 0; i < statusBanners.length; i++) ...[
                      statusBanners[i],
                      const SizedBox(height: AmraustSpacing.betweenCards),
                    ],
                    ...studentCards,
                    examWeekHero,
                    if (scheduledHomeCards.isNotEmpty) ...[
                      const SizedBox(height: AmraustSpacing.betweenCards),
                      ScheduledAnnouncementCard(
                        scheduledHomeCards.first,
                        onTap: () {
                          final top = scheduledHomeCards.first;
                          if (top.action != null) {
                            openStudentMessageRoute(context, top.action!);
                          } else {
                            unawaited(showScheduledMessageSheet(context, top));
                          }
                        },
                      ),
                    ],
                    if (afterExamCard != null) ...[
                      const SizedBox(height: AmraustSpacing.betweenCards),
                      afterExamCard,
                    ],
                  ],
                  tabletRightChildren: [
                    if (guestCgpaCard != null) ...[
                      guestCgpaCard,
                      const SizedBox(height: AmraustSpacing.betweenCards),
                    ],
                    if (bannerWidget != null) ...[
                      bannerWidget,
                      const SizedBox(height: AmraustSpacing.betweenCards),
                    ],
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

              final isGuestRoutineShowcase =
                  session.isDemo && allClasses.isNotEmpty;
              List<RoutineClass> effectiveTodayClasses = todayClasses;
              int effectiveNowMinutes = nowMinutes;
              RoutineClass? effectiveCurrentClass = currentClass;
              List<RoutineClass> effectiveUpcomingToday = upcomingToday;
              List<RoutineClass> effectiveDoneToday = doneToday;
              if (isGuestRoutineShowcase) {
                if (effectiveTodayClasses.isEmpty) {
                  final saturdayClasses = allClasses
                      .where((c) => c.dayIndex == 0)
                      .toList()
                    ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
                  if (saturdayClasses.isNotEmpty) {
                    effectiveTodayClasses = saturdayClasses;
                  } else {
                    final fallbackDay = allClasses
                        .map((c) => c.dayIndex)
                        .reduce((a, b) => a < b ? a : b);
                    effectiveTodayClasses = allClasses
                        .where((c) => c.dayIndex == fallbackDay)
                        .toList()
                      ..sort(
                        (a, b) => a.startMinutes.compareTo(b.startMinutes),
                      );
                  }
                }
                if (todayClasses.isEmpty ||
                    (currentClass == null && upcomingToday.isEmpty)) {
                  final first = effectiveTodayClasses.first;
                  effectiveNowMinutes = (first.startMinutes + 15)
                      .clamp(first.startMinutes, first.endMinutes - 1);
                }
                effectiveCurrentClass = effectiveTodayClasses
                    .where(
                      (c) =>
                          effectiveNowMinutes >= c.startMinutes &&
                          effectiveNowMinutes < c.endMinutes,
                    )
                    .firstOrNull;
                effectiveUpcomingToday = effectiveTodayClasses
                    .where((c) => c.startMinutes > effectiveNowMinutes)
                    .toList(growable: false);
                effectiveDoneToday = effectiveTodayClasses
                    .where((c) => c.endMinutes <= effectiveNowMinutes)
                    .toList(growable: false);
              }

              final nextClassHint = _findNextClassHint(allClasses, now, holidayCalendar);

              final afterClassNotice =
                  homeNotice == null &&
                          doneToday.isNotEmpty &&
                          doneToday.length == todayClasses.length
                      ? schedule?.messages.afterClassNotice(now)
                      : null;
              final heroNotice = afterClassNotice != null &&
                      afterClassNotice.showsOnHomeCard
                  ? afterClassNotice
                  : null;

              final heroCard = _TodayHeroCard(
                adviceNotice: session.isDemo ? null : heroNotice,
                scheduledCards: session.isDemo
                    ? const <ResolvedScheduledMessage>[]
                    : scheduledHomeCards,
                ongoingHoliday: session.isDemo ? null : ongoingHoliday,
                currentClass: effectiveCurrentClass,
                nextClassToday: effectiveUpcomingToday.firstOrNull,
                hasClassesToday: effectiveTodayClasses.isNotEmpty,
                routineUnavailable: routineAsync.hasError && !routineAsync.hasValue,
                isRoutineLoading:
                    routineAsync.isLoading && !routineAsync.hasValue,
                nowMinutes: effectiveNowMinutes,
                nextClassHint: nextClassHint,
                onRoutineTap: () => context.go('/routine'),
                onHolidayTap: () => context.push('/holidays'),
                onActionTap: (route) => openStudentMessageRoute(context, route),
              );

              final listUpcoming = effectiveCurrentClass != null
                  ? effectiveUpcomingToday
                  : (effectiveUpcomingToday.length > 1
                      ? effectiveUpcomingToday.sublist(1)
                      : const <RoutineClass>[]);
              final listDone =
                  isLargeTablet ? effectiveDoneToday : const <RoutineClass>[];

              final todayListSection = ((session.isDemo ||
                          ongoingHoliday == null) &&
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
                  ...studentCards,
                  heroCard,
                  ?todayListSection,
                  const SizedBox(height: 20),
                  countdownRow,
                  if (guestCgpaCard != null) ...[
                    const SizedBox(height: AmraustSpacing.betweenCards),
                    guestCgpaCard,
                  ],
                  if (!hasUrgentPayment && bannerWidget != null) ...[
                    const SizedBox(height: AmraustSpacing.betweenCards),
                    bannerWidget,
                  ],
                ],
                tabletLeftChildren: [
                  for (var i = 0; i < statusBanners.length; i++) ...[
                    statusBanners[i],
                    const SizedBox(height: AmraustSpacing.betweenCards),
                  ],
                  ...studentCards,
                  heroCard,
                  ?todayListSection,
                ],
                tabletRightChildren: [
                  countdownRow,
                  if (guestCgpaCard != null) ...[
                    const SizedBox(height: AmraustSpacing.betweenCards),
                    guestCgpaCard,
                  ],
                  if (bannerWidget != null) ...[
                    const SizedBox(height: AmraustSpacing.betweenCards),
                    bannerWidget,
                  ],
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

  String? _findNextClassHint(
    List<RoutineClass> allClasses,
    DateTime now,
    HolidayCalendar calendar,
  ) {
    if (allClasses.isEmpty) return null;
    final todayIdx = RoutineClass.dayIndexFromDateTime(now);
    for (var offset = 1; offset <= 7; offset++) {
      final date = DateTime(now.year, now.month, now.day + offset);
      if (calendar.holidays.any((h) => h.isOngoingOn(date))) continue;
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
    required this.savedName,
    required this.photoBytes,
    required this.unreadCount,
    required this.now,
    required this.isExamWeek,
    required this.isLargeTablet,
    required this.showProfileHint,
    required this.onNoticesTap,
    required this.onProfileTap,
  });

  final StudentProfile? profile;
  final String? savedName;
  final Uint8List? photoBytes;
  final int unreadCount;
  final DateTime now;
  final bool isExamWeek;
  final bool isLargeTablet;
  final bool showProfileHint;
  final VoidCallback onNoticesTap;
  final VoidCallback onProfileTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final profile = this.profile;
    final shortName = profile == null
        ? (savedName ?? '').trim()
        : profile.shortName.trim().isNotEmpty ? profile.shortName.trim() : profile.name;
    final title = isExamWeek
        ? DateFormat('EEEE').format(now)
        : shortName.isEmpty ? 'Welcome' : 'Hi, $shortName';
    final subtitle = isExamWeek
        ? DateFormat('d MMMM').format(now)
        : DateFormat('EEEE d MMMM').format(now);
    final avatarSize = (isLargeTablet ? 44.0 : 40.0) * 1.2;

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
          label: showProfileHint ? 'Your profile, explore profile and CGPA' : 'Your profile',
          child: Tooltip(
            message: 'Your profile',
            child: InkWell(
              onTap: onProfileTap,
              customBorder: const CircleBorder(),
              child: SizedBox(
                width: avatarSize,
                height: avatarSize,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                  Container(
                    key: const Key('home_profile_avatar'),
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
                            cacheWidth: (avatarSize * MediaQuery.devicePixelRatioOf(context)).ceil(),
                            width: avatarSize,
                            height: avatarSize,
                            fit: BoxFit.cover,
                          )
                        : Text(
                            profile?.initials ?? (shortName.isEmpty ? '' : shortName.characters.first.toUpperCase()),
                            style: AmraustText.style(
                              size: (isLargeTablet ? 18 : 16) * 1.2,
                              weight: FontWeight.w700,
                              height: 1.0,
                              color: semantic.action,
                            ),
                          ),
                  ),
                    if (showProfileHint)
                      Positioned(
                        top: 0,
                        left: 0,
                        child: Container(
                          key: const Key('home_profile_hint_dot'),
                          width: 11,
                          height: 11,
                          decoration: BoxDecoration(
                            color: semantic.highlight,
                            shape: BoxShape.circle,
                            border: Border.all(color: semantic.canvas, width: 2),
                          ),
                        ),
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

class _TodayHeroCard extends StatefulWidget {
  const _TodayHeroCard({
    required this.adviceNotice,
    required this.scheduledCards,
    required this.ongoingHoliday,
    required this.currentClass,
    required this.nextClassToday,
    required this.hasClassesToday,
    required this.isRoutineLoading,
    required this.routineUnavailable,
    required this.nowMinutes,
    required this.nextClassHint,
    required this.onRoutineTap,
    required this.onHolidayTap,
    required this.onActionTap,
  });

  final StudentNotice? adviceNotice;
  final List<ResolvedScheduledMessage> scheduledCards;
  final AustHoliday? ongoingHoliday;
  final RoutineClass? currentClass;
  final RoutineClass? nextClassToday;
  final bool hasClassesToday;
  final bool isRoutineLoading;
  final bool routineUnavailable;
  final int nowMinutes;
  final String? nextClassHint;
  final VoidCallback onRoutineTap;
  final VoidCallback onHolidayTap;
  final void Function(String route) onActionTap;

  @override
  State<_TodayHeroCard> createState() => _TodayHeroCardState();
}

class _TodayHeroCardState extends State<_TodayHeroCard> {
  int _cardIndex = 0;

  Widget _buildPagerControls(AppSemanticColors semantic, int count, int active) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          label: 'Previous message',
          child: InkWell(
            borderRadius: BorderRadius.circular(AmraustRadii.pill),
            onTap: () => setState(() {
              _cardIndex = (active - 1 + count) % count;
            }),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: AmraustIcon('back', size: 15, color: semantic.action),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            '${active + 1}/$count',
            style: AmraustText.style(
              size: 13,
              weight: FontWeight.w700,
              height: 1.2,
              color: semantic.inkMuted,
            ),
          ),
        ),
        Semantics(
          button: true,
          label: 'Next message',
          child: InkWell(
            borderRadius: BorderRadius.circular(AmraustRadii.pill),
            onTap: () => setState(() {
              _cardIndex = (active + 1) % count;
            }),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: AmraustIcon(
                'chevron-right',
                size: 15,
                color: semantic.action,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildScheduledCard({
    required AppSemanticColors semantic,
    required String rightLabel,
    required VoidCallback fallbackTap,
    required bool isHoliday,
  }) {
    final cards = widget.scheduledCards;
    final active = _cardIndex.clamp(0, cards.length - 1);
    final card = cards[active];
    final (badge, cardColor, leadingIcon) = isHoliday
        ? (
            'Holiday',
            card.style == StudentMessageStyle.important
                ? semantic.tint
                : semantic.card,
            card.style == StudentMessageStyle.celebration ? 'sun' : null,
          )
        : switch (card.style) {
            StudentMessageStyle.important => ('Update', semantic.tint, null),
            StudentMessageStyle.celebration => ('Special', semantic.card, 'sun'),
            StudentMessageStyle.normal => ('Today', semantic.card, null),
          };
    final actionRoute = card.action;

    return AmraustCard(
      key: const Key('home_today_scheduled_card'),
      color: cardColor,
      radius: AmraustRadii.hero,
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      onTap: actionRoute != null
          ? () => widget.onActionTap(actionRoute)
          : fallbackTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AmraustHighlighterLabel(label: badge),
              if (leadingIcon != null) ...[
                const SizedBox(width: 6),
                AmraustIcon(leadingIcon, size: 17, color: semantic.action),
              ],
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  rightLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: AmraustText.style(
                    size: 14.5,
                    weight: FontWeight.w500,
                    color: semantic.inkMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            card.title,
            style: AmraustText.style(
              size: 23,
              weight: FontWeight.w700,
              height: 1.15,
              color: semantic.ink,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            card.body,
            style: AmraustText.style(
              size: 16,
              height: 1.3,
              color: semantic.inkMuted,
            ),
          ),
          if (actionRoute != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Flexible(
                  child: Text(
                    studentMessageActionLabel(actionRoute),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AmraustText.style(
                      size: 14.5,
                      weight: FontWeight.w600,
                      height: 1.25,
                      color: semantic.action,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                AmraustIcon('chevron-right', size: 16, color: semantic.action),
              ],
            ),
          ],
          if ((!isHoliday && widget.nextClassHint != null) ||
              cards.length > 1) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                if (!isHoliday && widget.nextClassHint != null)
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AmraustRadii.tile),
                      onTap: widget.onRoutineTap,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            AmraustIcon(
                              'routine-calendar',
                              size: 17,
                              color: semantic.action,
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                widget.nextClassHint!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AmraustText.style(
                                  size: 14.5,
                                  weight: FontWeight.w600,
                                  height: 1.25,
                                  color: semantic.action,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  const Spacer(),
                if (cards.length > 1) ...[
                  const SizedBox(width: 8),
                  _buildPagerControls(semantic, cards.length, active),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final radius = BorderRadius.circular(AmraustRadii.hero);
    final ongoingHoliday = widget.ongoingHoliday;
    final currentClass = widget.currentClass;
    final nextClassToday = widget.nextClassToday;
    final hasClassesToday = widget.hasClassesToday;
    final isRoutineLoading = widget.isRoutineLoading;
    final routineUnavailable = widget.routineUnavailable;
    final nowMinutes = widget.nowMinutes;
    final nextClassHint = widget.nextClassHint;
    final onRoutineTap = widget.onRoutineTap;
    final onHolidayTap = widget.onHolidayTap;
    final adviceNotice = widget.adviceNotice;

    if (ongoingHoliday != null) {
      final holiday = ongoingHoliday;
      if (widget.scheduledCards.isNotEmpty) {
        return _buildScheduledCard(
          semantic: semantic,
          rightLabel: holiday.name,
          fallbackTap: onHolidayTap,
          isHoliday: true,
        );
      }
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
      final slot = currentClass;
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
                _HomeClassDetails(slot: slot),
              ],
            ),
          ),
        ),
      );
    }

    if (nextClassToday != null) {
      final slot = nextClassToday;
      final minsUntil = (slot.startMinutes - nowMinutes).clamp(0, 999);
      final isSoon = minsUntil <= 15;
      return AmraustCard(
        key: const Key('home_up_next_card'),
        color: AmraustPalette.fillLight,
        radius: AmraustRadii.hero,
        margin: EdgeInsets.zero,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 15),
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
                      size: 14,
                      weight: FontWeight.w600,
                      height: 1.3,
                      color: semantic.onFillMuted,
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
                      size: 14,
                      weight: FontWeight.w600,
                      height: 1.3,
                      color: semantic.onFillMuted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            Text(
              slot.courseTitle,
              style: AmraustText.style(
                size: 22,
                weight: FontWeight.w700,
                height: 1.15,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            _HomeClassDetails(slot: slot),
          ],
        ),
      );
    }

    final headline = routineUnavailable
        ? 'Routine unavailable'
        : isRoutineLoading
        ? "Loading today's classes..."
        : (hasClassesToday ? 'All done for today' : 'No classes today');
    if (!routineUnavailable &&
        !isRoutineLoading &&
        widget.scheduledCards.isNotEmpty) {
      return _buildScheduledCard(
        semantic: semantic,
        rightLabel: headline,
        fallbackTap: onRoutineTap,
        isHoliday: false,
      );
    }
    final notice = adviceNotice;
    if (!routineUnavailable && !isRoutineLoading && notice != null) {
      final illustration = studentCardStyle(notice);
      final background = illustration?.background(context) ?? semantic.card;
      final (badge, cardColor) = switch (notice.style) {
        StudentMessageStyle.important => ('Update', semantic.tint),
        StudentMessageStyle.celebration => ('Special', background),
        StudentMessageStyle.normal => ('Today', background),
      };
      final actionRoute = notice.action;
      return AmraustCard(
        key: const Key('home_today_advice'),
        color: cardColor,
        radius: AmraustRadii.hero,
        margin: EdgeInsets.zero,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        onTap: actionRoute != null
            ? () => widget.onActionTap(actionRoute)
            : onRoutineTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AmraustHighlighterLabel(label: badge),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    headline,
                    textAlign: TextAlign.end,
                    style: AmraustText.style(
                      size: 15,
                      weight: FontWeight.w500,
                      color: semantic.inkMuted,
                    ),
                  ),
                ),
                if (illustration != null) ...[
                  const SizedBox(width: 8),
                  illustration.illustrationWidget(),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Text(
              notice.message.title,
              style: AmraustText.style(
                size: 23,
                weight: FontWeight.w700,
                height: 1.15,
                color: semantic.ink,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              notice.message.body,
              style: AmraustText.style(
                size: 16,
                height: 1.3,
                color: semantic.inkMuted,
              ),
            ),
            if (nextClassHint != null) ...[
              const SizedBox(height: 14),
              InkWell(
                borderRadius: BorderRadius.circular(AmraustRadii.tile),
                onTap: onRoutineTap,
                child: Row(
                  children: [
                    AmraustIcon(
                      'routine-calendar',
                      size: 17,
                      color: semantic.action,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        nextClassHint,
                        style: AmraustText.style(
                          size: 15,
                          weight: FontWeight.w600,
                          height: 1.25,
                          color: semantic.action,
                        ),
                      ),
                    ),
                    AmraustIcon(
                      'chevron-right',
                      size: 17,
                      color: semantic.action,
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      );
    }
    final subtitle = routineUnavailable
        ? 'Open Routine to retry.'
        : isRoutineLoading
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

class _HomeClassDetails extends StatelessWidget {
  const _HomeClassDetails({required this.slot});

  final RoutineClass slot;

  @override
  Widget build(BuildContext context) {
    final room = slot.compactRoom;
    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: ClassTimeBadge(label: slot.timeRangeLabel, onGreen: true),
          ),
        ),
        if (room.isNotEmpty) ...[
          const SizedBox(width: 12),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                room,
                maxLines: 1,
                style: AmraustText.roomNow(color: context.semantic.onFill),
              ),
            ),
          ),
        ],
      ],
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
          topPadding: 10,
          onActionTap: onRoutineTap,
          horizontalPadding: 0,
        ),
        if (upcomingClasses.isNotEmpty)
          _UpcomingClassesRow(slots: upcomingClasses, onTap: onRoutineTap),
        if (upcomingClasses.isNotEmpty && doneClasses.isNotEmpty)
          const SizedBox(height: 8),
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
      ],
    );
  }
}

class _UpcomingClassesRow extends StatefulWidget {
  const _UpcomingClassesRow({required this.slots, required this.onTap});

  final List<RoutineClass> slots;
  final VoidCallback onTap;

  @override
  State<_UpcomingClassesRow> createState() => _UpcomingClassesRowState();
}

class _UpcomingClassesRowState extends State<_UpcomingClassesRow> {
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final minimumWidth = MediaQuery.textScalerOf(context).scale(90);
    const gap = 6.0;
    const extraCardWidth = 10.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth;
        final columns = ((available + gap) / (minimumWidth + gap))
            .floor()
            .clamp(1, 4);
        final baseCardWidth = (available - gap * (columns - 1)) / columns;
        final cardWidth = (baseCardWidth + extraCardWidth).clamp(0.0, available);
        final cardCount = widget.slots.length;
        final needsScroll = cardCount * cardWidth + (cardCount - 1) * gap >
            available;

        final row = SingleChildScrollView(
          key: const Key('home_upcoming_classes_row'),
          controller: _scrollController,
          scrollDirection: Axis.horizontal,
          primary: false,
          padding: needsScroll ? const EdgeInsets.only(bottom: 5) : null,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, slot) in widget.slots.indexed) ...[
                  if (index > 0) const SizedBox(width: gap),
                  SizedBox(
                    width: cardWidth,
                    child: _UpcomingClassCard(slot: slot, onTap: widget.onTap),
                  ),
                ],
              ],
            ),
          ),
        );
        return Scrollbar(
          controller: _scrollController,
          thumbVisibility: needsScroll,
          thickness: 2,
          child: row,
        );
      },
    );
  }
}

class _UpcomingClassCard extends StatelessWidget {
  const _UpcomingClassCard({required this.slot, required this.onTap});

  final RoutineClass slot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final room = slot.compactRoom;
    return AmraustCard(
      margin: EdgeInsets.zero,
      radius: AmraustRadii.tile,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      onTap: onTap,
      semanticLabel: [
        slot.courseTitle,
        slot.timeRangeLabel,
        if (room.isNotEmpty) 'Room $room',
      ].join(', '),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (room.isNotEmpty) ...[
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      room,
                      maxLines: 1,
                      style: AmraustText.style(
                        size: 17,
                        height: 1.0,
                        weight: FontWeight.w800,
                        color: semantic.action,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                ],
                Text(
                  slot.courseTitle,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: AmraustText.style(
                    size: 12.5,
                    width: 94,
                    height: 1.15,
                    weight: FontWeight.w700,
                    color: semantic.ink,
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: ClassTimeBadge(
                label: slot.timeRangeLabel,
                size: ClassTimeBadgeSize.compact,
              ),
            ),
          ],
        ),
      ),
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
    final quiz = nextQuiz;
    final exam = nextExam;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _CompactCountdownTile(
              label: 'Quiz',
              days: quiz == null ? null : _calendarDaysUntil(quiz.dateTime, now),
              title: quiz?.subjectName ?? 'Add a quiz',
              detail: quiz == null
                  ? 'Tap to schedule'
                  : DateFormat('EEE d MMM').format(quiz.dateTime),
              quizCount: totalUpcomingQuizzes,
              titleIsAction: quiz == null,
              onTap: onTap,
            ),
          ),
          const SizedBox(width: AmraustSpacing.betweenCards),
          Expanded(
            child: _CompactCountdownTile(
              label: 'Exam',
              days: exam == null ? null : _calendarDaysUntil(exam.startDate, now),
              title: exam?.shortTitle ?? 'No exam dates',
              detail: exam?.dateRangeLabel ?? 'Check academic calendar',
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

class _CompactCountdownTile extends StatelessWidget {
  const _CompactCountdownTile({
    required this.label,
    required this.days,
    required this.title,
    required this.detail,
    required this.onTap,
    this.quizCount,
    this.titleIsAction = false,
  });

  final String label;
  final int? days;
  final String title;
  final String detail;
  final VoidCallback onTap;
  final int? quizCount;
  final bool titleIsAction;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final days = this.days;
    final count = quizCount;
    final quizLabel = count == 1 ? 'quiz' : 'quizzes';
    final metric = days == null ? 'None' : _countdownLabel(days);
    final metricStyle = AmraustText.style(
      size: 25,
      weight: FontWeight.w800,
      width: 88,
      height: 1,
      color: days == null ? semantic.inkMuted : semantic.ink,
    );
    final labelStyle = AmraustText.style(
      size: 12.5,
      height: 1.2,
      color: semantic.inkMuted,
    );

    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AmraustRadii.card),
        border: Border.all(color: semantic.hairline),
      ),
      child: AmraustCard(
        color: semantic.surface,
        margin: EdgeInsets.zero,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(label, style: labelStyle),
                if (count != null) ...[
                  const SizedBox(width: 6),
                  Flexible(
                    child: Semantics(
                      label: '$count upcoming $quizLabel',
                      excludeSemantics: true,
                      child: Container(
                        key: const Key('home_quiz_total_badge'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: semantic.fill,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '$count $quizLabel',
                          style: AmraustText.style(
                            size: 13,
                            weight: FontWeight.w800,
                            height: 1.15,
                            color: semantic.onFill,
                            tabular: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: days != null && days <= 7
                  ? AmraustHighlighterLabel(
                      label: metric,
                      large: true,
                      style: metricStyle,
                      padding: const EdgeInsets.fromLTRB(7, 3, 7, 1),
                    )
                  : Padding(
                      padding: const EdgeInsets.only(top: 3, bottom: 1),
                      child: Text(metric, style: metricStyle),
                    ),
            ),
            const SizedBox(height: 5),
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AmraustText.style(
                size: 14,
                weight: FontWeight.w600,
                height: 1.15,
                color: titleIsAction ? semantic.action : semantic.ink,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              detail,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AmraustText.style(
                size: 12,
                height: 1.2,
                color: semantic.inkMuted,
              ),
            ),
          ],
        ),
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
