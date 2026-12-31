import 'dart:typed_data';

import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/design/components/amraust_components.dart';
import 'package:aust_iums/design/theme/app_semantic_colors.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/features/exams/domain/exam_models.dart';
import 'package:aust_iums/features/routine/presentation/all_routines_screen.dart';
import 'package:aust_iums/features/routine/presentation/routine_screen.dart';
import 'package:aust_iums/features/routine/presentation/routine_week_grid.dart';
import 'package:aust_iums/features/shared/data/demo_iums_repository.dart';
import 'package:aust_iums/features/shared/data/iums_repository.dart';
import 'package:aust_iums/features/shared/data/routine_catalog_service.dart';
import 'package:aust_iums/features/shared/domain/models/attendance_models.dart';
import 'package:aust_iums/features/shared/domain/models/notice_models.dart';
import 'package:aust_iums/features/shared/domain/models/payment_models.dart';
import 'package:aust_iums/features/shared/domain/models/result_models.dart';
import 'package:aust_iums/features/shared/domain/models/routine_models.dart';
import 'package:aust_iums/features/shared/domain/models/student_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubRoutineRepository implements IumsRepository {
  _StubRoutineRepository(this.routine);

  final List<RoutineClass> routine;
  final DemoIumsRepository _fallback = const DemoIumsRepository();

  @override
  bool get isDemo => true;

  @override
  Future<StudentProfile> fetchProfile() => _fallback.fetchProfile();

  @override
  Future<Uint8List?> fetchProfilePhoto(String studentId) async => null;

  @override
  Future<AcademicResults> fetchResults() => _fallback.fetchResults();

  @override
  Future<List<RoutineClass>> fetchRoutine() async => routine;

  @override
  Future<PaymentSummary> fetchPayments() => _fallback.fetchPayments();

  @override
  Future<List<CourseAttendance>> fetchAttendance() =>
      _fallback.fetchAttendance();

  @override
  Future<List<NoticeItem>> fetchNotices() async => const <NoticeItem>[];
}

const _sampleRoutine = <RoutineClass>[
  RoutineClass(
    dayIndex: 1, // Sunday
    startMinutes: 630, // 10:30 AM
    endMinutes: 780, // 1:00 PM
    courseCode: 'CSE 2104 (B1)',
    courseTitle: 'Data Structures Lab',
    room: 'Room 7B06',
    instructor: 'Mr. Md. Siam Ansary, Mr. Md. Rakibul Islam',
    classType: 'Lab',
    colorIndex: 1,
  ),
  RoutineClass(
    dayIndex: 1, // Sunday
    startMinutes: 780, // 1:00 PM
    endMinutes: 830, // 1:50 PM
    courseCode: 'EEE 2141',
    courseTitle:
        'Electronic Devices and Circuits with Very Long Course Name That Wraps',
    room: 'Room 7A04',
    instructor: 'Teacher TBA',
    classType: 'Theory',
    colorIndex: 0,
  ),
  RoutineClass(
    dayIndex: 2, // Monday
    startMinutes: 510, // 8:30 AM
    endMinutes: 660, // 11:00 AM
    courseCode: 'CSE 2100',
    courseTitle: 'Software Development II',
    room: 'Room 7B01',
    instructor: 'Lab Faculty',
    classType: 'Lab',
    colorIndex: 2,
  ),
  RoutineClass(
    dayIndex: 5, // Thursday
    startMinutes: 750, // 12:30 PM
    endMinutes: 800, // 1:20 PM
    courseCode: 'CSE 2105',
    courseTitle: 'Digital Logic Design',
    room: 'Room 7A04',
    instructor: 'Ms. Syeda Shabnam Hasan',
    classType: 'Theory',
    colorIndex: 3,
  ),
];

