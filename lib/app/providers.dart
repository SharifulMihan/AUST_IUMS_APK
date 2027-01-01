import 'dart:async';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/errors/app_failure.dart';
import '../core/cache/snapshot_cache.dart';
import '../core/cache/sync_policy.dart';
import '../core/identity/app_identity.dart';
import '../core/identity/section_key.dart';
import '../core/identity/student_presence_service.dart';
import '../core/identity/user_section_coordinator.dart';
import '../core/network/feedback_service.dart';
import '../core/network/iums_api_client.dart';
import '../core/network/cgpa_pin_api.dart';
import '../core/notifications/exam_notification_service.dart';
import '../core/notifications/routine_notification.dart';
import '../core/push/push_service.dart';
import '../core/remote_config/data_manifest_service.dart';
import '../core/security/biometric_auth_service.dart';
import '../core/storage/app_preferences.dart';
import '../core/storage/cgpa_pin_store.dart';
import '../core/storage/secure_credential_store.dart';
import '../core/update/app_update_models.dart';
import '../core/update/app_update_platform.dart';
import '../core/update/app_update_service.dart';
import '../features/clubs/presentation/coordinator_providers.dart';
import '../features/exams/domain/exam_models.dart';
import '../features/holidays/domain/holiday_models.dart';
import '../features/quizzes/data/shared_quiz_repository.dart';
import '../features/quizzes/domain/shared_quiz.dart';
import '../features/shared/data/cached_iums_repository.dart';
import '../features/shared/data/demo_iums_repository.dart';
import '../features/shared/data/iums_repository.dart';
import '../features/shared/data/live_iums_repository.dart';
import '../features/shared/data/routine_catalog_service.dart';
import '../features/shared/domain/models/attendance_models.dart';
import '../features/shared/domain/models/notice_models.dart';
import '../features/shared/domain/models/payment_models.dart';
import '../features/shared/domain/models/result_models.dart';
import '../features/shared/domain/models/routine_models.dart';
import '../features/shared/domain/models/student_profile.dart';
import 'startup.dart';

enum AuthMode { unauthenticated, livePortalSession, cachedSession, demoMode }

enum IumsSessionState { active, expired, syncing }

@immutable
class AppSessionState {
  const AppSessionState({
    required this.authMode,
    this.studentId,
    this.identity,
    this.sessionRevision = 0,
  });

  final AuthMode authMode;
  final String? studentId;
  final AppIdentity? identity;
  final int sessionRevision;

  bool get isAuthenticated => authMode != AuthMode.unauthenticated;
  bool get isDemo => authMode == AuthMode.demoMode;
  bool get isCachedSession => authMode == AuthMode.cachedSession;
  bool get hasLiveIumsSession => authMode == AuthMode.livePortalSession;

  AppSessionState copyWith({
    AuthMode? authMode,
    String? studentId,
    AppIdentity? identity,
    int? sessionRevision,
    bool clearIdentity = false,
    bool clearStudentId = false,
  }) {
    return AppSessionState(
      authMode: authMode ?? this.authMode,
      studentId: clearStudentId ? null : (studentId ?? this.studentId),
      identity: clearIdentity ? null : (identity ?? this.identity),
      sessionRevision: sessionRevision ?? this.sessionRevision,
    );
  }
}

final appPreferencesProvider = Provider<AppPreferences?>((ref) => ref.watch(localSessionProvider).valueOrNull?.preferences);

final initialAccessTokenProvider = Provider<String?>((ref) => ref.watch(localSessionProvider).valueOrNull?.token);

final skipSplashProvider = Provider<bool>((ref) => false);

final secureCredentialStoreProvider = Provider<SecureCredentialStore>(
  (ref) => SecureCredentialStore(),
);

final snapshotCacheProvider = Provider<SnapshotCache>((ref) => SnapshotCache());

/// Tracks whether the short-lived IUMS API token is currently active, expired,
/// or actively syncing. Separate from the persistent App session.
final iumsSessionStateProvider = StateProvider<IumsSessionState>((ref) {
  final authMode = ref.watch(appSessionProvider.select((s) => s.authMode));
  return switch (authMode) {
    AuthMode.cachedSession => IumsSessionState.expired,
    AuthMode.livePortalSession ||
    AuthMode.demoMode ||
    AuthMode.unauthenticated =>
      IumsSessionState.active,
  };
});

/// Timestamp of the most recent synced snapshot across profile/results/payments/routine.
final lastSyncedAtProvider = StateProvider<DateTime?>((ref) => null);

/// Active sync windows from the remote data manifest (populated in Phase 3).
final syncWindowsProvider = StateProvider<List<SyncWindow>>(
  (ref) => const <SyncWindow>[],
);

/// Current academic term ID from the remote data manifest (e.g. `spring2026`).
/// Synchronously seeded from persisted cache so
/// cold start never races between stale `fall2025_` and `spring2026_` keys.
final currentTermIdProvider = StateProvider<String?>((ref) {
  final cached = ref.watch(appPreferencesProvider)?.cachedCurrentTermId;
  if (cached != null && cached.trim().isNotEmpty) {
    return SectionKey.normalizeTermId(cached);
  }
  return null;
});

/// Incremented whenever [DataManifestService.refresh] downloads an updated
/// routine, academic calendar, or holiday dataset.
final remoteDataRevisionProvider = StateProvider<int>((ref) => 0);

/// One-shot trigger set when a user finishes interactive login so [IumsApp]
/// prompts for notification permission upon reaching `/home` if notifications
/// are still disabled.
final pendingNotificationPromptProvider = StateProvider<bool>((ref) => false);

/// Queued notification deep link received while the app was still starting on
/// `/splash` or before authentication finished.
final pendingDeepLinkRouteProvider = StateProvider<String?>((ref) => null);

class NotificationPrefsNotifier extends Notifier<NotificationPreferences> {
  @override
  NotificationPreferences build() {
    return ref.watch(appPreferencesProvider)?.notificationPreferences ??
        const NotificationPreferences.defaults();
  }

  Future<void> update(NotificationPreferences next) async {
    state = next;
    final appPrefs = ref.read(appPreferencesProvider);
    await appPrefs?.saveNotificationPreferences(next);
    final sectionKey = ref.read(sectionKeyProvider);
    await ref.read(pushServiceProvider).syncTopics(
          prefs: next,
          sectionKey: sectionKey,
          followedClubIds: appPrefs?.followedClubIds,
        );
  }
}

final notificationPrefsProvider =
    NotifierProvider<NotificationPrefsNotifier, NotificationPreferences>(
  NotificationPrefsNotifier.new,
);

