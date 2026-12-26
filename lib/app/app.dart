import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/background/background_tasks.dart';
import '../core/identity/section_key.dart';
import '../core/remote_config/data_manifest_service.dart';
import '../design/theme/app_theme.dart';
import 'providers.dart';
import 'router.dart';

<<<<<<< Updated upstream
=======
//Newtone more naiiiii......
// aj theke ami ei repo te kamla dibo

>>>>>>> Stashed changes
class IumsApp extends ConsumerStatefulWidget {
  const IumsApp({super.key});

  @override
  ConsumerState<IumsApp> createState() => _IumsAppState();
}

class _IumsAppState extends ConsumerState<IumsApp> with WidgetsBindingObserver {
  bool _pushInitialized = false;
  String? _appVersion;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _pushInitialized) return;
      _pushInitialized = true;
      unawaited(_initPushService());
      unawaited(_resolveAppVersionAndRecordPresence());
    });
  }

  Future<void> _resolveAppVersionAndRecordPresence() async {
    try {
      final platform = ref.read(appUpdatePlatformProvider);
      if (platform.isSupported) {
        final env = await platform.getEnvironment();
        _appVersion =
            '${env.appVersion.major}.${env.appVersion.minor}.${env.appVersion.patch}';
      }
    } catch (_) {}
    if (!mounted) return;
    _recordStudentPresence();
  }

  void _recordStudentPresence({bool force = false}) {
    final session = ref.read(appSessionProvider);
    if (!session.isAuthenticated || session.isDemo) return;
    final sectionKey = ref.read(sectionKeyProvider);
    if (sectionKey == null || sectionKey.isEmpty) return;
    ref.read(userSectionCoordinatorProvider).setDesiredSectionKey(sectionKey);
    unawaited(
      ref.read(studentPresenceServiceProvider).recordActive(
            sectionKey: sectionKey,
            appVersion: _appVersion,
            force: force,
          ),
    );
  }

  Future<void> _initPushService() async {
    final push = ref.read(pushServiceProvider);
    push.configureHandlers(
      onNavigateRoute: (route) {
        if (!mounted) return;
        final router = ref.read(routerProvider);
        if (route.startsWith('/home')) {
          router.go(route);
        } else {
          router.push(route);
        }
      },
      onDataUpdated: () async {
        final result = await ref
            .read(dataManifestServiceProvider)
            .refresh(force: true);
        if (!mounted) return;
        final manifest = result.manifest;
        if (manifest != null) {
          if (manifest.currentTermId.isNotEmpty) {
            final normalizedTerm =
                SectionKey.normalizeTermId(manifest.currentTermId);
            ref.read(currentTermIdProvider.notifier).state = normalizedTerm;
            unawaited(
              ref
                  .read(appPreferencesProvider)
                  ?.setCachedCurrentTermId(normalizedTerm),
            );
          }
          ref.read(syncWindowsProvider.notifier).state = manifest.syncWindows;
        }
        if (result.updatedKeys.isNotEmpty) {
          if (result.updatedKeys.contains(DataManifestService.keyRoutine)) {
            ref.read(routineCatalogServiceProvider).clearMemoryCache();
            await ref.read(snapshotCacheProvider).clearRoutine();
          }
          if (!mounted) return;
          ref.read(remoteDataRevisionProvider.notifier).state++;
        }
      },
      onFcmUnavailable: () {
        unawaited(BackgroundTasks.enableNoticeFallbackPolling());
      },
    );
    await push.initialize(initialSectionKey: ref.read(sectionKeyProvider));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Re-lock CGPA & Results when the app moves to the background.
    // Do NOT lock on `inactive`, because Android's BiometricPrompt triggers it.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      ref.read(cgpaUnlockedProvider.notifier).state = false;
    } else if (state == AppLifecycleState.resumed) {
      _recordStudentPresence();
      final session = ref.read(appSessionProvider);
      if (session.isAuthenticated && !session.isDemo) {
        final quizState = ref.read(sectionSharedQuizzesProvider);
        if (quizState.hasError || !quizState.hasValue) {
          ref.read(userSectionCoordinatorProvider).clearServerConfirmation();
          ref.invalidate(sectionSharedQuizzesProvider);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);

    ref.listen<String?>(sectionKeyProvider, (prev, next) {
      if (prev == next) return;
      ref.read(userSectionCoordinatorProvider).setDesiredSectionKey(next);
      final prefs = ref.read(notificationPrefsProvider);
      unawaited(
        ref.read(pushServiceProvider).syncTopics(
              prefs: prefs,
              sectionKey: next,
            ),
      );
      if (next != null && next.isNotEmpty) {
        _recordStudentPresence(force: true);
      }
    });

    return MaterialApp.router(
      title: 'amraust',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.light,
      routerConfig: router,
    );
  }
}
