import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/background/background_tasks.dart';
import '../core/notifications/exam_notification_service.dart';
import '../core/notifications/notification_channels.dart';
import '../core/notifications/routine_notification.dart';
import '../core/remote_config/data_manifest_service.dart';
import '../design/theme/app_theme.dart';
import '../features/bus/data/bus_reminders.dart';
import '../features/clubs/domain/club_models.dart';
import '../features/clubs/presentation/clubs_providers.dart';
import '../features/clubs/presentation/coordinator_providers.dart';
import '../features/notifications/presentation/notifications_providers.dart';
import '../features/shared/data/cached_iums_repository.dart';
import 'providers.dart';
import 'router.dart';
import 'schedule_sync.dart';
import 'startup.dart';

final _noticePollingProvider = Provider<void>((ref) {
  if (!ref.watch(sessionReadyProvider)) return;
  final signedIn = ref.watch(
    appSessionProvider.select((s) => s.isAuthenticated && !s.isDemo),
  );
  final enabled = ref.watch(
    notificationPrefsProvider.select((p) => p.noticesEnabled),
  );
  unawaited(BackgroundTasks.setNoticePolling(signedIn && enabled));
});

class IumsApp extends ConsumerStatefulWidget {
  const IumsApp({super.key});

  @override
  ConsumerState<IumsApp> createState() => _IumsAppState();
}

class _IumsAppState extends ConsumerState<IumsApp> with WidgetsBindingObserver {
  static const Set<String> _kNotificationPromptExcludedRoutes = <String>{
    '/splash',
    '/setup-pin',
    '/signin',
    '/portal',
    '/whats-new',
  };