class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    return ref.watch(appPreferencesProvider)?.themeMode ?? ThemeMode.system;
  }

  Future<void> setMode(ThemeMode mode) async {
    state = mode;
    await ref.read(appPreferencesProvider)?.setThemeMode(mode);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

final pushServiceProvider = Provider<PushService>((ref) {
  final service = PushService(
    notificationService: ref.watch(examNotificationServiceProvider),
    prefs: ref.watch(appPreferencesProvider),
    canSubscribe: () {
      final prefs = ref.read(appPreferencesProvider);
      return prefs?.isSignedIn == true && prefs?.isDemoMode == false;
    },
  );
  ref.onDispose(() {
    unawaited(service.dispose());
  });
  return service;
});

final userSectionCoordinatorProvider = Provider<UserSectionCoordinator>(
  (ref) => UserSectionCoordinator(),
);

final studentPresenceServiceProvider = Provider<StudentPresenceService>((ref) {
  final updatePlatform = ref.watch(appUpdatePlatformProvider);
  return StudentPresenceService(
    coordinator: ref.watch(userSectionCoordinatorProvider),
    prefs: ref.watch(appPreferencesProvider),
    appVersionResolver: () async {
      if (!updatePlatform.isSupported) return null;
      final env = await updatePlatform.getEnvironment();
      return '${env.appVersion.major}.${env.appVersion.minor}.${env.appVersion.patch}';
    },
  );
});

final dataManifestServiceProvider = Provider<DataManifestService>(
  (ref) => DataManifestService(prefs: ref.watch(appPreferencesProvider)),
);

/// Marks cached repository scopes to bypass the 24h auto-sync cooldown on the
/// next read (used by explicit pull-to-refresh / "Sync now" actions).
void requestForceRefreshScopes(WidgetRef ref, [Iterable<String>? scopes]) {
  final repo = ref.read(iumsRepositoryProvider);
  if (repo is CachedIumsRepository) {
    repo.requestForceRefresh(scopes);
  }
}

/// Per-scope revision counter incremented when a background stale-while-revalidate
/// refresh writes fresh data to [SnapshotCache], triggering downstream data
/// providers to re-read from cache cleanly without circular invalidation.
final cacheRefreshRevisionProvider = StateProvider<Map<String, int>>(
  (ref) => const <String, int>{},
);

final feedbackServiceProvider = Provider<FeedbackService>(
  (ref) => FeedbackService(),
);

final examNotificationServiceProvider = Provider<ExamNotificationService>(
  (ref) => ExamNotificationService(),
);

final onlineCgpaPinStoreProvider = Provider<CgpaPinStore>((ref) {
  return CgpaPinStore(
    prefs: ref.watch(appPreferencesProvider)?.rawPreferences,
    onlineRequest:
        CgpaPinApi(() => ref.read(iumsApiClientProvider).accessToken).request,
  );
});

final cgpaPinStoreProvider = Provider<CgpaPinStore>((ref) {
  final key = ref.watch(
    appSessionProvider.select(
      (session) => (session.isDemo, session.sessionRevision),
    ),
  );
  return key.$1
      ? DemoCgpaPinStore(initialPin: DemoIumsRepository.demoCgpaPin)
      : ref.watch(onlineCgpaPinStoreProvider);
});

Future<bool> shouldSetUpCgpaPin(
  CgpaPinStore store,
  String studentId, {
  Duration timeout = const Duration(seconds: 2),
}) async {
  try {
    return !await store.hasPin(studentId).timeout(timeout);
  } catch (_) {
    return false;
  }
}

final biometricAuthServiceProvider = Provider<BiometricAuthService>(
  (ref) => BiometricAuthService(),
);

final appUpdatePlatformProvider = Provider<AppUpdatePlatform>(
  (ref) => const MethodChannelAppUpdatePlatform(),
);

final appUpdateServiceProvider = Provider<AppUpdateService>(
  (ref) => AppUpdateService(
    platform: ref.watch(appUpdatePlatformProvider),
    prefs: ref.watch(appPreferencesProvider),
  ),
);

final availableAppUpdateProvider = StateProvider<AppUpdateInfo?>((ref) => null);

typedef WebViewSessionCleaner = Future<void> Function();

final webViewSessionCleanerProvider = Provider<WebViewSessionCleaner>(
  (ref) => () async {
    try {
      await WebViewCookieManager().clearCookies();
    } catch (_) {}
  },
);

/// In-memory session flag controlling CGPA visibility on Home.
/// Always starts `false` on every fresh app launch so CGPA stays hidden until
/// unlocked with the student's 4-digit PIN.
final cgpaUnlockedProvider = StateProvider<bool>((ref) => false);

/// True when a newly signed-in student still needs to set their 4-digit CGPA
/// privacy PIN before entering the Home dashboard.
final needsCgpaPinSetupProvider = StateProvider<bool>((ref) => false);

class AutoSyncEnabledNotifier extends Notifier<bool> {
  @override
  bool build() {
    ref.watch(appSessionProvider.select((s) => s.sessionRevision));
    return ref.watch(appPreferencesProvider)?.autoSyncEnabled ?? false;
  }

  Future<void> setEnabled(bool enabled) async {
    state = enabled;
    await ref.read(appPreferencesProvider)?.setAutoSyncEnabled(enabled);
    if (!enabled) {
      try {
        await ref.read(secureCredentialStoreProvider).clearCredentials();
      } catch (_) {}
    }
  }
}

final autoSyncEnabledProvider = NotifierProvider<AutoSyncEnabledNotifier, bool>(
  AutoSyncEnabledNotifier.new,
);

final iumsApiClientProvider = Provider<IumsApiClient>((ref) {
  final store = ref.watch(secureCredentialStoreProvider);
  final savedToken = ref.watch(initialAccessTokenProvider);
  final prefs = ref.read(appPreferencesProvider);
  final initialToken = prefs?.isExplicitlySignedOut == true ? null : savedToken;
  var disposed = false;
  ref.onDispose(() => disposed = true);

  return IumsApiClient(
    initialAccessToken: initialToken,
    onTokenRefreshed: (token, rawJson) async {
      if (disposed) return;
      try {
        await store.saveSessionToken(accessToken: token, rawTokenJson: rawJson);
      } catch (_) {}
      if (!disposed) {
        Future.microtask(() {
          if (disposed) return;
          ref.read(iumsSessionStateProvider.notifier).state =
              IumsSessionState.active;
        });
      }
    },
    readSavedCredentials: () async {
      if (disposed) return null;
      final prefs = ref.read(appPreferencesProvider);
      if (prefs == null ||
          !prefs.autoSyncEnabled ||
          prefs.isExplicitlySignedOut) {
        return null;
      }
      try {
        final creds = await store.readCredentials();
        if (creds == null) return null;
        return (studentId: creds.studentId, password: creds.password);
      } catch (_) {
        return null;
      }
    },
    onSilentLoginAuthFailed: (_) async {
      if (disposed) return;
      try {
        await store.clearCredentials();
      } catch (_) {}
      if (!disposed) {
        await ref.read(appPreferencesProvider)?.setAutoSyncEnabled(false);
        Future.microtask(() {
          if (disposed) return;
          ref.read(autoSyncEnabledProvider.notifier).setEnabled(false);
          ref.read(iumsSessionStateProvider.notifier).state =
              IumsSessionState.expired;
        });
      }
    },
  );
});

class AppSessionNotifier extends Notifier<AppSessionState> {
  bool _signedOutInProcess = false;
  Future<void>? _localSignOut;
  Future<void>? _clubSignOut;
  Future<void>? _presenceSignOut;

  Future<void>? get localSignOut => _localSignOut;

  @override
  AppSessionState build() {
    final prefs = ref.watch(appPreferencesProvider);
    final initialToken = ref.watch(initialAccessTokenProvider);
    if (_signedOutInProcess || prefs?.isExplicitlySignedOut == true) {
      return const AppSessionState(authMode: AuthMode.unauthenticated);
    }

    final savedIdentity = prefs?.appIdentity;

    final hasLiveToken = initialToken != null && initialToken.trim().isNotEmpty;
    final hasSavedIdentity = savedIdentity != null && savedIdentity.isValid;
    final initialMode = hasLiveToken
        ? AuthMode.livePortalSession
        : hasSavedIdentity
            ? AuthMode.cachedSession
            : ((prefs?.isSignedIn ?? false) && (prefs?.isDemoMode ?? false))
                ? AuthMode.demoMode
                : AuthMode.unauthenticated;

    return AppSessionState(
      authMode: initialMode,
      studentId: hasLiveToken || hasSavedIdentity
          ? (savedIdentity?.studentId ?? prefs?.lastStudentId)
          : (initialMode == AuthMode.demoMode
              ? DemoIumsRepository.demoStudentId
              : null),
      identity: hasLiveToken || hasSavedIdentity ? savedIdentity : null,
    );
  }

  Future<void> _signOutFirebaseSafely() async {
    try {
      if (Firebase.apps.isNotEmpty) {
        await FirebaseAuth.instance.signOut();
      }
    } catch (_) {}
  }

  Future<void> _clearAccountNotifications(AppPreferences? prefs) async {
    await prefs?.setIsSignedIn(false);
    await prefs?.clearAccountNotificationData();
    await RoutineNotification.sync(null);
    await ref.read(examNotificationServiceProvider).clearAll();
    final topics = ref.read(pushServiceProvider).unsubscribeSectionTopic();
    await _clearClubFollows();
    await topics;
  }

  Future<void> _clearClubFollows() async {
    try {
      if (Firebase.apps.isNotEmpty &&
          FirebaseAuth.instance.currentUser != null) {
        await ref.read(clubCoordinatorApiProvider).syncFollowedClubs(const {});
      }
    } catch (_) {}
  }

  Future<void> enterLiveSession({
    required String accessToken,
    String? rawTokenJson,
    String? studentId,
    bool clearCachedDataIfIdentityUnknown = false,
    bool isReauth = false,
  }) async {
    final localSignOut = _localSignOut;
    if (localSignOut != null) await localSignOut;
    final clubSignOut = _clubSignOut;
    if (clubSignOut != null) await clubSignOut;
    final presenceSignOut = _presenceSignOut;
    if (presenceSignOut != null) await presenceSignOut;
    _signedOutInProcess = false;
    final cleanToken = accessToken.trim();
    final prefs = ref.read(appPreferencesProvider);
    final store = ref.read(secureCredentialStoreProvider);
    final previousId = normalizeStudentAccountId(state.studentId) ??
        normalizeStudentAccountId(state.identity?.studentId) ??
        normalizeStudentAccountId(prefs?.lastStudentId);
    final firebaseOwnerId = normalizeStudentAccountId(
      prefs?.firebaseUidOwnerStudentId,
    );
    final incomingId = normalizeStudentAccountId(studentId);
    final switchedAccount = _isDifferentStudentAccount(incomingId, previousId) ||
        (clearCachedDataIfIdentityUnknown &&
            incomingId == null &&
            previousId != null);
    final switchedFirebaseOwner = _isDifferentStudentAccount(
      incomingId,
      firebaseOwnerId,
    );

    if (switchedAccount || switchedFirebaseOwner) {
      await ref.read(iumsApiClientProvider).clearCookies();
      await _clearAccountNotifications(prefs);
      if (switchedAccount) {
        try {
          await ref.read(snapshotCacheProvider).clearAll();
        } catch (_) {}
        try {
          await prefs?.clearAppIdentity();
        } catch (_) {}
        if (incomingId == null) {
          try {
            await prefs?.setLastStudentId(null);
          } catch (_) {}
        }
        try {
          final savedCreds = await store.readCredentials();
          if (savedCreds != null &&
              (incomingId == null ||
                  savedCreds.studentId.trim() != incomingId)) {
            await store.clearCredentials();
            await prefs?.setAutoSyncEnabled(false);
          }
        } catch (_) {}
        ref.read(cgpaUnlockedProvider.notifier).state = false;
        ref.read(lastSyncedAtProvider.notifier).state = null;
      }
      await _bestEffort(
        () => ref.read(studentPresenceServiceProvider).recordSignedOut(),
      );
      ref.read(userSectionCoordinatorProvider).reset();
      await _signOutFirebaseSafely();
    }

    ref.read(iumsApiClientProvider).setAccessToken(cleanToken);

    try {
      await store.saveSessionToken(
        accessToken: cleanToken,
        rawTokenJson: rawTokenJson,
      );
    } catch (_) {}

    await prefs?.setIsSignedIn(true);
    await prefs?.setIsDemoMode(false);
    if (incomingId != null) {
      await prefs?.setLastStudentId(incomingId);
      await prefs?.setFirebaseUidOwnerStudentId(incomingId);
    }

    ref.read(iumsSessionStateProvider.notifier).state = IumsSessionState.active;
    ref.read(pendingNotificationPromptProvider.notifier).state = true;

    final candidateId = incomingId ??
        normalizeStudentAccountId(state.studentId) ??
        normalizeStudentAccountId(state.identity?.studentId) ??
        normalizeStudentAccountId(prefs?.lastStudentId) ??
        CgpaPinStore.defaultAccountKey;
    final pinStore = ref.read(onlineCgpaPinStoreProvider);
    if (isReauth) {
      unawaited(pinStore.syncExistingPin(candidateId));
    } else {
      final needsSetup = await shouldSetUpCgpaPin(
        pinStore,
        candidateId,
        timeout: const Duration(seconds: 12),
      );
      if (ref.read(iumsApiClientProvider).accessToken != cleanToken) return;
      ref.read(needsCgpaPinSetupProvider.notifier).state = needsSetup;
    }

    state = state.copyWith(
      authMode: AuthMode.livePortalSession,
      studentId: incomingId ?? (switchedAccount ? null : state.studentId),
      clearIdentity: switchedAccount,
      clearStudentId: switchedAccount && incomingId == null,
      sessionRevision: state.sessionRevision + 1,
    );
  }

  Future<void> enterDemoMode() async {
    final localSignOut = _localSignOut;
    if (localSignOut != null) await localSignOut;
    final clubSignOut = _clubSignOut;
    if (clubSignOut != null) await clubSignOut;
    final presenceSignOut = _presenceSignOut;
    if (presenceSignOut != null) await presenceSignOut;
    _signedOutInProcess = false;

    final prefs = ref.read(appPreferencesProvider);
    await prefs?.setIsDemoMode(true);
    await prefs?.setIsSignedIn(true);

    ref.read(iumsSessionStateProvider.notifier).state = IumsSessionState.active;
    ref.read(cgpaUnlockedProvider.notifier).state = false;
    ref.read(needsCgpaPinSetupProvider.notifier).state = false;
    ref.read(pendingNotificationPromptProvider.notifier).state = false;

    state = AppSessionState(
      authMode: AuthMode.demoMode,
      studentId: DemoIumsRepository.demoStudentId,
      sessionRevision: state.sessionRevision + 1,
    );
  }

  Future<void> saveIdentity(AppIdentity identity) async {
    if (!identity.isValid || _signedOutInProcess) return;
    final sessionRevision = state.sessionRevision;
    bool sessionChanged() =>
        _signedOutInProcess || state.sessionRevision != sessionRevision;
    final prefs = ref.read(appPreferencesProvider);
    final firebaseOwnerId = normalizeStudentAccountId(
      prefs?.firebaseUidOwnerStudentId,
    );
    final incomingCleanId = normalizeStudentAccountId(identity.studentId);
    if (_isDifferentStudentAccount(incomingCleanId, firebaseOwnerId)) {
      await _clearAccountNotifications(prefs);
      if (sessionChanged()) return;
      await _bestEffort(
        () => ref.read(studentPresenceServiceProvider).recordSignedOut(),
      );
      if (sessionChanged()) return;
      await _signOutFirebaseSafely();
      if (sessionChanged()) return;
      await prefs?.setIsSignedIn(true);
      if (sessionChanged()) return;
      ref.read(userSectionCoordinatorProvider).reset();
      ref.invalidate(sectionSharedQuizzesProvider);
      try {
        await prefs?.setFirebaseUidOwnerStudentId(incomingCleanId);
      } catch (_) {}
    } else if (incomingCleanId != null && firebaseOwnerId == null) {
      try {
        await prefs?.setFirebaseUidOwnerStudentId(incomingCleanId);
      } catch (_) {}
    }
    if (sessionChanged()) return;
    try {
      await prefs?.saveAppIdentity(identity);
    } catch (_) {}

    if (sessionChanged() ||
        state.authMode == AuthMode.unauthenticated ||
        state.authMode == AuthMode.demoMode) {
      return;
    }
    if (state.identity == identity && state.studentId == identity.studentId) {
      return;
    }
    state = state.copyWith(studentId: identity.studentId, identity: identity);
  }

  void markSessionExpired() {
    if (state.authMode != AuthMode.livePortalSession) return;
    if (state.identity != null || state.studentId != null) {
      state = state.copyWith(authMode: AuthMode.cachedSession);
    }
  }

  Future<void> signOut() {
    if (!state.isAuthenticated) return _localSignOut ?? Future<void>.value();
    if (state.isDemo) {
      _signedOutInProcess = true;
      final prefs = ref.read(appPreferencesProvider);
      final cleanup = Future.wait<void>([
        _bestEffort(() async => prefs?.setIsSignedIn(false)),
        _bestEffort(() async => prefs?.setIsDemoMode(false)),
      ]);
      ref.read(cgpaUnlockedProvider.notifier).state = false;
      ref.read(lastSyncedAtProvider.notifier).state = null;
      ref.read(pendingDeepLinkRouteProvider.notifier).state = null;
      ref.read(pendingNotificationPromptProvider.notifier).state = false;
      ref.read(needsCgpaPinSetupProvider.notifier).state = false;
      state = AppSessionState(
        authMode: AuthMode.unauthenticated,
        sessionRevision: state.sessionRevision + 1,
      );
      return cleanup;
    }
    _signedOutInProcess = true;
    final prefs = ref.read(appPreferencesProvider);
    final currentOwner = normalizeStudentAccountId(state.studentId) ??
        normalizeStudentAccountId(state.identity?.studentId) ??
        normalizeStudentAccountId(prefs?.lastStudentId);

    // Start persisting the signed-out flag before removing local account data.
    final signedOut = _bestEffort(() async => prefs?.setIsSignedIn(false));
    final client = ref.read(iumsApiClientProvider);
    final cookies = _bestEffort(client.clearCookies);
    ref.invalidate(iumsApiClientProvider);
    final credentials = ref.read(secureCredentialStoreProvider);
    final cache = ref.read(snapshotCacheProvider);
    final clearWebView = ref.read(webViewSessionCleanerProvider);
    final reminders = ref.read(examNotificationServiceProvider);
    final presence = ref.read(studentPresenceServiceProvider);
    final push = ref.read(pushServiceProvider);

    // Keep local cleanup ahead of the next login so it cannot erase new data.
    final cleanup = Future.wait<void>([
      _bestEffort(() async {
        await signedOut;
        try {
          if (currentOwner != null) {
            await prefs?.setFirebaseUidOwnerStudentId(currentOwner);
          }
        } finally {
          await prefs?.clearSession();
        }
      }),
      cookies,
      _bestEffort(credentials.clearAll),
      _bestEffort(cache.clearAll),
      _bestEffort(clearWebView),
      _bestEffort(() => RoutineNotification.sync(null)),
      _bestEffort(reminders.clearAll),
    ]).then<void>((_) => _localSignOut = null);
    _localSignOut = cleanup;

    // Keep the anonymous Firebase Auth UID on-device so the same student
    // retains quiz ownership when they sign back in.
    ref.read(userSectionCoordinatorProvider).reset();
    _presenceSignOut = _bestEffort(presence.recordSignedOut)
        .whenComplete(() => _presenceSignOut = null);
    unawaited(_bestEffort(push.unsubscribeSectionTopic));
    _clubSignOut = _clearClubFollows().whenComplete(() => _clubSignOut = null);
    ref.read(cgpaUnlockedProvider.notifier).state = false;
    ref.read(lastSyncedAtProvider.notifier).state = null;
    ref.read(pendingDeepLinkRouteProvider.notifier).state = null;
    ref.read(pendingNotificationPromptProvider.notifier).state = false;

    state = AppSessionState(
      authMode: AuthMode.unauthenticated,
      sessionRevision: state.sessionRevision + 1,
    );
    ref.read(needsCgpaPinSetupProvider.notifier).state = false;
    return cleanup;
  }

  Future<void> _bestEffort(Future<void> Function() cleanup) async {
    try {
      await cleanup();
    } catch (_) {}
  }
}

final appSessionProvider =
    NotifierProvider<AppSessionNotifier, AppSessionState>(
  AppSessionNotifier.new,
);

final Provider<IumsRepository> iumsRepositoryProvider =
    Provider<IumsRepository>((ref) {
  final repoKey = ref.watch(
    appSessionProvider.select(
      (s) => (s.authMode == AuthMode.demoMode, s.sessionRevision),
    ),
  );
  if (repoKey.$1) {
    return DemoIumsRepository(catalog: ref.watch(routineCatalogServiceProvider));
  }

  var disposed = false;
  ref.onDispose(() => disposed = true);

  final client = ref.watch(iumsApiClientProvider);
  final cache = ref.watch(snapshotCacheProvider);
  final routineCatalog = ref.watch(routineCatalogServiceProvider);

  return CachedIumsRepository(
    remote: LiveIumsRepository(client, routineCatalog: routineCatalog),
    cache: cache,
    routineCatalog: routineCatalog,
    readIdentity: () =>
        ref.read(appSessionProvider).identity ??
        ref.read(appPreferencesProvider)?.appIdentity,
    readActiveStudentId: () =>
        normalizeStudentAccountId(ref.read(appSessionProvider).studentId) ??
        normalizeStudentAccountId(
          ref.read(appSessionProvider).identity?.studentId,
        ) ??
        normalizeStudentAccountId(
          ref.read(appPreferencesProvider)?.lastStudentId,
        ),
    readSessionRevision: () {
      if (disposed) return -1;
      final signedIn = ref.read(appPreferencesProvider)?.isSignedIn ?? false;
      return ref.read(appSessionProvider).sessionRevision * 2 +
          (signedIn ? 1 : 0);
    },
    hasLiveToken: () => client.hasToken,
    shouldAutoRefresh: ({required scope, required syncedAt}) {
      if (disposed) return false;
      final windows = ref.read(syncWindowsProvider);
      return SyncPolicy.shouldAutoRefresh(
        syncedAt: syncedAt,
        now: DateTime.now(),
        syncWindows: windows,
      );
    },
    onSynced: (syncedAt) {
      Future.microtask(() {
        if (disposed) return;
        final current = ref.read(lastSyncedAtProvider);
        if (current == null || syncedAt.isAfter(current)) {
          ref.read(lastSyncedAtProvider.notifier).state = syncedAt;
        }
      });
    },
    onSessionExpired: () {
      Future.microtask(() {
        if (disposed) return;
        ref.read(iumsSessionStateProvider.notifier).state =
            IumsSessionState.expired;
        ref.read(appSessionProvider.notifier).markSessionExpired();
      });
    },
    onBackgroundRefreshed: (scope) {
      Future.microtask(() {
        if (disposed) return;
        ref.read(cacheRefreshRevisionProvider.notifier).update(
              (current) => <String, int>{
                ...current,
                scope: (current[scope] ?? 0) + 1,
              },
            );
      });
    },
    readCachedNotices: () =>
        ref.read(appPreferencesProvider)?.getCachedNotices() ??
        const <NoticeItem>[],
    readNoticesSyncedAt: () =>
        ref.read(appPreferencesProvider)?.noticesSyncedAt,
    writeCachedNotices: (notices, syncedAt) async {
      await ref
          .read(appPreferencesProvider)
          ?.saveCachedNotices(notices, syncedAt: syncedAt);
    },
  );
});

final FutureProvider<StudentProfile> profileProvider =
    FutureProvider<StudentProfile>((ref) async {
  ref.watch(
    cacheRefreshRevisionProvider.select(
      (m) => m[CachedIumsRepository.scopeProfile] ?? 0,
    ),
  );
  final repo = ref.watch(iumsRepositoryProvider);
  final sessionRevision = ref.read(appSessionProvider).sessionRevision;
  final profile = await repo.fetchProfile();
  StartupTrace.mark('profile');
  if (sessionRevision != ref.read(appSessionProvider).sessionRevision) {
    return profile;
  }
  final cleanId = normalizeStudentAccountId(profile.id);
  if (cleanId != null) {
    if (repo.isDemo) {
      if (!ref.read(appSessionProvider).isDemo) {
        try {
          await ref.read(appPreferencesProvider)?.setLastStudentId(cleanId);
        } catch (_) {}
      }
    } else {
      final identity = AppIdentity.fromProfile(
        profile,
        termId: ref.read(currentTermIdProvider),
      );
      await ref.read(appSessionProvider.notifier).saveIdentity(identity);
    }
  }
  return profile;
});

final appIdentityProvider = Provider<AppIdentity?>((ref) {
  final session = ref.watch(appSessionProvider);
  if (!session.isAuthenticated) return null;
  if (session.identity != null && session.identity!.isValid) {
    return session.identity;
  }
  final profile = ref.watch(profileProvider).valueOrNull;
  if (profile == null) return null;
  final derived = AppIdentity.fromProfile(
    profile,
    termId: ref.read(currentTermIdProvider),
  );
  return derived.isValid ? derived : null;
});

final publishedQuizTermProvider = FutureProvider<String?>((ref) async {
  final prefs = ref.watch(appPreferencesProvider);
  final term = await ref.watch(dataManifestServiceProvider).loadPublishedTermId();
  if (term == null) return null;
  final normalized = SectionKey.normalizeTermId(term);
  // A full release may have finished while the metadata request was running.
  return prefs?.cachedCurrentTermId ?? normalized;
});

final sectionKeyProvider = Provider<String?>((ref) {
  final identity = ref.watch(appIdentityProvider);
  if (identity == null || !identity.isValid) return null;
  final manifestTermId = ref.watch(currentTermIdProvider);
  if (manifestTermId != null) return SectionKey.from(identity, manifestTermId);
  final session = ref.watch(appSessionProvider);
  if (!session.hasLiveIumsSession) return SectionKey.from(identity);
  final publishedTerm = ref.watch(publishedQuizTermProvider).valueOrNull;
  if (publishedTerm == null) return null;
  return SectionKey.from(identity, publishedTerm);
});

String? normalizeStudentAccountId(String? raw) {
  final clean = raw?.trim() ?? '';
  final lower = clean.toLowerCase();
  if (clean.isEmpty ||
      lower == 'n/a' ||
      lower == 'na' ||
      lower == 'null' ||
      lower == 'unknown' ||
      lower == CgpaPinStore.defaultAccountKey) {
    return null;
  }
  return clean;
}

String? canonicalStudentAccountId(String? raw) {
  final normalized = normalizeStudentAccountId(raw);
  if (normalized == null) return null;
  return normalized.toLowerCase().replaceAll(RegExp(r'[\s._-]+'), '');
}

bool _isDifferentStudentAccount(String? a, String? b) {
  final ca = canonicalStudentAccountId(a);
  final cb = canonicalStudentAccountId(b);
  return ca != null && cb != null && ca != cb;
}

Future<String> resolveCgpaAccountId(
  WidgetRef ref, {
  String? preferredId,
  Duration profileWaitTimeout = const Duration(seconds: 4),
}) async {
  final session = ref.read(appSessionProvider);
  final direct = normalizeStudentAccountId(session.studentId) ??
      normalizeStudentAccountId(session.identity?.studentId) ??
      normalizeStudentAccountId(preferredId) ??
      normalizeStudentAccountId(ref.read(profileProvider).valueOrNull?.id) ??
      normalizeStudentAccountId(
        ref.read(appPreferencesProvider)?.lastStudentId,
      );
  if (direct != null) return direct;

  try {
    final fetched =
        await ref.read(profileProvider.future).timeout(profileWaitTimeout);
    final fetchedId = normalizeStudentAccountId(fetched.id);
    if (fetchedId != null) return fetchedId;
  } catch (_) {}

  return CgpaPinStore.defaultAccountKey;
}

final profilePhotoProvider = FutureProvider<Uint8List?>((ref) async {
  ref.watch(
    cacheRefreshRevisionProvider.select(
      (m) => m[CachedIumsRepository.scopeProfilePhoto] ?? 0,
    ),
  );
  final profile = await ref.watch(profileProvider.future);
  return ref.watch(iumsRepositoryProvider).fetchProfilePhoto(profile.id);
});

final resultsProvider = FutureProvider<AcademicResults>((ref) {
  ref.watch(
    cacheRefreshRevisionProvider.select(
      (m) => m[CachedIumsRepository.scopeResults] ?? 0,
    ),
  );
  return ref.watch(iumsRepositoryProvider).fetchResults();
});

final routineProvider = FutureProvider<List<RoutineClass>>((ref) {
  // Only changes that can alter the saved section require another lookup.
  ref.watch(appSessionProvider.select((session) {
    final id = session.identity;
    if (id == null) return null;
    return (
      id.studentId, id.departmentCode, id.department, id.yearSemester,
      id.year, id.academicSemester, id.theorySection, id.section,
    );
  }));
  ref.watch(
    cacheRefreshRevisionProvider.select(
      (m) => m[CachedIumsRepository.scopeRoutine] ?? 0,
    ),
  );
  return ref.watch(iumsRepositoryProvider).fetchRoutine().whenComplete(
    () => StartupTrace.mark('routine'),
  );
});

class RoutineFilters extends Notifier<RoutineSelection> {
  String? _key;
  @override
  RoutineSelection build() {
    final session = ref.watch(appSessionProvider);
    final section = ref.watch(sectionKeyProvider);
    final id = session.studentId ?? session.identity?.studentId;
    _key = section != null && id != null ? '${id}_$section' : null;
    final stored = _key == null
        ? null
        : ref.watch(appPreferencesProvider)?.routineFilters(_key!);
    if (stored == null || stored.isEmpty) return const RoutineSelection();
    return RoutineSelection(
      lab: stored.first == 'auto' ? null : stored.first,
      tracks: stored.skip(1).toSet(),
    );
  }

  void select(RoutineSelection value) {
    state = value;
    if (_key != null) {
      unawaited(
        ref.read(appPreferencesProvider)?.saveRoutineFilters(_key!, [
          value.lab ?? 'auto',
          ...value.tracks,
        ]),
      );
    }
  }
}

final routineFiltersProvider =
    NotifierProvider<RoutineFilters, RoutineSelection>(RoutineFilters.new);
final selectedRoutineProvider = Provider<AsyncValue<List<RoutineClass>>>((ref) {
  final selection = ref.watch(routineFiltersProvider);
  final profile = ref.watch(profileProvider).valueOrNull;
  final identity = ref.watch(appSessionProvider).identity;
  final automaticLab = profile != null
      ? RoutineCatalog.detectLabGroup(profile)
      : RegExp(r'\b[A-Z][12]\b')
            .firstMatch(identity?.section.toUpperCase() ?? '')
            ?.group(0);
  return ref
      .watch(routineProvider)
      .whenData((slots) => selection.apply(slots, automaticLab: automaticLab));
});

/// Injectable clock for [RoutineScreen] so tests and screenshot tooling can
/// deterministically render live/completed class timing states.
final routineClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

final notificationPermissionRevisionProvider = StateProvider<int>((ref) => 0);

final paymentsProvider = FutureProvider<PaymentSummary>((ref) {
  ref.watch(
    cacheRefreshRevisionProvider.select(
      (m) => m[CachedIumsRepository.scopePayments] ?? 0,
    ),
  );
  return ref.watch(iumsRepositoryProvider).fetchPayments();
});

final attendanceProvider = FutureProvider<List<CourseAttendance>>((ref) {
  return ref.watch(iumsRepositoryProvider).fetchAttendance();
});

final noticesProvider = FutureProvider<List<NoticeItem>>((ref) {
  ref.watch(
    cacheRefreshRevisionProvider.select(
      (m) => m[CachedIumsRepository.scopeNotices] ?? 0,
    ),
  );
  return ref.watch(iumsRepositoryProvider).fetchNotices();
});

class SeenNoticeIdsNotifier extends Notifier<Set<String>> {
  String? _accountId;

  @override
  Set<String> build() {
    final prefs = ref.watch(appPreferencesProvider);
    final session = ref.watch(appSessionProvider);
    final profile = ref.watch(profileProvider).valueOrNull;

    final profileId =
        (profile?.id != null && profile!.id.isNotEmpty && profile.id != 'N/A')
            ? profile.id
            : null;
    final savedId = (session.studentId != null &&
            session.studentId!.isNotEmpty &&
            session.studentId != 'N/A')
        ? session.studentId
        : prefs?.lastStudentId;
    _accountId = profileId ?? savedId;

    return prefs?.seenNoticeIdsFor(_accountId) ?? const <String>{};
  }

  Future<void> markSeen(Iterable<String> ids) async {
    final cleanIds =
        ids.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
    if (cleanIds.isEmpty) return;
    if (cleanIds.every(state.contains)) return;

    final next = <String>{...state, ...cleanIds};
    state = next;

    if (ref.read(appSessionProvider).isDemo) return;
    final prefs = ref.read(appPreferencesProvider);
    if (prefs != null) {
      await prefs.markNoticesSeenFor(_accountId, cleanIds);
    }
  }
}

final seenNoticeIdsProvider =
    NotifierProvider<SeenNoticeIdsNotifier, Set<String>>(
  SeenNoticeIdsNotifier.new,
);

final unreadNoticeCountProvider = Provider<int>((ref) {
  final notices =
      ref.watch(noticesProvider).valueOrNull ?? const <NoticeItem>[];
  final seenIds = ref.watch(seenNoticeIdsProvider);
  return notices
      .where((n) => n.isUnread && !seenIds.contains(n.id.trim()))
      .length;
});

/// Canonical identifiers for every explorable section inside the More tab.
abstract final class MoreExplorationSections {
  static const String profile = 'profile';
  static String profileForStudent(String studentId) =>
      'profile:${studentId.trim().toLowerCase()}';
  static const String holidays = 'holidays';
  static const String allRoutines = 'all_routines';
  static const String payments = 'payments';
  static const String notices = 'notices';
  static const String clubs = 'clubs';
  static const String portal = 'portal';
  static const String settings = 'settings';
  static const String feedback = 'feedback';
  static const String updates = 'updates';
  static const String about = 'about';

  static const Set<String> all = <String>{
    profile,
    notices,
    clubs,
    holidays,
    allRoutines,
    payments,
    portal,
    settings,
    feedback,
    updates,
    about,
  };
}

class VisitedMoreSectionsNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    final prefs = ref.watch(appPreferencesProvider);
    return prefs?.visitedMoreSections ?? const <String>{};
  }

  Future<void> markVisited(String sectionId) async {
    final clean = sectionId.trim();
    if (clean.isEmpty || state.contains(clean)) return;
    final next = <String>{...state, clean};
    state = next;
    await ref.read(appPreferencesProvider)?.markMoreSectionVisited(clean);
  }
}

