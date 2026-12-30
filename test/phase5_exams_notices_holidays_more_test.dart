import 'schedule_fixtures.dart';
import 'dart:async';
import 'dart:io';

import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/identity/app_identity.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/design/components/amraust_components.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/features/exams/domain/exam_models.dart';
import 'package:aust_iums/features/exams/presentation/exams_screen.dart';
import 'package:aust_iums/features/holidays/presentation/holidays_screen.dart';
import 'package:aust_iums/features/more/presentation/more_screen.dart';
import 'package:aust_iums/features/notices/presentation/notice_detail_screen.dart';
import 'package:aust_iums/features/notices/presentation/notices_screen.dart';
import 'package:aust_iums/features/quizzes/data/shared_quiz_repository.dart';
import 'package:aust_iums/features/quizzes/domain/shared_quiz.dart';
import 'package:aust_iums/features/quizzes/presentation/shared_quiz_actions.dart';
import 'package:aust_iums/features/shared/data/demo_iums_repository.dart';
import 'package:aust_iums/features/shared/data/routine_catalog_service.dart';
import 'package:aust_iums/features/shared/domain/models/notice_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeSharedQuizRepository implements SharedQuizRepository {
  final List<String> createdSubjects = <String>[];
  final List<QuizReportReason> submittedReports = <QuizReportReason>[];

  @override
  Future<String> createSharedQuiz({
    required String sectionKey,
    required String subjectName,
    required String topic,
    required DateTime dateTime,
    String? studentId,
  }) async {
    createdSubjects.add(subjectName);
    return 'q_created_${createdSubjects.length}';
  }

  @override
  Future<void> reportQuiz({
    required String sectionKey,
    required String quizId,
    required QuizReportReason reason,
  }) async {
    submittedReports.add(reason);
  }

  @override
  Future<void> withdrawQuiz({
    required String sectionKey,
    required String quizId,
    String? studentId,
  }) async {}

  @override
  Stream<List<SharedQuizDoc>> watchSectionQuizzes(String sectionKey) =>
      const Stream<List<SharedQuizDoc>>.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<AppPreferences> _makePrefs() async {
  SharedPreferences.setMockInitialValues(const <String, Object>{});
  return AppPreferences(await SharedPreferences.getInstance());
}

List<NoticeItem> _sampleNotices() => <NoticeItem>[
      NoticeItem(
        id: 'n1',
        title: 'The University will remain closed on 25 December',
        summary:
            'It is hereby notified for information of all concerned that the University will remain closed on 25 December 2026 (Friday).',
        body:
            'It is hereby notified for information of all concerned that the University will remain closed on 25 December 2026 (Friday).',
        publishedAtLabel: '23 Dec 2026',
        publishedAt: DateTime(2026, 12, 23),
        category: NoticeCategory.holiday,
        isUnread: true,
        url: 'https://www.aust.edu/notice/1',
      ),
      NoticeItem(
        id: 'n2',
        title: 'সমাবর্তনে অংশগ্রহণকারীদের জন্য জরুরি বিজ্ঞপ্তি (নির্দেশমালা)',
        summary: 'নির্ধারিত সময়ে উপস্থিত থাকার অনুরোধ করা যাচ্ছে।',
        body: 'নির্ধারিত সময়ে উপস্থিত থাকার অনুরোধ করা যাচ্ছে।',
        publishedAtLabel: '22 Dec 2026',
        publishedAt: DateTime(2026, 12, 22),
        category: NoticeCategory.academic,
        isUnread: true,
        url: 'https://www.aust.edu/notice/2',
      ),
      NoticeItem(
        id: 'n3',
        title: 'Midterm examination seat plan published',
        summary: 'Check your assigned room on aust.edu.',
        body: 'Check your assigned room on aust.edu.',
        publishedAtLabel: '20 Dec 2026',
        publishedAt: DateTime(2026, 12, 20),
        category: NoticeCategory.exam,
        isUnread: false,
      ),
    ];

