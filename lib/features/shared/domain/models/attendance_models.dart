import '../../../../core/utils/json_parse.dart';

class CourseAttendance {
  const CourseAttendance({
    required this.courseCode,
    required this.courseTitle,
    required this.attended,
    required this.total,
    required this.colorIndex,
  });

  final String courseCode;
  final String courseTitle;
  final int attended;
  final int total;
  final int colorIndex;

  double get percentage {
    if (total <= 0) return 100.0;
    return (attended / total) * 100.0;
  }

  bool get isEligible => percentage >= 75.0;

  /// Number of consecutive classes needed to reach 75% attendance.
  ///
  /// Solves `(attended + x) / (total + x) >= 0.75` => `x >= 3*total - 4*attended`.
  int get classesNeededFor75Percent {
    if (total <= 0) return 0;
    if (attended * 100 >= total * 75) return 0;
    final needed = ((0.75 * total - attended) / 0.25).ceil();
    return needed < 0 ? 0 : needed;
  }

  factory CourseAttendance.fromJson(Map<String, dynamic> json) {
    return CourseAttendance(
      courseCode: JsonParse.asString(json['courseCode'], fallback: 'COURSE'),
      courseTitle: JsonParse.asString(
        json['courseTitle'],
        fallback: 'Course Attendance',
      ),
      attended: JsonParse.asInt(json['attended']),
      total: JsonParse.asInt(json['total']),
      colorIndex: JsonParse.asInt(json['colorIndex']),
    );
  }
}