final visitedMoreSectionsProvider =
    NotifierProvider<VisitedMoreSectionsNotifier, Set<String>>(
  VisitedMoreSectionsNotifier.new,
);

final hasUnvisitedMoreSectionsProvider = Provider<bool>((ref) {
  final visited = ref.watch(visitedMoreSectionsProvider);
  return MoreExplorationSections.all.any((id) => !visited.contains(id));
});

final routineCatalogServiceProvider = Provider<RoutineCatalogService>((ref) {
  final manifestService = ref.watch(dataManifestServiceProvider);
  return RoutineCatalogService(
    remoteDataSource: manifestService.loadRoutineCatalog,
  );
});

final routineCatalogProvider = FutureProvider<RoutineCatalog>((ref) async {
  ref.watch(remoteDataRevisionProvider);
  final catalog = await ref.watch(routineCatalogServiceProvider).loadCatalog();
  if (catalog.departments.isEmpty &&
      ref.watch(appSessionProvider.select((s) => s.isDemo))) {
    return DemoIumsRepository.demoRoutineCatalog();
  }
  return catalog;
});

final academicCalendarProvider = FutureProvider<AcademicCalendar>((ref) async {
  ref.watch(remoteDataRevisionProvider);
  final calendar =
      await ref.watch(dataManifestServiceProvider).loadAcademicCalendar();
  if (calendar.events.isEmpty &&
      ref.watch(appSessionProvider.select((s) => s.isDemo))) {
    return DemoIumsRepository.demoAcademicCalendar(
      now: ref.read(routineClockProvider)(),
    );
  }
  return calendar;
});

