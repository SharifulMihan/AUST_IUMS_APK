import 'schedule_fixtures.dart';
import 'dart:convert';
import 'dart:io';

import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/features/exams/domain/exam_models.dart';
import 'package:aust_iums/features/holidays/domain/holiday_models.dart';
import 'package:aust_iums/features/notifications/data/message_workbook.dart';
import 'package:aust_iums/features/notifications/data/message_feed.dart';
import 'package:aust_iums/features/notifications/domain/student_messages.dart';
import 'package:aust_iums/features/notifications/presentation/notifications_providers.dart';
import 'package:aust_iums/features/notifications/presentation/notifications_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messages = readMessageWorkbook(File(messageAsset).readAsBytesSync());
  final calendar = HolidayCalendar.fromJsonString(
    File('aust-iums-data/holidays/2027.json').readAsStringSync(),
  );
  final schedule = StudentSchedule(
    messages,
    calendar,
    testCalendar,
  );

  test('bundled Excel asset loads with distinct rotating messages', () async {
    final bundled = await loadStudentMessages();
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
    'published copy replaces the bundle and survives invalid updates',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = AppPreferences(await SharedPreferences.getInstance());
      final client = Dio();
      var body = jsonEncode({
        'schema': 1,
        'rows': [
          for (final key in messages.groups.keys)
            [key, 'Edited', 'New message'],
        ],
      });
      var calls = 0;
      client.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.uri.toString(), MessageFeed.url);
            calls++;
            handler.resolve(
              Response(requestOptions: options, data: body, statusCode: 200),
            );
          },
        ),
      );
      final feed = MessageFeed(prefs, client: client);
      expect(await feed.refresh(), isTrue);
      expect(await feed.refresh(), isFalse);
      expect(calls, 1);
      final good = body;
      for (body in [
        'offline',
        '{"schema":1,"rows":[]}',
        '{"schema":1,"rows":[[1,2,3]]}',
      ]) {
        expect(await feed.refresh(force: true), isFalse);
        expect(prefs.cachedMessageFeed, good);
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
      final plan = StudentSchedule(updated, calendar, AcademicCalendar.empty);
      expect(plan.noticeOn(DateTime(2027, 1, 8))!.message.body, 'New message');
    },
  );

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
    'new holiday names from an updated calendar use the workbook fallback',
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
}
