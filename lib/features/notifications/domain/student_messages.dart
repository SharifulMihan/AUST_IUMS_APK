import '../../exams/domain/exam_models.dart';
import '../../holidays/domain/holiday_models.dart';

typedef StudentMessage = ({String title, String body});

enum StudentOccasion { thursday, friday, saturday, holiday }

class StudentNotice {
  const StudentNotice(this.occasion, this.at, this.message);

  final StudentOccasion occasion;
  final DateTime at;
  final StudentMessage message;

  bool get isWeekend =>
      occasion == StudentOccasion.friday ||
      occasion == StudentOccasion.saturday;

  // Independent of the workbook row, so editing a message replaces its alarm.
  int get id => 5000000 + _dayNumber(at);
}

int _dayNumber(DateTime day) =>
    DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch ~/
    Duration.millisecondsPerDay;

class StudentMessages {
  const StudentMessages(this.groups);
  final Map<String, List<StudentMessage>> groups;

  StudentMessage? pick(String group, int index) {
    final choices = groups[group];
    if (choices == null || choices.isEmpty) return null;
    return choices[index % choices.length];
  }

  StudentMessage? afterClass(DateTime day) {
    // Count five class days per week starting on Sunday.
    final days = _dayNumber(day) - 3; // 4 January 1970 was a Sunday.
    return pick('After class', (days ~/ 7) * 5 + days % 7);
  }
}

class StudentSchedule {
  const StudentSchedule(this.messages, this.holidays, this.academic);

  final StudentMessages messages;
  final HolidayCalendar holidays;
  final AcademicCalendar academic;

  StudentNotice? noticeOn(DateTime day) {
    final holiday = holidays.holidays
        .where((h) => h.isOngoingOn(day))
        .firstOrNull;
    if (holiday != null) {
      // Only greet at the start of a break. Keep the rest of it quiet.
      if (_dayNumber(day) != _dayNumber(holiday.startDate)) return null;
      final name = holiday.name.split(' (').first.trim();
      final index = holidays.holidays
          .where(
            (h) =>
                h.name == holiday.name &&
                h.startDate.isBefore(holiday.startDate),
          )
          .length;
      final copy =
          messages.pick(name, index) ?? messages.pick('Other holiday', 0);
      if (copy == null) return null;
      return StudentNotice(
        StudentOccasion.holiday,
        DateTime(day.year, day.month, day.day, 10),
        (title: copy.title.replaceAll('{holiday}', name), body: copy.body),
      );
    }

    final slot = switch (day.weekday) {
      DateTime.thursday => (StudentOccasion.thursday, 'Thursday', 20),
      DateTime.friday => (StudentOccasion.friday, 'Friday', 10),
      DateTime.saturday => (StudentOccasion.saturday, 'Saturday', 11),
      _ => null,
    };
    if (slot == null) return null;
    final (occasion, key, hour) = slot;
    final at = DateTime(day.year, day.month, day.day, hour);
    final exams = academic.majorExams.any(
      (e) => e.statusAt(at) == ExamStatus.ongoing,
    );
    final week = _dayNumber(day) ~/ 7;
    final copy =
        messages.pick(exams ? 'Exam $key' : key, week) ??
        messages.pick(key, week);
    return copy == null ? null : StudentNotice(occasion, at, copy);
  }

  /// Refill twelve weeks of local reminders on launch/resume. Also queue
  /// later holiday greetings from the published calendar, even when offline.
  List<StudentNotice> upcoming(DateTime now) {
    final dates = <DateTime>{
      for (var i = 0; i < 84; i++) DateTime(now.year, now.month, now.day + i),
      for (final h in holidays.holidays) h.startDate,
    };
    return dates
        .map(noticeOn)
        .whereType<StudentNotice>()
        .where((n) => n.at.isAfter(now))
        .toList()
      ..sort((a, b) => a.at.compareTo(b.at));
  }
}
