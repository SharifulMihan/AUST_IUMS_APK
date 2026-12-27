import 'dart:convert';

import 'package:timezone/data/latest_10y.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

enum ExamStatus { upcoming, ongoing, completed }

/// An official major exam or academic calendar milestone from AUST Office Order
/// `No. AUST/A-20 (Pt-2)/R-2429` (Spring 2026 Semester).
class AcademicExamEvent {
  const AcademicExamEvent({
    required this.id,
    required this.title,
    required this.shortTitle,
    required this.dateRangeLabel,
    required this.details,
    required this.startDate,
    required this.endDate,
    required this.isMajorExam,
  });

  static final tz.Location _dhaka = _loadDhaka();
  static final _explicitZone = RegExp(
    r'[Tt ].*(?:[zZ]|[+-][0-9]{2}(?::?[0-9]{2})?)$',
  );

  static tz.Location _loadDhaka() {
    tz_data.initializeTimeZones();
    return tz.getLocation('Asia/Dhaka');
  }

  static tz.TZDateTime? _parseDate(String raw) {
    final value = raw.trim();
    if (_explicitZone.hasMatch(value)) {
      final instant = DateTime.tryParse(value);
      return instant == null ? null : tz.TZDateTime.from(instant, _dhaka);
    }
    final wallTime = DateTime.tryParse(
      value.contains('T') || value.contains('t') || value.contains(' ')
          ? '${value}Z'
          : '${value}T00:00:00Z',
    );
    if (wallTime == null) return null;
    return tz.TZDateTime(
      _dhaka,
      wallTime.year,
      wallTime.month,
      wallTime.day,
      wallTime.hour,
      wallTime.minute,
      wallTime.second,
      wallTime.millisecond,
      wallTime.microsecond,
    );
  }

  static DateTime _calendarDay(DateTime date) {
    final local = tz.TZDateTime.from(date, _dhaka);
    return DateTime.utc(local.year, local.month, local.day);
  }

  final String id;
  final String title;
  final String shortTitle;
  final String dateRangeLabel;
  final String details;
  final DateTime startDate;
  final DateTime endDate;
  final bool isMajorExam;

  ExamStatus statusAt(DateTime now) {
    if (now.isBefore(startDate)) return ExamStatus.upcoming;
    if (!now.isAfter(endDate)) return ExamStatus.ongoing;
    return ExamStatus.completed;
  }

  Duration remainingBeforeStart(DateTime now) {
    final diff = startDate.difference(now);
    return diff.isNegative ? Duration.zero : diff;
  }

  int currentOngoingDay(DateTime now) {
    final startDay = _calendarDay(startDate);
    final today = _calendarDay(now);
    return today.difference(startDay).inDays + 1;
  }

  int get totalSpanDays {
    final startDay = _calendarDay(startDate);
    final endDay = _calendarDay(endDate);
    return endDay.difference(startDay).inDays + 1;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'title': title,
        'shortTitle': shortTitle,
        'dateRangeLabel': dateRangeLabel,
        'details': details,
        'startDate': startDate.toIso8601String(),
        'endDate': endDate.toIso8601String(),
        'isMajorExam': isMajorExam,
      };

  factory AcademicExamEvent.fromJson(Map<String, dynamic> json) {
    final start = _parseDate((json['startDate'] ?? '').toString());
    final end = _parseDate((json['endDate'] ?? '').toString());
    if (start == null || end == null) {
      throw const FormatException('Invalid AcademicExamEvent date');
    }
    final id = (json['id'] ?? '').toString().trim();
    final title = (json['title'] ?? '').toString().trim();
    if (id.isEmpty || title.isEmpty) {
      throw const FormatException('Missing AcademicExamEvent id/title');
    }
    return AcademicExamEvent(
      id: id,
      title: title,
      shortTitle: ((json['shortTitle'] ?? title).toString()).trim(),
      dateRangeLabel: (json['dateRangeLabel'] ?? '').toString().trim(),
      details: (json['details'] ?? '').toString().trim(),
      startDate: start,
      endDate: end,
      isMajorExam: json['isMajorExam'] == true,
    );
  }
}