final holidaysProvider = FutureProvider<HolidayCalendar>((ref) async {
  ref.watch(remoteDataRevisionProvider);
  final holidays =
      await ref.watch(dataManifestServiceProvider).loadHolidayCalendar();
  if (holidays.holidays.isEmpty &&
      ref.watch(appSessionProvider.select((s) => s.isDemo))) {
    return DemoIumsRepository.demoHolidayCalendar(
      now: ref.read(routineClockProvider)(),
    );
  }
  return holidays;
});

/// Keep the OS schedule current even if the Routine tab has never been opened.
/// Retain the last good timetable across temporary fetch failures.
final routineNotificationProvider = Provider<void>((ref) {
  // Before restoration the session looks signed out. Never delete the native
  // offline schedule in that window, even if the process dies mid-launch.
  if (!RoutineNotification.supported ||
      !ref.watch(postLaunchProvider) ||
      !ref.watch(sessionReadyProvider) ||
      ref.watch(appPreferencesProvider) == null) {
    return;
  }
  final session = ref.watch(appSessionProvider);
  final enabled = ref.watch(
    notificationPrefsProvider.select((p) => p.routineEnabled),
  );
  if (!session.isAuthenticated || session.isDemo || !enabled) {
    unawaited(RoutineNotification.sync(null));
    return;
  }
  final routine = ref.watch(selectedRoutineProvider);
  final holidays = ref.watch(holidaysProvider);
  final exams = ref.watch(academicCalendarProvider);
  if (routine is! AsyncData<List<RoutineClass>> ||
      holidays is! AsyncData<HolidayCalendar> ||
      exams is! AsyncData<AcademicCalendar>) {
    return;
  }
  unawaited(RoutineNotification.sync(RoutineNotification.encode(
    routine.value,
    holidays.value,
    exams.value,
  )));
});

