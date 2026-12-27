import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/identity/section_key.dart';
import '../core/notifications/notification_channels.dart';
import '../core/remote_config/data_manifest_service.dart';
import '../core/update/app_update_models.dart';
import '../design/components/amraust_icon.dart';
import '../design/layout/responsive_layout.dart';
import '../design/theme/app_semantic_colors.dart';
import '../design/theme/app_typography.dart';
import '../design/tokens/app_tokens.dart';
import '../features/update/presentation/app_update_sheet.dart';
import 'providers.dart';

class _NavItemData {
  const _NavItemData({
    required this.label,
    required this.iconName,
    this.isMore = false,
  });

  final String label;
  final String iconName;
  final bool isMore;
}

const List<_NavItemData> _kNavItems = <_NavItemData>[
  _NavItemData(label: 'Home', iconName: 'home'),
  _NavItemData(label: 'Routine', iconName: 'routine-calendar'),
  _NavItemData(label: 'Quiz', iconName: 'timer'),
  _NavItemData(label: 'More', iconName: 'more-grid', isMore: true),
];

/// Adaptive navigation shell following Amraust DESIGN.md:
/// - Phones (`< 600dp`): flat bottom bar with hairline top divider.
/// - Tablets (`>= 600dp`): 96dp left side rail with app icon on top and
///   icon-over-label items (never extended).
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
      if (mounted) ref.read(paymentPermissionRevisionProvider.notifier).state++;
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
    final isDark = context.isDarkMode;
    final currentIndex = widget.navigationShell.currentIndex;
    final navigationShell = widget.navigationShell;
    final semantic = context.semantic;
    final hasUpdate = ref.watch(availableAppUpdateProvider) != null;
    final hasUnvisitedMore = ref.watch(hasUnvisitedMoreSectionsProvider);

    if (isTablet) {
      return Scaffold(
        body: Row(
          children: [
            Semantics(
              container: true,
              explicitChildNodes: true,
              child: Container(
                width: AmraustSizes.tabletRail,
                color: semantic.surface,
                child: SafeArea(
                  right: false,
                  child: Column(
                    children: [
                      const SizedBox(height: 20),
                      const AmraustAppIcon(size: 48, borderRadius: 12),
                      const SizedBox(height: 24),
                      for (var i = 0; i < _kNavItems.length; i++) ...[
                        _TabletRailItem(
                          item: _kNavItems[i],
                          selected: currentIndex == i,
                          showUpdateDot: _kNavItems[i].isMore && hasUpdate,
                          showExploreDot:
                              _kNavItems[i].isMore && hasUnvisitedMore,
                          onTap: () => _onDestinationSelected(i),
                        ),
                        if (i < _kNavItems.length - 1)
                          const SizedBox(height: 10),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                child: navigationShell,
              ),
            ),
          ],
        ),
      );
    }

    final barBg = isDark ? semantic.canvas : semantic.surface;

    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: barBg,
          border: Border(
            top: BorderSide(color: semantic.hairline, width: 1),
          ),
        ),
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: 8),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
            child: Row(
              children: [
                for (var i = 0; i < _kNavItems.length; i++)
                  Expanded(
                    child: _BottomNavItem(
                      item: _kNavItems[i],
                      selected: currentIndex == i,
                      showUpdateDot: _kNavItems[i].isMore && hasUpdate,
                      showExploreDot:
                          _kNavItems[i].isMore && hasUnvisitedMore,
                      onTap: () => _onDestinationSelected(i),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomNavItem extends StatelessWidget {
  const _BottomNavItem({
    required this.item,
    required this.selected,
    required this.showUpdateDot,
    required this.showExploreDot,
    required this.onTap,
  });

  final _NavItemData item;
  final bool selected;
  final bool showUpdateDot;
  final bool showExploreDot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final color = selected ? semantic.action : semantic.inkMuted;

    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AmraustRadii.tile),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _NavIconWithBadge(
                iconName: item.iconName,
                size: 25,
                color: color,
                showUpdateDot: showUpdateDot,
                showExploreDot: showExploreDot,
              ),
              const SizedBox(height: 3),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AmraustText.navLabel(
                  active: selected,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabletRailItem extends StatelessWidget {
  const _TabletRailItem({
    required this.item,
    required this.selected,
    required this.showUpdateDot,
    required this.showExploreDot,
    required this.onTap,
  });

  final _NavItemData item;
  final bool selected;
  final bool showUpdateDot;
  final bool showExploreDot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final color = selected ? semantic.action : semantic.inkMuted;

    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AmraustRadii.tile),
        child: SizedBox(
          width: 72,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _NavIconWithBadge(
                  iconName: item.iconName,
                  size: 26,
                  color: color,
                  showUpdateDot: showUpdateDot,
                  showExploreDot: showExploreDot,
                ),
                const SizedBox(height: 4),
                Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AmraustText.navLabel(
                    active: selected,
                    color: color,
                    isTablet: true,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavIconWithBadge extends StatelessWidget {
  const _NavIconWithBadge({
    required this.iconName,
    required this.size,
    required this.color,
    required this.showUpdateDot,
    required this.showExploreDot,
  });

  final String iconName;
  final double size;
  final Color color;
  final bool showUpdateDot;
  final bool showExploreDot;

  @override
  Widget build(BuildContext context) {
    final icon = AmraustIcon(iconName, size: size, color: color);
    if (!showUpdateDot && !showExploreDot) return icon;

    final semantic = context.semantic;
    final isDark = context.isDarkMode;
    return Badge(
      key: Key(showUpdateDot ? 'more_tab_update_dot' : 'more_tab_explore_dot'),
      smallSize: 8,
      backgroundColor: showUpdateDot ? semantic.highlight : semantic.danger,
      textColor: isDark ? semantic.onHighlight : semantic.onHighlight,
      child: icon,
    );
  }
}

/// Preserves every tab's scroll & widget state while fading calmly between
/// branches (respecting system reduced-motion preferences).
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

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppDurations.fast,
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(covariant AnimatedTabBranchContainer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.currentIndex != oldWidget.currentIndex) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.value = 1.0;
      } else {
        _controller
          ..reset()
          ..forward();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fadeCurve = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    );

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final opacity = fadeCurve.value.clamp(0.0, 1.0);
        return Stack(
          fit: StackFit.expand,
          children: [
            for (var index = 0; index < widget.children.length; index++)
              if (index == widget.currentIndex)
                TickerMode(
                  enabled: true,
                  child: Opacity(
                    opacity: opacity,
                    child: widget.children[index],
                  ),
                )
              else
                Offstage(
                  offstage: true,
                  child: TickerMode(
                    enabled: false,
                    child: widget.children[index],
                  ),
                ),
          ],
        );
      },
    );
  }
}
