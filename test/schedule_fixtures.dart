import 'dart:io';

import 'package:aust_iums/features/exams/domain/exam_models.dart';
import 'package:aust_iums/features/holidays/domain/holiday_models.dart';

final testCalendar = AcademicCalendar.fromJsonString(
  File('aust-iums-data/calendar/spring2026.json').readAsStringSync(),
);
final testHolidays = HolidayCalendar.fromJsonString(
  File('aust-iums-data/holidays/2027.json').readAsStringSync(),
);
