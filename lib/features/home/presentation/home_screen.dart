import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/errors/app_failure.dart';
import '../../../design/components/hero_metric_card.dart';
import '../../../design/components/section_header.dart';
import '../../../design/components/state_views.dart';
import '../../../design/components/status_banner.dart';
import '../../../design/components/student_avatar.dart';
import '../../../design/components/sync_status_chip.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../exams/domain/exam_models.dart';
import '../../exams/presentation/exam_countdown_card.dart';
import '../../portal/presentation/iums_portal_screen.dart';
import '../../quizzes/presentation/shared_quiz_actions.dart';
import '../../shared/data/cached_iums_repository.dart';
import '../../shared/domain/models/student_profile.dart';
import '../../update/presentation/app_update_sheet.dart';
import 'cgpa_pin_dialog.dart';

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
    final unreadCount = ref.watch(unreadNoticeCountProvider);
    final scheduledQuizzes = ref.watch(homeQuizzesProvider);
    final calendar = ref.watch(academicCalendarProvider).valueOrNull ??
        AustAcademicCalendar.defaultCalendar;
    final isCgpaUnlocked = ref.watch(cgpaUnlockedProvider);
    final availableUpdate = ref.watch(availableAppUpdateProvider);
    final session = ref.watch(appSessionProvider);
    final syncState = ref.watch(iumsSessionStateProvider);
    final lastSyncedAt = ref.watch(lastSyncedAtProvider);

    final now = DateTime.now();
    final currencyFmt = NumberFormat('#,##0', 'en_US');

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWideTablet = constraints.maxWidth >= 840;
            return RefreshIndicator(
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
              final academicCalendar =
                  ref.watch(academicCalendarProvider).valueOrNull ??
                      AustAcademicCalendar.defaultCalendar;
              final countdownTimeline = academicCalendar.buildHomeTimeline(
                now: now,
                quizzes: scheduledQuizzes,
              );

              final showSyncChip = !session.isDemo &&
                  (syncState != IumsSessionState.active ||
                      lastSyncedAt != null);

              final kpiSection = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (showSyncChip) ...[
                    SyncStatusChip(
                      sessionState: syncState,
                      lastSyncedAt: lastSyncedAt,
                      now: now,
                      onTap: () => _onSyncChipTap(
                        context,
                        ref,
                        studentId: profile.id,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  if (availableUpdate != null) ...[
                    StatusBanner(
                      tone: BannerTone.info,
                      icon: Icons.system_update_rounded,
                      title:
                          'Update Available (${availableUpdate.version.displayLabel})',
                      subtitle: 'Tap to download and install the latest version',
                      onTap: () => showAppUpdateSheet(
                        context: context,
                        service: ref.read(appUpdateServiceProvider),
                        update: availableUpdate,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  if (payments != null && payments.hasDues) ...[
                    StatusBanner(
                      tone: BannerTone.warning,
                      icon: Icons.account_balance_wallet_outlined,
                      title:
                          '৳${currencyFmt.format(payments.totalDueBdt)} Tuition Due',
                      subtitle: payments.nextDeadlineLabel != null
                          ? 'Deadline: ${payments.nextDeadlineLabel} · Tap to view ledger'
                          : 'Tap to inspect tuition details',
                      onTap: () => context.push('/payments'),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: HeroMetricCard(
                            label: 'CGPA',
                            value: !isCgpaUnlocked
                                ? '• • • •'
                                : (profile.cgpa > 0
                                    ? profile.cgpa.toStringAsFixed(2)
                                    : '—'),
                            deltaLabel: isCgpaUnlocked && profile.cgpaDelta != 0
                                ? '${profile.cgpaDelta > 0 ? '+' : ''}${profile.cgpaDelta.toStringAsFixed(2)}'
                                : null,
                            deltaPositive: profile.cgpaDelta >= 0,
                            subtitle: !isCgpaUnlocked
                                ? 'Tap to unlock'
                                : (profile.cgpaDelta > 0
                                    ? 'Up from last sem.'
                                    : profile.standing),
                            progress: isCgpaUnlocked && profile.cgpa > 0
                                ? (profile.cgpa / 4.0).clamp(0.0, 1.0)
                                : 0.0,
                            icon: Icons.insights_rounded,
                            highlighted: true,
                            headerTrailing: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                if (isCgpaUnlocked) {
                                  ref.read(cgpaUnlockedProvider.notifier).state =
                                      false;
                                } else {
                                  _onCgpaCardTap(context, ref, profile.id);
                                }
                              },
                              child: Padding(
                                padding: const EdgeInsets.only(left: 4),
                                child: Tooltip(
                                  message: isCgpaUnlocked
                                      ? 'Hide CGPA'
                                      : 'Locked CGPA',
                                  child: Icon(
                                    isCgpaUnlocked
                                        ? Icons.visibility_off_outlined
                                        : Icons.lock_outline_rounded,
                                    size: 16,
                                    color: Colors.white.withValues(alpha: 0.85),
                                  ),
                                ),
                              ),
                            ),
                            onTap: () =>
                                _onCgpaCardTap(context, ref, profile.id),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: HeroMetricCard(
                            label: 'Credits Done',
                            value: profile.completedCredits.toStringAsFixed(1),
                            subtitle:
                                'of ${profile.totalCredits.toStringAsFixed(0)} required',
                            progress: profile.creditCompletionRatio,
                            icon: Icons.school_outlined,
                            accentColor: context.colors.primary,
                            onTap: () => context.go('/results'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );

              final countdownSection = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionHeader(
                    title: 'Exam & Quiz Countdown',
                    countLabel: '${countdownTimeline.length}',
                    actionLabel: 'All Exams',
                    onActionTap: () => context.push('/exams'),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  if (countdownTimeline.isEmpty)
                    const EmptyStateView(
                      icon: Icons.event_available_outlined,
                      title: 'No upcoming exams',
                      message:
                          'Tap "All Exams" to schedule a custom quiz countdown.',
                    )
                  else
                    for (var i = 0; i < countdownTimeline.length; i++) ...[
                      switch (countdownTimeline[i]) {
                        MajorExamCountdownItem(:final exam) =>
                          MajorExamCountdownCard(
                            exam: exam,
                            termLabel: calendar.termLabel,
                            onTap: () => context.push('/exams'),
                          ),
                        QuizCountdownItem(:final quiz) => QuizCountdownCard(
                            quiz: quiz,
                            onTap: () => context.push('/exams'),
                            onTogglePin: quiz.isShared
                                ? () => SharedQuizActions.togglePin(
                                      context,
                                      ref,
                                      quiz,
                                    )
                                : null,
                            onHide: quiz.isShared
                                ? () => SharedQuizActions.hideWithUndo(
                                      context,
                                      ref,
                                      quiz,
                                    )
                                : null,
                            onReport: quiz.isShared && !quiz.isMine
                                ? () => SharedQuizActions.reportQuiz(
                                      context,
                                      ref,
                                      quiz,
                                    )
                                : null,
                            onWithdraw: quiz.isShared && quiz.isMine
                                ? () => SharedQuizActions.withdrawForEveryone(
                                      context,
                                      ref,
                                      quiz,
                                    )
                                : null,
                          ),
                      },
                      if (i < countdownTimeline.length - 1)
                        const SizedBox(height: AppSpacing.sm),
                    ],
                ],
              );

              return AdaptiveContent(
                maxWidth: 1080,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    isWideTablet ? AppSpacing.lg : AppSpacing.md,
                    AppSpacing.md,
                    isWideTablet ? AppSpacing.lg : AppSpacing.md,
                    AppSpacing.xxl,
                  ),
                  children: [
                    // Executive Slate-Emerald student identity header
                    _HomeStudentHeader(
                      profile: profile,
                      photoBytes: photoBytes,
                      unreadCount: unreadCount,
                      isWideTablet: isWideTablet,
                      onNoticesTap: () => context.push('/notices'),
                      onProfileTap: () => context.push('/profile'),
                    ),
                    const SizedBox(height: AppSpacing.md),

                    if (isWideTablet)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 5, child: kpiSection),
                          const SizedBox(width: AppSpacing.lg),
                          Expanded(flex: 6, child: countdownSection),
                        ],
                      )
                    else ...[
                      kpiSection,
                      const SizedBox(height: AppSpacing.lg),
                      countdownSection,
                    ],
                  ],
                ),
              );
            },
          ),
            );
          },
        ),
      ),
    );
  }
}

