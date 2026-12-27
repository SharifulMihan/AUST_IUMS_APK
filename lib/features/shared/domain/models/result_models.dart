import '../../../../core/utils/json_parse.dart';

class CourseGrade {
  const CourseGrade({
    required this.courseCode,
    required this.courseTitle,
    required this.credits,
    required this.gradeLetter,
    required this.gradePoint,
  });

  final String courseCode;
  final String courseTitle;
  final double credits;
  final String gradeLetter;
  final double gradePoint;

  bool get hasPublishedGrade =>
      CgpaCalculator.isPublishedGrade(gradeLetter) && credits > 0;

  double get effectiveGradePoint =>
      gradePoint > 0 ? gradePoint : CgpaCalculator.gradePointForLetter(gradeLetter);

  Map<String, dynamic> toJson() => <String, dynamic>{
        'courseCode': courseCode,
        'courseTitle': courseTitle,
        'credits': credits,
        'gradeLetter': gradeLetter,
        'gradePoint': gradePoint,
      };

  factory CourseGrade.fromJson(Map<String, dynamic> json) {
    final clearance = JsonParse.asMap(json['clearance']);
    final clearanceLetter = JsonParse.asString(clearance['letterGrade']);

    final rawLetter = clearanceLetter.isNotEmpty
        ? clearanceLetter
        : JsonParse.asString(
            json['letterGrade'] ?? json['gradeLetter'] ?? json['grade'],
            fallback: 'N/A',
          );

    final rawGp = clearanceLetter.isNotEmpty && clearance['gradePoint'] != null
        ? clearance['gradePoint']
        : (json['gradePoint'] ?? json['gp']);

    final parsedGp = JsonParse.asDouble(rawGp, fallback: 0.0);
    final resolvedGp = parsedGp > 0
        ? parsedGp
        : (CgpaCalculator.isPublishedGrade(rawLetter)
            ? CgpaCalculator.gradePointForLetter(rawLetter)
            : 0.0);

    return CourseGrade(
      courseCode: JsonParse.asString(
        json['no'] ?? json['courseCode'] ?? json['courseNo'],
        fallback: 'COURSE',
      ),
      courseTitle: JsonParse.asString(
        json['title'] ?? json['courseTitle'] ?? json['courseName'],
        fallback: 'Untitled Course',
      ),
      credits: JsonParse.asDouble(
        json['crhr'] ?? json['credits'] ?? json['credit'],
        fallback: 0.0,
      ),
      gradeLetter: rawLetter,
      gradePoint: resolvedGp,
    );
  }
}

class SemesterResult {
  const SemesterResult({
    required this.semesterName,
    required this.shortLabel,
    required this.gpa,
    required this.cumulativeCgpa,
    required this.credits,
    required this.courses,
    this.semesterIdNumber = 0,
    this.cumulativeCredits = 0,
    this.year = 0,
    this.semester = 0,
    this.allCoursesGraded = false,
    this.isCalculatedLocally = false,
  });

  final String semesterName;
  final String shortLabel;
  final double gpa;
  final double cumulativeCgpa;
  final double credits;
  final List<CourseGrade> courses;
  final int semesterIdNumber;
  final double cumulativeCredits;
  final int year;
  final int semester;
  final bool allCoursesGraded;
  final bool isCalculatedLocally;

  SemesterResult copyWith({
    double? gpa,
    double? cumulativeCgpa,
    double? credits,
    double? cumulativeCredits,
    bool? allCoursesGraded,
    bool? isCalculatedLocally,
  }) {
    return SemesterResult(
      semesterName: semesterName,
      shortLabel: shortLabel,
      gpa: gpa ?? this.gpa,
      cumulativeCgpa: cumulativeCgpa ?? this.cumulativeCgpa,
      credits: credits ?? this.credits,
      courses: courses,
      semesterIdNumber: semesterIdNumber,
      cumulativeCredits: cumulativeCredits ?? this.cumulativeCredits,
      year: year,
      semester: semester,
      allCoursesGraded: allCoursesGraded ?? this.allCoursesGraded,
      isCalculatedLocally: isCalculatedLocally ?? this.isCalculatedLocally,
    );
  }

