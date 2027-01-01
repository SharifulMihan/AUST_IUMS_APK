import 'schedule_fixtures.dart';

import 'dart:convert';
import 'dart:io';

import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/notifications/exam_notification_service.dart';
import 'package:aust_iums/core/push/topic_names.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/features/exams/domain/exam_models.dart';
import 'package:aust_iums/features/holidays/domain/holiday_models.dart';
import 'package:aust_iums/features/notifications/data/message_feed.dart';
import 'package:aust_iums/features/notifications/domain/student_messages.dart';
import 'package:aust_iums/features/notifications/presentation/notifications_providers.dart';
import 'package:aust_iums/features/notifications/presentation/notifications_screen.dart';
import 'package:aust_iums/core/notifications/notification_channels.dart';
import 'package:aust_iums/design/theme/app_semantic_colors.dart';
import 'package:aust_iums/features/notifications/presentation/student_notice_card.dart';
import 'package:dio/dio.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

class _FakePendingPlugin extends Fake
    implements FlutterLocalNotificationsPlugin {
  final Map<int, PendingNotificationRequest> pending = {};
  final Map<int, String?> channelById = {};
  final shown = <int, int?>{};
  late tz.TZDateTime lastScheduledAt;
  late AndroidScheduleMode lastScheduleMode;
  AndroidNotificationDetails? lastAndroidDetails;
  int showCount = 0;

  @override
  dynamic noSuchMethod(Invocation call) {
    switch (call.memberName) {
      case #initialize:
        return Future<bool?>.value(true);
      case #resolvePlatformSpecificImplementation:
        return null;
    }
    return super.noSuchMethod(call);
  }

  @override
  Future<List<ActiveNotification>> getActiveNotifications() async => [];

  @override
  Future<void> show(
    int id,
    String? title,
    String? body,
    NotificationDetails? details, {
    String? payload,
  }) async {
    shown[id] = details?.android?.timeoutAfter;
    showCount++;
  }

  @override
  Future<List<PendingNotificationRequest>>
  pendingNotificationRequests() async => pending.values.toList();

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
    lastScheduledAt = scheduledDate;
    lastScheduleMode = androidScheduleMode;
    lastAndroidDetails = notificationDetails.android;
  }
}

class _FakeNotifService extends ExamNotificationService {
  _FakeNotifService(_FakePendingPlugin plugin, {DateTime Function()? clock})
    : super(plugin: plugin, clock: clock ?? (() => DateTime.utc(2027, 1, 10)));
  bool enabled = true;

  @override
  Future<bool?> areNotificationsEnabled() async => enabled;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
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

  test(
    'calendar holidays have distinct artwork independent of the greeting',
    () {
      final illustrations = <String, String>{};
      for (final holiday in calendar.holidays) {
        final notice = schedule.noticeOn(holiday.startDate)!;
        final name = notice.category;
        final art = holidayCardStyle(name).illustration;
        expect(art, isNot('holiday-flowers'), reason: name);
        expect(File('assets/icons/$art.svg').existsSync(), isTrue);
        illustrations[name] = art;
      }
      expect(illustrations.values.toSet(), hasLength(illustrations.length));
      expect(
        holidayCardStyle('Pohela Boishakh').illustration,
        'holiday-boishakh',
      );
      expect(holidayCardStyle('Eid al-Fitr').illustration, 'holiday-fitr');
      expect(holidayCardStyle('Victory Day').illustration, 'holiday-victory');
      expect(
        holidayCardStyle('New campus holiday').illustration,
        'holiday-flowers',
      );
    },
  );

  test('holiday backgrounds are distinct and readable in both themes', () {
    final styles = calendar.holidays
        .map((h) => schedule.noticeOn(h.startDate)!.category)
        .toSet()
        .map(holidayCardStyle)
        .toList();
    for (final dark in [false, true]) {
      final colors = dark ? AppSemanticColors.dark : AppSemanticColors.light;
      final backgrounds = styles.map((s) => dark ? s.dark : s.light).toSet();
      expect(backgrounds, hasLength(styles.length));
      final body = Color.lerp(colors.ink, colors.inkMuted, 0.65)!;
      for (final background in backgrounds) {
        for (final text in [colors.ink, body]) {
          final a = background.computeLuminance() + 0.05;
          final b = text.computeLuminance() + 0.05;
          expect(
            a > b ? a / b : b / a,
            greaterThanOrEqualTo(4.5),
            reason: 'Text on $background',
          );
        }
      }
    }
  });

