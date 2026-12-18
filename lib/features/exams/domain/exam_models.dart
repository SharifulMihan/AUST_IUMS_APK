import 'dart:convert';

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
    final startDay = DateTime(startDate.year, startDate.month, startDate.day);
    final today = DateTime(now.year, now.month, now.day);
    return today.difference(startDay).inDays + 1;
  }

  int get totalSpanDays {
    final startDay = DateTime(startDate.year, startDate.month, startDate.day);
    final endDay = DateTime(endDate.year, endDate.month, endDate.day);
    return endDay.difference(startDay).inDays + 1;
  }
}

/// A student's manually scheduled quiz countdown stored strictly in local device
/// storage per student account.
class ScheduledQuiz {
  const ScheduledQuiz({
    required this.id,
    required this.subjectName,
    required this.dateTime,
    this.topic = '',
  });

  final String id;
  final String subjectName;
  final DateTime dateTime;
  final String topic;

  bool isUpcomingAt(DateTime now) => dateTime.isAfter(now);

  Duration remainingAt(DateTime now) {
    final diff = dateTime.difference(now);
    return diff.isNegative ? Duration.zero : diff;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'subjectName': subjectName,
        'dateTime': dateTime.toIso8601String(),
        'topic': topic,
      };

  factory ScheduledQuiz.fromJson(Map<String, dynamic> json) {
    return ScheduledQuiz(
      id: (json['id'] as String?) ?? '',
      subjectName: (json['subjectName'] as String?) ?? 'Quiz',
      dateTime: DateTime.tryParse((json['dateTime'] as String?) ?? '') ??
          DateTime.now(),
      topic: (json['topic'] as String?) ?? '',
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

/// Official AUST Spring 2026 Academic Calendar (`No. AUST/A-20 (Pt-2)/R-2429`).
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

  /// Returns the currently ongoing major exam, or otherwise the nearest
  /// upcoming major exam (Midterm -> then Semester Final).
  static AcademicExamEvent? nextMajorExam(DateTime now) {
    for (final exam in spring2026MajorExams) {
      final status = exam.statusAt(now);
      if (status == ExamStatus.ongoing || status == ExamStatus.upcoming) {
        return exam;
      }
    }
    return null;
  }

  /// Returns all ongoing or upcoming major exams in chronological order.
  static List<AcademicExamEvent> activeAndUpcomingMajorExams(DateTime now) {
    return spring2026MajorExams
        .where((e) => e.statusAt(now) != ExamStatus.completed)
        .toList(growable: false);
  }

  /// Builds the chronologically sorted Home countdown feed:
  /// - Quizzes before the next major exam appear ABOVE it
  /// - Quizzes after the next major exam appear BELOW it
  /// - Past quizzes (already elapsed) are omitted from Home automatically
  static List<HomeCountdownItem> buildHomeTimeline({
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
}