final routineExactAlarmProvider = FutureProvider<bool>((ref) {
  return ref.read(examNotificationServiceProvider).canScheduleExactly();
});

/// Per-student-account local quiz countdown store.
/// Keyed by the authenticated student ID so different student accounts on the
/// same phone never share or overwrite each other's scheduled quizzes.
class ScheduledQuizzesNotifier extends Notifier<List<ScheduledQuiz>> {
  String _accountKey = 'guest';

  @override
  List<ScheduledQuiz> build() {
    final prefs = ref.watch(appPreferencesProvider);
    final session = ref.watch(appSessionProvider);
    if (session.isDemo) {
      return DemoIumsRepository.demoPrivateQuizzes(
        now: ref.read(routineClockProvider)(),
      );
    }
    final profile = ref.watch(profileProvider).valueOrNull;

    final profileId =
        (profile?.id != null && profile!.id.isNotEmpty && profile.id != 'N/A')
            ? profile.id
            : null;
    final savedId = (session.studentId != null &&
            session.studentId!.isNotEmpty &&
            session.studentId != 'N/A')
        ? session.studentId
        : prefs?.lastStudentId;
    final resolvedId = profileId ?? savedId ?? 'guest';
    _accountKey = resolvedId;

    final raw = prefs?.getScheduledQuizzesJson(_accountKey);
    final list = ScheduledQuiz.decodeList(raw).toList()
      ..sort((a, b) => a.dateTime.compareTo(b.dateTime));

    return list;
  }