RoutineCatalog _sampleCatalog() {
  return const RoutineCatalog(
    updatedAt: 'Spring 2026',
    departments: <DepartmentRoutine>[
      DepartmentRoutine(
        code: 'CSE',
        program: 'Computer Science & Engineering',
        term: 'Spring 2026',
        semesters: <SemesterSchedule>[
          SemesterSchedule(
            id: 'cse_2_1',
            year: 2,
            semester: 1,
            sections: <String, List<CatalogSlot>>{
              'A': <CatalogSlot>[
                CatalogSlot(
                  dayIndex: 1,
                  startMinutes: 510,
                  endMinutes: 560,
                  displayCode: 'CSE 2103',
                  baseCode: 'CSE2103',
                  groupTag: '',
                  title: 'Data Structures',
                  room: '7A01',
                  instructor: 'Teacher A',
                  isLab: false,
                ),
              ],
              'B': <CatalogSlot>[
                CatalogSlot(
                  dayIndex: 1,
                  startMinutes: 630,
                  endMinutes: 780,
                  displayCode: 'CSE 2104 (B1)',
                  baseCode: 'CSE2104',
                  groupTag: 'B1',
                  title: 'Data Structures Lab',
                  room: '7B06',
                  instructor: 'Mr. Siam Ansary',
                  isLab: true,
                ),
              ],
            },
          ),
        ],
      ),
      DepartmentRoutine(
        code: 'EEE',
        program: 'Electrical & Electronic Engineering',
        term: 'Spring 2026',
        semesters: <SemesterSchedule>[
          SemesterSchedule(
            id: 'eee_1_1',
            year: 1,
            semester: 1,
            sections: <String, List<CatalogSlot>>{
              'A': <CatalogSlot>[
                CatalogSlot(
                  dayIndex: 2,
                  startMinutes: 540,
                  endMinutes: 590,
                  displayCode: 'EEE 1101',
                  baseCode: 'EEE1101',
                  groupTag: '',
                  title: 'Electrical Circuits I',
                  room: '4B02',
                  instructor: 'Dr. Rahman',
                  isLab: false,
                ),
              ],
            },
          ),
        ],
      ),
    ],
  );
}