/// Origin of a quiz item displayed in the countdown timeline.
enum QuizSource { private, shared, pinned }

/// A student's scheduled quiz countdown — either private (local only),
/// shared with their AUST section via Firestore, or a locally pinned snapshot.
class ScheduledQuiz {
  const ScheduledQuiz({
    required this.id,
    required this.subjectName,
    required this.dateTime,
    this.topic = '',
    this.room = '',
    this.source = QuizSource.private,
    this.remoteId,
    this.sectionKey,
    this.isMine = true,
    this.reportCount = 0,
    this.isPinned = false,
    this.wasRemovedByPoster = false,
    this.isPendingUpload = false,
  });

  final String id;
  final String subjectName;
  final DateTime dateTime;
  final String topic;
  final String room;
  final QuizSource source;
  final String? remoteId;
  final String? sectionKey;
  final bool isMine;
  final int reportCount;
  final bool isPinned;
  final bool wasRemovedByPoster;
  final bool isPendingUpload;

  bool get isShared => source != QuizSource.private;

  bool isUpcomingAt(DateTime now) => dateTime.isAfter(now);

  Duration remainingAt(DateTime now) {
    final diff = dateTime.difference(now);
    return diff.isNegative ? Duration.zero : diff;
  }

  ScheduledQuiz copyWith({
    String? id,
    String? subjectName,
    DateTime? dateTime,
    String? topic,
    String? room,
    QuizSource? source,
    String? remoteId,
    String? sectionKey,
    bool? isMine,
    int? reportCount,
    bool? isPinned,
    bool? wasRemovedByPoster,
    bool? isPendingUpload,
  }) {
    return ScheduledQuiz(
      id: id ?? this.id,
      subjectName: subjectName ?? this.subjectName,
      dateTime: dateTime ?? this.dateTime,
      topic: topic ?? this.topic,
      room: room ?? this.room,
      source: source ?? this.source,
      remoteId: remoteId ?? this.remoteId,
      sectionKey: sectionKey ?? this.sectionKey,
      isMine: isMine ?? this.isMine,
      reportCount: reportCount ?? this.reportCount,
      isPinned: isPinned ?? this.isPinned,
      wasRemovedByPoster: wasRemovedByPoster ?? this.wasRemovedByPoster,
      isPendingUpload: isPendingUpload ?? this.isPendingUpload,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'subjectName': subjectName,
    'dateTime': dateTime.toIso8601String(),
    'topic': topic,
    'room': room,
    'source': source.name,
    if (remoteId != null) 'remoteId': remoteId,
    if (sectionKey != null) 'sectionKey': sectionKey,
    'isMine': isMine,
    'reportCount': reportCount,
    'isPinned': isPinned,
    'wasRemovedByPoster': wasRemovedByPoster,
  };

  static QuizSource _parseSource(Object? raw) {
    final value = raw?.toString().trim().toLowerCase() ?? '';
    return switch (value) {
      'shared' => QuizSource.shared,
      'pinned' => QuizSource.pinned,
      _ => QuizSource.private,
    };
  }

  factory ScheduledQuiz.fromJson(Map<String, dynamic> json) {
    final source = _parseSource(json['source']);
    return ScheduledQuiz(
      id: (json['id'] as String?) ?? '',
      subjectName: (json['subjectName'] as String?) ?? 'Quiz',
      dateTime: DateTime.tryParse((json['dateTime'] as String?) ?? '') ??
          DateTime.now(),
      room: (json['room'] ?? '').toString(),
      topic: (json['topic'] as String?) ?? '',
      source: source,
      remoteId: (json['remoteId'] as String?)?.trim().isNotEmpty == true
          ? (json['remoteId'] as String).trim()
          : null,
      sectionKey: (json['sectionKey'] as String?)?.trim().isNotEmpty == true
          ? (json['sectionKey'] as String).trim()
          : null,
      isMine: json.containsKey('isMine')
          ? json['isMine'] == true
          : source == QuizSource.private,
      reportCount: json['reportCount'] is int ? json['reportCount'] as int : 0,
      isPinned: json['isPinned'] == true || source == QuizSource.pinned,
      wasRemovedByPoster: json['wasRemovedByPoster'] == true,
    );
  }

  static String encodeList(List<ScheduledQuiz> items) {
    return jsonEncode(items.map((e) => e.toJson()).toList(growable: false));
  }

  static List<ScheduledQuiz> decodeList(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const <ScheduledQuiz>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <ScheduledQuiz>[];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(ScheduledQuiz.fromJson)
          .where((q) => q.id.isNotEmpty && q.subjectName.trim().isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const <ScheduledQuiz>[];
    }
  }
}

/// Unified sorted timeline entry rendered on the Home page: either the active /
/// next major exam or a student's manually scheduled quiz.
sealed class HomeCountdownItem {
  const HomeCountdownItem({required this.sortDate});

