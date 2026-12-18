/// Official AUST 2027 Holiday record from Office Order `Ref: AUST/H-01 (PT-4)/R-2430`.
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

  int get durationDays =>
      endDate.difference(startDate).inDays + 1;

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
}

/// Official AUST Holidays List for 2027 (`Ref: AUST/H-01 (PT-4)/R-2430`,
/// dated 18 November 2026).
abstract final class AustHolidayCalendar {
  static final List<AustHoliday> holidays2027 = <AustHoliday>[
    AustHoliday(
      id: 'h27_01',
      name: 'Shab-e-Meraj',
      startDate: DateTime(2027, 1, 6),
      endDate: DateTime(2027, 1, 6),
      dateLabel: '06 January 2027',
      dayLabel: 'Wednesday',
      monthShort: 'JAN',
      dayBadge: '06',
      subjectToMoon: true,
    ),
    AustHoliday(
      id: 'h27_02',
      name: 'Shab-e-Barat',
      startDate: DateTime(2027, 1, 24),
      endDate: DateTime(2027, 1, 24),
      dateLabel: '24 January 2027',
      dayLabel: 'Sunday',
      monthShort: 'JAN',
      dayBadge: '24',
      subjectToMoon: true,
    ),
    AustHoliday(
      id: 'h27_03',
      name: 'Sharaswati Puja',
      startDate: DateTime(2027, 2, 11),
      endDate: DateTime(2027, 2, 11),
      dateLabel: '11 February 2027',
      dayLabel: 'Thursday',
      monthShort: 'FEB',
      dayBadge: '11',
    ),
    AustHoliday(
      id: 'h27_04',
      name: 'Martyr Day & International Mother Language Day',
      startDate: DateTime(2027, 2, 21),
      endDate: DateTime(2027, 2, 21),
      dateLabel: '21 February 2027',
      dayLabel: 'Sunday',
      monthShort: 'FEB',
      dayBadge: '21',
    ),
    AustHoliday(
      id: 'h27_05',
      name: 'Jumatul Bidah',
      startDate: DateTime(2027, 3, 5),
      endDate: DateTime(2027, 3, 5),
      dateLabel: '05 March 2027',
      dayLabel: 'Friday',
      monthShort: 'MAR',
      dayBadge: '05',
      subjectToMoon: true,
    ),
    AustHoliday(
      id: 'h27_06',
      name: 'Shab-e-Quadar',
      startDate: DateTime(2027, 3, 7),
      endDate: DateTime(2027, 3, 7),
      dateLabel: '07 March 2027',
      dayLabel: 'Sunday',
      monthShort: 'MAR',
      dayBadge: '07',
      subjectToMoon: true,
    ),
    AustHoliday(
      id: 'h27_07',
      name: 'Eid-ul-Fitr',
      startDate: DateTime(2027, 3, 8),
      endDate: DateTime(2027, 3, 14),
      dateLabel: '08 – 14 March 2027',
      dayLabel: 'Monday – Sunday',
      monthShort: 'MAR',
      dayBadge: '08-14',
      subjectToMoon: true,
    ),
    AustHoliday(
      id: 'h27_08',
      name: 'Independence and National Day',
      startDate: DateTime(2027, 3, 26),
      endDate: DateTime(2027, 3, 26),
      dateLabel: '26 March 2027',
      dayLabel: 'Friday',
      monthShort: 'MAR',
      dayBadge: '26',
    ),
    AustHoliday(
      id: 'h27_09',
      name: "Bengali New Year's Day",
      startDate: DateTime(2027, 4, 14),
      endDate: DateTime(2027, 4, 14),
      dateLabel: '14 April 2027',
      dayLabel: 'Wednesday',
      monthShort: 'APR',
      dayBadge: '14',
    ),
    AustHoliday(
      id: 'h27_10',
      name: 'May Day',
      startDate: DateTime(2027, 5, 1),
      endDate: DateTime(2027, 5, 1),
      dateLabel: '01 May 2027',
      dayLabel: 'Saturday',
      monthShort: 'MAY',
      dayBadge: '01',
    ),
    AustHoliday(
      id: 'h27_11',
      name: 'Eid-ul-Azha & Bouddha Purnima',
      startDate: DateTime(2027, 5, 16),
      endDate: DateTime(2027, 5, 20),
      dateLabel: '16 – 20 May 2027',
      dayLabel: 'Sunday – Thursday',
      monthShort: 'MAY',
      dayBadge: '16-20',
      subjectToMoon: true,
    ),
    AustHoliday(
      id: 'h27_12',
      name: 'Ashura',
      startDate: DateTime(2027, 6, 16),
      endDate: DateTime(2027, 6, 16),
      dateLabel: '16 June 2027',
      dayLabel: 'Wednesday',
      monthShort: 'JUN',
      dayBadge: '16',
      subjectToMoon: true,
    ),
    AustHoliday(
      id: 'h27_13',
      name: 'July Mass Uprising Day (জুলাই গণঅভ্যুত্থান দিবস)',
      startDate: DateTime(2027, 8, 5),
      endDate: DateTime(2027, 8, 5),
      dateLabel: '05 August 2027',
      dayLabel: 'Thursday',
      monthShort: 'AUG',
      dayBadge: '05',
    ),
    AustHoliday(
      id: 'h27_14',
      name: 'Eid-e-Miladunnabi',
      startDate: DateTime(2027, 8, 15),
      endDate: DateTime(2027, 8, 15),
      dateLabel: '15 August 2027',
      dayLabel: 'Sunday',
      monthShort: 'AUG',
      dayBadge: '15',
      subjectToMoon: true,
    ),
    AustHoliday(
      id: 'h27_15',
      name: 'Janmastami',
      startDate: DateTime(2027, 8, 25),
      endDate: DateTime(2027, 8, 25),
      dateLabel: '25 August 2027',
      dayLabel: 'Wednesday',
      monthShort: 'AUG',
      dayBadge: '25',
    ),
    AustHoliday(
      id: 'h27_16',
      name: 'Durga Puja',
      startDate: DateTime(2027, 10, 10),
      endDate: DateTime(2027, 10, 12),
      dateLabel: '10 – 12 October 2027',
      dayLabel: 'Sunday – Tuesday',
      monthShort: 'OCT',
      dayBadge: '10-12',
    ),
    AustHoliday(
      id: 'h27_17',
      name: 'National Revolution and Solidarity Day (জাতীয় বিপ্লব ও সংহতি দিবস)',
      startDate: DateTime(2027, 11, 7),
      endDate: DateTime(2027, 11, 7),
      dateLabel: '07 November 2027',
      dayLabel: 'Sunday',
      monthShort: 'NOV',
      dayBadge: '07',
    ),
    AustHoliday(
      id: 'h27_18',
      name: 'Victory Day',
      startDate: DateTime(2027, 12, 16),
      endDate: DateTime(2027, 12, 16),
      dateLabel: '16 December 2027',
      dayLabel: 'Thursday',
      monthShort: 'DEC',
      dayBadge: '16',
    ),
    AustHoliday(
      id: 'h27_19',
      name: 'Christmas Day',
      startDate: DateTime(2027, 12, 25),
      endDate: DateTime(2027, 12, 25),
      dateLabel: '25 December 2027',
      dayLabel: 'Saturday',
      monthShort: 'DEC',
      dayBadge: '25',
    ),
    AustHoliday(
      id: 'h27_20',
      name: 'Shab-e-Meraj',
      startDate: DateTime(2027, 12, 26),
      endDate: DateTime(2027, 12, 26),
      dateLabel: '26 December 2027',
      dayLabel: 'Sunday',
      monthShort: 'DEC',
      dayBadge: '26',
    ),
  ];

  static List<AustHoliday> upcoming(DateTime now) {
    return holidays2027
        .where((h) => h.isUpcomingOrOngoingAt(now))
        .toList(growable: false);
  }

  static AustHoliday? nextHoliday(DateTime now) {
    final list = upcoming(now);
    return list.isEmpty ? null : list.first;
  }
}
