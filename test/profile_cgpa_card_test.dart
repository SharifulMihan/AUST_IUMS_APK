import 'dart:io';

import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/features/profile/presentation/profile_screen.dart';
import 'package:aust_iums/features/shared/data/demo_iums_repository.dart';
import 'package:aust_iums/features/shared/domain/models/student_profile.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CustomProfileRepo extends DemoIumsRepository {
  const _CustomProfileRepo({
    this.cgpa = 3.74,
    this.completedCredits = 96.0,
    this.totalCredits = 160.0,
  });

  final double cgpa;
  final double completedCredits;
  final double totalCredits;

  @override
  Future<StudentProfile> fetchProfile() async {
    return StudentProfile(
      id: '20230104088',
      name: 'Tanvir Ahmed Chowdhury',
      shortName: 'Tanvir',
      department: 'Computer Science & Engineering (CSE)',
      program: 'B.Sc. in Computer Science and Engineering',
      yearSemester: '3rd Year · 2nd Semester',
      section: 'B (Group B1)',
      advisor: 'Dr. Farhan Sadik',
      email: '20230104088@aust.edu',
      phone: '+880 1711-000088',
      bloodGroup: 'O+',
      batch: '51st Batch',
      cgpa: cgpa,
      cgpaDelta: 0.06,
      completedCredits: completedCredits,
      totalCredits: totalCredits,
      standing: 'Good Academic Standing',
    );
  }
}

Future<void> _loadAnekBangla() async {
  final file = File('assets/fonts/AnekBangla-VariableFont_wdth,wght.ttf');
  final bytes = await file.readAsBytes();
  final loader = FontLoader('Anek Bangla')
    ..addFont(Future.value(ByteData.view(bytes.buffer)));
  await loader.load();
}

Future<AppPreferences> _makePrefs() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  return AppPreferences(await SharedPreferences.getInstance());
}