class _HomeStudentHeader extends StatelessWidget {
  const _HomeStudentHeader({
    required this.profile,
    required this.photoBytes,
    required this.unreadCount,
    required this.isWideTablet,
    required this.onNoticesTap,
    required this.onProfileTap,
  });

  final StudentProfile profile;
  final Uint8List? photoBytes;
  final int unreadCount;
  final bool isWideTablet;
  final VoidCallback onNoticesTap;
  final VoidCallback onProfileTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasSemester = profile.yearSemester.trim().isNotEmpty;
    final hasDepartment = profile.department.trim().isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const <double>[0.0, 0.52, 1.0],
          colors: isDark
              ? AppPalette.headerGradientDark
              : AppPalette.headerGradientLight,
        ),
        border: Border.all(
          color: isDark
              ? AppPalette.primaryDark.withValues(alpha: 0.24)
              : Colors.white.withValues(alpha: 0.14),
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppPalette.headerShadow.withValues(
              alpha: isDark ? 0.34 : 0.20,
            ),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned(
              top: -34,
              right: -24,
              child: IgnorePointer(
                child: Container(
                  width: 132,
                  height: 132,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: <Color>[
                        AppPalette.headerEmeraldGlow.withValues(alpha: 0.22),
                        AppPalette.headerEmeraldGlow.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -40,
              left: -24,
              child: IgnorePointer(
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: <Color>[
                        AppPalette.headerSkyGlow.withValues(alpha: 0.14),
                        AppPalette.headerSkyGlow.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            InkWell(
              onTap: onProfileTap,
              splashColor: Colors.white.withValues(alpha: 0.10),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  isWideTablet ? AppSpacing.lg : AppSpacing.md,
                  isWideTablet ? 16 : 14,
                  isWideTablet ? AppSpacing.lg : AppSpacing.md,
                  isWideTablet ? 14 : 12,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                profile.name,
                                style: context.textTheme.titleMedium?.copyWith(
                                  color: Colors.white,
                                  fontSize: isWideTablet ? 21 : 17.5,
                                  fontWeight: FontWeight.w700,
                                  height: 1.2,
                                  letterSpacing: -0.25,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (hasSemester) ...[
                                const SizedBox(height: 4),
                                Text(
                                  profile.yearSemester,
                                  style: context.textTheme.bodySmall?.copyWith(
                                    color: AppPalette.headerAccentMint
                                        .withValues(alpha: 0.92),
                                    fontSize: isWideTablet ? 13 : 12,
                                    fontWeight: FontWeight.w500,
                                    letterSpacing: 0.15,
                                    height: 1.2,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Tooltip(
                          message: 'Notices',
                          child: Badge(
                            isLabelVisible: unreadCount > 0,
                            label: Text('$unreadCount'),
                            offset: const Offset(-2, 2),
                            child: Material(
                              color: Colors.white.withValues(alpha: 0.12),
                              shape: CircleBorder(
                                side: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.20),
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: onNoticesTap,
                                splashColor:
                                    Colors.white.withValues(alpha: 0.16),
                                child: const SizedBox(
                                  width: 40,
                                  height: 40,
                                  child: Icon(
                                    Icons.notifications_none_rounded,
                                    color: Colors.white,
                                    size: 21,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        StudentAvatar(
                          initials: profile.initials,
                          seed: profile.id,
                          photoBytes: photoBytes,
                          radius: isWideTablet ? 25 : 22,
                          borderColor: Colors.white.withValues(alpha: 0.55),
                        ),
                      ],
                    ),
                    if (hasDepartment) ...[
                      const SizedBox(height: 11),
                      Container(
                        height: 1,
                        color: Colors.white.withValues(alpha: 0.12),
                      ),
                      const SizedBox(height: 9),
                      Row(
                        children: [
                          Icon(
                            Icons.account_balance_outlined,
                            size: 14,
                            color: AppPalette.headerAccentMint
                                .withValues(alpha: 0.90),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              profile.department,
                              style: context.textTheme.bodySmall?.copyWith(
                                color: Colors.white.withValues(alpha: 0.88),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                height: 1.25,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: Colors.white.withValues(alpha: 0.55),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
