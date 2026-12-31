import '../../exams/domain/exam_models.dart';
import '../../holidays/domain/holiday_models.dart';

typedef StudentMessage = ({String title, String body});

enum StudentOccasion { thursday, friday, saturday, holiday }

enum StudentMessageDelivery {
  notificationOnly,
  homeCardOnly,
  both;

  bool get showsNotification =>
      this == StudentMessageDelivery.notificationOnly ||
      this == StudentMessageDelivery.both;

  bool get showsHomeCard =>
      this == StudentMessageDelivery.homeCardOnly ||
      this == StudentMessageDelivery.both;
}

enum StudentMessageStyle {
  normal,
  important,
  celebration;

  int get priorityOrder => switch (this) {
        StudentMessageStyle.important => 0,
        StudentMessageStyle.celebration => 1,
        StudentMessageStyle.normal => 2,
      };
}

enum StudentScheduleType {
  date,
  dateRange,
  days;

  int get specificityOrder => switch (this) {
        StudentScheduleType.date => 0,
        StudentScheduleType.dateRange => 1,
        StudentScheduleType.days => 2,
      };
}

/// Returns the Asia/Dhaka (UTC+6) calendar day as a UTC midnight DateTime.
DateTime dhakaDate(DateTime instant) {
  final shifted = instant.toUtc().add(const Duration(hours: 6));
  return DateTime.utc(shifted.year, shifted.month, shifted.day);
}