  final DateTime sortDate;
}

class MajorExamCountdownItem extends HomeCountdownItem {
  MajorExamCountdownItem(this.exam) : super(sortDate: exam.startDate);

  final AcademicExamEvent exam;
}

class QuizCountdownItem extends HomeCountdownItem {
  QuizCountdownItem(this.quiz) : super(sortDate: quiz.dateTime);

  final ScheduledQuiz quiz;
}

/// Parsed academic calendar loaded from remote GitHub Pages JSON or the
/// bundled `assets/data/calendar_fallback.json` asset.
class AcademicCalendar {
  const AcademicCalendar({
    required this.termId,
    required this.termLabel,
    required this.events,
    this.officeOrderRef = '',
  });

  static const AcademicCalendar empty = AcademicCalendar(
    termId: '',
    termLabel: 'Academic Calendar',
    events: <AcademicExamEvent>[],
  );

  final String termId;
  final String termLabel;
  final String officeOrderRef;
  final List<AcademicExamEvent> events;

  List<AcademicExamEvent> get majorExams =>
      events.where((e) => e.isMajorExam).toList(growable: false);

  List<AcademicExamEvent> get milestones => events;

  AcademicExamEvent? nextMajorExam(DateTime now) {
    for (final exam in majorExams) {
      final status = exam.statusAt(now);
      if (status == ExamStatus.ongoing || status == ExamStatus.upcoming) {
        return exam;
      }
    }
    return null;
  }

  List<AcademicExamEvent> activeAndUpcomingMajorExams(DateTime now) {
    return majorExams
        .where((e) => e.statusAt(now) != ExamStatus.completed)
        .toList(growable: false);
  }

  List<HomeCountdownItem> buildHomeTimeline({
    required DateTime now,
    required List<ScheduledQuiz> quizzes,
  }) {
    final items = <HomeCountdownItem>[];
    final nextExam = nextMajorExam(now);
    if (nextExam != null) {
      items.add(MajorExamCountdownItem(nextExam));
    }
    for (final quiz in quizzes) {
      if (quiz.isUpcomingAt(now)) {
        items.add(QuizCountdownItem(quiz));
      }
    }
    items.sort((a, b) => a.sortDate.compareTo(b.sortDate));
    return items;
  }

  factory AcademicCalendar.fromJson(Map<String, dynamic> json) {
    final rawEvents = json['events'];
    if (rawEvents is! List) {
      throw const FormatException('AcademicCalendar missing events list');
    }
    final parsedEvents = rawEvents
        .whereType<Map>()
        .map(
          (e) => AcademicExamEvent.fromJson(
            e.map((k, v) => MapEntry(k.toString(), v)),
          ),
        )
        .toList(growable: false);
    if (parsedEvents.isEmpty) {
      throw const FormatException('AcademicCalendar events list is empty');
    }
    return AcademicCalendar(
      termId: (json['termId'] ?? '').toString().trim(),
      termLabel: (json['termLabel'] ?? 'Academic Calendar').toString().trim(),
      officeOrderRef: (json['officeOrderRef'] ?? '').toString().trim(),
      events: parsedEvents,
    );
  }

  factory AcademicCalendar.fromJsonString(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const FormatException('AcademicCalendar JSON must be an object');
    }
    return AcademicCalendar.fromJson(
      decoded.map((k, v) => MapEntry(k.toString(), v)),
    );
  }
}

