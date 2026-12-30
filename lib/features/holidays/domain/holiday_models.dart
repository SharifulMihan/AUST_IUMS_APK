import 'dart:convert';

/// Official AUST Holiday record (e.g. Office Order `Ref: AUST/H-01 (PT-4)/R-2430`).
class AustHoliday {
  const AustHoliday({
    required this.id,
    required this.name,
    required this.startDate,
    required this.endDate,
    required this.dateLabel,
    required this.dayLabel,
    required this.monthShort,
    required this.dayBadge,
    this.subjectToMoon = false,
  });

  final String id;
  final String name;
  final DateTime startDate;
  final DateTime endDate;
  final String dateLabel;
  final String dayLabel;
  final String monthShort;
  final String dayBadge;
  final bool subjectToMoon;

  int get durationDays => endDate.difference(startDate).inDays + 1;

  bool isOngoingOn(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final start = DateTime(startDate.year, startDate.month, startDate.day);
    final end = DateTime(endDate.year, endDate.month, endDate.day);
    return !today.isBefore(start) && !today.isAfter(end);
  }

  bool isUpcomingOrOngoingAt(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final end = DateTime(endDate.year, endDate.month, endDate.day);
    return !today.isAfter(end);
  }

  int daysUntil(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final start = DateTime(startDate.year, startDate.month, startDate.day);
    final diff = start.difference(today).inDays;
    return diff < 0 ? 0 : diff;
  }

  factory AustHoliday.fromJson(Map<String, dynamic> json) {
    final start = DateTime.tryParse((json['startDate'] ?? '').toString());
    final end = DateTime.tryParse((json['endDate'] ?? '').toString());
    if (start == null || end == null) {
      throw const FormatException('Invalid AustHoliday date');
    }
    final id = (json['id'] ?? '').toString().trim();
    final name = (json['name'] ?? '').toString().trim();
    if (id.isEmpty || name.isEmpty) {
      throw const FormatException('Missing AustHoliday id/name');
    }
    return AustHoliday(
      id: id,
      name: name,
      startDate: DateTime(start.year, start.month, start.day),
      endDate: DateTime(end.year, end.month, end.day),
      dateLabel: (json['dateLabel'] ?? '').toString().trim(),
      dayLabel: (json['dayLabel'] ?? '').toString().trim(),
      monthShort: (json['monthShort'] ?? '').toString().trim(),
      dayBadge: (json['dayBadge'] ?? '').toString().trim(),
      subjectToMoon: json['subjectToMoon'] == true,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'startDate': _isoDate(startDate),
        'endDate': _isoDate(endDate),
        'dateLabel': dateLabel,
        'dayLabel': dayLabel,
        'monthShort': monthShort,
        'dayBadge': dayBadge,
        'subjectToMoon': subjectToMoon,
      };

  static String _isoDate(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
}

/// Holiday calendar from the verified offline release.
class HolidayCalendar {
  const HolidayCalendar({
    required this.year,
    required this.title,
    required this.holidays,
    this.officeOrderRef = '',
  });

  static const HolidayCalendar empty = HolidayCalendar(
    year: 0,
    title: 'AUST Holidays',
    holidays: <AustHoliday>[],
  );

  final int year;
  final String title;
  final String officeOrderRef;
  final List<AustHoliday> holidays;

  List<AustHoliday> upcoming(DateTime now) {
    return holidays
        .where((h) => h.isUpcomingOrOngoingAt(now))
        .toList(growable: false);
  }

  AustHoliday? nextHoliday(DateTime now) {
    final list = upcoming(now);
    return list.isEmpty ? null : list.first;
  }

  factory HolidayCalendar.fromJson(Map<String, dynamic> json) {
    final rawHolidays = json['holidays'];
    if (rawHolidays is! List) {
      throw const FormatException('HolidayCalendar missing holidays list');
    }
    final parsed = rawHolidays
        .whereType<Map>()
        .map(
          (e) => AustHoliday.fromJson(
            e.map((k, v) => MapEntry(k.toString(), v)),
          ),
        )
        .toList(growable: false);
    if (parsed.isEmpty) {
      throw const FormatException('HolidayCalendar holidays list is empty');
    }
    final yr = json['year'] is int
        ? json['year'] as int
        : int.tryParse((json['year'] ?? '').toString()) ??
            parsed.first.startDate.year;
    return HolidayCalendar(
      year: yr,
      title: (json['title'] ?? 'AUST Holidays $yr').toString().trim(),
      officeOrderRef: (json['officeOrderRef'] ?? '').toString().trim(),
      holidays: parsed,
    );
  }

  factory HolidayCalendar.fromJsonString(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const FormatException('HolidayCalendar JSON must be an object');
    }
    return HolidayCalendar.fromJson(
      decoded.map((k, v) => MapEntry(k.toString(), v)),
    );
  }
}
