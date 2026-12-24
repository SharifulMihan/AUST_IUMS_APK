import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/identity/section_key.dart';
import '../core/notifications/notification_channels.dart';
import '../core/remote_config/data_manifest_service.dart';
import '../core/update/app_update_models.dart';
import '../design/layout/responsive_layout.dart';
import '../design/theme/app_semantic_colors.dart';
import '../design/tokens/app_tokens.dart';
import '../features/update/presentation/app_update_sheet.dart';
import 'providers.dart';

/// Adaptive navigation shell:
/// - Phones (`< 600dp`): Bottom NavigationBar with spring-animated kinetic
///   emerald top indicator ribbon.
/// - Tablets (`>= 600dp`): Sleek left NavigationRail (extended on `>= 900dp`)
///   with AUST shield crest for comfortable large-screen ergonomics.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({
    required this.navigationShell,
    super.key,
  });

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver {
  static const int _tabCount = 4;
  bool _startupUpdateCheckRan = false;
  bool _updateCheckInFlight = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _startupUpdateCheckRan) return;
      _startupUpdateCheckRan = true;
      unawaited(_checkForAppUpdate(isColdStart: true));
      unawaited(_runStartupRemoteDataRefresh());
      unawaited(_maybePromptNotificationPermission());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_checkForAppUpdate(isColdStart: false));
    }
  }

  Future<void> _maybePromptNotificationPermission() async {
    final pendingFlag = ref.read(pendingNotificationPromptProvider);
    if (pendingFlag) {
      ref.read(pendingNotificationPromptProvider.notifier).state = false;
    }

    final session = ref.read(appSessionProvider);
    final repo = ref.read(iumsRepositoryProvider);
    final prefs = ref.read(appPreferencesProvider);
    if (!session.isAuthenticated ||
        session.isDemo ||
        repo.isDemo ||
        prefs == null) {
      return;
    }
    if (prefs.notificationPromptShown) return;

    final notifService = ref.read(examNotificationServiceProvider);
    if (!pendingFlag) {
      final enabled = await notifService.areNotificationsEnabled();
      if (enabled != false || !mounted) return;
    }

    await prefs.setNotificationPromptShown(true);
    if (!mounted) return;
    final allow = await showNotificationPermissionDialog(context);
    if (allow) {
      await notifService.requestPermission();
    }
  }

  Future<void> _runStartupRemoteDataRefresh() async {
    if (ref.read(appSessionProvider).isDemo) return;
    final manifestService = ref.read(dataManifestServiceProvider);
    final updateService = ref.read(appUpdateServiceProvider);

    String? currentVersion;
    try {
      final platform = ref.read(appUpdatePlatformProvider);
      if (platform.isSupported) {
        final env = await platform.getEnvironment();
        currentVersion =
            '${env.appVersion.major}.${env.appVersion.minor}.${env.appVersion.patch}';
      }
    } catch (_) {}

    final result = await manifestService.refresh(
      force: false,
      currentAppVersion: currentVersion,
    );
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

    if (result.requiresAppUpdate && updateService.isSupportedPlatform) {
      final updateCheck = await updateService.checkForUpdate(force: true);
      if (!mounted) return;
      if (updateCheck.status == AppUpdateCheckStatus.updateAvailable &&
          updateCheck.update != null) {
        ref.read(availableAppUpdateProvider.notifier).state =
            updateCheck.update;
        await showAppUpdateSheet(
          context: context,
          service: updateService,
          update: updateCheck.update!,
        );
      }
    }
  }

  Future<void> _checkForAppUpdate({required bool isColdStart}) async {
    if (_updateCheckInFlight) return;
    final service = ref.read(appUpdateServiceProvider);
    if (!service.isSupportedPlatform) return;

    _updateCheckInFlight = true;
    try {
      if (isColdStart) {
        unawaited(service.cleanupOldApks());
        final cached = await service.getCachedUpdate();
        if (!mounted) return;
        if (cached.status == AppUpdateCheckStatus.updateAvailable &&
            cached.update != null) {
          ref.read(availableAppUpdateProvider.notifier).state = cached.update;
        }
      }

      final result = await service.checkForUpdate(
        bypassCooldown: isColdStart,
      );
      if (!mounted) return;
      if (result.status == AppUpdateCheckStatus.updateAvailable &&
          result.update != null) {
        ref.read(availableAppUpdateProvider.notifier).state = result.update;
        if (!result.isSnoozed) {
          await showAppUpdateSheet(
            context: context,
            service: service,
            update: result.update!,
          );
        }
      } else if (result.status == AppUpdateCheckStatus.upToDate) {
        ref.read(availableAppUpdateProvider.notifier).state = null;
      }
    } finally {
      _updateCheckInFlight = false;
    }
  }

  void _onDestinationSelected(int index) {
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = context.isTablet;
    final isLargeTablet = context.isLargeTablet;
    final currentIndex = widget.navigationShell.currentIndex;
    final navigationShell = widget.navigationShell;
    final semantic = context.semantic;
    final primary = context.colors.primary;
    final hasUpdate = ref.watch(availableAppUpdateProvider) != null;
    final hasUnvisitedMore = ref.watch(hasUnvisitedMoreSectionsProvider);

    if (isTablet) {
      final railSurface = Theme.of(context).cardTheme.color ??
          context.colors.surfaceContainerLowest;
      return Scaffold(
        body: Row(
          children: [
            Container(
              decoration: BoxDecoration(
                color: railSurface,
                border: Border(
                  right: BorderSide(color: semantic.cardBorder),
                ),
              ),
              child: SafeArea(
                child: NavigationRail(
                  selectedIndex: currentIndex,
                  onDestinationSelected: _onDestinationSelected,
                  extended: isLargeTablet,
                  labelType: isLargeTablet
                      ? NavigationRailLabelType.none
                      : NavigationRailLabelType.all,
                  minWidth: 80,
                  minExtendedWidth: 204,
                  backgroundColor: railSurface,
                  indicatorColor: semantic.successContainer,
                  leading: Padding(
                    padding: EdgeInsets.fromLTRB(
                      isLargeTablet ? 16 : 0,
                      14,
                      isLargeTablet ? 16 : 0,
                      20,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: primary.withValues(alpha: 0.2),
                            ),
                          ),
                          child: Image.asset(
                            'assets/images/app_logo.png',
                            fit: BoxFit.contain,
                          ),
                        ),
                        if (isLargeTablet) ...[
                          const SizedBox(width: 10),
                          Text(
                            'AUST IUMS',
                            style: context.textTheme.titleSmall?.copyWith(
                              color: primary,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  destinations: <NavigationRailDestination>[
                    const NavigationRailDestination(
                      icon: Icon(Icons.home_outlined),
                      selectedIcon: Icon(Icons.home_rounded),
                      label: Text('Home'),
                    ),
                    const NavigationRailDestination(
                      icon: Icon(Icons.calendar_month_outlined),
                      selectedIcon: Icon(Icons.calendar_month_rounded),
                      label: Text('Routine'),
                    ),
                    const NavigationRailDestination(
                      icon: Icon(Icons.school_outlined),
                      selectedIcon: Icon(Icons.school_rounded),
                      label: Text('Results'),
                    ),
                    NavigationRailDestination(
                      icon: _MoreNavIcon(
                        selected: false,
                        showUpdateDot: hasUpdate,
                        showExploreDot: hasUnvisitedMore,
                      ),
                      selectedIcon: _MoreNavIcon(
                        selected: true,
                        showUpdateDot: hasUpdate,
                        showExploreDot: hasUnvisitedMore,
                      ),
                      label: const Text('More'),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(child: navigationShell),
          ],
        ),
      );
    }

    // Phone bottom bar with spring-sliding emerald motion indicator ribbon
    final alignmentX = -1.0 + (2.0 * currentIndex / (_tabCount - 1));

    final barSurface = Theme.of(context).cardTheme.color ??
        context.colors.surfaceContainerLowest;
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: barSurface,
          border: Border(
            top: BorderSide(color: semantic.cardBorder),
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: const Color(0xFF064E3B).withValues(alpha: 0.06),
              blurRadius: 14,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Kinetic spring-sliding top emerald indicator ribbon
            SizedBox(
              height: 3.5,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final tabWidth = constraints.maxWidth / _tabCount;
                  return AnimatedAlign(
                    duration: const Duration(milliseconds: 380),
                    curve: Curves.easeOutBack,
                    alignment: Alignment(alignmentX, 0),
                    child: SizedBox(
                      width: tabWidth,
                      child: Center(
                        child: Container(
                          width: 44,
                          height: 3.5,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            gradient: const LinearGradient(
                              colors: <Color>[
                                Color(0xFF065F46),
                                Color(0xFF10B981),
                              ],
                            ),
                            boxShadow: <BoxShadow>[
                              BoxShadow(
                                color: const Color(0xFF10B981)
                                    .withValues(alpha: 0.45),
                                blurRadius: 6,
                                offset: const Offset(0, 1),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            NavigationBar(
              animationDuration: const Duration(milliseconds: 360),
              selectedIndex: currentIndex,
              onDestinationSelected: _onDestinationSelected,
              destinations: <NavigationDestination>[
                const NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded),
                  label: 'Home',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.calendar_month_outlined),
                  selectedIcon: Icon(Icons.calendar_month_rounded),
                  label: 'Routine',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.school_outlined),
                  selectedIcon: Icon(Icons.school_rounded),
                  label: 'Results',
                ),
                NavigationDestination(
                  icon: _MoreNavIcon(
                    selected: false,
                    showUpdateDot: hasUpdate,
                    showExploreDot: hasUnvisitedMore,
                  ),
                  selectedIcon: _MoreNavIcon(
                    selected: true,
                    showUpdateDot: hasUpdate,
                    showExploreDot: hasUnvisitedMore,
                  ),
                  label: 'More',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MoreNavIcon extends StatelessWidget {
  const _MoreNavIcon({
    required this.selected,
    required this.showUpdateDot,
    required this.showExploreDot,
  });

  final bool selected;
  final bool showUpdateDot;
  final bool showExploreDot;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(
      selected ? Icons.grid_view_rounded : Icons.grid_view_outlined,
    );
    if (!showUpdateDot && !showExploreDot) return icon;
    return Badge(
      key: Key(showUpdateDot ? 'more_tab_update_dot' : 'more_tab_explore_dot'),
      smallSize: 8,
      backgroundColor: const Color(0xFFEF4444),
      child: icon,
    );
  }
}

/// Eye-catching 3D perspective kinetic tab transition container.
///
/// Preserves every tab's scroll & widget state while choreographing a 3D
/// perspective sweep, depth zoom, directional glide, and a brief top luminous
/// emerald motion accent when changing tabs.
class AnimatedTabBranchContainer extends StatefulWidget {
  const AnimatedTabBranchContainer({
    required this.currentIndex,
    required this.children,
    super.key,
  });

  final int currentIndex;
  final List<Widget> children;

  @override
  State<AnimatedTabBranchContainer> createState() =>
      _AnimatedTabBranchContainerState();
}

class _AnimatedTabBranchContainerState extends State<AnimatedTabBranchContainer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  int _previousIndex = 0;
  int _direction = 1; // +1 = moving right, -1 = moving left

  @override
  void initState() {
    super.initState();
    _previousIndex = widget.currentIndex;
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(covariant AnimatedTabBranchContainer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.currentIndex != oldWidget.currentIndex) {
      _previousIndex = oldWidget.currentIndex;
      _direction = widget.currentIndex > oldWidget.currentIndex ? 1 : -1;
      _controller
        ..reset()
        ..forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motionCurve = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutExpo,
    );
    final fadeCurve = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = motionCurve.value;
        final fadeT = fadeCurve.value;
        final isAnimating = _controller.isAnimating;

        return Stack(
          fit: StackFit.expand,
          children: [
            ...List<Widget>.generate(widget.children.length, (index) {
              final isCurrent = index == widget.currentIndex;
              final isOutgoing =
                  isAnimating && index == _previousIndex && !isCurrent;

              if (!isCurrent && !isOutgoing) {
                return Offstage(
                  offstage: true,
                  child: TickerMode(
                    enabled: false,
                    child: widget.children[index],
                  ),
                );
              }

              final double opacity;
              final double dx;
              final double scale;
              final double rotY;

              if (isCurrent) {
                opacity = fadeT.clamp(0.0, 1.0);
                dx = (1.0 - t) * 0.16 * _direction;
                scale = 0.935 + (0.065 * t);
                rotY = (1.0 - t) * -0.075 * _direction;
              } else {
                opacity = (1.0 - fadeT).clamp(0.0, 1.0);
                dx = -t * 0.11 * _direction;
                scale = 1.0 - (0.065 * t);
                rotY = t * 0.065 * _direction;
              }

              final perspective = Matrix4.identity()
                ..setEntry(3, 2, 0.0012)
                ..rotateY(rotY);

              return IgnorePointer(
                ignoring: !isCurrent,
                child: TickerMode(
                  enabled: isCurrent,
                  child: Opacity(
                    opacity: opacity,
                    child: FractionalTranslation(
                      translation: Offset(dx, 0),
                      child: Transform(
                        alignment: Alignment.center,
                        transform: perspective,
                        child: Transform.scale(
                          scale: scale,
                          child: widget.children[index],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),

            // Kinetic emerald sweep shimmer bar across top during tab transition
            if (isAnimating)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: SafeArea(
                    bottom: false,
                    child: Opacity(
                      opacity: (1.0 - fadeT).clamp(0.0, 0.85),
                      child: FractionalTranslation(
                        translation: Offset(
                          (_direction == 1 ? -1.0 + 2.0 * t : 1.0 - 2.0 * t),
                          0,
                        ),
                        child: Container(
                          height: 2.5,
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: <Color>[
                                Color(0x0010B981),
                                Color(0xFF10B981),
                                Color(0x0010B981),
                              ],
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
      },
    );
  }
}
