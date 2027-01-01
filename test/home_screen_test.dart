import 'schedule_fixtures.dart';
import 'dart:io';
import 'dart:typed_data';

import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/core/storage/cgpa_pin_store.dart';
import 'package:aust_iums/design/components/amraust_components.dart';
import 'package:aust_iums/design/theme/app_semantic_colors.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/design/tokens/app_tokens.dart';
import 'package:aust_iums/features/exams/domain/exam_models.dart';
import 'package:aust_iums/features/holidays/domain/holiday_models.dart';
import 'package:aust_iums/features/home/presentation/home_banner_carousel.dart';
import 'package:aust_iums/features/home/presentation/home_screen.dart';
import 'package:aust_iums/features/notifications/data/message_feed.dart';
import 'package:aust_iums/features/notifications/domain/student_messages.dart';
import 'package:aust_iums/features/notifications/presentation/notifications_providers.dart';
import 'package:aust_iums/features/notifications/presentation/student_notice_card.dart';
import 'package:aust_iums/features/shared/data/demo_iums_repository.dart';
import 'package:aust_iums/features/shared/data/iums_repository.dart';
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

class _StubHomeRepository implements IumsRepository {
  _StubHomeRepository({
    this.routine = const <RoutineClass>[],
    this.payments,
  });

  final List<RoutineClass> routine;
  final PaymentSummary? payments;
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
  Future<PaymentSummary> fetchPayments() async =>
      payments ??
      const PaymentSummary(
        totalDueBdt: 0,
        totalPaidThisYearBdt: 38500,
        nextDeadlineLabel: null,
        records: <PaymentRecord>[],
      );

  @override
  Future<List<CourseAttendance>> fetchAttendance() =>
      _fallback.fetchAttendance();

  @override
  Future<List<NoticeItem>> fetchNotices() async => const <NoticeItem>[];
}

const _sampleSundayRoutine = <RoutineClass>[
  RoutineClass(
    dayIndex: 1, // Sunday
    startMinutes: 660, // 11:00 AM
    endMinutes: 780, // 1:00 PM
    courseCode: 'CSE2202',
    courseTitle: 'Data Structures Lab',
    room: 'Room 7B06',
    instructor: 'Lab Faculty',
    classType: 'Lab',
    colorIndex: 1,
  ),
  RoutineClass(
    dayIndex: 1, // Sunday
    startMinutes: 780, // 1:00 PM
    endMinutes: 830, // 1:50 PM
    courseCode: 'EEE2141',
    courseTitle: 'Electronic Devices and Circuits',
    room: 'Room 7A04',
    instructor: 'Teacher A',
    classType: 'Theory',
    colorIndex: 0,
  ),
  RoutineClass(
    dayIndex: 1, // Sunday
    startMinutes: 830, // 1:50 PM
    endMinutes: 880, // 2:40 PM
    courseCode: 'CSE2103',
    courseTitle: 'Data Structures',
    room: 'Room 7A04',
    instructor: 'Teacher B',
    classType: 'Theory',
    colorIndex: 2,
  ),
  RoutineClass(
    dayIndex: 1, // Sunday
    startMinutes: 880, // 2:40 PM
    endMinutes: 930, // 3:30 PM
    courseCode: 'CSE2105',
    courseTitle: 'Digital Logic Design',
    room: 'Room 7A04',
    instructor: 'Teacher C',
    classType: 'Theory',
    colorIndex: 3,
  ),
  RoutineClass(
    dayIndex: 0, // Saturday
    startMinutes: 510, // 8:30 AM
    endMinutes: 560, // 9:20 AM
    courseCode: 'MATH2101',
    courseTitle: 'Mathematics III',
    room: 'Room 7A02',
    instructor: 'Teacher D',
    classType: 'Theory',
    colorIndex: 4,
  ),
];

PaymentSummary _calmPayment() => const PaymentSummary(
      totalDueBdt: 38500,
      totalPaidThisYearBdt: 0,
      nextDeadlineLabel: '4 Feb 2027',
      records: <PaymentRecord>[
        PaymentRecord(
          id: 'p1',
          title: 'Tuition, 2nd installment',
          semester: 'Spring, 2026',
          amountBdt: 38500,
          dueDateLabel: 'Due 4 Feb 2027',
          status: PaymentStatus.due,
        ),
      ],
    );