  test(
    'late sign-in delivers each due student alert once before midnight',
    () async {
      for (final day in [6, 7, 8, 9]) {
        SharedPreferences.setMockInitialValues({});
        final plugin = _FakePendingPlugin();
        final now = DateTime(2027, 1, day, 23, 30);
        final service = _FakeNotifService(plugin, clock: () => now);
        final notice = schedule.noticeOn(now)!;
        await service.syncStudentMessages(schedule);
        expect(plugin.shown, {
          notice.id: const Duration(minutes: 30).inMilliseconds,
        });

        // A fresh service should not re-post a notification the user dismissed.
        await _FakeNotifService(
          plugin,
          clock: () => now,
        ).syncStudentMessages(schedule);
        expect(plugin.showCount, 1);

        SharedPreferences.setMockInitialValues({});
        final afterMidnight = _FakePendingPlugin();
        await _FakeNotifService(
          afterMidnight,
          clock: () => DateTime(2027, 1, day + 1),
        ).syncStudentMessages(schedule);
        expect(afterMidnight.shown, isEmpty);
      }
    },
  );

  test(
    'late campus announcements honor delivery and expire after 24 hours',
    () async {
      SharedPreferences.setMockInitialValues({});
      final plugin = _FakePendingPlugin();
      final plan = StudentSchedule(
        StudentMessages(
          messages.groups,
          scheduled: const [
            ScheduledStudentMessage(
              id: 'late_announcement',
              scheduleType: StudentScheduleType.date,
              dates: {'2027-01-15'},
              timeMinutes: 20 * 60,
              delivery: StudentMessageDelivery.both,
              title: 'Announcement',
              body: 'This message has just one delivery window.',
            ),
            ScheduledStudentMessage(
              id: 'home_only',
              scheduleType: StudentScheduleType.date,
              dates: {'2027-01-15'},
              delivery: StudentMessageDelivery.homeCardOnly,
              title: 'Home only',
              body: 'No Android alert.',
            ),
          ],
        ),
        HolidayCalendar.empty,
        AcademicCalendar.empty,
      );
      var now = DateTime.utc(2027, 1, 15, 13, 59); // 19:59 in Dhaka.
      final service = _FakeNotifService(plugin, clock: () => now);
      final alert = plan.upcomingScheduledNotifications(now).single;
      await service.syncStudentMessages(plan, evergreenEnabled: false);
      expect(plugin.shown, isEmpty);
      expect(plugin.pending.keys, [alert.notificationId]);

      now = DateTime.utc(2027, 1, 15, 17, 45); // 23:45 in Dhaka.
      await service.syncStudentMessages(plan, evergreenEnabled: false);
      expect(plugin.pending, isEmpty);
      expect(plugin.shown, {
        alert.notificationId: const Duration(
          hours: 20,
          minutes: 15,
        ).inMilliseconds,
      });

      now = DateTime.utc(2027, 1, 15, 18); // Midnight in Dhaka.
      await service.syncStudentMessages(plan, evergreenEnabled: false);
      expect(plugin.showCount, 1);
      expect(plan.activeScheduledNotificationsAt(now), hasLength(1));

      now = DateTime.utc(2027, 1, 16, 14); // 24 hours from the trigger.
      await service.syncStudentMessages(plan, evergreenEnabled: false);
      expect(plugin.showCount, 1);
      expect(plan.activeScheduledNotificationsAt(now), isEmpty);
    },
  );