  bool _startupCompleted = false;
  bool _notificationTapPending = false;
  String _pendingNotificationDestination = '/notifications';
  bool _whatsNewChecked = false;
  String? _lastOwnershipRecoveryKey;
  String? _appVersion;
  Future<String?>? _appVersionFuture;
  GoRouterDelegate? _routerDelegate;
  final _firstScreen = Completer<void>();
  bool _pushConfigured = false;
  bool _pushStarted = false;
  bool _notificationPromptInFlight = false;
  bool _promptedThisForegroundVisit = false;
  bool _awaitingSystemPermissionResult = false;
  bool _sawLifecycleTransitionDuringOsPrompt = false;
  bool _awaitingNotificationSettingsReturn = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final router = ref.read(routerProvider);
      final delegate = _routerDelegate = router.routerDelegate;
      delegate.addListener(_onRouteChanged);
      _startPushWhenReady();
      _onRouteChanged();
    });
  }

  Future<void> _handleRoutineTap() async {
    if (!ref.read(sessionReadyProvider)) return;
    if (!await RoutineNotification.consumeTap() || !mounted) return;
    if (!ref.read(appSessionProvider).isAuthenticated) return;
    _whatsNewChecked = true;
    final router = ref.read(routerProvider);
    final path = router.routerDelegate.currentConfiguration.uri.path;
    if (path == '/splash' || path == '/setup-pin') {
      ref.read(pendingDeepLinkRouteProvider.notifier).state = '/routine';
    } else {
      router.go('/routine');
    }
  }

  void _onRouteChanged() {
    final path = _routerDelegate?.currentConfiguration.uri.path ?? '';
    if (!_startupCompleted && path != '/splash') {
      WidgetsBinding.instance.addPostFrameCallback((_) => _runPostSplashStartup());
    } else if (_startupCompleted &&
        path.isNotEmpty &&
        !_kNotificationPromptExcludedRoutes.contains(path)) {
      if (ref.read(pendingNotificationPromptProvider)) {
        ref.read(pendingNotificationPromptProvider.notifier).state = false;
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => unawaited(_maybePromptNotificationPermission(force: true)),
        );
      } else if (!_promptedThisForegroundVisit && !_notificationPromptInFlight) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => unawaited(_maybePromptNotificationPermission()),
        );
      }
    }
    if (_notificationTapPending) scheduleMicrotask(_openPendingNotifications);
  }

  void _runPostSplashStartup() {
    if (!mounted || _startupCompleted ||
        _routerDelegate?.currentConfiguration.uri.path == '/splash') {
      return;
    }
    StartupTrace.mark('destination-frame');
    _startupCompleted = true;
    ref.read(postLaunchProvider.notifier).state = true;
    _firstScreen.complete();
    _syncPaymentAlarms();
    unawaited(BackgroundTasks.enableStudentMessages());
    unawaited(_consumeBackgroundChanges());
    unawaited(_resolveAppVersionAndRecordPresence());
    if (ref.read(pendingNotificationPromptProvider)) {
      final path = _routerDelegate?.currentConfiguration.uri.path ?? '';
      if (path.isNotEmpty && !_kNotificationPromptExcludedRoutes.contains(path)) {
        ref.read(pendingNotificationPromptProvider.notifier).state = false;
      }
    }
    unawaited(_maybePromptNotificationPermission());
  }

  Future<void> _maybePromptNotificationPermission({bool force = false}) async {
    if (!mounted ||
        !_startupCompleted ||
        _notificationPromptInFlight ||
        _awaitingSystemPermissionResult ||
        _awaitingNotificationSettingsReturn) {
      return;
    }
    if (!force && _promptedThisForegroundVisit) return;

    final router = ref.read(routerProvider);
    final path = router.routerDelegate.currentConfiguration.uri.path;
    if (path.isEmpty || _kNotificationPromptExcludedRoutes.contains(path)) {
      return;
    }
    final navContext = router.routerDelegate.navigatorKey.currentContext;
    if (navContext == null || !navContext.mounted) return;

    _notificationPromptInFlight = true;
    try {
      final prefs = ref.read(appPreferencesProvider);
      final notifService = ref.read(examNotificationServiceProvider);
      final permissionState = await notifService.getPermissionState(
        osPromptAttempted: prefs?.notificationOsPromptAttempted ?? false,
      );
      if (!mounted) return;
      if (permissionState == NotificationPermissionState.enabled) {
        ref.read(pendingNotificationPromptProvider.notifier).state = false;
        return;
      }
      if (permissionState == NotificationPermissionState.unsupported) {
        return;
      }

      final activePath = router.routerDelegate.currentConfiguration.uri.path;
      if (activePath.isEmpty ||
          _kNotificationPromptExcludedRoutes.contains(activePath) ||
          !navContext.mounted) {
        return;
      }

      _promptedThisForegroundVisit = true;
      unawaited(prefs?.setNotificationPromptShown(true));
      final accepted = await showNotificationPermissionDialog(
        navContext,
        openSettings:
            permissionState == NotificationPermissionState.needsSystemSettings,
      );
      if (!mounted || !accepted) return;

      if (permissionState == NotificationPermissionState.needsSystemSettings) {
        _awaitingNotificationSettingsReturn = true;
        final opened = await notifService.openNotificationSettings();
        if (!opened) {
          _awaitingNotificationSettingsReturn = false;
        }
        return;
      }

      _awaitingSystemPermissionResult = true;
      _sawLifecycleTransitionDuringOsPrompt = false;
      await prefs?.setNotificationOsPromptAttempted(true);
      bool granted = false;
      try {
        granted = await notifService.requestPermission();
      } finally {
        _awaitingSystemPermissionResult = false;
      }
      if (!mounted) return;
      if (granted) {
        _onNotificationPermissionGranted();
      } else if (!_sawLifecycleTransitionDuringOsPrompt) {
        final enabledNow = await notifService.areNotificationsEnabled();
        if (mounted && enabledNow == false) {
          _awaitingNotificationSettingsReturn = true;
          final opened = await notifService.openNotificationSettings();
          if (!opened) {
            _awaitingNotificationSettingsReturn = false;
          }
        }
      }
    } finally {
      _notificationPromptInFlight = false;
    }
  }

  Future<void> _reconcileAfterSettingsReturn() async {
    final enabled =
        await ref.read(examNotificationServiceProvider).areNotificationsEnabled();
    if (mounted && enabled == true) {
      _onNotificationPermissionGranted();
    }
  }

  void _onNotificationPermissionGranted() {
    ref.read(pendingNotificationPromptProvider.notifier).state = false;
    ref.invalidate(busReminderAlarmReconcileProvider);
    ref.invalidate(routineNotificationProvider);
    ref.invalidate(studentAlarmsProvider);
    ref.read(notificationPermissionRevisionProvider.notifier).state++;
    _syncPaymentAlarms();
    if (ref.read(firebaseReadyProvider)) {
      unawaited(
        ref.read(pushServiceProvider).syncTopics(
              prefs: ref.read(notificationPrefsProvider),
              sectionKey: ref.read(sectionKeyProvider),
              followedClubIds: ref.read(followedClubIdsProvider),
            ),
      );
    }
  }

  Future<String?> _ensureAppVersion() {
    final cached = _appVersion;
    if (cached != null) return Future<String?>.value(cached);
    final inFlight = _appVersionFuture;
    if (inFlight != null) return inFlight;

    final future = () async {
      try {
        final platform = ref.read(appUpdatePlatformProvider);
        if (!platform.isSupported) return null;
        final env = await platform.getEnvironment();
        final resolved =
            '${env.appVersion.major}.${env.appVersion.minor}.${env.appVersion.patch}';
        _appVersion = resolved;
        return resolved;
      } catch (_) {
        return null;
      }
    }();
    _appVersionFuture = future;
    future.whenComplete(() {
      if (identical(_appVersionFuture, future)) {
        _appVersionFuture = null;
      }
    });
    return future;
  }

  Future<void> _resolveAppVersionAndRecordPresence() async {
    await _ensureAppVersion();
    if (!mounted) return;
    _maybeOpenWhatsNewOnce();
    _startPresence();
  }

  void _startPresence() {
    if (!_startupCompleted || !ref.read(firebaseReadyProvider)) return;
    if (!ref.read(appSessionProvider).isAuthenticated) {
      unawaited(ref.read(studentPresenceServiceProvider).flushPendingSignOut());
    }
    _recordStudentPresence();
  }

  void _maybeOpenWhatsNewOnce() {
    if (_whatsNewChecked ||
        _appVersion == null ||
        ref.read(pendingDeepLinkRouteProvider) != null) {
      return;
    }
    final session = ref.read(appSessionProvider);
    final prefs = ref.read(appPreferencesProvider);
    if (!session.isAuthenticated || prefs == null) return;
    final seen = prefs.seenWhatsNewVersion;
    // Only auto-open once after an actual version upgrade (not fresh installs
    // or widget tests that leave seenWhatsNewVersion null).
    if (seen == null || seen == _appVersion) return;
    _whatsNewChecked = true;
    final router = ref.read(routerProvider);
    if (router.routerDelegate.currentConfiguration.uri.path == '/splash') {
      ref.read(pendingDeepLinkRouteProvider.notifier).state = '/whats-new';
    } else {
      router.push('/whats-new');
    }
  }

  void _recordStudentPresence({bool force = false}) {
    if (!_startupCompleted || !ref.read(firebaseReadyProvider)) return;
    final session = ref.read(appSessionProvider);
    if (!session.isAuthenticated || session.isDemo) return;
    final sectionKey = ref.read(sectionKeyProvider);
    if (sectionKey == null || sectionKey.isEmpty) return;
    ref.read(userSectionCoordinatorProvider).setDesiredSectionKey(sectionKey);
    unawaited(
      _writeStudentPresence(
        sectionKey: sectionKey,
        sessionRevision: session.sessionRevision,
        force: force,
      ),
    );
    unawaited(
      ref
          .read(clubCoordinatorApiProvider)
          .syncFollowedClubs(ref.read(followedClubIdsProvider)),
    );
    unawaited(_recoverOwnedQuizzesIfNeeded(sectionKey));
    unawaited(ref.read(myCoordinatedClubsProvider.notifier).recoverIfNeeded());
    // The active listeners already share the club and quiz streams.
    ref.read(noticesProvider);
  }

  Future<void> _writeStudentPresence({
    required String sectionKey,
    required int sessionRevision,
    required bool force,
  }) async {
    final version = _appVersion ?? await _ensureAppVersion();
    if (!mounted || !ref.read(firebaseReadyProvider)) return;
    final session = ref.read(appSessionProvider);
    if (!session.isAuthenticated ||
        session.isDemo ||
        session.sessionRevision != sessionRevision) {
      return;
    }
    if (ref.read(sectionKeyProvider) != sectionKey) return;
    await ref.read(studentPresenceServiceProvider).recordActive(
          sectionKey: sectionKey,
          appVersion: version,
          force: force,
        );
  }

  Future<void> _recoverOwnedQuizzesIfNeeded(String sectionKey) async {
    final session = ref.read(appSessionProvider);
    if (!session.isAuthenticated || session.isDemo) return;
    final studentId = ref.read(appIdentityProvider)?.studentId ??
        session.studentId ??
        ref.read(appPreferencesProvider)?.lastStudentId;
    if (studentId == null || studentId.trim().isEmpty) return;
    final recoveryKey = '$studentId|$sectionKey';
    if (_lastOwnershipRecoveryKey == recoveryKey) return;
    final sharedRepo = ref.read(sharedQuizRepositoryProvider);
    if (sharedRepo == null) return;
    _lastOwnershipRecoveryKey = recoveryKey;
    try {
      final ownedIds = await sharedRepo.fetchMyOwnedQuizIds(
        sectionKey: sectionKey,
        studentId: studentId,
      );
      if (ownedIds.isNotEmpty && mounted) {
        await ref
            .read(localQuizPersonalProvider.notifier)
            .recordCreatedQuizzes(ownedIds);
      }
    } catch (_) {
      _lastOwnershipRecoveryKey = null;
    }
  }

  Future<void> _refreshAvailableUpdate() async {
    final service = ref.read(appUpdateServiceProvider);
    if (!service.isSupportedPlatform) return;
    final result = await service.checkForUpdate(force: true);
    if (mounted && result.update != null) {
      ref.read(availableAppUpdateProvider.notifier).state = result.update;
    }
  }

  void _startPushWhenReady() {
    if (!mounted || !ref.read(sessionReadyProvider)) return;
    final push = ref.read(pushServiceProvider);
    if (!_pushConfigured) {
      _pushConfigured = true;
      unawaited(_handleRoutineTap());
      _configurePush();
      unawaited(push.captureLocalLaunch());
    }
    if (_pushStarted || !ref.read(firebaseReadyProvider)) return;
    _pushStarted = true;
    unawaited(push.initialize(
      afterFirstScreen: _firstScreen.future,
      currentSectionKey: () => mounted ? ref.read(sectionKeyProvider) : null,
      initialFollowedClubIds: ref.read(followedClubIdsProvider),
    ));
  }

  void _configurePush() {
    final push = ref.read(pushServiceProvider);
    push.configureHandlers(
      onNavigateRoute: (route) {
        if (!mounted) return;
        _whatsNewChecked = true;
        if (route == '/whats-new') {
          unawaited(_refreshAvailableUpdate());
        }
        if (Uri.tryParse(route)?.path == '/notices') {
          final repository = ref.read(iumsRepositoryProvider);
          if (repository is CachedIumsRepository) {
            repository.requestForceRefresh([CachedIumsRepository.scopeNotices]);
            ref.invalidate(noticesProvider);
          }
        }
        final parsed = Uri.tryParse(route);
        if (parsed?.queryParameters['direct'] == '1' &&
            parsed!.path.isNotEmpty) {
          _pendingNotificationDestination = parsed.path;
        } else {
          _pendingNotificationDestination =
              route == '/bus' ? route : '/notifications';
        }
        _notificationTapPending = true;
        _openPendingNotifications();
      },
      onWithdrawal: () {
        if (mounted) ref.invalidate(sectionSharedQuizzesProvider);
      },
      onDataUpdated: () async {
        if (!mounted) return null;
        return syncSchedules(context, ref);
      },
      onMessagesUpdated: () async {
        if (!mounted) return false;
        final feed = ref.read(messageFeedProvider);
        if (feed == null) return false;
        final changed = await feed.refresh(force: true);
        if (changed && mounted) {
          ref.invalidate(studentMessagesProvider);
        }
        return changed;
      },
    );
  }

  void _openPendingNotifications() {
    if (!mounted ||
        !_notificationTapPending ||
        !ref.read(appSessionProvider).isAuthenticated ||
        ref.read(needsCgpaPinSetupProvider)) {
      return;
    }
    final router = ref.read(routerProvider);
    if (router.routerDelegate.currentConfiguration.isEmpty) return;
    final location = router.state.matchedLocation;
    if (const {'/splash', '/login', '/signin', '/setup-pin'}.contains(location)) {
      return;
    }
    _notificationTapPending = false;
    if (location != _pendingNotificationDestination) {
      if (const {'/home', '/routine', '/quizzes', '/more'}
          .contains(_pendingNotificationDestination)) {
        router.go(_pendingNotificationDestination);
      } else {
        unawaited(router.push<void>(_pendingNotificationDestination));
      }
    }
  }

  @override
  void dispose() {
    _routerDelegate?.removeListener(_onRouteChanged);
    _routerDelegate = null;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Re-lock CGPA & Results when the app moves to the background.
    // Do NOT lock on `inactive`, because Android's BiometricPrompt triggers it.
    if (state == AppLifecycleState.inactive) {
      if (_awaitingSystemPermissionResult) {
        _sawLifecycleTransitionDuringOsPrompt = true;
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (_awaitingSystemPermissionResult) {
        _sawLifecycleTransitionDuringOsPrompt = true;
      }
      if (!_notificationPromptInFlight &&
          !_awaitingSystemPermissionResult &&
          !_awaitingNotificationSettingsReturn) {
        _promptedThisForegroundVisit = false;
      }
      ref.read(cgpaUnlockedProvider.notifier).state = false;
    } else if (state == AppLifecycleState.resumed) {
      if (_awaitingNotificationSettingsReturn) {
        _awaitingNotificationSettingsReturn = false;
        unawaited(_reconcileAfterSettingsReturn());
      } else if (_startupCompleted &&
          !_promptedThisForegroundVisit &&
          !_notificationPromptInFlight &&
          !_awaitingSystemPermissionResult) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => unawaited(_maybePromptNotificationPermission()),
        );
      }
      ref.invalidate(todayClockProvider);
      final resumedSession = ref.read(appSessionProvider);
      if (resumedSession.isAuthenticated && !resumedSession.isDemo) {
        final feed = ref.read(messageFeedProvider);
        if (feed != null) {
          unawaited(
            feed.refresh(force: true).then((changed) {
              if (changed && mounted) {
                ref.invalidate(studentMessagesProvider);
              }
            }).catchError((_) {}),
          );
        }
      }
      ref.invalidate(studentAlarmsProvider);
      ref.invalidate(busReminderCloudSyncProvider);
      ref.invalidate(busReminderAlarmReconcileProvider);
      ref.invalidate(routineNotificationProvider);
      ref.invalidate(routineExactAlarmProvider);
      unawaited(_handleRoutineTap());
      if (ref.read(firebaseStartupProvider).hasError) {
        ref.invalidate(firebaseStartupProvider);
      }
      if (!_startupCompleted) return;
      _recordStudentPresence();
      _syncPaymentAlarms();
      unawaited(_consumeBackgroundChanges());
      if (!ref.read(firebaseReadyProvider)) return;
      unawaited(
        ref
            .read(pushServiceProvider)
            .syncTopics(
              prefs: ref.read(notificationPrefsProvider),
              sectionKey: ref.read(sectionKeyProvider),
              followedClubIds: ref.read(followedClubIdsProvider),
            ),
      );
      final session = ref.read(appSessionProvider);
      if (session.isAuthenticated && !session.isDemo) {
        if (ref.read(currentTermIdProvider) == null &&
            ref.read(publishedQuizTermProvider).valueOrNull == null) {
          ref.invalidate(publishedQuizTermProvider);
        }
        unawaited(ref.read(myCoordinatedClubsProvider.notifier)
            .recoverIfNeeded(forceRefresh: true));
        final quizState = ref.read(sectionSharedQuizzesProvider);
        if (quizState.hasError || !quizState.hasValue) {
          ref.read(userSectionCoordinatorProvider).clearServerConfirmation();
          ref.invalidate(sectionSharedQuizzesProvider);
        }
        if (ref.read(clubsListProvider).hasError) {
          ref.invalidate(clubsListProvider);
        }
        if (ref.read(clubPostsProvider).hasError) {
          ref.invalidate(clubPostsProvider);
        }
      }
    }
  }

  Future<void> _consumeBackgroundChanges() async {
    final prefs = ref.read(appPreferencesProvider);
    if (prefs == null) return;
    try {
      final changed = await prefs.consumeBackgroundChanges();
      if (!mounted || changed.isEmpty) return;
      if (changed.remove('student_messages')) {
        ref.invalidate(studentMessagesProvider);
      }
      if (changed.remove('quizzes')) {
        ref.invalidate(sectionSharedQuizzesProvider);
      }
      if (changed.contains(DataManifestService.keyRoutine)) {
        await refreshPublishedRoutine(context, ref);
      }
      if (mounted && changed.isNotEmpty) {
        ref.read(remoteDataRevisionProvider.notifier).state++;
        await syncSchedules(context, ref, force: false, reconcileAlarms: true);
      }
    } catch (_) {
      // The regular foreground refresh can retry on storage errors.
    }
  }

  void _syncPaymentAlarms() {
    final session = ref.read(appSessionProvider);
    if (!session.isAuthenticated || session.isDemo) return;
    final id =
        normalizeStudentAccountId(session.studentId) ??
        normalizeStudentAccountId(session.identity?.studentId) ??
        normalizeStudentAccountId(
          ref.read(appPreferencesProvider)?.lastStudentId,
        );
    if (id == null) return;
    final cache = ref.read(snapshotCacheProvider);
    unawaited(
      ref
          .read(examNotificationServiceProvider)
          .syncPayments(
            enabled: ref.read(notificationPrefsProvider).paymentsEnabled,
            stillCurrent: () =>
                mounted &&
                ref.read(appPreferencesProvider)?.isSignedIn == true &&
                ref.read(appSessionProvider).sessionRevision ==
                    session.sessionRevision,
            readFresh: () async {
              final entry = await cache.readPayments(studentId: id);
              if (entry == null ||
                  DateTime.now().difference(entry.syncedAt) >
                      const Duration(days: 1)) {
                return null;
              }
              return entry.data;
            },
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(routineNotificationProvider);
    ref.listen<bool>(sessionReadyProvider, (_, ready) {
      if (ready) scheduleMicrotask(_startPushWhenReady);
    });
    ref.listen<bool>(firebaseReadyProvider, (_, ready) {
      if (!ready) return;
      scheduleMicrotask(() {
        if (!mounted) return;
        _startPushWhenReady();
        _startPresence();
      });
    });
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeModeProvider);
    if (ref.watch(postLaunchProvider)) _listenForUpdates();
    return MaterialApp.router(
      title: 'amraust',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
    );
  }

  void _listenForUpdates() {
    ref.watch(_noticePollingProvider);
    ref.listen(studentAlarmsProvider, (_, _) {});
    ref.listen(messageRefreshProvider, (_, _) {});
    if (ref.watch(
      appSessionProvider.select((s) => s.isAuthenticated && !s.isDemo),
    )) {
      ref.watch(busReminderCloudSyncProvider);
      ref.watch(busReminderAlarmReconcileProvider);
      ref.listen(homeQuizzesProvider, (_, _) {});
      ref.listen(paymentsProvider, (_, next) {
        if (next is AsyncData) _syncPaymentAlarms();
      });
      ref.listen(
        notificationPrefsProvider.select((p) => p.paymentsEnabled),
        (_, _) => _syncPaymentAlarms(),
      );
      ref.listen(
        notificationPermissionRevisionProvider,
        (_, _) => _syncPaymentAlarms(),
      );
    }
    if (!ref.watch(firebaseReadyProvider)) return;

    ref.listen<int>(appSessionProvider.select((s) => s.sessionRevision), (
      _,
      _,
    ) {
      final session = ref.read(appSessionProvider);
      if (!session.isAuthenticated) {
        _notificationTapPending = false;
      }
      unawaited(
        ref
            .read(pushServiceProvider)
            .syncTopics(
              prefs: ref.read(notificationPrefsProvider),
              sectionKey: ref.read(sectionKeyProvider),
              followedClubIds: ref.read(followedClubIdsProvider),
            ),
      );
      if (session.isAuthenticated && !session.isDemo) {
        _recordStudentPresence(force: true);
      }
    });

    ref.listen<String?>(sectionKeyProvider, (prev, next) {
      if (prev == next) return;
      ref.read(userSectionCoordinatorProvider).setDesiredSectionKey(next);
      final prefs = ref.read(notificationPrefsProvider);
      unawaited(
        ref.read(pushServiceProvider).syncTopics(
              prefs: prefs,
              sectionKey: next,
              followedClubIds: ref.read(followedClubIdsProvider),
            ),
      );
      if (next != null && next.isNotEmpty) {
        _recordStudentPresence(force: true);
      }
    });

    ref.listen<Set<String>>(followedClubIdsProvider, (prev, next) {
      if (prev == next) return;
      unawaited(
        ref.read(pushServiceProvider).syncTopics(
              prefs: ref.read(notificationPrefsProvider),
              sectionKey: ref.read(sectionKeyProvider),
              followedClubIds: next,
            ),
      );
    });

    ref.listen<IumsSessionState>(iumsSessionStateProvider, (prev, next) {
      if (prev == next || next != IumsSessionState.active) return;
      final session = ref.read(appSessionProvider);
      if (!session.isAuthenticated || session.isDemo) return;
      unawaited(
        ref
            .read(myCoordinatedClubsProvider.notifier)
            .recoverIfNeeded(forceRefresh: true),
      );
    });

    ref.listen<AsyncValue<List<ClubPost>>>(clubPostsProvider, (_, next) {
      final posts = next.valueOrNull;
      if (posts == null) return;
      unawaited(
        ref
            .read(clubRemindersProvider.notifier)
            .reconcileWithActivePosts(posts),
      );
    });

    ref.listen<AsyncValue<List<ClubInfo>>>(clubsListProvider, (_, next) {
      final clubs = next.valueOrNull;
      final session = ref.read(appSessionProvider);
      if (clubs == null || !session.isAuthenticated || session.isDemo) return;
      final dept = ref.read(appIdentityProvider)?.departmentCode;
      unawaited(
        ref.read(followedClubIdsProvider.notifier).applyDepartmentDefaultsIfUnset(
              clubs: clubs,
              departmentCode: dept,
            ),
      );
    });
  }
}