void main() {
  group('Exams & Quizzes flows', () {
    testWidgets('adds a private quiz then removes it via Quiz options sheet', (tester) async {
      final prefs = await _makePrefs();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
            iumsRepositoryProvider.overrideWithValue(const DemoIumsRepository()),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ExamsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No quizzes yet'), findsOneWidget);
      await tester.tap(find.text('Add a quiz'));
      await tester.pumpAndSettle();

      expect(find.text('Add a quiz'), findsWidgets);
      if (find.text('Other').evaluate().isNotEmpty) {
        await tester.tap(find.text('Other'));
        await tester.pumpAndSettle();
      }

      await tester.enterText(
        find.byType(TextField).first,
        'Digital Logic Design',
      );
      await tester.ensureVisible(find.text('Save quiz'));
      await tester.tap(find.text('Save quiz'));
      await tester.pumpAndSettle();

      expect(find.text('Next quiz'), findsOneWidget);
      expect(find.text('Digital Logic Design'), findsOneWidget);

      await tester.tap(find.byTooltip('Quiz options'));
      await tester.pumpAndSettle();
      expect(find.text('Remove quiz'), findsOneWidget);
      await tester.tap(find.text('Remove quiz'));
      await tester.pumpAndSettle();

      expect(find.text('No quizzes yet'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows duplicate quiz sheet and supports Pin or Add anyway', (tester) async {
      final prefs = await _makePrefs();
      final fakeRepo = _FakeSharedQuizRepository();
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      final existingTime = DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 10, 30);
      final existingQuiz = ScheduledQuiz(
        id: 'shared_s_q1',
        subjectName: 'CSE 2105',
        topic: 'Lec 1 to 9',
        dateTime: existingTime,
        source: QuizSource.shared,
        remoteId: 'q1',
        sectionKey: 'spring2026_cse_2-1_b',
        isMine: false,
      );

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
            iumsRepositoryProvider.overrideWithValue(const DemoIumsRepository()),
            sharedQuizRepositoryProvider.overrideWithValue(fakeRepo),
            appIdentityProvider.overrideWithValue(
              const AppIdentity(
                studentId: '20230104088',
                name: 'Tahsin Rahman',
                department: 'Computer Science & Engineering',
                departmentCode: 'CSE',
                yearSemester: '2nd Year · 1st Semester',
                year: 2,
                academicSemester: 1,
                section: 'B',
                termId: 'spring2026',
              ),
            ),
            homeQuizzesProvider.overrideWith((_) => <ScheduledQuiz>[existingQuiz]),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ExamsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add quiz'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('quiz_subject_field')),
        'CSE 2105',
      );
      await tester.ensureVisible(find.text('Share with section'));
      await tester.tap(find.text('Share with section'));
      await tester.pumpAndSettle();

      expect(find.text('Your section already has this quiz'), findsOneWidget);
      expect(find.text('Pin the existing quiz'), findsOneWidget);
      await tester.tap(find.text('Add mine anyway'));
      await tester.pumpAndSettle();

      expect(fakeRepo.createdSubjects, contains('CSE 2105'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Add quiz sheet shows distinct Date & Time picker buttons and quick presets', (tester) async {
      final prefs = await _makePrefs();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
            iumsRepositoryProvider.overrideWithValue(const DemoIumsRepository()),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ExamsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add a quiz'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('quiz_date_picker_button')), findsOneWidget);
      expect(find.byKey(const Key('quiz_time_picker_button')), findsOneWidget);
      expect(find.text('Date'), findsOneWidget);
      expect(find.text('Time'), findsOneWidget);
      expect(find.text('Tomorrow'), findsOneWidget);
      expect(find.text('In 3 days'), findsOneWidget);
      expect(find.text('Next week'), findsOneWidget);

      await tester.tap(find.text('In 3 days'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('Add quiz sheet keeps Subject field editable after selecting a course chip', (tester) async {
      final prefs = await _makePrefs();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
            iumsRepositoryProvider.overrideWithValue(const DemoIumsRepository()),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const ExamsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add a quiz'));
      await tester.pumpAndSettle();

      final subjectField = find.byKey(const Key('quiz_subject_field'));
      expect(subjectField, findsOneWidget);
      await tester.enterText(subjectField, 'Circuits Quiz 1');
      await tester.pumpAndSettle();
      expect(find.text('Circuits Quiz 1'), findsOneWidget);
      expect(find.text('You can edit this name to anything you prefer'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('report quiz opens Amraust radio sheet on tablet dialog', (tester) async {
      final prefs = await _makePrefs();
      final fakeRepo = _FakeSharedQuizRepository();
      final quiz = ScheduledQuiz(
        id: 'shared_s_q2',
        subjectName: 'Digital Logic Design',
        dateTime: DateTime.now().add(const Duration(days: 4)),
        source: QuizSource.shared,
        remoteId: 'q2',
        sectionKey: 'spring2026_cse_2-1_b',
        isMine: false,
      );

      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
            sharedQuizRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: Consumer(
              builder: (ctx, ref, _) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => SharedQuizActions.reportQuiz(ctx, ref, quiz),
                    child: const Text('Open report'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open report'));
      await tester.pumpAndSettle();

      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('What is wrong with this quiz?'), findsOneWidget);
      expect(find.text('Something else'), findsOneWidget);
      await tester.tap(find.text('Duplicate quiz'));
      await tester.pump();
      await tester.tap(find.text('Send report'));
      await tester.pumpAndSettle();

      expect(fakeRepo.submittedReports, <QuizReportReason>[QuizReportReason.duplicate]);
      expect(tester.takeException(), isNull);
    });
  });

  group('Notices & Detail', () {
    testWidgets('search, filter, Bangla notice rendering and phone detail push', (tester) async {
      final prefs = await _makePrefs();
      Uri? portalUri;
      final router = GoRouter(
        initialLocation: '/notices',
        routes: [
          GoRoute(path: '/notices', builder: (_, _) => const NoticesScreen()),
          GoRoute(
            path: '/portal',
            builder: (_, state) {
              portalUri = state.uri;
              return const Scaffold(body: Text('Portal Opened'));
            },
          ),
        ],
      );

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
            noticesProvider.overrideWith((_) async => _sampleNotices()),
          ],
          child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('সমাবর্তনে অংশগ্রহণকারীদের জন্য জরুরি বিজ্ঞপ্তি (নির্দেশমালা)'),
        findsOneWidget,
      );
      expect(find.text('New'), findsNWidgets(2));

      // Filter by Exam
      await tester.tap(find.widgetWithText(AmraustChip, 'Exam'));
      await tester.pumpAndSettle();
      expect(find.text('Midterm examination seat plan published'), findsOneWidget);
      expect(find.text('The University will remain closed on 25 December'), findsNothing);

      // Reset to All and search Bangla
      await tester.tap(find.widgetWithText(AmraustChip, 'All'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'সমাবর্তন');
      await tester.pumpAndSettle();
      expect(
        find.text('সমাবর্তনে অংশগ্রহণকারীদের জন্য জরুরি বিজ্ঞপ্তি (নির্দেশমালা)'),
        findsOneWidget,
      );
      expect(find.text('Midterm examination seat plan published'), findsNothing);

      // Open Bangla notice detail
      await tester.tap(
        find.text('সমাবর্তনে অংশগ্রহণকারীদের জন্য জরুরি বিজ্ঞপ্তি (নির্দেশমালা)'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Read full notice on aust.edu'), findsOneWidget);
      expect(
        find.text('নির্ধারিত সময়ে উপস্থিত থাকার অনুরোধ করা যাচ্ছে।'),
        findsOneWidget,
      );
      await tester.tap(find.text('Read full notice on aust.edu'));
      await tester.pumpAndSettle();
      expect(find.text('Portal Opened'), findsOneWidget);
      expect(portalUri?.queryParameters['url'], 'https://www.aust.edu/notice/2');
      expect(tester.takeException(), isNull);
    });

    testWidgets('tablet shows split-pane reading view', (tester) async {
      final prefs = await _makePrefs();
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
            noticesProvider.overrideWith((_) async => _sampleNotices()),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const NoticesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Default first notice appears in both list and right detail pane
      expect(find.text('Read full notice on aust.edu'), findsOneWidget);
      expect(
        find.text('The University will remain closed on 25 December'),
        findsNWidgets(2),
      );

      // Select another notice updates detail pane without leaving screen
      await tester.tap(find.text('Midterm examination seat plan published'));
      await tester.pumpAndSettle();
      expect(find.text('Check your assigned room on aust.edu.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Holidays & More', () {
    testWidgets('Holidays expands remaining months after tapping button', (tester) async {
      final prefs = await _makePrefs();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appPreferencesProvider.overrideWithValue(prefs), holidaysProvider.overrideWith((_) async => testHolidays)],
          child: MaterialApp(theme: AppTheme.light, home: const HolidaysScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Holidays 2027'), findsOneWidget);
      expect(find.text('Next holiday'), findsOneWidget);
      expect(find.text('January'), findsOneWidget);
      expect(find.text('December'), findsNothing);

      final expandBtn = find.text('Show June to December');
      await tester.scrollUntilVisible(expandBtn, 200);
      await tester.tap(expandBtn);
      await tester.pumpAndSettle();

      expect(find.text('Show June to December'), findsNothing);
      await tester.scrollUntilVisible(find.text('December'), 300);
      expect(find.text('December'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('More opens every route and switches to the Clubs tab', (tester) async {
      final prefs = await _makePrefs();
      final catalog = RoutineCatalog.fromJsonString(
        File('assets/data/aust_routines.json').readAsStringSync(),
      );
      final router = GoRouter(
        initialLocation: '/more',
        routes: [
          GoRoute(path: '/more', builder: (_, _) => const MoreScreen()),
          for (final route in const <String>[
            '/profile',
            '/notices',
            '/clubs',
            '/holidays',
            '/all-routines',
            '/payments',
            '/portal',
            '/settings',
            '/feedback',
          ])
            GoRoute(
              path: route,
              builder: (_, _) => Scaffold(body: Text('Route $route')),
            ),
        ],
      );

      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
            iumsRepositoryProvider.overrideWithValue(const DemoIumsRepository()),
            routineCatalogProvider.overrideWith((_) async => catalog),
          ],
          child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Clubs'), findsOneWidget);
      expect(find.text('Exams and quizzes'), findsNothing);
      expect(find.text('Notices'), findsOneWidget);
      expect(find.text('Holidays'), findsOneWidget);
      final campusRows = ['Holidays', 'Bus kokhon?', 'Tools', 'All department routines'];
      final positions = campusRows.map((s) => tester.getCenter(find.text(s)).dy).toList();
      expect(positions, orderedEquals(positions.toList()..sort()));
      expect(find.text('All department routines'), findsOneWidget);
      expect(find.text('Tuition and payments'), findsOneWidget);
      expect(find.text('IUMS website'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Send feedback'), findsOneWidget);
      expect(find.text('Check for updates'), findsOneWidget);
      expect(find.text('About amraust'), findsOneWidget);

      // On campus sits left of Your account on large tablet
      expect(
        tester.getCenter(find.text('On campus')).dx,
        lessThan(tester.getCenter(find.text('Your account')).dx),
      );

      for (final (label, route) in const <(String, String)>[
        ('Notices', '/notices'),
        ('Clubs', '/clubs'),
        ('Holidays', '/holidays'),
        ('All department routines', '/all-routines'),
        ('Tuition and payments', '/payments'),
        ('IUMS website', '/portal'),
        ('Settings', '/settings'),
        ('Send feedback', '/feedback'),
      ]) {
        await tester.ensureVisible(find.text(label));
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(find.text('Route $route'), findsOneWidget);
        router.pop();
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('Phase 5 viewport & text-scale sweep', () {
    testWidgets(
      'zero overflow across 360/390/800/1024 light/dark at 1.3x text scale',
      (tester) async {
        final prefs = await _makePrefs();
        final sampleNotice = _sampleNotices().first;
        final sizes = <Size>[
          const Size(360, 800),
          const Size(390, 844),
          const Size(800, 1024),
          const Size(1024, 768),
        ];

        for (final size in sizes) {
          for (final theme in <ThemeData>[AppTheme.light, AppTheme.dark]) {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1.0;
            addTearDown(tester.view.reset);

            Widget wrap(Widget child) => ProviderScope(
                  overrides: [
                    appPreferencesProvider.overrideWithValue(prefs),
                    iumsRepositoryProvider
                        .overrideWithValue(const DemoIumsRepository()),
                    noticesProvider
                        .overrideWith((_) async => _sampleNotices()),
                  ],
                  child: MaterialApp(
                    theme: theme,
                    builder: (context, w) => MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        textScaler: const TextScaler.linear(1.3),
                      ),
                      child: w!,
                    ),
                    home: child,
                  ),
                );

            for (final (name, widget) in <(String, Widget)>[
              ('Exams', const ExamsScreen()),
              ('Notices', const NoticesScreen()),
              ('NoticeDetail', NoticeDetailScreen(notice: sampleNotice)),
              ('Holidays', const HolidaysScreen()),
              ('More', const MoreScreen()),
            ]) {
              await tester.pumpWidget(wrap(widget));
              await tester.pumpAndSettle();
              expect(
                tester.takeException(),
                isNull,
                reason: '$name overflow at $size ${theme.brightness}',
              );
            }
          }
        }
      },
    );
  });
}