  Future<void> _persist(List<ScheduledQuiz> next) async {
    final sorted = List<ScheduledQuiz>.from(next)
      ..sort((a, b) => a.dateTime.compareTo(b.dateTime));
    state = sorted;
    final session = ref.read(appSessionProvider);
    if (session.isDemo) return;
    final prefs = ref.read(appPreferencesProvider);
    if (prefs != null) {
      await prefs.saveScheduledQuizzesJson(
        _accountKey,
        ScheduledQuiz.encodeList(sorted),
      );
    }
  }

  Future<void> addQuiz(ScheduledQuiz quiz) async {
    if (!ref.read(appSessionProvider).isDemo) {
      await ref.read(examNotificationServiceProvider).requestPermission();
    }
    await _persist(<ScheduledQuiz>[...state, quiz]);
  }

  Future<void> editPrivateQuiz(
    ScheduledQuiz original,
    ScheduledQuiz next,
  ) async {
    final index = state.indexWhere((q) => q.id == original.id && !q.isShared);
    if (index < 0 ||
        next.id != original.id ||
        next.isShared ||
        state[index].dateTime != original.dateTime ||
        state[index].room != original.room ||
        state[index].topic != original.topic ||
        !original.isUpcomingAt(DateTime.now()) ||
        !next.isUpcomingAt(DateTime.now())) {
      throw const ServerFailure(
        'This quiz changed or expired. Reopen it to continue.',
      );
    }
    await _persist([...state]..[index] = next);
  }