  static String _buildShortLabel(Map<String, dynamic> json, String semName) {
    final explicit = JsonParse.asString(json['shortLabel']);
    if (explicit.isNotEmpty) return explicit;

    final year = JsonParse.asInt(json['year']);
    final sem = JsonParse.asInt(json['semester']);
    if (year > 0 && sem > 0) return '$year-$sem';

    final parts = semName
        .replaceAll(',', ' ')
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.length >= 2) {
      final term = parts.first.length >= 2
          ? parts.first.substring(0, 2)
          : parts.first;
      final yr = parts.last.length >= 2
          ? parts.last.substring(parts.last.length - 2)
          : parts.last;
      return "$term'$yr";
    }
    return semName.length > 6 ? semName.substring(0, 6) : semName;
  }

  factory SemesterResult.fromJson(Map<String, dynamic> json) {
    final regular = JsonParse.asMapList(json['regular']);
    final carry = JsonParse.asMapList(json['carry']);
    final genericCourses = JsonParse.asMapList(json['courses']);
    final combinedRaw = <Map<String, dynamic>>[
      ...genericCourses,
      ...regular,
      ...carry,
    ];
    final courseList =
        combinedRaw.map(CourseGrade.fromJson).toList(growable: false);

    final semName = JsonParse.asString(
      json['semesterName'],
      fallback: 'Semester',
    );
    final year = JsonParse.asInt(json['year']);
    final sem = JsonParse.asInt(json['semester']);
    final displaySemName = (year > 0 &&
            sem > 0 &&
            !semName.contains('Year') &&
            !semName.startsWith('$year.$sem'))
        ? '$year.$sem · $semName'
        : semName;

    final allGraded = json.containsKey('allCoursesGraded')
        ? JsonParse.asBool(json['allCoursesGraded'])
        : (courseList.isNotEmpty &&
            courseList.every((c) => c.hasPublishedGrade));

    return SemesterResult(
      semesterName: displaySemName,
      shortLabel: _buildShortLabel(json, semName),
      gpa: JsonParse.asDouble(json['gpa']),
      cumulativeCgpa: JsonParse.asDouble(
        json['cgpa'] ?? json['cumulativeCgpa'],
      ),
      credits: JsonParse.asDouble(json['semesterCrHr'] ?? json['credits']),
      cumulativeCredits: JsonParse.asDouble(
        json['cumulativeCrHr'] ?? json['cumulativeCredits'],
      ),
      semesterIdNumber: JsonParse.asInt(
        json['semesterIdNumber'] ?? json['semesterId'],
      ),
      year: year,
      semester: sem,
      allCoursesGraded: allGraded,
      isCalculatedLocally: JsonParse.asBool(json['isCalculatedLocally']),
      courses: courseList,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'semesterName': semesterName,
        'shortLabel': shortLabel,
        'gpa': gpa,
        'cumulativeCgpa': cumulativeCgpa,
        'credits': credits,
        'cumulativeCredits': cumulativeCredits,
        'semesterIdNumber': semesterIdNumber,
        'year': year,
        'semester': semester,
        'allCoursesGraded': allCoursesGraded,
        'isCalculatedLocally': isCalculatedLocally,
        'courses': courses.map((c) => c.toJson()).toList(growable: false),
      };
}

class AcademicResults {
  const AcademicResults({
    required this.cgpa,
    required this.completedCredits,
    required this.totalCredits,
    required this.standing,
    required this.semesters,
  });

  final double cgpa;
  final double completedCredits;
  final double totalCredits;
  final String standing;
  final List<SemesterResult> semesters;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'cgpa': cgpa,
        'completedCredits': completedCredits,
        'totalCredits': totalCredits,
        'standing': standing,
        'semesters': semesters.map((s) => s.toJson()).toList(growable: false),
      };

  factory AcademicResults.fromJson(Map<String, dynamic> json) {
    final semesters = JsonParse.asMapList(json['semesters'])
        .map(SemesterResult.fromJson)
        .toList(growable: false);
    return AcademicResults(
      cgpa: JsonParse.asDouble(json['cgpa']),
      completedCredits: JsonParse.asDouble(json['completedCredits']),
      totalCredits: JsonParse.asDouble(json['totalCredits'], fallback: 160),
      standing: JsonParse.asString(
        json['standing'],
        fallback: 'Active Student',
      ),
      semesters: semesters,
    );
  }
}

