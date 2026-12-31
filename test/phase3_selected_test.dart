import 'package:aust_iums/app/app.dart';
import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/background/background_tasks.dart';
import 'package:aust_iums/core/network/notice_links.dart';
import 'package:aust_iums/core/notifications/exam_notification_service.dart';
import 'package:aust_iums/core/push/push_service.dart';
import 'package:aust_iums/core/push/topic_names.dart';
import 'package:aust_iums/core/remote_config/data_manifest_service.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/core/storage/cgpa_pin_store.dart';
import 'package:aust_iums/features/exams/domain/exam_models.dart';
import 'package:aust_iums/features/home/presentation/home_screen.dart';
import 'package:aust_iums/features/notifications/presentation/notifications_screen.dart';
import 'package:aust_iums/features/holidays/domain/holiday_models.dart';
import 'package:aust_iums/features/notifications/domain/student_messages.dart';
import 'package:aust_iums/features/quizzes/domain/shared_quiz.dart';
import 'package:aust_iums/features/shared/data/demo_iums_repository.dart';
import 'package:aust_iums/features/shared/domain/models/payment_models.dart';
import 'package:aust_iums/features/shared/domain/models/result_models.dart';
import 'package:aust_iums/features/shared/domain/models/routine_models.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:aust_iums/features/results/presentation/cgpa_calculator_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Plugin implements FlutterLocalNotificationsPlugin {
  final pending = <int, PendingNotificationRequest>{};
  int scheduled = 0;
  bool failNext = false;
  DidReceiveNotificationResponseCallback? onTap;
  String? launchPayload;
  NotificationResponse tap(String? payload) => NotificationResponse(
    notificationResponseType: NotificationResponseType.selectedNotification,
    payload: payload,
  );
  @override
  dynamic noSuchMethod(Invocation call) {
    final args = call.positionalArguments;
    switch (call.memberName) {
      case #getNotificationAppLaunchDetails:
        return Future<NotificationAppLaunchDetails?>.value(
          NotificationAppLaunchDetails(
            launchPayload != null,
            notificationResponse: launchPayload == null
                ? null
                : tap(launchPayload!),
          ),
        );
      case #initialize:
        onTap = call.namedArguments[#onDidReceiveNotificationResponse];
        return Future<bool?>.value(true);
      case #resolvePlatformSpecificImplementation:
        return null;
      case #pendingNotificationRequests:
        return Future.value(pending.values.toList());
      case #cancel:
        pending.remove(args[0]);
        return Future<void>.value();
      case #zonedSchedule:
        if (failNext) {
          failNext = false;
          throw StateError('OS error');
        }
        scheduled++;
        final id = args[0] as int;
        pending[id] = PendingNotificationRequest(
          id,
          args[1],
          args[2],
          call.namedArguments[#payload],
        );
        return Future<void>.value();
    }
    return super.noSuchMethod(call);
  }
}

class _Service extends ExamNotificationService {
  _Service(FlutterLocalNotificationsPlugin plugin) : super(plugin: plugin);
  bool enabled = true;
  final payloads = <String?>[];
  @override
  Future<bool?> areNotificationsEnabled() async => enabled;
  @override
  Future<bool> showImmediate({
    required int id,
    required String channelId,
    required String title,
    required String body,
    String? payload,
  }) async {
    payloads.add(payload);
    return true;
  }
}

PaymentSummary bill(String date, {String status = 'unpaid'}) {
  final record = PaymentRecord.fromJson({
    'payBefore': date,
    'status': status,
    'amount': 100,
  });
  return PaymentSummary(
    totalDueBdt: 100,
    totalPaidThisYearBdt: 0,
    nextDeadlineLabel: date,
    records: [record, record],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppPreferences prefs;
  late _Plugin plugin;
  late _Service service;
  const section = 'spring2026_cse_3-2_a';
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = AppPreferences(await SharedPreferences.getInstance());
    await prefs.setIsSignedIn(true);
    await prefs.setDesiredSectionTopic('sec_$section');
    plugin = _Plugin();
    service = _Service(plugin);
  });

  test('student alarms reconcile, respect mute and leave other channels alone', () async {
    StudentSchedule schedule(String body) => StudentSchedule(
      StudentMessages({'Friday': [(title: 'Revision', body: body)]}),
      HolidayCalendar.empty,
      AcademicCalendar.empty,
    );
    plugin.pending[42] = const PendingNotificationRequest(42, 'Fee', '', 'payment:due');
    service.enabled = false;
    await service.syncStudentMessages(schedule('First'));
    expect(plugin.scheduled, 0);
    service.enabled = true;
    await service.syncStudentMessages(schedule('First'));
    final count = plugin.scheduled;
    expect(count, greaterThan(0));
    await service.syncStudentMessages(schedule('First'));
    expect(plugin.scheduled, count);
    await service.syncStudentMessages(schedule('Edited'));
    expect(plugin.pending, hasLength(count + 1));
    final alarm = plugin.pending.values.last;
    expect(alarm.body, 'Edited');
    expect(PushDeepLink.resolveFromLocalPayload(alarm.payload), '/home?direct=1');
    await service.syncStudentMessages(null);
    expect(plugin.pending.keys, [42]);
    await prefs.saveNotificationPreferences(
      prefs.notificationPreferences.copyWith(studentMessagesEnabled: false),
    );
    expect(prefs.notificationPreferences.studentMessagesEnabled, isFalse);
    expect(prefs.notificationPreferences.studentAnnouncementsEnabled, isTrue);
    expect(prefs.notificationPreferences.paymentsEnabled, isTrue);
    await prefs.saveNotificationPreferences(
      prefs.notificationPreferences.copyWith(studentAnnouncementsEnabled: false),
    );
    expect(prefs.notificationPreferences.studentAnnouncementsEnabled, isFalse);
  });

  test('Dhaka calendar reminders group dues and skip paid, malformed and past dates', () {
    final now = DateTime.utc(2026, 12, 20);
    final plan = PaymentReminderPlanner.plan(
      bill('2027-01-03T00:00:00+06:00'),
      now,
    );
    expect(plan.map((p) => p.scheduledAt), [
      DateTime.utc(2026, 12, 27, 3),
      DateTime.utc(2026, 12, 31, 3),
      DateTime.utc(2027, 1, 2, 3),
    ]);
    expect(
      PushDeepLink.resolveFromLocalPayload(plan.first.payload),
      '/payments',
    );
    expect(
      PaymentReminderPlanner.plan(bill('03 Jan 2027'), plan.first.scheduledAt),
      hasLength(2),
    );
    for (final summary in [
      bill('31/02/2027'),
      bill(''),
      bill('03 Jan 2027', status: 'paid'),
      bill('2025-01-01'),
    ]) {
      expect(PaymentReminderPlanner.plan(summary, now), isEmpty);
    }
    expect(PaymentRecord.fromJson({'appliedOn': '2027-01-03'}).dueDate, isNull);
  });

  test('OS failure retries, no duplicate alarms, stale cache preserves, paid and mute cancel', () async {
    final future = DateTime.now()
        .toUtc()
        .add(const Duration(days: 15))
        .toIso8601String();
    Future<void> sync(PaymentSummary? value, {bool enabled = true}) =>
        service.syncPayments(
          enabled: enabled,
          readFresh: () async => value,
          stillCurrent: () => true,
        );
    plugin.failNext = true;
    await sync(bill(future));
    expect(plugin.pending, hasLength(2));
    await sync(bill(future));
    await sync(bill(future));
    await sync(null);
    expect(plugin.scheduled, 3);
    expect(plugin.pending, hasLength(3));
    await sync(bill(future, status: 'paid'));
    expect(plugin.pending, isEmpty);
    await sync(bill(future));
    await sync(null, enabled: false);
    expect(plugin.pending, isEmpty);
    service.enabled = false;
    await sync(bill(future));
    expect(plugin.pending, isEmpty);
  });

  test('withdrawal cancels only matching section alarms, silently and idempotently', () async {
    const event = {
      'type': 'quiz_withdrawn',
      'sectionKey': section,
      'quizId': 'q1',
    };
    for (final id in [1, 2]) {
      plugin.pending[id] = PendingNotificationRequest(
        id,
        '',
        '',
        'quiz:shared_${section}_q1',
      );
    }
    plugin.pending[3] = const PendingNotificationRequest(
      3,
      '',
      '',
      'quiz:private',
    );
    expect(
      await PushService.processWithdrawal(service, prefs, {
        ...event,
        'sectionKey': 'spring2026_cse_3-2_b',
      }),
      false,
    );
    expect(
      await PushService.processWithdrawal(service, prefs, {
        ...event,
        'quizId': '../q1',
      }),
      false,
    );
    expect(plugin.pending, hasLength(3));
    await PushService.processWithdrawal(service, prefs, event);
    await PushService.processWithdrawal(service, prefs, event);
    expect(plugin.pending.keys, [3]);
    expect(prefs.withdrawnQuizIds(section), {'q1'});
    await prefs.confirmActiveQuizzes(section, ['q1']);
    expect(prefs.withdrawnQuizIds(section), isEmpty);
    expect(service.payloads, isEmpty);
    expect(PushDeepLink.resolveFromData(event), isNull);
  });

  test('app update validates version, deduplicates and hands off to existing release page', () async {
    ForegroundPushDecision decide(String version) =>
        PushService.evaluateForegroundMessage(
          data: {'type': 'app_update', 'version': version},
          prefs: prefs.notificationPreferences,
        );
    expect(decide('https://invalid.example').shouldDisplay, false);
    expect(decide('v3.2.1').shouldDisplay, true);
    expect(decide('v3.2.1').deepLinkRoute, '/whats-new');
    expect(await prefs.claimAlert('update', 'v3.2.1', DateTime.now()), true);
    expect(await prefs.claimAlert('update', 'v3.2.1', DateTime.now()), false);
    await prefs.saveNotificationPreferences(
      prefs.notificationPreferences.copyWith(appUpdatesEnabled: false),
    );
    expect(decide('3.2.2').shouldDisplay, false);
  });

  test(
    'sync nudge needs a changed dataset, signed-in permission, and cooldown',
    () async {
      const changed = DataRefreshResult(
        fetched: true,
        updatedKeys: {'routine'},
        manifest: DataManifest(
          schemaVersion: 1,
          currentTermId: 'term',
          minAppVersion: '1.0.0',
          syncWindows: [],
          updatedAt: '',
          files: {
            'routine': DataFileEntry(
              path: 'routine.json',
              version: 3,
              sha256: 'abc',
            ),
          },
        ),
      );
      await PushService.notifyChanges(
        service,
        prefs,
        const DataRefreshResult(fetched: true, updatedKeys: {}),
      );
      await prefs.setIsSignedIn(false);
      await PushService.notifyChanges(service, prefs, changed);
      await prefs.setIsSignedIn(true);
      await PushService.notifyChanges(service, prefs, changed);
      await PushService.notifyChanges(service, prefs, changed);
      expect(service.payloads, ['route:/routine']);
      expect(
        PushDeepLink.resolveFromLocalPayload(service.payloads.single),
        '/routine',
      );
      expect(await prefs.claimAlert('sync', 'other', DateTime.now()), false);
      expect(
        await prefs.claimAlert(
          'sync',
          'other',
          DateTime.now().add(const Duration(days: 2)),
        ),
        true,
      );
    },
  );

  test(
    'quiz edit updates merged pin and preserves ownership and report count',
    () {
      final time = DateTime.now().add(const Duration(days: 6));
      final doc = SharedQuizDoc(
        id: 'q',
        sectionKey: section,
        subjectName: 'Math',
        topic: 'Updated',
        room: '101',
        dateTime: time,
        createdByUid: 'alice',
        status: 'active',
        reportCount: 2,
      );
      final saved = doc
          .toScheduledQuiz(currentUid: 'alice', isPinned: true)
          .copyWith(topic: 'Old', room: '102');
      final merged = QuizListMerger.merge(
        privateQuizzes: [],
        remoteQuizzes: SharedQuizDoc.decodeList(
          SharedQuizDoc.encodeList([doc]),
        ),
        pinnedSnapshots: [saved],
        hiddenRemoteIds: {},
        currentUid: 'alice',
      );
      final updated = ScheduledQuiz.decodeList(ScheduledQuiz.encodeList(merged))
          .single;
      expect(
        [
          updated.room,
          updated.topic,
          updated.reportCount,
          updated.isMine,
          updated.isPinned,
        ],
        ['101', 'Updated', 2, true, true],
      );
      expect(updated.dateTime, time);
    },
  );

  test(
    'routine filters preserve shared slots, track labs and legacy records',
    () {
      RoutineClass slot(String tag) => RoutineClass.fromJson({
        'courseCode': 'code',
        'startMinutes': 500,
        'endMinutes': 560,
        'groupTag': tag,
      });
      final slots = [
        'A1',
        'A2',
        'A1/A2',
        'Marketing',
        'Finance',
        '',
        'DWMGr-1',
        'DWM A',
      ].map(slot).toList();
      const filters = RoutineSelection(lab: 'A2', tracks: {'Finance', 'DWM'});
      final selected = filters.apply([...slots, slots.first, slots.last]);
      expect(selected.map((s) => s.groupTag), [
        'A2',
        'A1/A2',
        'Finance',
        '',
        'DWMGr-1',
        'DWM A',
      ]);
      expect(RoutineClass.fromJson(selected.first.toJson()).groupTag, 'A2');
      expect(filters.apply([slot('')]), hasLength(1));
      expect(
        const RoutineSelection().apply(slots, automaticLab: 'A1'),
        hasLength(7),
      );
    },
  );

  test('overlap clusters reuse lanes at exact boundaries, ignoring invalid durations', () {
    final layout = splitRoutineOverlaps([
      (id: 'a', start: 0, end: 50),
      (id: 'b', start: 20, end: 90),
      (id: 'c', start: 25, end: 50),
      (id: 'd', start: 50, end: 90),
      (id: 'e', start: 90, end: 100),
      (id: 'bad', start: 90, end: 90),
    ]);
    expect(layout['a']!.count, 3);
    expect(layout['d']!.column, layout['a']!.column);
    expect(layout['e']!.count, 1);
    expect(layout.containsKey('bad'), false);
  });

  test('notice URL normalization and device success/failure', () async {
    final pdf = NoticeLinks.parse('/notice/files/List.PDF?x=1#page=2')!;
    expect(NoticeLinks.isPdf(pdf), true);
    expect(NoticeLinks.parse('http://www.aust.edu/notice')!.scheme, 'https');
    for (final bad in [
      'file:///tmp/a',
      'javascript:x',
      'https://user@example.com',
      'http://example.org',
      'https://',
      '',
    ]) {
      expect(NoticeLinks.parse(bad), isNull, reason: bad);
    }
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      NoticeLinks.channel,
      (call) async => call.arguments == pdf.toString(),
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(NoticeLinks.channel, null),
    );
    expect(await NoticeLinks.open(pdf), true);
    expect(
      await NoticeLinks.open(NoticeLinks.parse('https://other.example/page')!),
      false,
    );
  });

  test('projection and weighted goal handle fractional credits, caps and impossible targets', () {
    expect(
      CgpaCalculator.projectCgpa(
        currentCgpa: 3,
        completedCredits: 6,
        plannedCourses: [
          const PlannedCourse(title: 'Lab', credits: 1.5, targetGradePoint: 4),
        ],
      ),
      closeTo(3.2, 1e-9),
    );
    final goal = CgpaCalculator.solveGoal(
      currentCgpa: 3,
      completedCredits: 60,
      target: 3.25,
      remaining: 30,
    );
    expect(goal.average, 3.75);
    expect(goal.uniformGrade, 'A');
    expect(
      CgpaCalculator.solveGoal(
        currentCgpa: 3,
        completedCredits: 60,
        target: 3.25,
        remaining: 30,
        ceiling: 3.5,
      ).average,
      isNull,
    );
    expect(
      CgpaCalculator.solveGoal(
        currentCgpa: 3,
        completedCredits: 60,
        target: 3,
        remaining: 0,
      ).average,
      0,
    );
    expect(
      CgpaCalculator.solveGoal(
        currentCgpa: 3,
        completedCredits: 60,
        target: 4,
        remaining: 0,
      ).average,
      isNull,
    );
    expect(
      () => CgpaCalculator.solveGoal(
        currentCgpa: 3,
        completedCredits: 60,
        target: double.nan,
        remaining: 10,
      ),
      throwsFormatException,
    );
  });

  test('notice push and polling share delivery without marking it read', () async {
    await prefs.setLastStudentId('20230104088');
    final push = PushService(notificationService: service, prefs: prefs);
    const notice = RemoteMessage(data: {
      'type': 'notice', 'noticeId': '1001', 'title': 'Notice', 'body': 'New timetable',
    });
    service.enabled = false;
    await push.receive(notice, background: true);
    expect(service.payloads, isEmpty);
    service.enabled = true;
    await push.receive(notice, background: true);
    await push.receive(notice);
    await BackgroundTasks.postNotice(
      prefs, service, prefs.noticeAccount, ['1001'], title: 'Notice', body: 'New timetable',
    );
    expect(service.payloads, ['route:/notices']);
    expect(prefs.seenNoticeIdsFor(prefs.noticeAccount), isEmpty);
    await prefs.setLastStudentId('20230104089');
    await push.receive(notice, background: true);
    expect(service.payloads, hasLength(2));
    await prefs.saveNotificationPreferences(
      prefs.notificationPreferences.copyWith(noticesEnabled: false),
    );
    await BackgroundTasks.postNotice(
      prefs, service, prefs.noticeAccount, ['1002'], title: 'Notice', body: 'Muted',
    );
    expect(service.payloads, hasLength(2));
    await push.dispose();
  });

  test('foreground and background share delivery, cold and warm taps honor sign-out', () async {
    final routes = <String>[];
    final push = PushService(
      notificationService: service,
      prefs: prefs,
      onNavigateRoute: routes.add,
    );
    plugin.launchPayload = 'payment:due';
    await push.initialize(initialSectionKey: section);
    const message = RemoteMessage(
      data: {'type': 'app_update', 'version': 'v3.4.5'},
    );
    await push.receive(message, background: true);
    await push.receive(message);
    expect(service.payloads, ['route:/whats-new']);
    plugin.onTap!(plugin.tap(service.payloads.single!));
    expect(routes, ['/payments', '/whats-new']);
    await prefs.setIsSignedIn(false);
    plugin.onTap!(plugin.tap('route:/routine'));
    await push.receive(
      const RemoteMessage(data: {'type': 'app_update', 'version': '3.4.6'}),
    );
    expect(routes, hasLength(2));
    expect(service.payloads, hasLength(1));
    await push.dispose();
  });

  testWidgets('phone notification taps open the Notifications hub on cold and warm starts', (tester) async {
    const studentId = '20230104088';
    await prefs.setLastStudentId(studentId);
    final pinStore = CgpaPinStore(useMemoryFallbackForTest: true);
    await pinStore.savePin(studentId, '1234');
    plugin.launchPayload = 'quiz:q123';

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPreferencesProvider.overrideWithValue(prefs),
          initialAccessTokenProvider.overrideWithValue('test-token'),
          cgpaPinStoreProvider.overrideWithValue(pinStore),
          iumsRepositoryProvider.overrideWithValue(const DemoIumsRepository()),
          examNotificationServiceProvider.overrideWithValue(service),
        ],
        child: const IumsApp(),
      ),
    );
    // Advance the splash after its logo assets have been laid out.
    for (var frame = 0;
        frame < 60 && find.byType(NotificationsScreen).evaluate().isEmpty;
        frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(find.byType(NotificationsScreen), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);

    plugin.onTap!(plugin.tap(null));
    await tester.pumpAndSettle();
    expect(find.byType(NotificationsScreen), findsOneWidget);

    plugin.onTap!(plugin.tap('payment:due'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(NotificationsScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('student alerts open Home on cold and warm starts', (tester) async {
    const studentId = '20230104088';
    await prefs.setLastStudentId(studentId);
    final pinStore = CgpaPinStore(useMemoryFallbackForTest: true);
    await pinStore.savePin(studentId, '1234');
    plugin.launchPayload = 'student:1798725600000';

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPreferencesProvider.overrideWithValue(prefs),
          initialAccessTokenProvider.overrideWithValue('test-token'),
          cgpaPinStoreProvider.overrideWithValue(pinStore),
          iumsRepositoryProvider.overrideWithValue(const DemoIumsRepository()),
          examNotificationServiceProvider.overrideWithValue(service),
        ],
        child: const IumsApp(),
      ),
    );
    for (var frame = 0; frame < 60; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(NotificationsScreen), findsNothing);

    plugin.onTap!(plugin.tap(null));
    await tester.pumpAndSettle();
    expect(find.byType(NotificationsScreen), findsOneWidget);

    plugin.onTap!(plugin.tap('student:1798776000000'));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(NotificationsScreen), findsNothing);
  });

  test('background sync invalidates cached routine once and ignores unchanged refresh', () async {
    var syncs = 0;
    final push = PushService(
      notificationService: service,
      prefs: prefs,
      onDataUpdated: () async {
        if (syncs++ > 0) {
          return const DataRefreshResult(fetched: true, updatedKeys: {});
        }
        return const DataRefreshResult(
          fetched: true,
          updatedKeys: {'routine'},
          manifest: DataManifest(
            schemaVersion: 1,
            currentTermId: 'term',
            minAppVersion: '1.0.0',
            syncWindows: [],
            updatedAt: '',
            files: {
              'routine': DataFileEntry(
                path: 'routine.json',
                version: 3,
                sha256: 'abc',
              ),
            },
          ),
        );
      },
    );
    await push.receive(
      const RemoteMessage(data: {'type': 'sync_nudge'}),
      background: true,
    );
    await push.receive(const RemoteMessage(data: {'type': 'data_updated'}));
    expect(service.payloads, ['route:/routine']);
    expect(await prefs.consumeBackgroundChanges(), {'routine'});
    expect(await prefs.consumeBackgroundChanges(), isEmpty);
  });

  testWidgets(
    'unpublished grades stay out of the baseline and routine seeds unique future courses',
    (tester) async {
      const results = AcademicResults(
        cgpa: 3,
        completedCredits: 60,
        totalCredits: 90,
        standing: '',
        semesters: [
          SemesterResult(
            semesterName: 'Spring',
            shortLabel: '2.1',
            gpa: 3,
            cumulativeCgpa: 3,
            credits: 3,
            courses: [
              CourseGrade(
                courseCode: '101',
                courseTitle: 'Published',
                credits: 3,
                gradeLetter: 'B',
                gradePoint: 3,
              ),
              CourseGrade(
                courseCode: '102',
                courseTitle: 'Pending',
                credits: 3,
                gradeLetter: 'N/A',
                gradePoint: 0,
              ),
            ],
          ),
        ],
      );
      final slot = RoutineClass.fromJson({
        'courseCode': 'CSE 2101',
        'courseTitle': 'Planned',
      });
      await tester.pumpWidget(
        MaterialApp(
          home: CgpaCalculatorScreen(results: results, routine: [slot, slot]),
        ),
      );
      expect(find.text('Pending'), findsNothing);
      expect(find.text('1 course'), findsOneWidget);
      await tester.tap(find.textContaining('Edit past semester'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Project current semester'));
      await tester.pumpAndSettle();
      expect(find.text('1 course'), findsOneWidget);
      expect(find.text('Planned'), findsOneWidget);
      await tester.tap(find.text('Target CGPA'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, '3.25');
      await tester.pump();
      expect(find.textContaining('3.750'), findsOneWidget);
      expect(results.semesters.first.courses.last.gradeLetter, 'N/A');
      expect(results.cgpa, 3);
    },
  );
}
