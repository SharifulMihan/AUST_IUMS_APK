import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/features/more/presentation/more_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'fresh install shows red dots on every More section and hides each dot after visit',
    (tester) async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final prefs = AppPreferences(await SharedPreferences.getInstance());

      final router = GoRouter(
        routes: <RouteBase>[
          GoRoute(
            path: '/',
            builder: (_, _) => const MoreScreen(),
          ),
          for (final route in const <String>[
            '/profile',
            '/holidays',
            '/all-routines',
            '/exams',
            '/payments',
            '/notices',
            '/clubs',
            '/portal',
            '/settings',
            '/feedback',
          ])
            GoRoute(
              path: route,
              builder: (_, _) => Scaffold(body: Text('Visited $route')),
            ),
        ],
      );

      final container = ProviderContainer(
        overrides: [
          appPreferencesProvider.overrideWithValue(prefs),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially the More tab dot flag is true and every section dot is visible.
      expect(container.read(hasUnvisitedMoreSectionsProvider), isTrue);

      for (final id in MoreExplorationSections.all) {
        final dot = find.byKey(Key('more_explore_dot_$id'));
        await tester.scrollUntilVisible(dot, 200);
        expect(dot, findsOneWidget, reason: 'Expected red dot for $id');
      }

      // Scroll back to top and tap Holidays -> dot disappears.
      final holidaysTile = find.text('Holidays');
      await tester.scrollUntilVisible(holidaysTile, -200);
      await tester.ensureVisible(holidaysTile);
      await tester.pumpAndSettle();
      await tester.tap(holidaysTile);
      await tester.pumpAndSettle();
      expect(find.text('Visited /holidays'), findsOneWidget);

      router.pop();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('more_explore_dot_${MoreExplorationSections.holidays}')),
        findsNothing,
      );
      expect(prefs.visitedMoreSections, contains(MoreExplorationSections.holidays));
      expect(container.read(hasUnvisitedMoreSectionsProvider), isTrue);

      // Mark all remaining sections visited -> More tab red dot clears.
      for (final id in MoreExplorationSections.all) {
        await container.read(visitedMoreSectionsProvider.notifier).markVisited(id);
      }
      await tester.pumpAndSettle();
      expect(container.read(hasUnvisitedMoreSectionsProvider), isFalse);
      for (final id in MoreExplorationSections.all) {
        expect(
          find.byKey(Key('more_explore_dot_$id')),
          findsNothing,
          reason: 'Expected red dot for $id to be gone after visit',
        );
      }
    },
  );
}
