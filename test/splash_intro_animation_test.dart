import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/design/tokens/app_tokens.dart';
import 'package:aust_iums/features/splash/presentation/amraust_intro_animation.dart';
import 'package:aust_iums/features/splash/presentation/splash_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppPreferences> _makePrefs() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final raw = await SharedPreferences.getInstance();
  return AppPreferences(raw);
}

void main() {
  testWidgets(
    'AmraustIntroAnimation renders cleanly across key beats, themes, and viewports',
    (tester) async {
      const progressPoints = <double>[0.0, 0.25, 0.45, 0.72, 1.0];
      const viewports = <Size>[Size(320, 568), Size(390, 844)];
      final themes = <(bool, Color)>[
        (false, AmraustPalette.fillLight),
        (true, AmraustPalette.canvasDark),
      ];

      for (final size in viewports) {
        await tester.binding.setSurfaceSize(size);
        for (final (isDark, bg) in themes) {
          for (final p in progressPoints) {
            await tester.pumpWidget(
              MaterialApp(
                theme: isDark ? AppTheme.dark : AppTheme.light,
                home: Scaffold(
                  backgroundColor: bg,
                  body: AmraustIntroAnimation(
                    progress: AlwaysStoppedAnimation<double>(p),
                    isDark: isDark,
                  ),
                ),
              ),
            );
            await tester.pump();
            expect(
              tester.takeException(),
              isNull,
              reason: 'Failed at size=$size isDark=$isDark progress=$p',
            );
            final animFinder = find.byType(AmraustIntroAnimation);
            expect(animFinder, findsOneWidget);
            expect(
              find.descendant(
                of: animFinder,
                matching: find.byType(RepaintBoundary),
              ),
              findsOneWidget,
            );
            expect(
              find.descendant(
                of: animFinder,
                matching: find.byType(CustomPaint),
              ),
              findsOneWidget,
            );
            expect(
              find.descendant(
                of: animFinder,
                matching: find.byType(Opacity),
              ),
              findsNothing,
            );
            expect(
              find.descendant(
                of: animFinder,
                matching: find.byType(ShaderMask),
              ),
              findsNothing,
            );
            if (size.width == 390 && p == 1.0 && !isDark) {
              final stageSize = tester.getSize(
                find.byKey(const ValueKey<String>('amraust_logo_stage')),
              );
              const expectedWidth = 390 * 0.746;
              expect(stageSize.width, closeTo(expectedWidth, 1.0));
              expect(
                stageSize.height,
                closeTo(expectedWidth * (388 / 2066), 1.0),
              );
            }
          }
        }
      }
      addTearDown(() => tester.binding.setSurfaceSize(null));
    },
  );

  testWidgets(
    'SplashScreen waits for settle delay before starting full 2.5s intro motion',
    (tester) async {
      final prefs = await _makePrefs();
      final router = GoRouter(
        initialLocation: '/splash',
        routes: <RouteBase>[
          GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
          GoRoute(
            path: '/login',
            builder: (_, _) => const Scaffold(body: Text('Login dest')),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appPreferencesProvider.overrideWithValue(prefs)],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );

      // Immediately after mount, motion must not have started yet.
      final initialAnim = tester.widget<AmraustIntroAnimation>(
        find.byType(AmraustIntroAnimation),
      );
      expect(initialAnim.progress.value, 0.0);

      // Finish precache + endOfFrame, still before settleDelay expires.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(initialAnim.progress.value, 0.0);

      // Advance past settleDelay so intro begins from frame 0.
      await tester.pump(SplashScreen.settleDelay);
      await tester.pump(const Duration(milliseconds: 100));
      expect(initialAnim.progress.value, greaterThan(0.0));
      expect(initialAnim.progress.value, lessThan(1.0));
      expect(find.text('Login dest'), findsNothing);

      // Full remaining animation completes and then routes to /login.
      await tester.pump(const Duration(milliseconds: 2450));
      await tester.pumpAndSettle();
      expect(find.text('Login dest'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('SplashScreen respects disableAnimations media query', (tester) async {
    final prefs = await _makePrefs();
    final router = GoRouter(
      initialLocation: '/splash',
      routes: <RouteBase>[
        GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
        GoRoute(
          path: '/login',
          builder: (_, _) => const Scaffold(body: Text('Login dest')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appPreferencesProvider.overrideWithValue(prefs)],
        child: MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            disableAnimations: true,
          ),
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(AmraustIntroAnimation), findsOneWidget);
    final anim = tester.widget<AmraustIntroAnimation>(
      find.byType(AmraustIntroAnimation),
    );
    expect(anim.progress.value, 1.0);
    expect(find.text('Made by students, for AUST students'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pump(SplashScreen.introDuration);
    await tester.pumpAndSettle();
    expect(find.text('Login dest'), findsOneWidget);
  });

  testWidgets('SplashScreen disposes cleanly when unmounted mid-animation', (
    tester,
  ) async {
    final prefs = await _makePrefs();
    final router = GoRouter(
      initialLocation: '/splash',
      routes: <RouteBase>[
        GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
        GoRoute(
          path: '/login',
          builder: (_, _) => const Scaffold(body: Text('Login dest')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appPreferencesProvider.overrideWithValue(prefs)],
        child: MaterialApp.router(
          theme: AppTheme.light,
          routerConfig: router,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(SplashScreen), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });
}