class PlannedCourse {
  const PlannedCourse({
    required this.title,
    required this.credits,
    required this.targetGradePoint,
  });

  final String title;
  final double credits;
  final double targetGradePoint;
}

/// Pure AUST grading scale, GPA/CGPA fallback calculator, and What-If simulator.
abstract final class CgpaCalculator {
  static const Map<String, double> austScale = <String, double>{
    'A+': 4.00,
    'A': 3.75,
    'A-': 3.50,
    'B+': 3.25,
    'B': 3.00,
    'B-': 2.75,
    'C+': 2.50,
    'C': 2.25,
    'D': 2.00,
    'F': 0.00,
  };

  /// Required weighted average on new credits, before rounding for display.
  static ({double? average, double maximum, String? uniformGrade}) solveGoal({
    required double currentCgpa,
    required double completedCredits,
    required double target,
    required double remaining,
    double ceiling = 4,
  }) {
    if (![
          currentCgpa,
          completedCredits,
          target,
          remaining,
          ceiling,
        ].every((v) => v.isFinite) ||
        currentCgpa < 0 ||
        currentCgpa > 4 ||
        completedCredits < 0 ||
        target < 0 ||
        target > 4 ||
        remaining < 0 ||
        !austScale.values.contains(ceiling) ||
        !(completedCredits * 4 + remaining * 4).isFinite ||
        completedCredits + remaining <= 0) {
      throw const FormatException('Check your CGPA and credit values.');
    }
    final total = completedCredits + remaining;
    final points = currentCgpa * completedCredits;
    final maximum = (points + remaining * ceiling) / total;
    if (target > maximum + 1e-10) {
      return (average: null, maximum: maximum, uniformGrade: null);
    }
    final required = remaining == 0
        ? 0.0
        : ((target * total - points) / remaining)
              .clamp(0.0, ceiling)
              .toDouble();
    final letter = austScale.entries
        .lastWhere((g) => g.value + 1e-10 >= required)
        .key;
    return (average: required, maximum: maximum, uniformGrade: letter);
  }

  static bool isPublishedGrade(String letter) {
    return austScale.containsKey(letter.trim().toUpperCase());
  }

  static double gradePointForLetter(String letter) {
    return austScale[letter.trim().toUpperCase()] ?? 0.0;
  }

  /// Computes a chronological sort key (`YYYY * 10 + termWeight`, where
  /// Spring = 1, Summer = 2, Fall = 3) so AUST numeric IDs like `11012026`
  /// (Spring 2026) properly sort after `11022025` (Fall 2025).
  static int semesterChronologicalSortKey(SemesterResult sem) {
    if (sem.semesterIdNumber > 0) {
      final id = sem.semesterIdNumber.toString();
      if (id.length >= 6) {
        final tail4 = int.tryParse(id.substring(id.length - 4));
        if (tail4 != null && tail4 >= 2015 && tail4 <= 2040) {
          final codeDigit = id[id.length - 5];
          final termWeight = codeDigit == '2' ? 3 : 1;
          return tail4 * 10 + termWeight;
        }
        final head4 = int.tryParse(id.substring(0, 4));
        if (head4 != null && head4 >= 2015 && head4 <= 2040) {
          final suffix = id.substring(4);
          final termWeight = suffix.endsWith('2') ? 3 : 1;
          return head4 * 10 + termWeight;
        }
      }
    }

    final name = sem.semesterName.toLowerCase();
    final yearMatch = RegExp(r'(20\d{2})').firstMatch(name);
    if (yearMatch != null) {
      final year = int.tryParse(yearMatch.group(1)!) ?? 0;
      if (year >= 2015 && year <= 2040) {
        final termWeight = name.contains('fall')
            ? 3
            : name.contains('summer')
                ? 2
                : name.contains('spring')
                    ? 1
                    : 0;
        if (termWeight > 0) {
          return year * 10 + termWeight;
        }
      }
    }

    return 0;
  }

