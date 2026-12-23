import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/background/background_tasks.dart';
import '../core/remote_config/data_manifest_service.dart';
import '../design/theme/app_theme.dart';
import 'providers.dart';
import 'router.dart';

class IumsApp extends ConsumerStatefulWidget {
  const IumsApp({super.key});

  @override
  ConsumerState<IumsApp> createState() => _IumsAppState();
}

class _IumsAppState extends ConsumerState<IumsApp> with WidgetsBindingObserver {
  bool _pushInitialized = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _pushInitialized) return;
      _pushInitialized = true;
      unawaited(_initPushService());
    });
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
            ref.read(currentTermIdProvider.notifier).state =
                manifest.currentTermId;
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
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);

    ref.listen<String?>(sectionKeyProvider, (prev, next) {
      if (prev == next) return;
      final prefs = ref.read(notificationPrefsProvider);
      unawaited(
        ref.read(pushServiceProvider).syncTopics(
              prefs: prefs,
              sectionKey: next,
            ),
      );
    });

    return MaterialApp.router(
      title: 'AUST IUMS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.light,
      routerConfig: router,
    );
  }
}
