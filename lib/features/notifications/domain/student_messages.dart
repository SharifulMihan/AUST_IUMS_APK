import '../../../core/identity/section_key.dart';
import '../../exams/domain/exam_models.dart';
import '../../holidays/domain/holiday_models.dart';

typedef StudentMessage = ({String title, String body});

enum StudentOccasion { afterClass, thursday, friday, saturday, holiday }

enum HolidayTriggerMode { firstDay, allDays }

enum EvergreenTrigger { afterClass, weekly, examWeekly, holiday }

class EvergreenMessageOverride {
  const EvergreenMessageOverride({
    this.hasTime = false,
    this.timeMinutes,
    this.delivery,
    this.style,
    this.hasAction = false,
    this.action,
  });

  final bool hasTime;
  final int? timeMinutes;
  final StudentMessageDelivery? delivery;
  final StudentMessageStyle? style;
  final bool hasAction;
  final String? action;
}

class EvergreenCategoryRule {
  const EvergreenCategoryRule({
    required this.active,
    required this.trigger,
    required this.delivery,
    required this.style,
    this.days = const <int>{},
    this.timeMinutes,
    this.action,
    this.holidayMode,
  });

  final bool active;
  final EvergreenTrigger trigger;
  final Set<int> days;
  final int? timeMinutes;
  final StudentMessageDelivery delivery;
  final StudentMessageStyle style;
  final String? action;
  final HolidayTriggerMode? holidayMode;
}

const Map<String, EvergreenCategoryRule> kDefaultEvergreenRules =
    <String, EvergreenCategoryRule>{
  'After class': EvergreenCategoryRule(
    active: true,
    trigger: EvergreenTrigger.afterClass,
    days: <int>{1, 2, 3, 4, 7},
    timeMinutes: null,
    delivery: StudentMessageDelivery.homeCardOnly,
    style: StudentMessageStyle.normal,
    action: '/routine',
  ),
  'Thursday': EvergreenCategoryRule(
    active: true,
    trigger: EvergreenTrigger.weekly,
    days: <int>{4},
    timeMinutes: 20 * 60,
    delivery: StudentMessageDelivery.notificationOnly,
    style: StudentMessageStyle.normal,
  ),
  'Friday': EvergreenCategoryRule(
    active: true,
    trigger: EvergreenTrigger.weekly,
    days: <int>{5},
    timeMinutes: 10 * 60,
    delivery: StudentMessageDelivery.both,
    style: StudentMessageStyle.normal,
  ),
  'Saturday': EvergreenCategoryRule(
    active: true,
    trigger: EvergreenTrigger.weekly,
    days: <int>{6},
    timeMinutes: 11 * 60,
    delivery: StudentMessageDelivery.both,
    style: StudentMessageStyle.normal,
  ),
  'Exam Thursday': EvergreenCategoryRule(
    active: true,
    trigger: EvergreenTrigger.examWeekly,
    days: <int>{4},
    timeMinutes: 20 * 60,
    delivery: StudentMessageDelivery.notificationOnly,
    style: StudentMessageStyle.normal,
    action: '/exams',
  ),
  'Exam Friday': EvergreenCategoryRule(
    active: true,
    trigger: EvergreenTrigger.examWeekly,
    days: <int>{5},
    timeMinutes: 10 * 60,
    delivery: StudentMessageDelivery.both,
    style: StudentMessageStyle.normal,
    action: '/exams',
  ),
  'Exam Saturday': EvergreenCategoryRule(
    active: true,
    trigger: EvergreenTrigger.examWeekly,
    days: <int>{6},
    timeMinutes: 11 * 60,
    delivery: StudentMessageDelivery.both,
    style: StudentMessageStyle.normal,
    action: '/exams',
  ),
  'Holidays': EvergreenCategoryRule(
    active: true,
    trigger: EvergreenTrigger.holiday,
    timeMinutes: 10 * 60,
    delivery: StudentMessageDelivery.notificationOnly,
    style: StudentMessageStyle.celebration,
    action: '/holidays',
    holidayMode: HolidayTriggerMode.firstDay,
  ),
};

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

String? _normalizeStudentDepartment(String? raw) {
  final text = raw?.trim() ?? '';
  if (text.isEmpty) return null;
  final detected = SectionKey.tryDetectDepartmentCode(text);
  if (detected != null) return detected;
  return text.toLowerCase() == 'mpe' ? 'mpe' : null;
}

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
    this.departments = const <String>{},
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
  final Set<String> departments;
  final int? timeMinutes;
  final StudentMessageDelivery delivery;
  final String title;
  final String body;
  final StudentMessageStyle style;
  final String? action;

  bool matchesDepartment(String? departmentCode) {
    if (departments.isEmpty) return true;
    final normalized = _normalizeStudentDepartment(departmentCode);
    return normalized != null && departments.contains(normalized);
  }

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
  const StudentNotice(
    this.occasion,
    this.at,
    this.message, {
    this.delivery = StudentMessageDelivery.both,
    this.style = StudentMessageStyle.normal,
    this.action,
    this.category = '',
  });

  final StudentOccasion occasion;
  final DateTime at;
  final StudentMessage message;
  final StudentMessageDelivery delivery;
  final StudentMessageStyle style;
  final String? action;
  final String category;

  bool get isWeekend =>
      occasion == StudentOccasion.friday ||
      occasion == StudentOccasion.saturday;

  bool get showsOnHomeCard => delivery.showsHomeCard;
  bool get showsNotification => delivery.showsNotification;

  // Independent of the row index, so editing a message replaces its alarm.
  int get id =>
      (occasion == StudentOccasion.afterClass ? 5100000 : 5000000) +
      _dayNumber(at);
}

