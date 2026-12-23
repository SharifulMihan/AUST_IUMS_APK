import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/admin_providers.dart';
import 'quizzes_screen.dart';
import 'reports_screen.dart';
import 'students_dashboard_screen.dart';

class AdminShell extends ConsumerWidget {
  const AdminShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(selectedTabProvider);
    final reportedCount = ref.watch(activeReportedCountProvider);
    final themeMode = ref.watch(themeModeProvider);
    final user = ref.watch(authStateProvider).valueOrNull;

    final pages = const <Widget>[
      StudentsDashboardScreen(),
      QuizzesScreen(),
      ReportsScreen(),
    ];

    final titles = const <String>[
      'Student Overview',
      'Quiz Control',
      'Reported Quizzes',
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(titles[tab]),
        actions: [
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