  test(
    'student test uses the public student channel and a 10-second alarm',
    () async {
      final plugin = _FakePendingPlugin();
      final now = DateTime.utc(2027, 1, 7, 14);
      final service = _FakeNotifService(plugin, clock: () => now);
      expect(await service.scheduleStudentTestNotification(), isTrue);
      expect(plugin.pending.values.single.payload, 'student-test');
      expect(
        plugin.lastScheduledAt.difference(now),
        const Duration(seconds: 10),
      );
      expect(plugin.lastScheduleMode, AndroidScheduleMode.exactAllowWhileIdle);
      expect(
        plugin.lastAndroidDetails?.channelId,
        NotificationChannels.studentMessagesId,
      );
      expect(
        plugin.lastAndroidDetails?.visibility,
        NotificationVisibility.public,
      );
    },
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

  test(
    'evergreen rules and per-row overrides control schedule, delivery, style, actions, and holiday mode',
    () {
      final baseRows = [
        ['After class', 'After tip', 'After body.'],
        ['Thursday', 'Thu tip', 'Thu body.'],
        ['Friday', 'Fri tip', 'Fri body.'],
        ['Saturday', 'Sat tip', 'Sat body.'],
        ['Other holiday', '{holiday}', 'Holiday fallback.'],
      ];
      final rawFeed = jsonEncode({
        'schema': 2,
        'evergreen': {
          'rows': baseRows,
          'rules': {
            'After class': {
              'active': true,
              'trigger': 'after_class',
              'days': [1, 2, 3, 4, 7],
              'time': '17:30',
              'delivery': 'both',
              'style': 'normal',
              'action': '/routine',
              'holidayMode': null,
            },
            'Thursday': {
              'active': true,
              'trigger': 'weekly',
              'days': [3, 4],
              'time': '19:30',
              'delivery': 'home_card',
              'style': 'important',
              'action': '/notices',
              'holidayMode': null,
            },
            'Friday': {
              'active': false,
              'trigger': 'weekly',
              'days': [5],
              'time': '10:00',
              'delivery': 'both',
              'style': 'normal',
              'action': null,
              'holidayMode': null,
            },
            'Saturday': {
              'active': true,
              'trigger': 'weekly',
              'days': [6],
              'time': '11:00',
              'delivery': 'both',
              'style': 'normal',
              'action': null,
              'holidayMode': null,
            },
            'Holidays': {
              'active': true,
              'trigger': 'holiday',
              'days': [],
              'time': '09:15',
              'delivery': 'both',
              'style': 'celebration',
              'action': '/holidays',
              'holidayMode': 'all_days',
            },
          },
          'overrides': {
            '3': {
              'time': '12:45',
              'delivery': 'notification',
              'style': 'important',
              'action': '/bus',
            },
          },
        },
        'scheduled': [],
      });

      final parsed = MessageFeed.parse(rawFeed)!;
      final multiDayHoliday = HolidayCalendar.fromJson({
        'holidays': [
          {
            'id': 'eid',
            'name': 'Eid break',
            'startDate': '2027-03-20',
            'endDate': '2027-03-22',
            'dateLabel': 'Mar 20-22',
            'dayLabel': '3 days',
            'monthBadge': 'MAR',
            'dayBadge': '20',
          },
        ],
      });
      final plan = StudentSchedule(parsed, multiDayHoliday, AcademicCalendar.empty);

      // Wednesday (2027-01-06) triggers customized Thursday rule at 19:30, homeCardOnly.
      final wed = plan.noticeOn(DateTime(2027, 1, 6))!;
      expect(wed.at, DateTime(2027, 1, 6, 19, 30));
      expect(wed.showsOnHomeCard, isTrue);
      expect(wed.showsNotification, isFalse);
      expect(wed.style, StudentMessageStyle.important);
      expect(wed.action, '/notices');

      // Friday paused -> null.
      expect(plan.noticeOn(DateTime(2027, 1, 8)), isNull);

      // Saturday row override applies custom time, delivery, style, and action.
      final sat = plan.noticeOn(DateTime(2027, 1, 9))!;
      expect(sat.at, DateTime(2027, 1, 9, 12, 45));
      expect(sat.delivery, StudentMessageDelivery.notificationOnly);
      expect(sat.style, StudentMessageStyle.important);
      expect(sat.action, '/bus');

      // Holidays all_days greets on day 2 of multi-day break as well!
      final holDay2 = plan.noticeOn(DateTime(2027, 3, 21))!;
      expect(holDay2.occasion, StudentOccasion.holiday);
      expect(holDay2.at, DateTime(2027, 3, 21, 9, 15));
      expect(holDay2.showsOnHomeCard, isTrue);
      expect(holDay2.showsNotification, isTrue);
      expect(holDay2.action, '/holidays');

      // upcoming() includes after-class notification at 17:30 and omits homeCardOnly Wed/Thu.
      final up = plan.upcoming(DateTime(2027, 1, 4, 8));
      expect(up.any((n) => n.occasion == StudentOccasion.afterClass && n.at.hour == 17 && n.at.minute == 30), isTrue);
      expect(up.any((n) => n.occasion == StudentOccasion.thursday), isFalse);
      expect(up.where((n) => n.occasion == StudentOccasion.holiday).length, 3);

      // Malformed rule or out-of-range override is rejected.
      for (final bad in [
        jsonEncode({
          'schema': 2,
          'evergreen': {
            'rows': baseRows,
            'rules': {
              'Thursday': {
                'active': true,
                'trigger': 'weekly',
                'days': [9],
                'time': '20:00',
                'delivery': 'both',
                'style': 'normal',
                'action': null,
              },
            },
          },
          'scheduled': [],
        }),
        jsonEncode({
          'schema': 2,
          'evergreen': {
            'rows': baseRows,
            'overrides': {
              '99': {'time': '10:00'},
            },
          },
          'scheduled': [],
        }),
      ]) {
        expect(MessageFeed.parse(bad), isNull);
      }
    },
  );

  test('student: local payload preserves allowlisted action route', () {
    expect(
      PushDeepLink.resolveFromLocalPayload('student:1799352000000'),
      '/notifications',
    );
    expect(
      PushDeepLink.resolveFromLocalPayload('student:1799352000000:/holidays'),
      '/holidays?direct=1',
    );
    expect(
      PushDeepLink.resolveFromLocalPayload('student:1799352000000:https://evil.example'),
      '/notifications',
    );
  });

  testWidgets(
    'pull-to-refresh on Notifications forces MessageFeed refresh and updates Thursday copy',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = AppPreferences(await SharedPreferences.getInstance());
      String makePayload(String body) => jsonEncode({
            'schema': 2,
            'evergreen': {
              'rows': [
                for (final key in messages.groups.keys)
                  [key, 'Pobitro Brihoshpotibar', body],
              ],
            },
            'scheduled': [],
          });
      await prefs.saveMessageFeed(makePayload('Old Thursday copy'), etag: '"e1"');
      final forceFlags = <bool>[];
      final feed = _FakeMessageFeed(prefs, (force) async {
        forceFlags.add(force);
        await prefs.saveMessageFeed(
          makePayload('Ei time ta saber ke dew'),
          etag: '"e2"',
        );
        return true;
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
            messageFeedProvider.overrideWithValue(feed),
            holidaysProvider.overrideWith((_) async => calendar),
            academicCalendarProvider.overrideWith(
              (_) async => AcademicCalendar.empty,
            ),
            routineClockProvider.overrideWithValue(
              () => DateTime(2026, 12, 31, 21),
            ),
            noticesProvider.overrideWith((_) async => []),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const NotificationsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Old Thursday copy'), findsOneWidget);

      await tester.fling(
        find.byType(SingleChildScrollView),
        const Offset(0, 300),
        1000,
      );
      await tester.pumpAndSettle();

      expect(forceFlags, [true]);
      expect(find.text('Ei time ta saber ke dew'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'MessageFeed parses targetedScheduled and rejects malformed entries',
    () {
      final baseRows = [
        for (final key in MessageFeed.mandatoryGroups) [key, 'Title', 'Body'],
      ];
      final valid = MessageFeed.parse(
        jsonEncode({
          'schema': 2,
          'evergreen': {'rows': baseRows},
          'scheduled': [
            {
              'id': 'all-msg',
              'schedule': 'date',
              'dates': ['2027-01-15'],
              'time': '11:00',
              'delivery': 'both',
              'title': 'Campus wide',
              'message': 'Everyone gets this.',
              'style': 'normal',
              'action': '/home',
            },
          ],
          'targetedScheduled': [
            {
              'id': 'cse-eee-msg',
              'schedule': 'date',
              'dates': ['2027-01-15'],
              'departments': ['cse', 'eee'],
              'time': '11:00',
              'delivery': 'both',
              'title': 'CSE & EEE',
              'message': 'Lab update.',
              'style': 'normal',
              'action': '/routine',
            },
          ],
        }),
      );
      expect(valid, isNotNull);
      expect(valid!.scheduled, hasLength(2));
      expect(valid.scheduled[0].departments, isEmpty);
      expect(valid.scheduled[1].departments, {'cse', 'eee'});

      for (final bad in [
        jsonEncode({
          'schema': 2,
          'evergreen': {'rows': baseRows},
          'scheduled': [],
          'targetedScheduled': [
            {
              'id': 'missing-dept',
              'schedule': 'date',
              'dates': ['2027-01-15'],
              'time': '11:00',
              'delivery': 'both',
              'title': 'Oops',
              'message': 'No departments field.',
            },
          ],
        }),
        jsonEncode({
          'schema': 2,
          'evergreen': {'rows': baseRows},
          'scheduled': [],
          'targetedScheduled': [
            {
              'id': 'empty-dept',
              'schedule': 'date',
              'dates': ['2027-01-15'],
              'departments': [],
              'time': '11:00',
              'delivery': 'both',
              'title': 'Oops',
              'message': 'Empty departments list.',
            },
          ],
        }),
        jsonEncode({
          'schema': 2,
          'evergreen': {'rows': baseRows},
          'scheduled': [],
          'targetedScheduled': [
            {
              'id': 'bad-dept',
              'schedule': 'date',
              'dates': ['2027-01-15'],
              'departments': ['cse-invalid!'],
              'time': '11:00',
              'delivery': 'both',
              'title': 'Oops',
              'message': 'Invalid department token.',
            },
          ],
        }),
        jsonEncode({
          'schema': 2,
          'evergreen': {'rows': baseRows},
          'scheduled': [
            {
              'id': 'dup-id',
              'schedule': 'date',
              'dates': ['2027-01-15'],
              'time': '11:00',
              'delivery': 'both',
              'title': 'Global',
              'message': 'Global body.',
            },
          ],
          'targetedScheduled': [
            {
              'id': 'dup-id',
              'schedule': 'date',
              'dates': ['2027-01-15'],
              'departments': ['cse'],
              'time': '11:00',
              'delivery': 'both',
              'title': 'CSE',
              'message': 'Duplicate ID across arrays.',
            },
          ],
        }),
      ]) {
        expect(MessageFeed.parse(bad), isNull);
      }
    },
  );

  test(
    'StudentSchedule filters targeted messages by department and prioritizes them on Home',
    () {
      const allMsg = ScheduledStudentMessage(
        id: 'all-1',
        scheduleType: StudentScheduleType.date,
        dates: {'2027-01-15'},
        timeMinutes: 11 * 60,
        delivery: StudentMessageDelivery.both,
        title: 'All Students',
        body: 'General update.',
        style: StudentMessageStyle.normal,
      );
      const cseMsg = ScheduledStudentMessage(
        id: 'cse-1',
        scheduleType: StudentScheduleType.date,
        dates: {'2027-01-15'},
        departments: {'cse'},
        timeMinutes: 11 * 60,
        delivery: StudentMessageDelivery.both,
        title: 'CSE Only',
        body: 'CSE seminar.',
        style: StudentMessageStyle.normal,
      );
      const eeeMsg = ScheduledStudentMessage(
        id: 'eee-1',
        scheduleType: StudentScheduleType.date,
        dates: {'2027-01-15'},
        departments: {'eee'},
        timeMinutes: 11 * 60,
        delivery: StudentMessageDelivery.both,
        title: 'EEE Only',
        body: 'EEE lab.',
        style: StudentMessageStyle.normal,
      );

      final catalog = StudentMessages(
        messages.groups,
        scheduled: const [allMsg, cseMsg, eeeMsg],
      );
      final before = DateTime.utc(2027, 1, 15, 4, 0); // 10:00 AM Dhaka
      final after = DateTime.utc(2027, 1, 15, 6, 0); // 12:00 PM Dhaka

      final csePlan = StudentSchedule(
        catalog,
        calendar,
        AcademicCalendar.empty,
        departmentCode: 'CSE',
      );
      expect(
        csePlan.scheduledHomeCardsAt(after).map((m) => m.id).toList(),
        ['cse-1', 'all-1'],
      );
      expect(
        csePlan.activeScheduledNotificationsAt(after).map((m) => m.id).toSet(),
        {'cse-1', 'all-1'},
      );
      expect(
        csePlan.upcomingScheduledNotifications(before).map((m) => m.id).toSet(),
        {'cse-1', 'all-1'},
      );

      final fullNameCsePlan = StudentSchedule(
        catalog,
        calendar,
        AcademicCalendar.empty,
        departmentCode: 'Computer Science & Engineering',
      );
      expect(
        fullNameCsePlan.scheduledHomeCardsAt(after).map((m) => m.id).toList(),
        ['cse-1', 'all-1'],
      );

      final eeePlan = StudentSchedule(
        catalog,
        calendar,
        AcademicCalendar.empty,
        departmentCode: 'EEE',
      );
      expect(
        eeePlan.scheduledHomeCardsAt(after).map((m) => m.id).toList(),
        ['eee-1', 'all-1'],
      );
      expect(
        eeePlan.upcomingScheduledNotifications(before).map((m) => m.id).toSet(),
        {'eee-1', 'all-1'},
      );

      for (final unknown in <String?>[null, 'aust']) {
        final plan = StudentSchedule(
          catalog,
          calendar,
          AcademicCalendar.empty,
          departmentCode: unknown,
        );
        expect(
          plan.scheduledHomeCardsAt(after).map((m) => m.id).toList(),
          ['all-1'],
        );
        expect(
          plan.activeScheduledNotificationsAt(after).map((m) => m.id).toList(),
          ['all-1'],
        );
        expect(
          plan.upcomingScheduledNotifications(before).map((m) => m.id).toList(),
          ['all-1'],
        );
      }
    },
  );
}

class _FakeMessageFeed extends MessageFeed {
  _FakeMessageFeed(super.prefs, this._onRefresh);

  final Future<bool> Function(bool force) _onRefresh;

  @override
  Future<bool> refresh({bool force = false}) => _onRefresh(force);
}