Future<void> _pumpProfile(
  WidgetTester tester, {
  required AppPreferences prefs,
  required _CustomProfileRepo repo,
  bool unlocked = false,
  Size size = const Size(390, 844),
  double textScale = 1.0,
  ThemeData? theme,
  VoidCallback? onResultsOpened,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final router = GoRouter(
    initialLocation: '/profile',
    routes: [
      GoRoute(
        path: '/profile',
        builder: (_, _) => const ProfileScreen(),
      ),
      GoRoute(
        path: '/results',
        builder: (_, _) {
          onResultsOpened?.call();
          return const Scaffold(body: Center(child: Text('Results target')));
        },
      ),
    ],
  );

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appPreferencesProvider.overrideWithValue(prefs),
        iumsRepositoryProvider.overrideWithValue(repo),
        cgpaUnlockedProvider.overrideWith((_) => unlocked),
      ],
      child: MaterialApp.router(
        theme: theme ?? AppTheme.light,
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await _loadAnekBangla();
  });

  group('Profile CGPA card', () {
    testWidgets('locked state renders compact Figma layout and whole credits',
        (tester) async {
      final prefs = await _makePrefs();
      await _pumpProfile(
        tester,
        prefs: prefs,
        repo: const _CustomProfileRepo(
          cgpa: 3.74,
          completedCredits: 96.0,
          totalCredits: 160.0,
        ),
        unlocked: false,
      );

      final cardFinder = find.byKey(const Key('profile_cgpa_card'));
      expect(cardFinder, findsOneWidget);
      expect(find.byKey(const Key('profile_cgpa_hidden_dots')), findsOneWidget);
      expect(find.text('Unlock CGPA'), findsOneWidget);
      expect(find.text('3.74'), findsNothing);
      expect(find.text('View results'), findsNothing);
      expect(find.byTooltip('Hide CGPA'), findsNothing);
      expect(find.text('96 of 160 credits done'), findsOneWidget);
      expect(find.text('64 to go'), findsOneWidget);

      final cardSize = tester.getSize(cardFinder);
      expect(cardSize.height, lessThanOrEqualTo(132.0));
      expect(tester.takeException(), isNull);
    });

    testWidgets('formats half-credit and quarter-credit values cleanly',
        (tester) async {
      final prefs = await _makePrefs();
      await _pumpProfile(
        tester,
        prefs: prefs,
        repo: const _CustomProfileRepo(
          cgpa: 3.74,
          completedCredits: 103.5,
          totalCredits: 160.0,
        ),
      );
      expect(find.text('103.5 of 160 credits done'), findsOneWidget);
      expect(find.text('56.5 to go'), findsOneWidget);

      await _pumpProfile(
        tester,
        prefs: prefs,
        repo: const _CustomProfileRepo(
          cgpa: 3.74,
          completedCredits: 96.75,
          totalCredits: 160.0,
        ),
      );
      expect(find.text('96.75 of 160 credits done'), findsOneWidget);
      expect(find.text('63.25 to go'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'unlocked state opens Results on button or card tap and Hide re-locks',
        (tester) async {
      final prefs = await _makePrefs();
      var resultsOpens = 0;

      await _pumpProfile(
        tester,
        prefs: prefs,
        repo: const _CustomProfileRepo(
          cgpa: 3.74,
          completedCredits: 96.0,
          totalCredits: 160.0,
        ),
        unlocked: true,
        onResultsOpened: () => resultsOpens++,
      );

      expect(find.text('3.74'), findsOneWidget);
      expect(find.text('View results'), findsOneWidget);
      expect(find.byTooltip('Hide CGPA'), findsOneWidget);
      expect(find.byKey(const Key('profile_cgpa_hidden_dots')), findsNothing);

      // Tapping View results navigates to /results.
      await tester.tap(find.text('View results'));
      await tester.pumpAndSettle();
      expect(find.text('Results target'), findsOneWidget);
      expect(resultsOpens, 1);

      // Return to Profile and tap card body (CGPA) -> also navigates to /results.
      await _pumpProfile(
        tester,
        prefs: prefs,
        repo: const _CustomProfileRepo(
          cgpa: 3.74,
          completedCredits: 96.0,
          totalCredits: 160.0,
        ),
        unlocked: true,
        onResultsOpened: () => resultsOpens++,
      );
      await tester.tap(find.text('CGPA'));
      await tester.pumpAndSettle();
      expect(find.text('Results target'), findsOneWidget);
      expect(resultsOpens, 2);

      // Return to Profile and tap Hide CGPA -> re-locks without navigating.
      await _pumpProfile(
        tester,
        prefs: prefs,
        repo: const _CustomProfileRepo(
          cgpa: 3.74,
          completedCredits: 96.0,
          totalCredits: 160.0,
        ),
        unlocked: true,
        onResultsOpened: () => resultsOpens++,
      );
      await tester.tap(find.byTooltip('Hide CGPA'));
      await tester.pump();
      expect(find.text('3.74'), findsNothing);
      expect(find.text('View results'), findsNothing);
      expect(find.text('Unlock CGPA'), findsOneWidget);
      expect(find.byKey(const Key('profile_cgpa_hidden_dots')), findsOneWidget);
      expect(find.text('Results target'), findsNothing);
      expect(resultsOpens, 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'zero overflow across 320/360/390/1024 at 1.0x and 1.3x in light/dark',
        (tester) async {
      final prefs = await _makePrefs();
      final sizes = <Size>[
        const Size(320, 640),
        const Size(360, 800),
        const Size(390, 844),
        const Size(1024, 768),
      ];
      final scales = <double>[1.0, 1.3];
      final themes = <String, ThemeData>{
        'light': AppTheme.light,
        'dark': AppTheme.dark,
      };

      for (final size in sizes) {
        for (final scale in scales) {
          for (final entry in themes.entries) {
            for (final unlocked in <bool>[false, true]) {
              await _pumpProfile(
                tester,
                prefs: prefs,
                repo: const _CustomProfileRepo(
                  cgpa: 3.74,
                  completedCredits: 103.5,
                  totalCredits: 160.0,
                ),
                unlocked: unlocked,
                size: size,
                textScale: scale,
                theme: entry.value,
              );
              expect(
                tester.takeException(),
                isNull,
                reason:
                    'Exception at $size scale=$scale theme=${entry.key} unlocked=$unlocked',
              );
            }
          }
        }
      }
    });
  });
}
