import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../features/exams/domain/exam_models.dart';
import '../../features/holidays/domain/holiday_models.dart';
import '../../features/shared/domain/models/routine_models.dart';

/// No profile, credentials, instructor details or network access are needed
/// by the Android receiver.
abstract final class RoutineNotification {
  static const _channel = MethodChannel('amraust/routine');

  static bool get supported => !kIsWeb && Platform.isAndroid;

  static String abbreviation(RoutineClass slot) {
    const skip = {
      '',
      'the',
      'of',
      'and',
      'in',
      'lab',
      'laboratory',
      'sessional',
    };
    final words = slot.courseTitle
        .split(RegExp(r'[^a-zA-Z0-9]+'))
        .where((w) => !skip.contains(w.toLowerCase()));
    final initials = words.map((w) => w[0]).take(slot.isLab ? 2 : 4).join();
    final short = initials.isEmpty
        ? slot.courseCode.split(' ').first
        : initials;
    return slot.isLab ? '${short.toUpperCase()} Lab' : short.toUpperCase();
  }

  static String encode(
    List<RoutineClass> slots,
    HolidayCalendar holidays,
    AcademicCalendar calendar,
  ) {
    String date(DateTime value) => value.toIso8601String().split('T').first;
    return jsonEncode({
      'slots': [
        for (final slot in slots)
          {
            'day': slot.dayIndex,
            'start': slot.startMinutes,
            'end': slot.endMinutes,
            'title': slot.courseTitle.isEmpty
                ? slot.courseCode
                : slot.courseTitle,
            'room': slot.compactRoom,
            'lab': slot.isLab,
            'short': abbreviation(slot),
          },
      ],
      'excluded': [
        for (final h in holidays.holidays) [date(h.startDate), date(h.endDate)],
        for (final exam in calendar.majorExams)
          [date(exam.startDate), date(exam.endDate)],
      ],
    });
  }

  static Future<T?> _call<T>(String method, [String? data]) async {
    if (!supported) return null;
    try {
      return await _channel.invokeMethod<T>(method, data);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      debugPrint('Routine notification $method failed: ${e.code}');
      return null;
    }
  }

  static Future<void> sync(String? data) => _call<void>('sync', data);

  static Future<bool?> showPreview() => _call<bool>('showPreview');

  static Future<bool> consumeTap() async =>
      await _call<bool>('consumeTap') ?? false;
}
