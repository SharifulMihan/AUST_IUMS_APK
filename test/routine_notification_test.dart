import 'dart:convert';

import 'package:aust_iums/core/notifications/routine_notification.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/features/exams/domain/exam_models.dart';
import 'package:aust_iums/features/holidays/domain/holiday_models.dart';
import 'package:aust_iums/features/shared/domain/models/routine_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('all subjects share one payload without personal details', () {
    final slots = [
      for (final title in [
        'Computer Graphics',
        'Cloud Computing',
        'Digital Image Processing',
        'Data Analytics Lab',
        'Data Analytics',
      ])
        RoutineClass.fromJson({
          'dayIndex': 2,
          'courseTitle': title,
          'classType': title.endsWith('Lab') ? 'Lab' : 'Theory',
          'room': 'Room 7A03',
          'instructor': 'Not needed',
        }),
    ];
    final data = RoutineNotification.encode(
      slots,
      HolidayCalendar.empty,
      AcademicCalendar.empty,
    );
    final rows = jsonDecode(data)['slots'] as List;
    expect(rows.map((s) => s['short']), ['CG', 'CC', 'DIP', 'DA Lab', 'DA']);
    expect(rows.map((s) => s['room']), everyElement('7A03'));
    expect(rows[3]['lab'], isTrue);
    expect(data, isNot(contains('Not needed')));
  });

  test('daily routine defaults on and can be disabled independently', () async {
    SharedPreferences.setMockInitialValues({});
    final store = AppPreferences(await SharedPreferences.getInstance());
    final initial = store.notificationPreferences;
    expect(initial.routineEnabled, isTrue);
    final updated = initial.copyWith(routineEnabled: false);
    expect(updated, isNot(initial));
    await store.saveNotificationPreferences(updated);
    expect(store.notificationPreferences, updated);
    expect(store.notificationPreferences.quizzesEnabled, isTrue);
  });
}