  /// Calculates missing semester GPA, cumulative CGPA, and earned credits when
  /// course grades are published on IUMS before official semester finalization.
  ///
  /// Returns semesters sorted newest-first.
  static List<SemesterResult> enrichSemesters(List<SemesterResult> input) {
    if (input.isEmpty) return const <SemesterResult>[];

    // Sort oldest -> newest chronologically.
    final chronological = List<SemesterResult>.from(input)
      ..sort((a, b) {
        final aKey = semesterChronologicalSortKey(a);
        final bKey = semesterChronologicalSortKey(b);
        if (aKey > 0 && bKey > 0 && aKey != bKey) {
          return aKey.compareTo(bKey);
        }
        if (a.year != b.year) return a.year.compareTo(b.year);
        if (a.semester != b.semester) return a.semester.compareTo(b.semester);
        return a.semesterIdNumber.compareTo(b.semesterIdNumber);
      });

    var runningGradedCredits = 0.0;
    var runningQualityPoints = 0.0;
    var runningEarnedCredits = 0.0;
    // Track latest graded attempt per normalized course code so retakes/carry
    // courses replace prior attempts instead of double-counting credits.
    final latestAttemptByCode = <String, CourseGrade>{};

    final enriched = <SemesterResult>[];

    for (final sem in chronological) {
      final gradedCourses =
          sem.courses.where((c) => c.hasPublishedGrade).toList(growable: false);
      final allGraded = sem.courses.isNotEmpty &&
          gradedCourses.length == sem.courses.length;

      final courseGradedCredits = gradedCourses.fold<double>(
        0.0,
        (sum, c) => sum + c.credits,
      );
      final courseEarnedCredits = gradedCourses.fold<double>(
        0.0,
        (sum, c) => sum + (c.gradePoint > 0 ? c.credits : 0.0),
      );
      final courseQualityPoints = gradedCourses.fold<double>(
        0.0,
        (sum, c) => sum + (c.credits * c.gradePoint),
      );

      final computedGpa = courseGradedCredits > 0
          ? (courseQualityPoints / courseGradedCredits)
          : 0.0;

      final effectiveCredits = sem.credits > 0
          ? sem.credits
          : (courseEarnedCredits > 0
              ? courseEarnedCredits
              : courseGradedCredits);
      final effectiveGpa = sem.gpa > 0 ? sem.gpa : computedGpa;

      if (sem.cumulativeCgpa > 0 && sem.cumulativeCredits > 0) {
        runningGradedCredits = sem.cumulativeCredits;
        runningQualityPoints = sem.cumulativeCredits * sem.cumulativeCgpa;
        runningEarnedCredits = sem.cumulativeCredits;
        for (final course in gradedCourses) {
          final codeKey = course.courseCode
              .trim()
              .toUpperCase()
              .replaceAll(RegExp(r'\s+'), '');
          if (codeKey.isNotEmpty) {
            latestAttemptByCode[codeKey] = course;
          }
        }
      } else {
        for (final course in gradedCourses) {
          if (course.credits <= 0) continue;
          final codeKey = course.courseCode
              .trim()
              .toUpperCase()
              .replaceAll(RegExp(r'\s+'), '');
          final prior = codeKey.isNotEmpty ? latestAttemptByCode[codeKey] : null;
          if (prior != null && prior.credits > 0 && prior.gradePoint > 0) {
            runningGradedCredits =
                (runningGradedCredits - prior.credits).clamp(0.0, double.infinity);
            runningEarnedCredits =
                (runningEarnedCredits - prior.credits).clamp(0.0, double.infinity);
            runningQualityPoints =
                (runningQualityPoints - (prior.credits * prior.gradePoint))
                    .clamp(0.0, double.infinity);
          }
          if (course.gradePoint > 0) {
            runningGradedCredits += course.credits;
            runningEarnedCredits += course.credits;
            runningQualityPoints += course.credits * course.gradePoint;
          }
          if (codeKey.isNotEmpty) {
            latestAttemptByCode[codeKey] = course;
          }
        }
        if (gradedCourses.isEmpty && effectiveCredits > 0 && effectiveGpa > 0) {
          runningGradedCredits += effectiveCredits;
          runningQualityPoints += effectiveCredits * effectiveGpa;
          runningEarnedCredits += effectiveCredits;
        }
      }

      final computedCgpa = runningGradedCredits > 0
          ? (runningQualityPoints / runningGradedCredits)
          : 0.0;

      final effectiveCumCgpa =
          sem.cumulativeCgpa > 0 ? sem.cumulativeCgpa : computedCgpa;
      final effectiveCumCredits = sem.cumulativeCredits > 0
          ? sem.cumulativeCredits
          : runningEarnedCredits;

      final calculatedLocally =
          (sem.gpa <= 0 || sem.cumulativeCgpa <= 0 || sem.credits <= 0) &&
              gradedCourses.isNotEmpty;

      enriched.add(
        sem.copyWith(
          gpa: effectiveGpa,
          cumulativeCgpa: effectiveCumCgpa,
          credits: effectiveCredits,
          cumulativeCredits: effectiveCumCredits,
          allCoursesGraded: allGraded,
          isCalculatedLocally: calculatedLocally,
        ),
      );
    }

    return enriched.reversed.toList(growable: false);
  }

