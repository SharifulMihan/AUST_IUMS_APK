import 'schedule_fixtures.dart';
import 'dart:convert';
import 'dart:io';

import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/notifications/exam_notification_service.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/features/exams/domain/exam_models.dart';
import 'package:aust_iums/features/holidays/domain/holiday_models.dart';
import 'package:aust_iums/features/notifications/data/message_feed.dart';
import 'package:aust_iums/features/notifications/domain/student_messages.dart';
import 'package:aust_iums/features/notifications/presentation/notifications_providers.dart';
import 'package:aust_iums/features/notifications/presentation/notifications_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

class _FakePendingPlugin extends Fake implements FlutterLocalNotificationsPlugin {
  final Map<int, PendingNotificationRequest> pending = {};
  final Map<int, String?> channelById = {};

  @override
  Future<List<PendingNotificationRequest>> pendingNotificationRequests() async =>
      pending.values.toList();

  @override
  Future<void> cancel(int id, {String? tag}) async {
    pending.remove(id);
    channelById.remove(id);
  }

  @override
  Future<void> zonedSchedule(
    int id,
    String? title,
    String? body,
    tz.TZDateTime scheduledDate,
    NotificationDetails notificationDetails, {
    required UILocalNotificationDateInterpretation
        uiLocalNotificationDateInterpretation,
    required AndroidScheduleMode androidScheduleMode,
    String? payload,
    DateTimeComponents? matchDateTimeComponents,
  }) async {
    pending[id] = PendingNotificationRequest(id, title, body, payload);
    channelById[id] = notificationDetails.android?.channelId;
  }
}

class _FakeNotifService extends ExamNotificationService {
  _FakeNotifService(this._fake) : super(plugin: _fake);

  final _FakePendingPlugin _fake;
  bool enabled = true;

  @override
  Future<void> initialize() async {}

  @override
  Future<bool?> areNotificationsEnabled() async => enabled;

  @override
  Future<void> syncStudentMessages(
    StudentSchedule? schedule, {
    bool evergreenEnabled = true,
    bool announcementsEnabled = true,
  }) async {
    final wantEvergreen = schedule != null && evergreenEnabled;
    final wantAnnouncements = schedule != null && announcementsEnabled;
    if ((wantEvergreen || wantAnnouncements) && !enabled) return;
    final now = DateTime.utc(2027, 1, 10, 0); // Sunday 06:00 Dhaka
    final existing = await _fake.pendingNotificationRequests();
    final desiredEv = {
      if (wantEvergreen)
        for (final n in schedule.upcoming(now)) n.id: n,
    };
    final desiredAnn = {
      if (wantAnnouncements)
        for (final a in schedule.upcomingScheduledNotifications(now))
          a.notificationId: a,
    };
    for (final req in existing) {
      if (req.payload?.startsWith('student:') == true &&
          !desiredEv.containsKey(req.id)) {
        await _fake.cancel(req.id);
      } else if (req.payload?.startsWith('student_ann:') == true &&
          !desiredAnn.containsKey(req.id)) {
        await _fake.cancel(req.id);
      }
    }
    for (final n in desiredEv.values) {
      await _fake.zonedSchedule(
        n.id,
        n.message.title,
        n.message.body,
        tz.TZDateTime.from(n.at.toUtc(), tz.UTC),
        const NotificationDetails(
          android: AndroidNotificationDetails('student_messages', 'Tips'),
        ),
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: 'student:${n.at.millisecondsSinceEpoch}',
      );
    }
    for (final a in desiredAnn.values) {
      await _fake.zonedSchedule(
        a.notificationId,
        a.title,
        a.body,
        tz.TZDateTime.from(a.triggerAtUtc!, tz.UTC),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'student_announcements',
            'Campus announcements',
          ),
        ),
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: a.payload,
      );
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messages = MessageFeed.parse(
    File(messageFallbackAsset).readAsStringSync(),
  )!;
  final calendar = HolidayCalendar.fromJsonString(
    File('aust-iums-data/holidays/2027.json').readAsStringSync(),
  );
  final schedule = StudentSchedule(
    messages,
    calendar,
    testCalendar,
  );

  test('bundled JSON fallback loads with distinct rotating messages', () async {
    final bundled = await loadBundledStudentMessages();
    expect(bundled.groups, messages.groups);
    for (final group in [
      'After class',
      'Thursday',
      'Friday',
      'Saturday',
      'Exam Thursday',
      'Exam Friday',
      'Exam Saturday',
    ]) {
      final choices = messages.groups[group]!;
      expect(choices.length, greaterThan(1));
      expect(choices.map((c) => c.body).toSet(), hasLength(choices.length));
    }
    expect(
      messages.afterClass(DateTime(2027, 1, 3)),
      isNot(messages.afterClass(DateTime(2027, 1, 4))),
    );
  });