  Future<void> removeQuiz(String id) async {
    await _persist(state.where((q) => q.id != id).toList(growable: false));
  }

  Future<void> clearExpired(DateTime now) async {
    await _persist(
      state.where((q) => q.isUpcomingAt(now)).toList(growable: false),
    );
  }
}

final scheduledQuizzesProvider =
    NotifierProvider<ScheduledQuizzesNotifier, List<ScheduledQuiz>>(
  ScheduledQuizzesNotifier.new,
);

/// Local per-student shared-quiz state (pinned copies, locally hidden IDs,
/// and quizzes created by this student).
@immutable
class LocalQuizPersonalState {
  const LocalQuizPersonalState({
    this.hiddenRemoteIds = const <String>{},
    this.pinnedSnapshots = const <ScheduledQuiz>[],
    this.myCreatedRemoteIds = const <String>{},
  });

  final Set<String> hiddenRemoteIds;
  final List<ScheduledQuiz> pinnedSnapshots;
  final Set<String> myCreatedRemoteIds;

  LocalQuizPersonalState copyWith({
    Set<String>? hiddenRemoteIds,
    List<ScheduledQuiz>? pinnedSnapshots,
    Set<String>? myCreatedRemoteIds,
  }) {
    return LocalQuizPersonalState(
      hiddenRemoteIds: hiddenRemoteIds ?? this.hiddenRemoteIds,
      pinnedSnapshots: pinnedSnapshots ?? this.pinnedSnapshots,
      myCreatedRemoteIds: myCreatedRemoteIds ?? this.myCreatedRemoteIds,
    );
  }
}

class LocalQuizPersonalNotifier extends Notifier<LocalQuizPersonalState> {
  String _accountKey = 'guest';

  @override
  LocalQuizPersonalState build() {
    final prefs = ref.watch(appPreferencesProvider);
    final session = ref.watch(appSessionProvider);
    if (session.isDemo) return const LocalQuizPersonalState();
    final profile = ref.watch(profileProvider).valueOrNull;

    final profileId =
        (profile?.id != null && profile!.id.isNotEmpty && profile.id != 'N/A')
            ? profile.id
            : null;
    final savedId = (session.studentId != null &&
            session.studentId!.isNotEmpty &&
            session.studentId != 'N/A')
        ? session.studentId
        : prefs?.lastStudentId;
    _accountKey = profileId ?? savedId ?? 'guest';

    if (prefs == null) return const LocalQuizPersonalState();
    return LocalQuizPersonalState(
      hiddenRemoteIds: prefs.hiddenQuizIdsFor(_accountKey),
      pinnedSnapshots: ScheduledQuiz.decodeList(
        prefs.getPinnedQuizzesJson(_accountKey),
      ),
      myCreatedRemoteIds: prefs.myCreatedQuizIdsFor(_accountKey),
    );
  }

  Future<void> pinQuiz(ScheduledQuiz quiz) async {
    final remoteId = quiz.remoteId ?? '';
    if (remoteId.isEmpty) return;
    final nextPinned = <ScheduledQuiz>[
      ...state.pinnedSnapshots.where((p) => p.remoteId != remoteId),
      quiz.copyWith(source: QuizSource.pinned, isPinned: true),
    ];
    final nextHidden = Set<String>.from(state.hiddenRemoteIds)
      ..remove(remoteId);
    state = state.copyWith(
      pinnedSnapshots: nextPinned,
      hiddenRemoteIds: nextHidden,
    );
    if (ref.read(appSessionProvider).isDemo) return;
    final prefs = ref.read(appPreferencesProvider);
    await prefs?.savePinnedQuizzesJson(
      _accountKey,
      ScheduledQuiz.encodeList(nextPinned),
    );
    await prefs?.saveHiddenQuizIdsFor(_accountKey, nextHidden);
  }