Future<void> _pumpRoutine(
  WidgetTester tester, {
  required Size size,
  required DateTime now,
  ThemeData? theme,
  double textScale = 1.0,
  List<RoutineClass> routine = _sampleRoutine,
  List<ScheduledQuiz> quizzes = const <ScheduledQuiz>[],
}) async {
  SharedPreferences.setMockInitialValues(const <String, Object>{});
  final prefs = AppPreferences(await SharedPreferences.getInstance());
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appPreferencesProvider.overrideWithValue(prefs),
        iumsRepositoryProvider.overrideWithValue(_StubRoutineRepository(routine)),
        routineClockProvider.overrideWithValue(() => now),
        homeQuizzesProvider.overrideWith((_) => quizzes),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
        home: const RoutineScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpAllRoutines(
  WidgetTester tester, {
  required Size size,
  ThemeData? theme,
  double textScale = 1.0,
}) async {
  SharedPreferences.setMockInitialValues(const <String, Object>{});
  final prefs = AppPreferences(await SharedPreferences.getInstance());
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appPreferencesProvider.overrideWithValue(prefs),
        iumsRepositoryProvider.overrideWithValue(const DemoIumsRepository()),
        routineClockProvider.overrideWithValue(
          () => DateTime(2026, 12, 27, 13, 20), // Sunday
        ),
        routineCatalogProvider.overrideWith((_) async => _sampleCatalog()),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
        home: const AllRoutinesScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Weekly grid distinguishes midnight from noon while zoomed', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: SingleChildScrollView(
            child: RoutineWeekGrid(
              allClasses: [
                RoutineClass(
                  dayIndex: 2,
                  startMinutes: 1390,
                  endMinutes: 1440,
                  courseCode: 'CSE 2100',
                  courseTitle: 'Software Development II',
                  room: 'Room 7B01',
                  instructor: 'Lab Faculty',
                  classType: 'Lab',
                  colorIndex: 2,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('week_zoom_in_button')));
    await tester.pumpAndSettle();
    expect(find.text('125%'), findsOneWidget);
    expect(find.text('12 PM'), findsOneWidget);
    expect(find.text('12 AM'), findsOneWidget);
  });

  group('RoutineScreen', () {
    testWidgets('Day view shows live green card, lab group, wrapped title, day switch and free day', (tester) async {
      await _pumpRoutine(
        tester,
        size: const Size(390, 844),
        now: DateTime(2026, 12, 27, 13, 20), // Sunday 1:20 PM
      );

      expect(find.text('Routine'), findsOneWidget);
      expect(find.text('Sunday, today'), findsOneWidget);
      expect(find.text('2 classes, 1 lab'), findsOneWidget);
      expect(find.text('Now, 30 min left'), findsOneWidget);
      expect(find.text('Lab, group B1'), findsOneWidget);
      expect(find.text('7A04'), findsOneWidget);
      expect(find.text('7B06'), findsOneWidget);
      expect(
        tester.widgetList<ClassTimeBadge>(find.byType(ClassTimeBadge))
            .map((badge) => (badge.label, badge.onGreen)),
        [('10:30 AM to 1:00 PM', false), ('1:00 to 1:50 PM', true)],
      );
      expect(
        find.text(
          'Electronic Devices and Circuits with Very Long Course Name That Wraps',
        ),
        findsOneWidget,
      );

      // Tap live tile check: highlighter badge inside green container
      expect(find.byType(AmraustHighlighterLabel), findsWidgets);

      // Switch to Saturday (free day)
      await tester.tap(find.text('Sat'));
      await tester.pumpAndSettle();
      expect(find.text('Saturday'), findsOneWidget);
      expect(find.text('No classes scheduled'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Week view shows time gutter, legend, quiz highlight, and tapping a block selects that day', (tester) async {
      await _pumpRoutine(
        tester,
        size: const Size(390, 844),
        now: DateTime(2026, 12, 27, 13, 20), // Sunday
        quizzes: [
          ScheduledQuiz(
            id: 'q_thu',
            subjectName: 'CSE 2105 Digital Logic Design',
            dateTime: DateTime(2026, 12, 31, 12, 30), // Thursday
          ),
        ],
      );

      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();

      expect(find.text('8 AM'), findsOneWidget);
      expect(find.text('5 PM'), findsOneWidget);
      expect(find.text('Now'), findsOneWidget);
      expect(find.text('Theory'), findsOneWidget);
      expect(find.text('Lab'), findsOneWidget);
      expect(find.text('Quiz'), findsOneWidget);
      // Specific class and lab time ranges appear inside week blocks right after room code.
      expect(
        tester.widgetList<ClassTimeBadge>(find.byType(ClassTimeBadge))
            .map((badge) => badge.label),
        unorderedEquals(['10:30–1:00', '1:00–1:50', '8:30–11:00', '12:30–1:20']),
      );
      expect(
        tester.getTopLeft(find.text('1:00–1:50')).dy,
        greaterThan(tester.getTopLeft(find.text('7A04').first).dy),
      );
      expect(
        tester.getTopLeft(find.text('1:00–1:50')).dy,
        lessThan(tester.getTopLeft(find.text('EEE 2141')).dy),
      );

      // Tap Monday's CSE 2100 block -> switches back to Day view on Monday
      await tester.tap(find.text('CSE 2100'));
      await tester.pumpAndSettle();
      expect(find.text('Monday'), findsOneWidget);
      expect(find.text('Software Development II'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Week view zoom controls, pinch-to-zoom, horizontal pan with pinned axis, and block tap while zoomed', (tester) async {
      await _pumpRoutine(
        tester,
        size: const Size(390, 844),
        now: DateTime(2026, 12, 27, 13, 20), // Sunday
      );

      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();

      expect(find.text('100%'), findsOneWidget);
      expect(find.text('Pinch to zoom'), findsOneWidget);

      Finder blockFinder(String code) => find
          .ancestor(of: find.text(code), matching: find.byType(Material))
          .first;

      final initialBlockSize = tester.getSize(blockFinder('CSE 2100'));
      final initialAxisDx = tester.getTopLeft(find.text('8 AM')).dx;

      // Zoom in twice (100% -> 125% -> 150%).
      await tester.tap(find.byKey(const Key('week_zoom_in_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('week_zoom_in_button')));
      await tester.pumpAndSettle();

      expect(find.text('150%'), findsOneWidget);
      expect(find.text('Pinch or drag to pan'), findsOneWidget);
      final zoomedBlockSize = tester.getSize(blockFinder('CSE 2100'));
      expect(zoomedBlockSize.width, greaterThan(initialBlockSize.width * 1.4));
      expect(zoomedBlockSize.height, greaterThan(initialBlockSize.height * 1.4));

      // Horizontal pan keeps time axis pinned while blocks shift left.
      final blockDxBeforePan = tester.getTopLeft(find.text('CSE 2100')).dx;
      await tester.drag(
        find.byKey(const Key('week_grid_horizontal_scroll')),
        const Offset(-120, 0),
      );
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('8 AM')).dx, initialAxisDx);
      expect(
        tester.getTopLeft(find.text('CSE 2100')).dx,
        lessThan(blockDxBeforePan - 20),
      );

      // Reset zoom returns to 100% and original block dimensions.
      await tester.tap(find.byKey(const Key('week_zoom_reset_button')));
      await tester.pumpAndSettle();
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('Pinch to zoom'), findsOneWidget);
      final resetBlockSize = tester.getSize(blockFinder('CSE 2100'));
      expect(resetBlockSize.width, closeTo(initialBlockSize.width, 0.5));
      expect(resetBlockSize.height, closeTo(initialBlockSize.height, 0.5));

      // 2-finger pinch out zooms in and does not leave Week view on release.
      final gridRect = tester.getRect(
        find.byKey(const Key('week_grid_horizontal_scroll')),
      );
      final pinchY = (gridRect.top + 160).clamp(gridRect.top + 20, 760.0);
      final p1Start = Offset(gridRect.left + 90, pinchY);
      final p2Start = Offset(gridRect.left + 170, pinchY);
      final g1 = await tester.startGesture(p1Start, pointer: 1);
      final g2 = await tester.startGesture(p2Start, pointer: 2);
      await tester.pump();
      await g1.moveBy(const Offset(-30, 0));
      await g2.moveBy(const Offset(50, 0));
      await tester.pump();
      await g1.up();
      await g2.up();
      await tester.pumpAndSettle();

      // Still on Week view with zoom > 100% and larger block.
      expect(find.text('8 AM'), findsOneWidget);
      expect(find.text('Pinch or drag to pan'), findsOneWidget);
      expect(find.text('100%'), findsNothing);
      expect(
        tester.getSize(blockFinder('CSE 2100')).width,
        greaterThan(initialBlockSize.width * 1.2),
      );

      // Pan back to start so Monday's block is tappable while still zoomed.
      await tester.drag(
        find.byKey(const Key('week_grid_horizontal_scroll')),
        const Offset(200, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('CSE 2100'));
      await tester.pumpAndSettle();
      expect(find.text('Monday'), findsOneWidget);
      expect(find.text('Software Development II'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Week view highlights quizzes by short name, course number, time overlap, UTC day, and renders standalone quiz block', (tester) async {
      final thuClass = <RoutineClass>[
        const RoutineClass(
          dayIndex: 5, // Thursday
          startMinutes: 630, // 10:30 AM
          endMinutes: 680, // 11:20 AM
          courseCode: 'CSE 2103',
          courseTitle: 'Data Structures',
          room: 'Room 7A04',
          instructor: 'Faculty A',
          classType: 'Theory',
          colorIndex: 0,
        ),
        const RoutineClass(
          dayIndex: 5, // Thursday
          startMinutes: 680, // 11:20 AM
          endMinutes: 730, // 12:10 PM
          courseCode: 'MATH 2101',
          courseTitle: 'Mathematics III',
          room: 'Room 7A04',
          instructor: 'Faculty B',
          classType: 'Theory',
          colorIndex: 1,
        ),
        const RoutineClass(
          dayIndex: 5, // Thursday
          startMinutes: 730, // 12:10 PM
          endMinutes: 780, // 1:00 PM
          courseCode: 'CSE 2105',
          courseTitle: 'Digital Logic Design',
          room: 'Room 7A04',
          instructor: 'Faculty C',
          classType: 'Theory',
          colorIndex: 2,
        ),
      ];

      Color blockColorOf(String codeText) {
        final materialFinder = find.ancestor(
          of: find.text(codeText),
          matching: find.byType(Material),
        );
        return tester.widget<Material>(materialFinder.first).color!;
      }

      // 1) Short/custom subject "Math" + UTC quiz for "2105" + time-only "Class Test 1"
      final utcQuizForCse2105 = DateTime(2026, 12, 31, 12, 20).toUtc();
      await _pumpRoutine(
        tester,
        size: const Size(390, 844),
        now: DateTime(2026, 12, 27, 9, 0), // Sunday 27 Dec (Thu is 31 Dec)
        routine: thuClass,
        quizzes: [
          ScheduledQuiz(
            id: 'q_math',
            subjectName: 'Math',
            dateTime: DateTime(2026, 12, 31, 9, 0),
          ),
          ScheduledQuiz(
            id: 'q_time',
            subjectName: 'Class Test 1',
            dateTime: DateTime(2026, 12, 31, 10, 40),
          ),
          ScheduledQuiz(
            id: 'q_utc',
            subjectName: '2105',
            dateTime: utcQuizForCse2105,
          ),
          ScheduledQuiz(
            id: 'q_outside',
            subjectName: 'EEE 2141',
            dateTime: DateTime(2026, 12, 31, 15, 0),
          ),
        ],
      );

      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();

      expect(blockColorOf('MATH 2101'), AppSemanticColors.light.highlight);
      expect(blockColorOf('CSE 2103'), AppSemanticColors.light.highlight);
      expect(blockColorOf('CSE 2105'), AppSemanticColors.light.highlight);

      final standaloneFinder = find.byKey(const Key('week_quiz_block_q_outside'));
      expect(standaloneFinder, findsOneWidget);
      expect(tester.widget<Material>(standaloneFinder).color,
          AppSemanticColors.light.highlight);
      expect(find.text('QUIZ'), findsOneWidget);
      expect(find.text('3:00 PM'), findsOneWidget);
      expect(find.text('EEE 2141'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Large tablet renders Day list and Week grid side-by-side in dark mode', (tester) async {
      await _pumpRoutine(
        tester,
        size: const Size(1024, 768),
        now: DateTime(2026, 12, 27, 13, 20),
        theme: AppTheme.dark,
      );

      expect(find.text('Sunday, today'), findsOneWidget);
      expect(find.text('8 AM'), findsOneWidget);
      expect(find.text('Now, 30 min left'), findsOneWidget);
      expect(find.text('Theory'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Responsive & 1.3x text scale sweep across 360/390/800/1024 light & dark', (tester) async {
      final sizes = <Size>[
        const Size(360, 800),
        const Size(390, 844),
        const Size(800, 1024),
        const Size(1024, 768),
      ];
      for (final size in sizes) {
        for (final theme in <ThemeData>[AppTheme.light, AppTheme.dark]) {
          await _pumpRoutine(
            tester,
            size: size,
            now: DateTime(2026, 12, 27, 13, 20),
            theme: theme,
            textScale: 1.3,
          );
          expect(
            tester.takeException(),
            isNull,
            reason: 'Routine overflow at $size (${theme.brightness}) 1.3x',
          );
        }
      }
    });
  });

  group('AllRoutinesScreen (Weekly View)', () {
    testWidgets('switches department chips, opens section picker sheet, shows weekly grid and slot detail sheet', (tester) async {
      await _pumpAllRoutines(tester, size: const Size(390, 844));

      expect(find.text('All routines'), findsOneWidget);
      expect(find.text('Spring 2026'), findsOneWidget);
      expect(find.text('CSE'), findsOneWidget);
      expect(find.text('EEE'), findsOneWidget);
      expect(find.text('CSE 2.1 · Section A'), findsOneWidget);
      expect(find.text('8 AM'), findsOneWidget);
      expect(find.text('8:30–9:20'), findsOneWidget);
      expect(find.text('Theory'), findsOneWidget);
      expect(find.text('Lab'), findsOneWidget);

      // Tap weekly slot block -> opens detail sheet with full course details
      await tester.tap(find.text('CSE 2103'));
      await tester.pumpAndSettle();
      expect(find.text('Data Structures'), findsOneWidget);
      expect(find.text('Teacher A'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      // Open Section picker sheet and choose Section B (Lab block with exact time)
      await tester.tap(find.text('Section'));
      await tester.pumpAndSettle();
      expect(find.text('Section B'), findsOneWidget);
      await tester.tap(find.text('Section B'));
      await tester.pumpAndSettle();
      expect(find.text('CSE 2.1 · Section B'), findsOneWidget);
      expect(find.text('10:30–1:00'), findsOneWidget);
      expect(find.text('7B06'), findsOneWidget);

      // Switch to EEE -> shows EEE weekly routine
      await tester.tap(find.text('EEE'));
      await tester.pumpAndSettle();
      expect(find.text('EEE 1.1 · Section A'), findsOneWidget);
      expect(find.text('9:00–9:50'), findsOneWidget);
      expect(find.text('4B02'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders weekly grid cleanly on 360/390/800/1024 light & dark at 1.3x scale', (tester) async {
      for (final size in <Size>[
        const Size(360, 800),
        const Size(390, 844),
        const Size(800, 1024),
        const Size(1024, 768),
      ]) {
        for (final theme in <ThemeData>[AppTheme.light, AppTheme.dark]) {
          await _pumpAllRoutines(
            tester,
            size: size,
            theme: theme,
            textScale: 1.3,
          );
          expect(find.text('All routines'), findsOneWidget);
          expect(find.text('8:30–9:20'), findsOneWidget);
          expect(tester.takeException(), isNull,
              reason: 'AllRoutines overflow at $size ${theme.brightness}');
        }
      }
    });

    testWidgets('supports zoom controls, horizontal pan with pinned axis, pinch, double-tap, and slot detail sheet while zoomed', (tester) async {
      await _pumpAllRoutines(tester, size: const Size(390, 844));

      Finder blockFinder(String code) => find
          .ancestor(of: find.text(code), matching: find.byType(Material))
          .first;

      expect(find.text('100%'), findsOneWidget);
      final initialBlockSize = tester.getSize(blockFinder('CSE 2103'));
      final initialAxisDx = tester.getTopLeft(find.text('8 AM')).dx;

      // Zoom in three times (100% -> 125% -> 150% -> 175%).
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byKey(const Key('week_zoom_in_button')));
        await tester.pumpAndSettle();
      }
      expect(find.text('175%'), findsOneWidget);
      final zoomedBlockSize = tester.getSize(blockFinder('CSE 2103'));
      expect(zoomedBlockSize.width, greaterThan(initialBlockSize.width * 1.6));
      expect(zoomedBlockSize.height, greaterThan(initialBlockSize.height * 1.6));

      // Horizontal pan shifts blocks while keeping time axis pinned.
      final blockDxBeforePan = tester.getTopLeft(find.text('CSE 2103')).dx;
      final zoomedGridRect = tester.getRect(
        find.byKey(const Key('week_grid_horizontal_scroll')),
      );
      final dragStart = Offset(
        zoomedGridRect.left + 140,
        (zoomedGridRect.top + 160).clamp(zoomedGridRect.top + 20, 760.0),
      );
      await tester.dragFrom(dragStart, const Offset(-80, 0));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('8 AM')).dx, initialAxisDx);
      expect(
        tester.getTopLeft(find.text('CSE 2103')).dx,
        lessThan(blockDxBeforePan - 20),
      );

      // Pan back to the start and tap CSE 2103 while zoomed -> opens detail sheet cleanly.
      await tester.dragFrom(dragStart, const Offset(300, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('CSE 2103'));
      await tester.pumpAndSettle();
      expect(find.text('Data Structures'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      // Reset to 100%.
      await tester.tap(find.byKey(const Key('week_zoom_reset_button')));
      await tester.pumpAndSettle();
      expect(find.text('100%'), findsOneWidget);

      // 2-finger pinch out & back in starting on CSE 2103 does not open detail sheet.
      final blockCenter = tester.getCenter(find.text('CSE 2103'));
      final g1 = await tester.startGesture(blockCenter, pointer: 10);
      final g2 = await tester.startGesture(
        blockCenter + const Offset(100, 0),
        pointer: 11,
      );
      await tester.pump();
      await g1.moveBy(const Offset(-20, 0));
      await g2.moveBy(const Offset(80, 0));
      await tester.pump();
      expect(find.text('100%'), findsNothing);
      await g1.moveBy(const Offset(25, 0));
      await g2.moveBy(const Offset(-85, 0));
      await tester.pump();
      await g1.up();
      await g2.up();
      await tester.pumpAndSettle();
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('Data Structures'), findsNothing);

      // Double-tap empty space on the grid toggles 100% -> 175% -> 100%.
      final gridRect = tester.getRect(
        find.byKey(const Key('week_grid_horizontal_scroll')),
      );
      final emptyPoint = Offset(gridRect.right - 40, gridRect.top + 220);
      await tester.tapAt(emptyPoint);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(emptyPoint);
      await tester.pumpAndSettle();
      expect(find.text('175%'), findsOneWidget);

      await tester.tapAt(emptyPoint);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(emptyPoint);
      await tester.pumpAndSettle();
      expect(find.text('100%'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders zoomed weekly grid cleanly across 360/390/800/1024 light & dark at 1.3x scale', (tester) async {
      for (final size in <Size>[
        const Size(360, 800),
        const Size(390, 844),
        const Size(800, 1024),
        const Size(1024, 768),
      ]) {
        for (final theme in <ThemeData>[AppTheme.light, AppTheme.dark]) {
          await _pumpAllRoutines(
            tester,
            size: size,
            theme: theme,
            textScale: 1.3,
          );
          // 100% -> 175% (3 taps)
          for (var i = 0; i < 3; i++) {
            await tester.tap(find.byKey(const Key('week_zoom_in_button')));
            await tester.pumpAndSettle();
          }
          expect(find.text('175%'), findsOneWidget);
          expect(
            tester.takeException(),
            isNull,
            reason: 'AllRoutines 175% overflow at $size ${theme.brightness}',
          );

          // 175% -> 250% (3 more taps)
          for (var i = 0; i < 3; i++) {
            await tester.tap(find.byKey(const Key('week_zoom_in_button')));
            await tester.pumpAndSettle();
          }
          expect(find.text('250%'), findsOneWidget);
          expect(
            tester.takeException(),
            isNull,
            reason: 'AllRoutines 250% overflow at $size ${theme.brightness}',
          );

          // Reset zoom so the next size/theme iteration starts cleanly at 100%.
          await tester.tap(find.byKey(const Key('week_zoom_reset_button')));
          await tester.pumpAndSettle();
          expect(find.text('100%'), findsOneWidget);
        }
      }
    });
  });
}