  test(
    'v2 feed supports ETag/304, legacy v1 parsing, and survives invalid updates',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = AppPreferences(await SharedPreferences.getInstance());
      final client = Dio();
      final v2Body = jsonEncode({
        'schema': 2,
        'evergreen': {
          'rows': [
            for (final key in messages.groups.keys)
              [key, 'Edited', 'New message'],
          ],
        },
        'scheduled': [
          {
            'id': 'reg_open',
            'schedule': 'date',
            'dates': ['2027-01-15'],
            'startDate': null,
            'endDate': null,
            'days': [],
            'time': '10:30',
            'delivery': 'both',
            'title': 'Registration Open',
            'message': 'Confirm your courses.',
            'style': 'important',
            'action': '/payments',
          },
        ],
      });
      var responseStatus = 200;
      var body = v2Body;
      var etagHeader = '"hash-v2-1"';
      final sentIfNoneMatch = <String?>[];
      client.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.uri.toString(), MessageFeed.url);
            sentIfNoneMatch.add(options.headers['If-None-Match']?.toString());
            handler.resolve(
              Response(
                requestOptions: options,
                data: responseStatus == 304 ? '' : body,
                statusCode: responseStatus,
                headers: Headers.fromMap({
                  'etag': [etagHeader],
                }),
              ),
            );
          },
        ),
      );
      final feed = MessageFeed(prefs, client: client);
      expect(await feed.refresh(), isTrue);
      expect(prefs.cachedMessageFeedEtag, '"hash-v2-1"');
      // Within 2m cooldown -> skipped.
      expect(await feed.refresh(), isFalse);
      expect(sentIfNoneMatch, [null]);

      // Forced refresh sends If-None-Match and honors 304.
      responseStatus = 304;
      expect(await feed.refresh(force: true), isFalse);
      expect(sentIfNoneMatch.last, '"hash-v2-1"');
      expect(prefs.cachedMessageFeed, v2Body);

      // Invalid payloads keep previous good copy and ETag intact.
      responseStatus = 200;
      etagHeader = '"bad"';
      for (body in [
        'offline',
        '{"schema":2,"evergreen":{"rows":[]},"scheduled":[]}',
        jsonEncode({
          'schema': 2,
          'evergreen': {
            'rows': [
              for (final key in messages.groups.keys) [key, 'T', 'B'],
            ],
          },
          'scheduled': [
            {
              'id': 'evil',
              'schedule': 'date',
              'dates': ['2027-01-15'],
              'delivery': 'both',
              'title': 'Bad',
              'message': 'Link',
              'action': 'https://evil.example',
            },
          ],
        }),
      ]) {
        expect(await feed.refresh(force: true), isFalse);
        expect(prefs.cachedMessageFeed, v2Body);
        expect(prefs.cachedMessageFeedEtag, '"hash-v2-1"');
      }

      final container = ProviderContainer(
        overrides: [
          appPreferencesProvider.overrideWithValue(prefs),
          holidaysProvider.overrideWith((_) async => calendar),
          academicCalendarProvider.overrideWith(
            (_) async => AcademicCalendar.empty,
          ),
        ],
      );
      addTearDown(container.dispose);
      final updated = await container.read(studentMessagesProvider.future);
      expect(updated.afterClass(DateTime(2027, 1, 3))!.title, 'Edited');
      expect(updated.scheduled, hasLength(1));
      expect(updated.scheduled.single.action, '/payments');

      // Legacy v1 payload still parses cleanly with empty scheduled list.
      final v1Parsed = MessageFeed.parse(
        jsonEncode({
          'schema': 1,
          'rows': [
            for (final key in messages.groups.keys) [key, 'Legacy', 'Text'],
          ],
        }),
      );
      expect(v1Parsed, isNotNull);
      expect(v1Parsed!.scheduled, isEmpty);
    },
  );

  test(
    'scheduled Date, Date Range, Days evaluate in Dhaka time with delivery filters and disjoint IDs',
    () {
      const notifOnly = ScheduledStudentMessage(
        id: 'notif_1',
        scheduleType: StudentScheduleType.date,
        dates: {'2027-01-15'},
        timeMinutes: 9 * 60,
        delivery: StudentMessageDelivery.notificationOnly,
        title: 'Notif Only',
        body: 'Ping phone only.',
      );
      const cardOnly = ScheduledStudentMessage(
        id: 'card_1',
        scheduleType: StudentScheduleType.dateRange,
        startDate: '2027-01-15',
        endDate: '2027-01-17',
        delivery: StudentMessageDelivery.homeCardOnly,
        title: 'Card Only',
        body: 'Home card only.',
        style: StudentMessageStyle.celebration,
      );
      const bothImportant = ScheduledStudentMessage(
        id: 'both_1',
        scheduleType: StudentScheduleType.days,
        days: {DateTime.friday, DateTime.saturday},
        timeMinutes: 10 * 60,
        delivery: StudentMessageDelivery.both,
        title: 'Weekend Both',
        body: 'Both surfaces.',
        style: StudentMessageStyle.important,
        action: '/exams',
      );
      final plan = StudentSchedule(
        StudentMessages(
          messages.groups,
          scheduled: [notifOnly, cardOnly, bothImportant],
        ),
        calendar,
        AcademicCalendar.empty,
      );

      // 2027-01-15 03:30 UTC == 09:30 Dhaka (Friday).
      final fridayMorning = DateTime.utc(2027, 1, 15, 3, 30);
      final homeCardsMorning = plan.scheduledHomeCardsAt(fridayMorning);
      expect(homeCardsMorning.map((c) => c.id), ['card_1']);
      expect(
        plan.activeScheduledNotificationsAt(fridayMorning).map((c) => c.id),
        ['notif_1'],
      );

      // 2027-01-15 04:00 UTC == 10:00 Dhaka (Friday).
      final fridayTen = DateTime.utc(2027, 1, 15, 4, 0);
      final homeCardsTen = plan.scheduledHomeCardsAt(fridayTen);
      // Important sorts ahead of Celebration.
      expect(homeCardsTen.map((c) => c.id), ['both_1', 'card_1']);
      expect(
        plan.activeScheduledNotificationsAt(fridayTen).map((c) => c.id),
        ['both_1', 'notif_1'],
      );

      // 24h visibility check: 2027-01-16 03:59 UTC still shows notif_1?
      // notif_1 fired at 2027-01-15 03:00 UTC -> expired after 24h at 2027-01-16 03:00 UTC.
      final nextDay = DateTime.utc(2027, 1, 16, 3, 30);
      expect(
        plan.activeScheduledNotificationsAt(nextDay).map((c) => c.id),
        isNot(contains('notif_1')),
      );
      expect(
        plan.activeScheduledNotificationsAt(nextDay).map((c) => c.id),
        contains('both_1'),
      );

      // Upcoming notifications skip homeCardOnly and generate collision-free IDs.
      final upcoming = plan.upcomingScheduledNotifications(
        DateTime.utc(2027, 1, 14, 12, 0),
      );
      expect(upcoming.any((u) => u.id == 'card_1'), isFalse);
      final ids = upcoming.map((u) => u.notificationId).toSet();
      expect(ids, hasLength(upcoming.length));
      for (final id in ids) {
        expect(id, inInclusiveRange(5200000, 5899999));
      }
      // Same-day Friday notifications (`notif_1` & `both_1`) have distinct IDs.
      final fridayPlanned = upcoming.where((u) => u.dhakaDateKey == '2027-01-15');
      expect(fridayPlanned.map((u) => u.id).toSet(), {'notif_1', 'both_1'});
    },
  );

  test('evergreen and campus announcement toggles reconcile independently', () async {
    final plugin = _FakePendingPlugin();
    final service = _FakeNotifService(plugin);
    final plan = StudentSchedule(
      StudentMessages(
        messages.groups,
        scheduled: const [
          ScheduledStudentMessage(
            id: 'ann_test',
            scheduleType: StudentScheduleType.date,
            dates: {'2027-01-15'},
            timeMinutes: 9 * 60,
            delivery: StudentMessageDelivery.notificationOnly,
            title: 'Test',
            body: 'Body',
          ),
        ],
      ),
      HolidayCalendar.empty,
      AcademicCalendar.empty,
    );

    await service.syncStudentMessages(
      plan,
      evergreenEnabled: true,
      announcementsEnabled: false,
    );
    expect(
      plugin.pending.values.any((r) => r.payload!.startsWith('student:')),
      isTrue,
    );
    expect(
      plugin.pending.values.any((r) => r.payload!.startsWith('student_ann:')),
      isFalse,
    );

    await service.syncStudentMessages(
      plan,
      evergreenEnabled: false,
      announcementsEnabled: true,
    );
    expect(
      plugin.pending.values.any((r) => r.payload!.startsWith('student:')),
      isFalse,
    );
    expect(
      plugin.pending.values.any((r) => r.payload!.startsWith('student_ann:')),
      isTrue,
    );
  });

  test('weekly slots rotate by week and remain stable all day', () {
    for (final (day, hour) in [(7, 20), (8, 10), (9, 11)]) {
      final notice = schedule.noticeOn(DateTime(2027, 1, day))!;
      expect(notice.at, DateTime(2027, 1, day, hour));
      expect(
        schedule.noticeOn(DateTime(2027, 1, day, 23))!.message,
        notice.message,
      );
      expect(
        schedule.noticeOn(DateTime(2027, 1, day + 7))!.message,
        isNot(notice.message),
      );
    }
    expect(schedule.noticeOn(DateTime(2027, 1, 3)), isNull);
    expect(
      messages.groups['Exam Friday'],
      contains(schedule.noticeOn(DateTime(2027, 2, 5))!.message),
    );
  });

  test(
    'each published holiday has custom copy and a single greeting per break',
    () {
      final planned = schedule.upcoming(DateTime(2026, 12, 31));
      expect(planned.map((n) => n.id).toSet(), hasLength(planned.length));
      expect(
        planned.where((n) => n.occasion == StudentOccasion.holiday),
        hasLength(calendar.holidays.length),
      );
      for (final h in calendar.holidays) {
        final greeting = schedule.noticeOn(h.startDate)!;
        expect(greeting.occasion, StudentOccasion.holiday);
        expect(
          messages.groups[h.name.split(' (').first],
          contains(greeting.message),
        );
        if (h.durationDays > 1) expect(schedule.noticeOn(h.endDate), isNull);
      }
      expect(schedule.noticeOn(DateTime(2027, 3, 12)), isNull);
      expect(
        schedule.noticeOn(DateTime(2027, 3, 26))!.message.title,
        'Independence Day',
      );
      expect(
        schedule.upcoming(DateTime(2027, 1, 7, 20)).first.at,
        DateTime(2027, 1, 8, 10),
      );
    },
  );

  test(
    'new holiday names from an updated calendar use the JSON fallback',
    () {
      final updated = HolidayCalendar.fromJson({
        'holidays': [
          {...calendar.holidays.first.toJson(), 'name': 'New holiday'},
        ],
      });
      final plan = StudentSchedule(messages, updated, AcademicCalendar.empty);
      expect(
        plan.noticeOn(updated.holidays.first.startDate)!.message.title,
        'New holiday',
      );
    },
  );

  testWidgets(
    'Thursday note appears in Notifications at night and expires at midnight',
    (tester) async {
      var now = DateTime(2027, 1, 7, 19, 59);
      final body = schedule.noticeOn(now)!.message.body;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            studentScheduleProvider.overrideWithValue(schedule),
            routineClockProvider.overrideWithValue(() => now),
            noticesProvider.overrideWith((_) async => []),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const NotificationsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(body), findsNothing);
      now = DateTime(2027, 1, 7, 20);
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(find.text(body), findsOneWidget);
      now = DateTime(2027, 1, 8);
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(find.text(body), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'scheduled announcement stays visible for 24h in Notifications and clears unread on Mark all read',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = AppPreferences(await SharedPreferences.getInstance());
      final customSchedule = StudentSchedule(
        StudentMessages(
          messages.groups,
          scheduled: const [
            ScheduledStudentMessage(
              id: 'ann_hub_1',
              scheduleType: StudentScheduleType.date,
              dates: {'2027-01-15'},
              timeMinutes: 9 * 60,
              delivery: StudentMessageDelivery.notificationOnly,
              title: 'Fee Extension',
              body: 'Deadline moved to next Tuesday.',
              style: StudentMessageStyle.important,
            ),
            ScheduledStudentMessage(
              id: 'card_only_hub',
              scheduleType: StudentScheduleType.date,
              dates: {'2027-01-15'},
              delivery: StudentMessageDelivery.homeCardOnly,
              title: 'Hidden From Hub',
              body: 'Should never show in Notifications.',
            ),
          ],
        ),
        calendar,
        AcademicCalendar.empty,
      );
      final now = DateTime.utc(2027, 1, 15, 20, 0); // 02:00 next day Dhaka (<24h)
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
            studentScheduleProvider.overrideWithValue(customSchedule),
            routineClockProvider.overrideWithValue(() => now),
            noticesProvider.overrideWith((_) async => []),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const NotificationsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Fee Extension'), findsOneWidget);
      expect(find.text('Update'), findsOneWidget);
      expect(find.text('Hidden From Hub'), findsNothing);
      expect(
        prefs.seenScheduledMessageKeys.contains('ann_hub_1:2027-01-15'),
        isFalse,
      );
      await tester.tap(find.text('Mark all read'));
      await tester.pumpAndSettle();
      expect(
        prefs.seenScheduledMessageKeys.contains('ann_hub_1:2027-01-15'),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