  Future<void> unpinQuiz(String remoteId) async {
    final nextPinned = state.pinnedSnapshots
        .where((p) => p.remoteId != remoteId)
        .toList(growable: false);
    state = state.copyWith(pinnedSnapshots: nextPinned);
    if (ref.read(appSessionProvider).isDemo) return;
    await ref.read(appPreferencesProvider)?.savePinnedQuizzesJson(
          _accountKey,
          ScheduledQuiz.encodeList(nextPinned),
        );
  }

  Future<void> hideQuiz(String remoteId) async {
    if (remoteId.isEmpty) return;
    final nextHidden = <String>{...state.hiddenRemoteIds, remoteId};
    final nextPinned = state.pinnedSnapshots
        .where((p) => p.remoteId != remoteId)
        .toList(growable: false);
    state = state.copyWith(
      hiddenRemoteIds: nextHidden,
      pinnedSnapshots: nextPinned,
    );
    if (ref.read(appSessionProvider).isDemo) return;
    final prefs = ref.read(appPreferencesProvider);
    await prefs?.saveHiddenQuizIdsFor(_accountKey, nextHidden);
    await prefs?.savePinnedQuizzesJson(
      _accountKey,
      ScheduledQuiz.encodeList(nextPinned),
    );
  }

  Future<void> unhideQuiz(String remoteId) async {
    final nextHidden = Set<String>.from(state.hiddenRemoteIds)
      ..remove(remoteId);
    state = state.copyWith(hiddenRemoteIds: nextHidden);
    if (ref.read(appSessionProvider).isDemo) return;
    await ref
        .read(appPreferencesProvider)
        ?.saveHiddenQuizIdsFor(_accountKey, nextHidden);
  }

  Future<void> recordCreatedQuiz(String remoteId) async {
    if (remoteId.isEmpty) return;
    final next = <String>{...state.myCreatedRemoteIds, remoteId};
    state = state.copyWith(myCreatedRemoteIds: next);
    await ref
        .read(appPreferencesProvider)
        ?.saveMyCreatedQuizIdsFor(_accountKey, next);
  }

  Future<void> recordCreatedQuizzes(Iterable<String> remoteIds) async {
    final next = <String>{...state.myCreatedRemoteIds};
    var changed = false;
    for (final raw in remoteIds) {
      final clean = raw.trim();
      if (clean.isNotEmpty && next.add(clean)) {
        changed = true;
      }
    }
    if (!changed) return;
    state = state.copyWith(myCreatedRemoteIds: next);
    await ref
        .read(appPreferencesProvider)
        ?.saveMyCreatedQuizIdsFor(_accountKey, next);
  }
}

final localQuizPersonalProvider =
    NotifierProvider<LocalQuizPersonalNotifier, LocalQuizPersonalState>(
  LocalQuizPersonalNotifier.new,
);

/// Nullable [SharedQuizRepository] — returns `null` in demo/unit-test mode or
/// when Firebase has not been initialized.
final sharedQuizRepositoryProvider = Provider<SharedQuizRepository?>((ref) {
  final eligible = ref.watch(appSessionProvider.select(
    (s) => s.isAuthenticated && !s.isDemo,
  ));
  if (!eligible || !ref.watch(firebaseReadyProvider) ||
      ref.watch(iumsRepositoryProvider).isDemo) {
    return null;
  }
  try {
    if (Firebase.apps.isEmpty) return null;
    return SharedQuizRepository(
      prefs: ref.watch(appPreferencesProvider),
      coordinator: ref.watch(userSectionCoordinatorProvider),
    );
  } catch (_) {
    return null;
  }
});

final sectionSharedQuizzesProvider = StreamProvider<List<SharedQuizDoc>>((
  ref,
) async* {
  if (ref.watch(
    appSessionProvider.select((s) => s.isAuthenticated && s.isDemo),
  )) {
    yield DemoIumsRepository.demoSharedQuizzes(
      now: ref.read(routineClockProvider)(),
    );
    return;
  }
  final repo = ref.watch(sharedQuizRepositoryProvider);
  final sectionKey = ref.watch(sectionKeyProvider);
  final canReadSaved = ref.watch(appSessionProvider.select(
    (s) => s.isAuthenticated && !s.isDemo,
  ));
  if ((repo == null && !canReadSaved) || sectionKey == null || sectionKey.isEmpty) {
    yield const <SharedQuizDoc>[];
    return;
  }

  final prefs = ref.watch(appPreferencesProvider);
  final withdrawn = prefs?.withdrawnQuizIds(sectionKey) ?? const <String>{};
  final cutoff = DateTime.now().subtract(const Duration(minutes: 5));
  final cached = prefs
          ?.getCachedSharedQuizzes(sectionKey)
          .where((q) => q.isActive && !withdrawn.contains(q.id) && q.dateTime.isAfter(cutoff))
          .toList(growable: false) ??
      const <SharedQuizDoc>[];
  if (cached.isNotEmpty) {
    yield cached;
  }

  if (repo == null) {
    if (cached.isEmpty) yield const <SharedQuizDoc>[];
    return;
  }
  await for (final live in repo.watchSectionQuizzes(sectionKey)) {
    if (prefs != null) {
      unawaited(prefs.saveCachedSharedQuizzes(sectionKey, live));
    }
    yield live;
  }
});

/// Combined Home & Exams quiz list merging private local quizzes, shared
/// Firestore section quizzes (minus hidden / auto-hidden), and locally pinned
/// copies whose remote doc was withdrawn. Also keeps local countdown alarms in
/// sync for the merged visible list.
final homeQuizzesProvider = Provider<List<ScheduledQuiz>>((ref) {
  final privateQuizzes = ref.watch(scheduledQuizzesProvider);
  final personal = ref.watch(localQuizPersonalProvider);
  final remoteDocs = ref.watch(sectionSharedQuizzesProvider).valueOrNull ??
      const <SharedQuizDoc>[];
  final sharedRepo = ref.watch(sharedQuizRepositoryProvider);
  final currentUid = sharedRepo?.currentUid;

  final merged = QuizListMerger.merge(
    privateQuizzes: privateQuizzes,
    remoteQuizzes: remoteDocs,
    pinnedSnapshots: personal.pinnedSnapshots,
    hiddenRemoteIds: personal.hiddenRemoteIds,
    currentUid: currentUid,
    myCreatedRemoteIds: personal.myCreatedRemoteIds,
  );

  // Keep local countdown alarms synced with the merged visible list (including
  // classmates' shared quizzes only when the quizzes notification toggle is on,
  // while keeping private quizzes scheduled).
  final session = ref.read(appSessionProvider);
  if (session.isAuthenticated && !session.isDemo && ref.watch(postLaunchProvider)) {
    final notifPrefs = ref.watch(notificationPrefsProvider);
    final reminderQuizzes = merged
        .where(
          (q) =>
              !q.wasRemovedByPoster &&
              (q.source == QuizSource.private || notifPrefs.quizzesEnabled),
        )
        .toList(growable: false);
    final majorExams =
        ref.watch(academicCalendarProvider).valueOrNull?.majorExams;
    unawaited(
      ref
          .read(examNotificationServiceProvider)
          .syncReminders(quizzes: reminderQuizzes, majorExams: majorExams),
    );
  }

  return merged;
});