/// Official AUST Spring 2026 Academic Calendar (`No. AUST/A-20 (Pt-2)/R-2429`),
/// kept as the synchronous in-memory default while [academicCalendarProvider]
/// resolves the remote/bundled JSON.
abstract final class AustAcademicCalendar {
  static final List<AcademicExamEvent> spring2026MajorExams =
      <AcademicExamEvent>[
    AcademicExamEvent(
      id: 'spring26_midterm',
      title: 'Midterm Examinations',
      shortTitle: 'Midterm Exam',
      dateRangeLabel: '31 Jan – 06 Feb 2027',
      details: '5 working days + Saturday · Spring 2026 Semester',
      startDate: DateTime(2027, 1, 31, 9, 0),
      endDate: DateTime(2027, 2, 6, 23, 59, 59),
      isMajorExam: true,
    ),
    AcademicExamEvent(
      id: 'spring26_final',
      title: 'Semester Final Examinations',
      shortTitle: 'Final Exam',
      dateRangeLabel: '18 Apr – 11 May 2027',
      details: '18 working days · All Undergraduate Programs',
      startDate: DateTime(2027, 4, 18, 9, 0),
      endDate: DateTime(2027, 5, 11, 23, 59, 59),
      isMajorExam: true,
    ),
  ];

  static final List<AcademicExamEvent> spring2026Milestones =
      <AcademicExamEvent>[
    AcademicExamEvent(
      id: 'spring26_midterm_break',
      title: 'Midterm Break',
      shortTitle: 'Midterm Break',
      dateRangeLabel: '22 Jan – 30 Jan 2027',
      details: '1 Week · Before Midterm Examinations',
      startDate: DateTime(2027, 1, 22, 0, 0),
      endDate: DateTime(2027, 1, 30, 23, 59, 59),
      isMajorExam: false,
    ),
    ...spring2026MajorExams,
    AcademicExamEvent(
      id: 'spring26_prep_leave',
      title: 'Preparatory Leave (PL)',
      shortTitle: 'Prep Leave',
      dateRangeLabel: '02 Apr – 17 Apr 2027',
      details: '2 Weeks · Study leave before Semester Final',
      startDate: DateTime(2027, 4, 2, 0, 0),
      endDate: DateTime(2027, 4, 17, 23, 59, 59),
      isMajorExam: false,
    ),
    AcademicExamEvent(
      id: 'spring26_result_pub',
      title: 'Final Result Publication',
      shortTitle: 'Result Publication',
      dateRangeLabel: 'Up to 24 May 2027',
      details: 'Publication of Spring 2026 Final Examination Results',
      startDate: DateTime(2027, 5, 24, 9, 0),
      endDate: DateTime(2027, 5, 24, 23, 59, 59),
      isMajorExam: false,
    ),
    AcademicExamEvent(
      id: 'fall26_classes_start',
      title: 'Fall 2026 Classes Begin',
      shortTitle: 'Fall 2026 Start',
      dateRangeLabel: '06 Jun 2027 (Sunday)',
      details: 'Next semester regular classes commence',
      startDate: DateTime(2027, 6, 6, 8, 0),
      endDate: DateTime(2027, 6, 6, 23, 59, 59),
      isMajorExam: false,
    ),
  ];

  static final AcademicCalendar defaultCalendar = AcademicCalendar(
    termId: 'spring2026',
    termLabel: 'Spring 2026',
    officeOrderRef: 'No. AUST/A-20 (Pt-2)/R-2429',
    events: spring2026Milestones,
  );

  static AcademicExamEvent? nextMajorExam(DateTime now) =>
      defaultCalendar.nextMajorExam(now);

  static List<AcademicExamEvent> activeAndUpcomingMajorExams(DateTime now) =>
      defaultCalendar.activeAndUpcomingMajorExams(now);

  static List<HomeCountdownItem> buildHomeTimeline({
    required DateTime now,
    required List<ScheduledQuiz> quizzes,
  }) =>
      defaultCalendar.buildHomeTimeline(now: now, quizzes: quizzes);
}