class StudentMessages {
  const StudentMessages(
    this.groups, {
    this.scheduled = const <ScheduledStudentMessage>[],
    this.rules = const <String, EvergreenCategoryRule>{},
    this.overrides = const <String, Map<int, EvergreenMessageOverride>>{},
  });

  final Map<String, List<StudentMessage>> groups;
  final List<ScheduledStudentMessage> scheduled;
  final Map<String, EvergreenCategoryRule> rules;
  final Map<String, Map<int, EvergreenMessageOverride>> overrides;

  EvergreenCategoryRule ruleFor(String category) =>
      rules[category] ??
      kDefaultEvergreenRules[category] ??
      kDefaultEvergreenRules['Holidays']!;

  ({StudentMessage message, EvergreenMessageOverride? override})?
  pickWithOverride(String group, int index) {
    final choices = groups[group];
    if (choices == null || choices.isEmpty) return null;
    final slot = index % choices.length;
    return (
      message: choices[slot],
      override: overrides[group]?[slot],
    );
  }

  StudentMessage? pick(String group, int index) =>
      pickWithOverride(group, index)?.message;

  StudentNotice? afterClassNotice(DateTime day) {
    final rule = ruleFor('After class');
    if (!rule.active || !rule.days.contains(day.weekday)) return null;
    // Count five class days per week starting on Sunday.
    final days = _dayNumber(day) - 3; // 4 January 1970 was a Sunday.
    final picked = pickWithOverride('After class', (days ~/ 7) * 5 + days % 7);
    if (picked == null) return null;
    final ov = picked.override;
    final mins = ov != null && ov.hasTime ? ov.timeMinutes : rule.timeMinutes;
    final at = mins == null
        ? DateTime(day.year, day.month, day.day)
        : DateTime(day.year, day.month, day.day, mins ~/ 60, mins % 60);
    return StudentNotice(
      StudentOccasion.afterClass,
      at,
      picked.message,
      delivery: ov?.delivery ?? rule.delivery,
      style: ov?.style ?? rule.style,
      action: ov != null && ov.hasAction ? ov.action : rule.action,
      category: 'After class',
    );
  }

  StudentMessage? afterClass(DateTime day) => afterClassNotice(day)?.message;
}

class StudentSchedule {
  const StudentSchedule(
    this.messages,
    this.holidays,
    this.academic, {
    this.departmentCode,
  });

  static const int evergreenLookaheadDays = 28;
  static const int scheduledDaysLookahead = 28;
  static const int scheduledDateLookaheadDays = 90;
  static const int maxPendingScheduledAlarms = 30;

  final StudentMessages messages;
  final HolidayCalendar holidays;
  final AcademicCalendar academic;
  final String? departmentCode;

  StudentNotice _materializeNotice(
    StudentOccasion occasion,
    String category,
    DateTime day,
    EvergreenCategoryRule rule,
    ({StudentMessage message, EvergreenMessageOverride? override}) picked,
  ) {
    final ov = picked.override;
    final delivery = ov?.delivery ?? rule.delivery;
    final mins = ov != null && ov.hasTime ? ov.timeMinutes : rule.timeMinutes;
    final effectiveMins =
        mins ?? (delivery.showsNotification ? 9 * 60 : 0);
    final at = DateTime(
      day.year,
      day.month,
      day.day,
      effectiveMins ~/ 60,
      effectiveMins % 60,
    );
    return StudentNotice(
      occasion,
      at,
      picked.message,
      delivery: delivery,
      style: ov?.style ?? rule.style,
      action: ov != null && ov.hasAction ? ov.action : rule.action,
      category: category,
    );
  }