  static double semesterGpa(List<PlannedCourse> courses) {
    var totalCredits = 0.0;
    var totalPoints = 0.0;
    for (final course in courses) {
      if (course.credits <= 0) continue;
      totalCredits += course.credits;
      totalPoints += course.credits * course.targetGradePoint.clamp(0.0, 4.0);
    }
    if (totalCredits <= 0) return 0.0;
    return totalPoints / totalCredits;
  }

  static String nearestLetterForGradePoint(double gp) {
    if (gp <= 0) return 'A';
    var bestLetter = 'A';
    var bestDiff = double.infinity;
    austScale.forEach((letter, value) {
      final diff = (value - gp).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        bestLetter = letter;
      }
    });
    return bestLetter;
  }

  static double projectCgpa({
    required double currentCgpa,
    required double completedCredits,
    required List<PlannedCourse> plannedCourses,
  }) {
    final safeCompleted = completedCredits < 0 ? 0.0 : completedCredits;
    final currentPoints = currentCgpa.clamp(0.0, 4.0) * safeCompleted;

    var addedCredits = 0.0;
    var addedPoints = 0.0;
    for (final course in plannedCourses) {
      if (course.credits <= 0) continue;
      addedCredits += course.credits;
      addedPoints += course.credits * course.targetGradePoint.clamp(0.0, 4.0);
    }

    final totalCredits = safeCompleted + addedCredits;
    if (totalCredits <= 0) return 0.0;
    return (currentPoints + addedPoints) / totalCredits;
  }

  /// Recalculates CGPA when editing one or more grades from the immediate
  /// previous semester instead of appending duplicate credits on top.
  static double recalculateCgpaReplacingSemester({
    required double currentCgpa,
    required double completedCredits,
    required List<PlannedCourse> originalSemesterCourses,
    required List<PlannedCourse> editedSemesterCourses,
  }) {
    final safeCompleted = completedCredits < 0 ? 0.0 : completedCredits;
    final currentPoints = currentCgpa.clamp(0.0, 4.0) * safeCompleted;

    var origEarnedCredits = 0.0;
    var origQualityPoints = 0.0;
    for (final c in originalSemesterCourses) {
      if (c.credits <= 0 || c.targetGradePoint <= 0) continue;
      origEarnedCredits += c.credits;
      origQualityPoints += c.credits * c.targetGradePoint.clamp(0.0, 4.0);
    }

    final priorCredits = (safeCompleted - origEarnedCredits).clamp(0.0, double.infinity);
    final priorPoints = (currentPoints - origQualityPoints).clamp(0.0, double.infinity);

    var editedCredits = 0.0;
    var editedPoints = 0.0;
    for (var i = 0; i < editedSemesterCourses.length; i++) {
      final edited = editedSemesterCourses[i];
      if (edited.credits <= 0) continue;
      final gp = edited.targetGradePoint.clamp(0.0, 4.0);
      if (gp > 0) {
        editedCredits += edited.credits;
        editedPoints += edited.credits * gp;
      } else {
        final orig = i < originalSemesterCourses.length
            ? originalSemesterCourses[i]
            : null;
        final wasPassingOrNew = orig == null || orig.targetGradePoint > 0;
        if (wasPassingOrNew) {
          editedCredits += edited.credits;
        }
      }
    }

    final totalCredits = priorCredits + editedCredits;
    if (totalCredits <= 0) return 0.0;
    return ((priorPoints + editedPoints) / totalCredits).clamp(0.0, 4.0);
  }
}
