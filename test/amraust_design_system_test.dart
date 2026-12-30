import 'package:aust_iums/app/app_shell.dart';
import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/design/components/amraust_components.dart';
import 'package:aust_iums/design/theme/app_semantic_colors.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/design/theme/app_typography.dart';
import 'package:aust_iums/design/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('ThemeMode persistence & theme tokens', () {
    test('defaults to ThemeMode.system and persists light/dark/system without altering other keys', () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{
        'is_signed_in': true,
        'last_student_id_v1': '20230104001',
      });
      final prefs = AppPreferences(await SharedPreferences.getInstance());

      expect(prefs.themeMode, ThemeMode.system);

      await prefs.setThemeMode(ThemeMode.dark);
      expect(prefs.themeMode, ThemeMode.dark);
      expect(prefs.isSignedIn, isTrue);
      expect(prefs.lastStudentId, '20230104001');

      await prefs.setThemeMode(ThemeMode.light);
      expect(prefs.themeMode, ThemeMode.light);

      await prefs.setThemeMode(ThemeMode.system);
      expect(prefs.themeMode, ThemeMode.system);
    });

    test('uses Amraust canvas colours including true-black dark mode', () {
      expect(
        AppTheme.light.scaffoldBackgroundColor,
        const Color(0xFFFBFEFC),
      );
      expect(
        AppTheme.dark.scaffoldBackgroundColor,
        const Color(0xFF000000),
      );
      expect(
        AppTheme.light.extension<AppSemanticColors>()?.fill,
        AmraustPalette.widgetFillLight,
      );
      expect(
        AppTheme.dark.extension<AppSemanticColors>()?.raisedTile,
        AmraustPalette.raisedTileDark,
      );
    });

    test('AmraustText sets Anek Bangla, even leading, and figure wdth variation', () {
      final room = AmraustText.roomNow();
      expect(room.fontFamily, 'Anek Bangla');
      expect(room.leadingDistribution, TextLeadingDistribution.even);
      expect(
        room.fontVariations,
        const <FontVariation>[
          FontVariation('wght', 800),
          FontVariation('wdth', 88),
        ],
      );

      final money = AmraustText.moneyHero();
      expect(money.fontFamily, 'Anek Bangla');
      expect(
        money.fontVariations,
        const <FontVariation>[
          FontVariation('wght', 800),
          FontVariation('wdth', 86),
        ],
      );

      final body = AmraustText.body();
      expect(
        body.fontVariations,
        const <FontVariation>[
          FontVariation('wght', 400),
          FontVariation('wdth', 100),
        ],
      );
    });
  });

  group('showAmraustSheetOrDialog', () {
    testWidgets('opens a bottom sheet on phone (390x844)', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: AmraustButton(
                  label: 'Open',
                  expanded: false,
                  onPressed: () {
                    showAmraustSheetOrDialog<void>(
                      context: context,
                      title: 'Add a quiz',
                      builder: (_) => const Text('Sheet body'),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Add a quiz'), findsOneWidget);
      expect(find.text('Sheet body'), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(BottomSheet), findsOneWidget);
    });

    testWidgets('opens a centred dialog (<= 520dp wide) on tablet (1024x768)', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: AmraustButton(
                  label: 'Open',
                  expanded: false,
                  onPressed: () {
                    showAmraustSheetOrDialog<void>(
                      context: context,
                      title: 'Add a quiz',
                      builder: (_) => const Text('Dialog body'),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.bySemanticsLabel('Close'), findsOneWidget);
      expect(find.text('Dialog body'), findsOneWidget);

      final dialogSurface = find.byKey(const Key('amraust_dialog_surface'));
      expect(dialogSurface, findsOneWidget);
      final dialogSize = tester.getSize(dialogSurface);
      expect(dialogSize.width, lessThanOrEqualTo(520));
    });
  });

  group('AppShell responsive navigation', () {
    Future<GoRouter> pumpShell(WidgetTester tester, Size size) async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final prefs = AppPreferences(await SharedPreferences.getInstance());
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final router = GoRouter(
        initialLocation: '/home',
        routes: <RouteBase>[
          GoRoute(
            path: '/detail',
            builder: (_, _) => const Scaffold(body: Text('Detail page')),
          ),
          StatefulShellRoute(
            builder: (_, _, shell) => AppShell(navigationShell: shell),
            navigatorContainerBuilder: (_, shell, children) =>
                AnimatedTabBranchContainer(
              currentIndex: shell.currentIndex,
              children: children,
            ),
            branches: <StatefulShellBranch>[
              for (final path in const <String>[
                '/home',
                '/routine',
                '/quizzes',
                '/more',
              ])
                StatefulShellBranch(
                  routes: <RouteBase>[
                    GoRoute(
                      path: path,
                      builder: (_, _) => Center(child: Text('Tab $path')),
                    ),
                  ],
                ),
            ],
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return router;
    }

    testWidgets('system Back returns to Home from each other tab', (
      tester,
    ) async {
      final router = await pumpShell(tester, const Size(390, 844));

      for (final tab in ['Routine', 'Quiz', 'More']) {
        await tester.tap(find.text(tab));
        await tester.pumpAndSettle();
        expect(find.text('Tab /home'), findsNothing);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Tab /home'), findsOneWidget);
      }

      // Home lets the platform handle Back when the app has no route to pop.
      expect(await router.routerDelegate.popRoute(), isFalse);
    });

    testWidgets('system Back closes a pushed page before switching tabs', (
      tester,
    ) async {
      final router = await pumpShell(tester, const Size(390, 844));
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      router.push<void>('/detail');
      await tester.pumpAndSettle();
      expect(find.text('Detail page'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Tab /more'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Tab /home'), findsOneWidget);
    });

    testWidgets('renders flat bottom bar on phone (390x844)', (tester) async {
      await pumpShell(tester, const Size(390, 844));

      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Routine'), findsOneWidget);
      expect(find.text('Quiz'), findsOneWidget);
      expect(find.text('Results'), findsNothing);
      expect(find.text('More'), findsOneWidget);
      expect(find.byKey(const Key('more_tab_explore_dot')), findsOneWidget);
      expect(tester.getCenter(find.text('Home')).dy, greaterThan(700));

      await tester.tap(find.text('Routine'));
      await tester.pumpAndSettle();
      expect(find.text('Tab /routine'), findsOneWidget);

      await tester.tap(find.text('Quiz'));
      await tester.pumpAndSettle();
      expect(find.text('Tab /quizzes'), findsOneWidget);
    });

    testWidgets('renders 96dp icon-over-label rail on large tablet (1024x768)', (tester) async {
      await pumpShell(tester, const Size(1024, 768));

      final railBox = tester.getSize(find.byType(Container).first);
      expect(railBox.width, AmraustSizes.tabletRail);
      final semanticsHandle = tester.ensureSemantics();
      try {
        await tester.pump();
        expect(find.byType(AmraustAppIcon), findsOneWidget);
        expect(find.bySemanticsLabel('amraust icon'), findsOneWidget);
      } finally {
        semanticsHandle.dispose();
      }

      final homePos = tester.getCenter(find.text('Home'));
      final tabPos = tester.getCenter(find.text('Tab /home'));
      expect(homePos.dx, lessThan(AmraustSizes.tabletRail));
      expect(tabPos.dx, greaterThan(AmraustSizes.tabletRail));

      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(find.text('Tab /more'), findsOneWidget);
    });
  });
}