  StudentNotice? noticeOn(DateTime day) {
    final holidayRule = messages.ruleFor('Holidays');
    final holiday = holidays.holidays
        .where((h) => h.isOngoingOn(day))
        .firstOrNull;
    if (holiday != null) {
      if (!holidayRule.active) return null;
      final isFirstDay = _dayNumber(day) == _dayNumber(holiday.startDate);
      if (holidayRule.holidayMode != HolidayTriggerMode.allDays &&
          !isFirstDay) {
        return null;
      }
      final name = holiday.name.split(' (').first.trim();
      final index = holidays.holidays
          .where(
            (h) =>
                h.name == holiday.name &&
                h.startDate.isBefore(holiday.startDate),
          )
          .length;
      final dayOffset = holidayRule.holidayMode == HolidayTriggerMode.allDays
          ? (_dayNumber(day) - _dayNumber(holiday.startDate))
          : 0;
      final picked =
          messages.pickWithOverride(name, index + dayOffset) ??
          messages.pickWithOverride('Other holiday', 0);
      if (picked == null) return null;
      final replaced = (
        title: picked.message.title.replaceAll('{holiday}', name),
        body: picked.message.body,
      );
      return _materializeNotice(
        StudentOccasion.holiday,
        name,
        day,
        holidayRule,
        (message: replaced, override: picked.override),
      );
    }

    const slots = <(StudentOccasion, String, String)>[
      (StudentOccasion.thursday, 'Thursday', 'Exam Thursday'),
      (StudentOccasion.friday, 'Friday', 'Exam Friday'),
      (StudentOccasion.saturday, 'Saturday', 'Exam Saturday'),
    ];
    final week = _dayNumber(day) ~/ 7;
    for (final (occasion, normalKey, examKey) in slots) {
      final examRule = messages.ruleFor(examKey);
      final normalRule = messages.ruleFor(normalKey);
      final matchesExam = examRule.days.contains(day.weekday);
      final matchesNormal = normalRule.days.contains(day.weekday);
      if (!matchesExam && !matchesNormal) continue;

      final probeMins =
          (matchesNormal ? normalRule.timeMinutes : examRule.timeMinutes) ??
          10 * 60;
      final probeAt = DateTime(
        day.year,
        day.month,
        day.day,
        probeMins ~/ 60,
        probeMins % 60,
      );
      final isExam = academic.majorExams.any(
        (e) => e.statusAt(probeAt) == ExamStatus.ongoing,
      );

      if (isExam && matchesExam) {
        if (!examRule.active) continue;
        final picked =
            messages.pickWithOverride(examKey, week) ??
            (normalRule.active
                ? messages.pickWithOverride(normalKey, week)
                : null);
        if (picked == null) continue;
        return _materializeNotice(occasion, examKey, day, examRule, picked);
      }
      if (!isExam && matchesNormal) {
        if (!normalRule.active) continue;
        final picked = messages.pickWithOverride(normalKey, week);
        if (picked == null) continue;
        return _materializeNotice(occasion, normalKey, day, normalRule, picked);
      }
    }
    return null;
  }

  /// Refill four weeks of weekly local reminders on launch/resume. Also queue
  /// later holiday greetings from the published calendar, even when offline.
  List<StudentNotice> upcoming(DateTime now) {
    final holidayRule = messages.ruleFor('Holidays');
    final dates = <DateTime>{
      for (var i = 0; i < evergreenLookaheadDays; i++)
        DateTime(now.year, now.month, now.day + i),
      for (final h in holidays.holidays)
        for (
          var offset = 0;
          offset <
              (holidayRule.holidayMode == HolidayTriggerMode.allDays
                  ? h.durationDays.clamp(1, 30)
                  : 1);
          offset++
        )
          DateTime(h.startDate.year, h.startDate.month, h.startDate.day + offset),
    };
    final items = dates
        .map(noticeOn)
        .whereType<StudentNotice>()
        .where((n) => n.showsNotification && n.at.isAfter(now))
        .toList();

    final afterClassRule = messages.ruleFor('After class');
    if (afterClassRule.active &&
        afterClassRule.delivery.showsNotification &&
        afterClassRule.timeMinutes != null) {
      for (var i = 0; i < evergreenLookaheadDays; i++) {
        final day = DateTime(now.year, now.month, now.day + i);
        if (holidays.holidays.any((h) => h.isOngoingOn(day))) continue;
        final notice = messages.afterClassNotice(day);
        if (notice != null &&
            notice.showsNotification &&
            notice.at.isAfter(now)) {
          items.add(notice);
        }
      }
    }

    items.sort((a, b) => a.at.compareTo(b.at));
    return items;
  }

  /// Home card messages active right now on today's Dhaka calendar date.
  List<ResolvedScheduledMessage> scheduledHomeCardsAt(DateTime now) {
    final today = dhakaDate(now);
    final nowUtc = now.toUtc();
    final dateKey = formatDhakaDate(today);
    final matches = <(int order, ResolvedScheduledMessage item)>[];

    for (var i = 0; i < messages.scheduled.length; i++) {
      final item = messages.scheduled[i];
      if (!item.delivery.showsHomeCard ||
          !item.matchesDepartment(departmentCode) ||
          !item.matchesDhakaDate(today)) {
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
      final aTargeted = a.$2.source.departments.isNotEmpty ? 0 : 1;
      final bTargeted = b.$2.source.departments.isNotEmpty ? 0 : 1;
      final deptCmp = aTargeted.compareTo(bTargeted);
      if (deptCmp != 0) return deptCmp;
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
        if (!item.delivery.showsNotification ||
            !item.matchesDepartment(departmentCode) ||
            !item.matchesDhakaDate(day)) {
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
      if (!item.delivery.showsNotification ||
          !item.matchesDepartment(departmentCode)) {
        continue;
      }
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