/// Formats a calendar day as `YYYY-MM-DD`.
String formatDhakaDate(DateTime day) {
  final y = day.year.toString().padLeft(4, '0');
  final m = day.month.toString().padLeft(2, '0');
  final d = day.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// Converts a Dhaka wall-clock time on [dhakaDay] to a UTC instant.
DateTime dhakaWallClockToUtc(DateTime dhakaDay, int hour, int minute) {
  return DateTime.utc(
    dhakaDay.year,
    dhakaDay.month,
    dhakaDay.day,
    hour,
    minute,
  ).subtract(const Duration(hours: 6));
}

int _stableHash(String input) {
  var hash = 5381;
  for (final unit in input.codeUnits) {
    hash = ((hash << 5) + hash + unit) & 0x7FFFFFFF;
  }
  return hash;
}

int _dayNumber(DateTime day) =>
    DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch ~/
    Duration.millisecondsPerDay;

class ScheduledStudentMessage {
  const ScheduledStudentMessage({
    required this.id,
    required this.scheduleType,
    required this.delivery,
    required this.title,
    required this.body,
    this.dates = const <String>{},
    this.startDate,
    this.endDate,
    this.days = const <int>{},
    this.timeMinutes,
    this.style = StudentMessageStyle.normal,
    this.action,
  });

  final String id;
  final StudentScheduleType scheduleType;
  final Set<String> dates;
  final String? startDate;
  final String? endDate;
  final Set<int> days;
  final int? timeMinutes;
  final StudentMessageDelivery delivery;
  final String title;
  final String body;
  final StudentMessageStyle style;
  final String? action;

  bool matchesDhakaDate(DateTime day) {
    final key = formatDhakaDate(day);
    return switch (scheduleType) {
      StudentScheduleType.date => dates.contains(key),
      StudentScheduleType.dateRange =>
        startDate != null &&
            endDate != null &&
            key.compareTo(startDate!) >= 0 &&
            key.compareTo(endDate!) <= 0,
      StudentScheduleType.days => days.contains(day.weekday),
    };
  }

  DateTime? triggerAtUtcOn(DateTime day) {
    final mins = timeMinutes;
    if (mins == null) return null;
    return dhakaWallClockToUtc(day, mins ~/ 60, mins % 60);
  }
}

class ResolvedScheduledMessage {
  const ResolvedScheduledMessage({
    required this.source,
    required this.dhakaDateKey,
    this.triggerAtUtc,
  });

  final ScheduledStudentMessage source;
  final String dhakaDateKey;
  final DateTime? triggerAtUtc;

  String get id => source.id;
  String get title => source.title;
  String get body => source.body;
  StudentMessageDelivery get delivery => source.delivery;
  StudentMessageStyle get style => source.style;
  StudentScheduleType get scheduleType => source.scheduleType;
  String? get action => source.action;

  String get occurrenceKey => '${source.id}:$dhakaDateKey';

  /// Disjoint ID space [5,200,000 .. 5,899,999], avoiding collisions with
  /// exams/quizzes, clubs, payments, evergreen tips, notices, and buses.
  int get notificationId => 5200000 + (_stableHash(occurrenceKey) % 700000);

  String get payload =>
      'student_ann:${source.id}:$dhakaDateKey${source.action != null ? ':${source.action}' : ''}';
}

class StudentNotice {
  const StudentNotice(this.occasion, this.at, this.message);

  final StudentOccasion occasion;
  final DateTime at;
  final StudentMessage message;

  bool get isWeekend =>
      occasion == StudentOccasion.friday ||
      occasion == StudentOccasion.saturday;

  // Independent of the row index, so editing a message replaces its alarm.
  int get id => 5000000 + _dayNumber(at);
}

class StudentMessages {
  const StudentMessages(
    this.groups, {
    this.scheduled = const <ScheduledStudentMessage>[],
  });

  final Map<String, List<StudentMessage>> groups;
  final List<ScheduledStudentMessage> scheduled;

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

  static const int evergreenLookaheadDays = 28;
  static const int scheduledDaysLookahead = 28;
  static const int scheduledDateLookaheadDays = 90;
  static const int maxPendingScheduledAlarms = 30;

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

  /// Refill four weeks of weekly local reminders on launch/resume. Also queue
  /// later holiday greetings from the published calendar, even when offline.
  List<StudentNotice> upcoming(DateTime now) {
    final dates = <DateTime>{
      for (var i = 0; i < evergreenLookaheadDays; i++)
        DateTime(now.year, now.month, now.day + i),
      for (final h in holidays.holidays) h.startDate,
    };
    return dates
        .map(noticeOn)
        .whereType<StudentNotice>()
        .where((n) => n.at.isAfter(now))
        .toList()
      ..sort((a, b) => a.at.compareTo(b.at));
  }

  /// Home card messages active right now on today's Dhaka calendar date.
  List<ResolvedScheduledMessage> scheduledHomeCardsAt(DateTime now) {
    final today = dhakaDate(now);
    final nowUtc = now.toUtc();
    final dateKey = formatDhakaDate(today);
    final matches = <(int order, ResolvedScheduledMessage item)>[];

    for (var i = 0; i < messages.scheduled.length; i++) {
      final item = messages.scheduled[i];
      if (!item.delivery.showsHomeCard || !item.matchesDhakaDate(today)) {
        continue;
      }
      final trigger = item.triggerAtUtcOn(today);
      if (trigger != null && nowUtc.isBefore(trigger)) continue;
      matches.add((
        i,
        ResolvedScheduledMessage(
          source: item,
          dhakaDateKey: dateKey,
          triggerAtUtc: trigger,
        ),
      ));
    }

    matches.sort((a, b) {
      final styleCmp =
          a.$2.style.priorityOrder.compareTo(b.$2.style.priorityOrder);
      if (styleCmp != 0) return styleCmp;
      final specCmp = a.$2.scheduleType.specificityOrder
          .compareTo(b.$2.scheduleType.specificityOrder);
      if (specCmp != 0) return specCmp;
      return a.$1.compareTo(b.$1);
    });
    return matches.map((entry) => entry.$2).toList(growable: false);
  }

  /// Scheduled notification items currently inside their 24-hour visibility
  /// window in the Notifications Hub (checking today and yesterday in Dhaka).
  List<ResolvedScheduledMessage> activeScheduledNotificationsAt(DateTime now) {
    final today = dhakaDate(now);
    final yesterday = DateTime.utc(today.year, today.month, today.day - 1);
    final nowUtc = now.toUtc();
    final matches = <(int order, ResolvedScheduledMessage item)>[];

    for (final day in <DateTime>[today, yesterday]) {
      final dateKey = formatDhakaDate(day);
      for (var i = 0; i < messages.scheduled.length; i++) {
        final item = messages.scheduled[i];
        if (!item.delivery.showsNotification || !item.matchesDhakaDate(day)) {
          continue;
        }
        final trigger =
            item.triggerAtUtcOn(day) ?? dhakaWallClockToUtc(day, 9, 0);
        if (nowUtc.isBefore(trigger)) continue;
        if (nowUtc.difference(trigger) >= const Duration(hours: 24)) continue;
        matches.add((
          i,
          ResolvedScheduledMessage(
            source: item,
            dhakaDateKey: dateKey,
            triggerAtUtc: trigger,
          ),
        ));
      }
    }

    matches.sort((a, b) {
      final timeCmp = b.$2.triggerAtUtc!.compareTo(a.$2.triggerAtUtc!);
      if (timeCmp != 0) return timeCmp;
      return a.$1.compareTo(b.$1);
    });
    return matches.map((entry) => entry.$2).toList(growable: false);
  }

  /// Future scheduled notifications capped cleanly for Android AlarmManager.
  List<ResolvedScheduledMessage> upcomingScheduledNotifications(DateTime now) {
    final today = dhakaDate(now);
    final nowUtc = now.toUtc();
    final planned = <ResolvedScheduledMessage>[];

    for (final item in messages.scheduled) {
      if (!item.delivery.showsNotification) continue;
      final horizon = item.scheduleType == StudentScheduleType.days
          ? scheduledDaysLookahead
          : scheduledDateLookaheadDays;
      for (var offset = 0; offset < horizon; offset++) {
        final day = DateTime.utc(today.year, today.month, today.day + offset);
        if (!item.matchesDhakaDate(day)) continue;
        final trigger =
            item.triggerAtUtcOn(day) ?? dhakaWallClockToUtc(day, 9, 0);
        if (!trigger.isAfter(nowUtc)) continue;
        planned.add(
          ResolvedScheduledMessage(
            source: item,
            dhakaDateKey: formatDhakaDate(day),
            triggerAtUtc: trigger,
          ),
        );
      }
    }

    planned.sort((a, b) => a.triggerAtUtc!.compareTo(b.triggerAtUtc!));
    if (planned.length > maxPendingScheduledAlarms) {
      return planned.sublist(0, maxPendingScheduledAlarms);
    }
    return planned;
  }
}
