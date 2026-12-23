import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/admin_providers.dart';
import '../update/admin_update_models.dart';
import '../update/admin_update_sheet.dart';
import 'quizzes_screen.dart';
import 'reports_screen.dart';
import 'students_dashboard_screen.dart';

class AdminShell extends ConsumerStatefulWidget {
  const AdminShell({super.key});

  @override
  ConsumerState<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends ConsumerState<AdminShell> {
  bool _checkingUpdate = false;

  Future<void> _manualCheckForUpdates() async {
    if (_checkingUpdate) return;
    setState(() => _checkingUpdate = true);
    final messenger = ScaffoldMessenger.of(context);
    final service = ref.read(adminUpdateServiceProvider);
    try {
      final result = await service.checkForUpdate(force: true);
      if (!mounted) return;
      switch (result.status) {
        case AppUpdateCheckStatus.updateAvailable:
          final update = result.update;
          if (update != null) {
            ref.read(availableAdminUpdateProvider.notifier).state = update;
            await showAdminUpdateSheet(
              context: context,
              service: service,
              update: update,
            );
          }
        case AppUpdateCheckStatus.upToDate:
          ref.read(availableAdminUpdateProvider.notifier).state = null;
          final ver = result.currentVersion?.displayLabel;
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                ver != null
                    ? 'IUMS Admin $ver is up to date.'
                    : 'IUMS Admin is up to date.',
              ),
            ),
          );
        case AppUpdateCheckStatus.unsupportedPlatform:
          messenger.showSnackBar(
            const SnackBar(
              content: Text('In-app updates are only supported on Android.'),
            ),
          );
        case AppUpdateCheckStatus.error:
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                result.errorMessage ?? 'Could not check for updates.',
              ),
            ),
          );
      }
    } finally {
      if (mounted) {
        setState(() => _checkingUpdate = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tab = ref.watch(selectedTabProvider);
    final reportedCount = ref.watch(activeReportedCountProvider);
    final themeMode = ref.watch(themeModeProvider);
    final user = ref.watch(authStateProvider).valueOrNull;
    final availableUpdate = ref.watch(availableAdminUpdateProvider);

    const pages = <Widget>[
      StudentsDashboardScreen(),
      QuizzesScreen(),
      ReportsScreen(),
    ];

    const titles = <String>[
      'Student Overview',
      'Quiz Control',
      'Reported Quizzes',
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(titles[tab]),
        actions: [
          if (availableUpdate != null)
            IconButton(
              tooltip: 'Update available (${availableUpdate.version.displayLabel})',
              icon: const Badge(
                child: Icon(Icons.system_update_rounded),
              ),
              onPressed: () => showAdminUpdateSheet(
                context: context,
                service: ref.read(adminUpdateServiceProvider),
                update: availableUpdate,
              ),
            ),
          IconButton(
            tooltip: 'Toggle theme',
            icon: Icon(
              themeMode == ThemeMode.dark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
            ),
            onPressed: () {
              final isDark = Theme.of(context).brightness == Brightness.dark;
              ref.read(themeModeProvider.notifier).state =
                  isDark ? ThemeMode.light : ThemeMode.dark;
            },
          ),
          PopupMenuButton<String>(
            tooltip: 'Account',
            icon: const Icon(Icons.account_circle_outlined),
            onSelected: (value) async {
              if (value == 'sign_out') {
                await ref.read(adminAuthRepositoryProvider).signOut();
              } else if (value == 'refresh') {
                ref.invalidate(usersStreamProvider);
                ref.invalidate(quizzesStreamProvider);
              } else if (value == 'check_update') {
                await _manualCheckForUpdates();
              }
            },
            itemBuilder: (ctx) => [
              PopupMenuItem<String>(
                enabled: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Admin Account',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                    Text(
                      user?.email ?? 'Signed in',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              PopupMenuItem<String>(
                value: 'check_update',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Badge(
                    isLabelVisible: availableUpdate != null,
                    child: const Icon(Icons.system_update_rounded, size: 20),
                  ),
                  title: const Text('Check for Updates'),
                  subtitle: availableUpdate != null
                      ? Text('${availableUpdate.version.displayLabel} available')
                      : null,
                ),
              ),
              const PopupMenuItem<String>(
                value: 'refresh',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.refresh_rounded, size: 20),
                  title: Text('Refresh Streams'),
                ),
              ),
              const PopupMenuItem<String>(
                value: 'sign_out',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.logout_rounded, size: 20),
                  title: Text('Sign Out'),
                ),
              ),
            ],
          ),
        ],
      ),
      body: IndexedStack(
        index: tab,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (idx) =>
            ref.read(selectedTabProvider.notifier).state = idx,
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.people_outline_rounded),
            selectedIcon: Icon(Icons.people_rounded),
            label: 'Students',
          ),
          const NavigationDestination(
            icon: Icon(Icons.quiz_outlined),
            selectedIcon: Icon(Icons.quiz_rounded),
            label: 'Quizzes',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: reportedCount > 0,
              label: Text('$reportedCount'),
              child: const Icon(Icons.flag_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: reportedCount > 0,
              label: Text('$reportedCount'),
              child: const Icon(Icons.flag_rounded),
            ),
            label: 'Reports',
          ),
        ],
      ),
    );
  }
}