PaymentSummary _urgentPayment() => const PaymentSummary(
      totalDueBdt: 38500,
      totalPaidThisYearBdt: 0,
      nextDeadlineLabel: '4 Feb 2027',
      records: <PaymentRecord>[
        PaymentRecord(
          id: 'p1',
          title: 'Tuition, 2nd installment',
          semester: 'Spring, 2026',
          amountBdt: 38500,
          dueDateLabel: 'Due 4 Feb 2027',
          status: PaymentStatus.due,
        ),
      ],
    );

final _messages =
    MessageFeed.parse(File(messageFallbackAsset).readAsStringSync())!;

Future<void> _pumpHome(
  WidgetTester tester, {
  required Size size,
  required DateTime now,
  required IumsRepository repository,
  DateTime Function()? clock,
  StudentMessages? messages,
  AcademicCalendar? calendar,
  HolidayCalendar? holidays,
  List<ScheduledQuiz> quizzes = const <ScheduledQuiz>[],
  ThemeData? theme,
  double textScale = 1.0,
  bool isDemoSession = false,
  IumsSessionState sessionState = IumsSessionState.active,
  DateTime? lastSyncedAt,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'is_signed_in': true,
    'is_demo_mode': isDemoSession,
    'last_student_id_v1': '20230104088',
  });
  final prefs = AppPreferences(await SharedPreferences.getInstance());
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appPreferencesProvider.overrideWithValue(prefs),
        initialAccessTokenProvider.overrideWithValue(
          isDemoSession ? null : 'test_live_token',
        ),
        cgpaPinStoreProvider
            .overrideWithValue(CgpaPinStore(useMemoryFallbackForTest: true)),
        iumsRepositoryProvider.overrideWithValue(repository),
        routineClockProvider.overrideWithValue(clock ?? () => now),
        studentMessagesProvider.overrideWith((_) async => messages ?? _messages),
        academicCalendarProvider.overrideWith(
          (_) async => calendar ?? testCalendar,
        ),
        holidaysProvider.overrideWith(
          (_) async => holidays ?? testHolidays,
        ),
        homeQuizzesProvider.overrideWith((_) => quizzes),
        iumsSessionStateProvider.overrideWith((_) => sessionState),
        lastSyncedAtProvider.overrideWith((_) => lastSyncedAt),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
        home: const HomeScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('PaymentRecord & RoutineClass helpers', () {
    test('parses Due-prefixed dates and flags <= 7 days as urgent', () {
      const rec = PaymentRecord(
        id: '1',
        title: 'Tuition',
        semester: 'Spring, 2026',
        amountBdt: 38500,
        dueDateLabel: 'Due 4 Feb 2027',
        status: PaymentStatus.due,
      );
      expect(rec.dueDate, DateTime(2027, 2, 4));
      expect(rec.daysUntilDue(DateTime(2027, 2, 1, 22, 0)), 3);
      expect(rec.isUrgentAt(DateTime(2027, 2, 1)), isTrue);
      expect(rec.isUrgentAt(DateTime(2027, 1, 28)), isTrue);
      expect(rec.isUrgentAt(DateTime(2027, 1, 27)), isFalse);
    });

    test('compactRoom and timeRangeLabel format cleanly', () {
      const sameMeridiem = RoutineClass(
        dayIndex: 1,
        startMinutes: 780,
        endMinutes: 830,
        courseCode: 'EEE2141',
        courseTitle: 'Electronic Devices',
        room: 'Room 7A04',
        instructor: 'A',
        classType: 'Theory',
        colorIndex: 0,
      );
      expect(sameMeridiem.compactRoom, '7A04');
      expect(sameMeridiem.timeRangeLabel, '1:00 to 1:50 PM');
      expect(sameMeridiem.isLab, isFalse);

      const crossing = RoutineClass(
        dayIndex: 1,
        startMinutes: 710,
        endMinutes: 810,
        courseCode: 'CSE2104',
        courseTitle: 'DS Lab',
        room: '7B06',
        instructor: 'B',
        classType: 'Lab',
        colorIndex: 1,
      );
      expect(crossing.compactRoom, '7B06');
      expect(crossing.timeRangeLabel, '11:50 AM to 1:30 PM');
      expect(crossing.isLab, isTrue);
    });
  });

  group('HomeScreen states & layout', () {
    testWidgets('normal day phone shows live Now card, Later today, yellow Quiz, calm payment, locked CGPA', (tester) async {
      final now = DateTime(2026, 12, 27, 13, 20); // Sunday 1:20 PM
      await _pumpHome(
        tester,
        size: const Size(390, 844),
        now: now,
        repository: _StubHomeRepository(
          routine: _sampleSundayRoutine,
          payments: _calmPayment(),
        ),
        quizzes: [
          ScheduledQuiz(
            id: 'q1',
            subjectName: 'Digital Logic Design',
            dateTime: DateTime(2026, 12, 31, 10, 0),
          ),
        ],
      );

      expect(find.text('Hi, Saber'), findsOneWidget);
      expect(find.text('Now'), findsOneWidget);
      expect(find.text('30 min left'), findsOneWidget);
      expect(find.text('Electronic Devices and Circuits'), findsOneWidget);
      expect(find.text('7A04'), findsWidgets);
      final currentTime = find.text('1:00 to 1:50 PM');
      expect(tester.widget<Text>(currentTime).style?.fontWeight, FontWeight.w800);
      expect(
        find.ancestor(
          of: currentTime,
          matching: find.byWidgetPredicate(
            (widget) => widget is Container &&
                widget.decoration is BoxDecoration &&
                (widget.decoration as BoxDecoration).color ==
                    AppSemanticColors.light.onFillMuted,
          ),
        ),
        findsOneWidget,
      );
      expect(find.text('Later today'), findsOneWidget);
      expect(find.text('Data Structures Lab'), findsNothing); // done hidden on phone
      expect(find.text('4 days'), findsOneWidget);
      expect(find.text('35 days'), findsOneWidget);
      expect(find.text('Next payment'), findsOneWidget);
      expect(find.text('in 39 days'), findsOneWidget);
      expect(find.text('৳38,500'), findsOneWidget);
      expect(find.byKey(const Key('profile_cgpa_card')), findsNothing);
      expect(find.byKey(const Key('home_profile_hint_dot')), findsOneWidget);

      // Quiz <= 7 days gets highlighter, exam > 7 days does not
      expect(
        find.ancestor(
          of: find.text('4 days'),
          matching: find.byType(AmraustHighlighterLabel),
        ),
        findsOneWidget,
      );
      expect(
        find.ancestor(
          of: find.text('35 days'),
          matching: find.byType(AmraustHighlighterLabel),
        ),
        findsNothing,
      );
      expect(find.byKey(const Key('home_quiz_total_badge')), findsOneWidget);
      expect(find.text('1 quiz'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows the quiz count beside the compact card heading', (tester) async {
      final now = DateTime(2026, 12, 27, 13, 20);
      await _pumpHome(
        tester,
        size: const Size(320, 640),
        textScale: 1.3,
        theme: AppTheme.dark,
        now: now,
        repository: _StubHomeRepository(routine: _sampleSundayRoutine),
        quizzes: [
          ScheduledQuiz(
            id: 'q1',
            subjectName: 'Digital Logic Design',
            dateTime: DateTime(2026, 12, 31, 10, 0),
          ),
          ScheduledQuiz(
            id: 'q2',
            subjectName: 'Data Structures',
            dateTime: DateTime(2027, 1, 3, 11, 0),
          ),
          ScheduledQuiz(
            id: 'q3',
            subjectName: 'Mathematics III',
            dateTime: DateTime(2027, 1, 6, 9, 0),
          ),
        ],
      );

      final badge = find.byKey(const Key('home_quiz_total_badge'));
      expect(badge, findsOneWidget);
      expect(
        (tester.widget<Container>(badge).decoration as BoxDecoration).color,
        AppSemanticColors.dark.fill,
      );
      expect(find.text('3 quizzes'), findsOneWidget);
      expect(tester.getCenter(find.text('3 quizzes')).dy,
          tester.getCenter(find.text('Quiz')).dy);
      expect(tester.takeException(), isNull);
    });

    testWidgets('normal day large tablet shows Today including muted done class', (tester) async {
      final now = DateTime(2026, 12, 27, 13, 20); // Sunday 1:20 PM
      await _pumpHome(
        tester,
        size: const Size(1024, 768),
        now: now,
        theme: AppTheme.dark,
        repository: _StubHomeRepository(
          routine: _sampleSundayRoutine,
          payments: _calmPayment(),
        ),
      );

      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Data Structures Lab'), findsOneWidget);
      expect(find.text('Done at 1:00 PM'), findsOneWidget);
      expect(find.text('Data Structures'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('exam week shows Midterm week Day 2 of 7, urgent payment above hero on phone, session ended banner', (tester) async {
      final now = DateTime(2027, 2, 1, 10, 0); // Monday, Day 2 of 7
      await _pumpHome(
        tester,
        size: const Size(390, 844),
        now: now,
        isDemoSession: false,
        sessionState: IumsSessionState.expired,
        lastSyncedAt: now.subtract(const Duration(days: 2)),
        repository: _StubHomeRepository(
          routine: _sampleSundayRoutine,
          payments: _urgentPayment(),
        ),
      );

      expect(find.text('Monday'), findsOneWidget);
      expect(find.text('1 February'), findsOneWidget);
      expect(find.text('Your IUMS session ended'), findsOneWidget);
      expect(find.text('Data is 2 days old. Tap to sync.'), findsOneWidget);
      expect(find.text('Payment due'), findsOneWidget);
      expect(find.text('3 days left'), findsOneWidget);
      expect(find.text('Midterm week'), findsOneWidget);
      expect(find.text('Day 2 of 7'), findsOneWidget);
      expect(find.text('After midterms'), findsOneWidget);
      expect(find.text('76 days'), findsOneWidget);

      // On phone during exam week, urgent payment is above the Midterm week hero
      expect(
        tester.getTopLeft(find.text('Payment due')).dy,
        lessThan(tester.getTopLeft(find.text('Midterm week')).dy),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('exam week large tablet renders cleanly with no overflow', (tester) async {
      final now = DateTime(2027, 2, 1, 10, 0);
      await _pumpHome(
        tester,
        size: const Size(1024, 768),
        now: now,
        isDemoSession: false,
        sessionState: IumsSessionState.expired,
        lastSyncedAt: now.subtract(const Duration(days: 2)),
        repository: _StubHomeRepository(
          routine: _sampleSundayRoutine,
          payments: _urgentPayment(),
        ),
      );

      expect(find.text('Midterm week'), findsOneWidget);
      expect(find.text('Day 2 of 7'), findsOneWidget);
      expect(find.text('Payment due'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('later classes sit below Up next in one row above the countdowns', (tester) async {
      await _pumpHome(
        tester,
        size: const Size(390, 844),
        now: DateTime(2026, 12, 27, 10),
        repository: _StubHomeRepository(routine: _sampleSundayRoutine),
      );

      final row = find.byKey(const Key('home_upcoming_classes_row'));
      final cards = find.descendant(of: row, matching: find.byType(AmraustCard));
      final previousCardWidth = (tester.getSize(row).width - 12) / 3;
      expect(tester.getSize(cards.first).width, greaterThan(previousCardWidth));
      final hero = tester.widget<AmraustCard>(
        find.byKey(const Key('home_up_next_card')),
      );
      expect(hero.color, AmraustPalette.fillLight);
      final firstRoom = find.descendant(of: row, matching: find.text('7A04')).first;
      expect(tester.widget<Text>(firstRoom).style?.fontSize, 17);
      final firstTime = find.descendant(
        of: row,
        matching: find.text('1:00 to 1:50 PM'),
      );
      expect(tester.widget<Text>(firstTime).style?.fontWeight, FontWeight.w800);
      expect(
        tester.getBottomLeft(firstRoom).dy,
        lessThan(tester.getTopLeft(find.text('Electronic Devices and Circuits')).dy),
      );
      expect(
        tester.getSize(find.byKey(const Key('home_profile_avatar'))),
        const Size.square(48),
      );
      final titles = [
        'Electronic Devices and Circuits',
        'Data Structures',
        'Digital Logic Design',
      ].map((title) => find.descendant(of: row, matching: find.text(title)));
      final positions = titles.map(tester.getTopLeft).toList();
      expect(positions.map((position) => position.dy).toSet(), hasLength(1));
      expect(positions[0].dx, lessThan(positions[1].dx));
      expect(positions[1].dx, lessThan(positions[2].dx));
      expect(titles.last.hitTestable(), findsOneWidget);
      expect(tester.getTopLeft(row).dy, greaterThan(tester.getBottomLeft(find.text('Up next')).dy));
      expect(tester.getBottomLeft(row).dy, lessThan(tester.getTopLeft(find.text('Add a quiz')).dy));
      expect(
        find.ancestor(of: row, matching: find.byType(Scrollbar)),
        findsNothing,
      );
      expect(find.text('Data Structures Lab'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('later classes can be swiped on a narrow phone with larger text', (tester) async {
      await _pumpHome(
        tester,
        size: const Size(320, 640),
        now: DateTime(2026, 12, 27, 10),
        textScale: 1.3,
        theme: AppTheme.dark,
        repository: _StubHomeRepository(routine: _sampleSundayRoutine),
      );

      final row = find.byKey(const Key('home_upcoming_classes_row'));
      expect(tester.widget<AmraustCard>(
        find.byKey(const Key('home_up_next_card')),
      ).color, AmraustPalette.fillLight);
      final lastClass = find.descendant(
        of: row,
        matching: find.text('Digital Logic Design'),
      );
      expect(lastClass.hitTestable(), findsNothing);
      await tester.drag(row, const Offset(-260, 0));
      await tester.pumpAndSettle();
      expect(lastClass.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('edge states: holiday, upcoming without duplicate, all done, no classes, empty quiz/exam/payment', (tester) async {
      // 1) Ongoing holiday
      await _pumpHome(
        tester,
        size: const Size(390, 844),
        now: DateTime(2027, 2, 21, 10, 0),
        repository: _StubHomeRepository(routine: _sampleSundayRoutine),
        calendar: AcademicCalendar.empty,
      );
      expect(find.text('Holiday'), findsOneWidget);
      expect(find.byKey(const Key('home_today_advice')), findsNothing);
      expect(find.text('Martyr Day & International Mother Language Day'), findsOneWidget);
      expect(find.text('Add a quiz'), findsOneWidget);
      expect(find.text('0 quizzes'), findsOneWidget);
      expect(find.text('No exam dates'), findsOneWidget);
      expect(find.byType(HomeBannerCarousel), findsNothing);
      expect(tester.takeException(), isNull);

      // 2) No class now, upcoming class later (must not duplicate first upcoming in Later today)
      await _pumpHome(
        tester,
        size: const Size(390, 844),
        now: DateTime(2026, 12, 27, 10, 0), // before 11:00 AM lab
        repository: _StubHomeRepository(routine: _sampleSundayRoutine),
      );
      expect(find.text('Up next'), findsOneWidget);
      expect(find.text('Data Structures Lab'), findsOneWidget); // only once!
      expect(find.byKey(const Key('home_today_advice')), findsNothing);
      expect(find.text('Later today'), findsOneWidget);
      expect(find.text('Electronic Devices and Circuits'), findsOneWidget);

      // 3) All done for today
      await _pumpHome(
        tester,
        size: const Size(390, 844),
        now: DateTime(2026, 12, 27, 18, 0),
        repository: _StubHomeRepository(routine: _sampleSundayRoutine),
      );
      expect(find.text('All done for today'), findsOneWidget);
      expect(find.text(_messages.afterClass(DateTime(2026, 12, 27))!.body), findsOneWidget);
      expect(find.textContaining('Next: Saturday at 8:30 AM'), findsOneWidget);
      expect(find.text('Later today'), findsNothing);

      // 4) Friday (no classes)
      await _pumpHome(
        tester,
        size: const Size(390, 844),
        now: DateTime(2026, 12, 25, 10, 0),
        repository: _StubHomeRepository(routine: _sampleSundayRoutine),
      );
      expect(find.text('No classes today'), findsOneWidget);
      expect(find.byType(StudentNoticeCard), findsOneWidget);
      expect(find.textContaining('Next: Tomorrow at 8:30 AM'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Today switches to advice at the last class end without reopening', (tester) async {
      var now = DateTime(2026, 12, 27, 15, 29);
      await _pumpHome(
        tester,
        size: const Size(360, 800),
        now: now,
        clock: () => now,
        repository: _StubHomeRepository(routine: _sampleSundayRoutine),
      );
      expect(find.text('Now'), findsOneWidget);
      now = now.add(const Duration(minutes: 1));
      await tester.pump(const Duration(minutes: 1));
      await tester.pump();
      expect(find.text(_messages.afterClass(now)!.body), findsOneWidget);
    });

    testWidgets('Home shows each student notice once from its scheduled time', (tester) async {
      final schedule = StudentSchedule(
        _messages, testHolidays, testCalendar,
      );
      for (final now in [
        DateTime(2026, 12, 31, 21),
        DateTime(2027, 1, 1, 9),
        DateTime(2027, 1, 2, 11),
        DateTime(2027, 2, 5, 11),
      ]) {
        await _pumpHome(
          tester,
          size: const Size(360, 800),
          textScale: 1.3,
          theme: AppTheme.dark,
          now: now,
          repository: _StubHomeRepository(),
        );
        final note = schedule.noticeOn(now)!;
        expect(
          find.text(note.message.body),
          now.isBefore(note.at) ? findsNothing : findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      }
    });

    for (final width in [360.0, 1200.0]) {
      testWidgets('Thursday notice above Today expires at midnight on $width', (tester) async {
        var now = DateTime(2026, 12, 31, 19, 59);
        await _pumpHome(
          tester,
          size: Size(width, 844),
          now: now,
          clock: () => now,
          repository: _StubHomeRepository(),
        );
        final card = find.byType(StudentNoticeCard);
        expect(card, findsNothing);
        now = DateTime(2026, 12, 31, 20);
        await tester.pump(const Duration(minutes: 1));
        await tester.pump();
        expect(find.text('Pobitro Brihoshpotibar'), findsOneWidget);
        expect(tester.getBottomLeft(card).dy,
            lessThan(tester.getTopLeft(find.text('Today').first).dy));
        now = DateTime(2026, 12, 31, 23, 59);
        await tester.pump(const Duration(hours: 3, minutes: 59));
        expect(card, findsOneWidget);
        now = DateTime(2027);
        await tester.pump(const Duration(minutes: 1));
        await tester.pump();
        expect(card, findsNothing);
      });
    }

    testWidgets('Home honors customized evergreen rules for holiday cards and disabled after-class tips', (tester) async {
      final holidayDay = testHolidays.holidays.first.startDate;
      final customRulesMessages = StudentMessages(
        _messages.groups,
        rules: {
          ...kDefaultEvergreenRules,
          'After class': const EvergreenCategoryRule(
            active: false,
            trigger: EvergreenTrigger.afterClass,
            days: {1, 2, 3, 4, 7},
            delivery: StudentMessageDelivery.homeCardOnly,
            style: StudentMessageStyle.normal,
          ),
          'Holidays': const EvergreenCategoryRule(
            active: true,
            trigger: EvergreenTrigger.holiday,
            timeMinutes: 9 * 60,
            delivery: StudentMessageDelivery.both,
            style: StudentMessageStyle.celebration,
            action: '/holidays',
            holidayMode: HolidayTriggerMode.allDays,
          ),
        },
      );

      // Holiday with delivery=both shows a greeting above the Today card.
      await _pumpHome(
        tester,
        size: const Size(390, 844),
        now: DateTime(holidayDay.year, holidayDay.month, holidayDay.day, 10),
        messages: customRulesMessages,
        repository: _StubHomeRepository(),
      );
      expect(find.byType(StudentNoticeCard), findsOneWidget);
      expect(find.text('Holiday'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Disabled After class hides after-class advice card.
      await tester.pumpWidget(const SizedBox.shrink());
      await _pumpHome(
        tester,
        size: const Size(390, 844),
        now: DateTime(2026, 12, 27, 15, 30),
        messages: customRulesMessages,
        repository: _StubHomeRepository(routine: _sampleSundayRoutine),
      );
      expect(find.byKey(const Key('home_today_advice')), findsNothing);
      expect(find.text('All done for today'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('scheduled Home cards show only on no-class Today card and cycle cleanly', (tester) async {
      final customMessages = StudentMessages(
        _messages.groups,
        scheduled: const [
          ScheduledStudentMessage(
            id: 'notif_only',
            scheduleType: StudentScheduleType.date,
            dates: {'2026-12-27'},
            delivery: StudentMessageDelivery.notificationOnly,
            title: 'Never On Home',
            body: 'Notification only body.',
          ),
          ScheduledStudentMessage(
            id: 'important_msg',
            scheduleType: StudentScheduleType.date,
            dates: {'2026-12-27'},
            delivery: StudentMessageDelivery.homeCardOnly,
            title: 'Campus Closed',
            body: 'No classes today.',
            style: StudentMessageStyle.important,
            action: '/notices',
          ),
          ScheduledStudentMessage(
            id: 'celeb_msg',
            scheduleType: StudentScheduleType.dateRange,
            startDate: '2026-12-27',
            endDate: '2026-12-28',
            delivery: StudentMessageDelivery.both,
            title: 'Winter Gathering',
            body: 'Join the meetup at 4 PM.',
            style: StudentMessageStyle.celebration,
          ),
        ],
      );

      // While a class is active on Sunday, scheduled card stays hidden.
      await _pumpHome(
        tester,
        size: const Size(390, 844),
        now: DateTime(2026, 12, 27, 13, 20), // active Sunday class; same Dhaka day in UTC and UTC+6
        repository: _StubHomeRepository(routine: _sampleSundayRoutine),
        messages: customMessages,
      );
      expect(find.byKey(const Key('home_today_scheduled_card')), findsNothing);
      expect(find.text('Campus Closed'), findsNothing);
      expect(find.text('Never On Home'), findsNothing);

      // When there are no classes today, scheduled card takes over Today hero (1/2)
      // and cycles to the second message on compact 360px / 1.3x text scale.
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        await tester.pumpWidget(const SizedBox.shrink());
        await _pumpHome(
          tester,
          size: const Size(360, 800),
          now: DateTime(2026, 12, 27, 17, 0), // all classes done; still 2026-12-27 in UTC and UTC+6
          theme: theme,
          textScale: 1.3,
          repository: _StubHomeRepository(routine: _sampleSundayRoutine),
          messages: customMessages,
        );
        expect(find.byKey(const Key('home_today_scheduled_card')), findsOneWidget);
        expect(find.text('Campus Closed'), findsOneWidget);
        expect(find.text('Update'), findsOneWidget);
        expect(find.text('Open Notices'), findsOneWidget);
        expect(find.text('Never On Home'), findsNothing);
        expect(find.text('1/2'), findsOneWidget);

        await tester.tap(find.bySemanticsLabel('Next message'));
        await tester.pumpAndSettle();
        expect(find.text('Winter Gathering'), findsOneWidget);
        expect(find.text('2/2'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('responsive & 1.3x text scale sweep across 360/390/800/1024 light & dark', (tester) async {
      final sizes = <Size>[
        const Size(360, 800),
        const Size(390, 844),
        const Size(800, 1024),
        const Size(1024, 768),
      ];
      for (final size in sizes) {
        for (final theme in <ThemeData>[AppTheme.light, AppTheme.dark]) {
          await _pumpHome(
            tester,
            size: size,
            now: DateTime(2026, 12, 27, 13, 20),
            theme: theme,
            textScale: 1.3,
            repository: _StubHomeRepository(
              routine: _sampleSundayRoutine,
              payments: _urgentPayment(),
            ),
            quizzes: [
              ScheduledQuiz(
                id: 'q1',
                subjectName: 'Digital Logic Design',
                dateTime: DateTime(2026, 12, 31, 10, 0),
              ),
            ],
          );
          expect(
            tester.takeException(),
            isNull,
            reason: 'Overflow at $size (${theme.brightness}) 1.3x scale',
          );
        }
      }
    });
  });

  group('HomeBannerCarousel behavior', () {
    List<HomeBannerSlide> twoSlides() => [
          HomeBannerSlide(
            id: 's1',
            semanticLabel: 'Slide one',
            builder: (_) => const ColoredBox(
              color: Colors.blue,
              child: Center(child: Text('Slide 1')),
            ),
          ),
          HomeBannerSlide(
            id: 's2',
            semanticLabel: 'Slide two',
            builder: (_) => const ColoredBox(
              color: Colors.green,
              child: Center(child: Text('Slide 2')),
            ),
          ),
        ];

    testWidgets('hides when empty and hides dots for 1 slide', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: HomeBannerCarousel(slides: [])),
        ),
      );
      expect(find.bySemanticsLabel('Updates'), findsNothing);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: HomeBannerCarousel(slides: [twoSlides().first]),
          ),
        ),
      );
      expect(find.text('Slide 1'), findsOneWidget);
      expect(find.bySemanticsLabel('Show slide 1 of 1'), findsNothing);
    });

    testWidgets('auto-advances after 3s, pauses while held, resumes on release', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(body: HomeBannerCarousel(slides: twoSlides())),
        ),
      );

      expect(find.text('Slide 1'), findsOneWidget);

      // Hold down across the 3s tick -> stays on Slide 1
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Slide 1')),
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Slide 1'), findsOneWidget);

      // Release starts a fresh three-second interval.
      await gesture.up();
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 999));
      expect(find.text('Slide 1'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.text('Slide 2'), findsOneWidget);
    });

    testWidgets('stops auto-advancing permanently after dot tap or manual swipe', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(body: HomeBannerCarousel(slides: twoSlides())),
        ),
      );

      final semantics = tester.ensureSemantics();
      try {
        await tester.pump();
        await tester.tap(find.bySemanticsLabel('Show slide 2 of 2'));
      } finally {
        semantics.dispose();
      }
      await tester.pumpAndSettle();
      expect(find.text('Slide 2'), findsOneWidget);

      // Wait well past 5s -> must stay on Slide 2
      await tester.pump(const Duration(seconds: 12));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Slide 2'), findsOneWidget);

      // Rebuild fresh and verify manual swipe stops auto-slide permanently
      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey<String>('swipe_test'),
          theme: AppTheme.light,
          home: Scaffold(body: HomeBannerCarousel(slides: twoSlides())),
        ),
      );
      await tester.drag(find.byType(PageView), const Offset(-500, 0));
      await tester.pumpAndSettle();
      expect(find.text('Slide 2'), findsOneWidget);

      await tester.pump(const Duration(seconds: 12));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Slide 2'), findsOneWidget);
    });

    testWidgets('does not auto-advance when disableAnimations is true', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(body: HomeBannerCarousel(slides: twoSlides())),
          ),
        ),
      );

      await tester.pump(const Duration(seconds: 12));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Slide 1'), findsOneWidget);
    });

    testWidgets('urgent vs calm payment banner uses dangerTint vs card colors', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: HomePaymentBannerContent(
              payments: _urgentPayment(),
              now: DateTime(2027, 2, 1),
              onTap: () {},
            ),
          ),
        ),
      );
      final urgentMaterial = tester.widget<Material>(
        find
            .ancestor(
              of: find.text('Payment due'),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(urgentMaterial.color, AppTheme.light.extension<AppSemanticColors>()!.dangerTint);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: HomePaymentBannerContent(
              payments: _calmPayment(),
              now: DateTime(2026, 12, 27),
              onTap: () {},
            ),
          ),
        ),
      );
      final calmMaterial = tester.widget<Material>(
        find
            .ancestor(
              of: find.text('Next payment'),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(calmMaterial.color, AppTheme.light.extension<AppSemanticColors>()!.card);
    });
  });
}
