import '../../../../core/utils/json_parse.dart';

class StudentProfile {
  const StudentProfile({
    required this.id,
    required this.name,
    required this.shortName,
    required this.department,
    required this.program,
    required this.yearSemester,
    required this.section,
    required this.advisor,
    required this.email,
    required this.phone,
    required this.bloodGroup,
    required this.batch,
    required this.cgpa,
    required this.cgpaDelta,
    required this.completedCredits,
    required this.totalCredits,
    required this.standing,
    this.year = 0,
    this.academicSemester = 0,
    this.programId = '',
    this.theorySection = '',
  });

  final String id;
  final String name;
  final String shortName;
  final String department;
  final String program;
  final String yearSemester;
  final String section;
  final String advisor;
  final String email;
  final String phone;
  final String bloodGroup;
  final String batch;
  final double cgpa;
  final double cgpaDelta;
  final double completedCredits;
  final double totalCredits;
  final String standing;
  final int year;
  final int academicSemester;
  final String programId;
  final String theorySection;

  double get creditCompletionRatio =>
      totalCredits <= 0 ? 0 : (completedCredits / totalCredits).clamp(0.0, 1.0);

  String get initials {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'ST';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  StudentProfile copyWith({
    String? program,
    double? cgpa,
    double? cgpaDelta,
    double? completedCredits,
    double? totalCredits,
    String? standing,
    String? batch,
    int? year,
    int? academicSemester,
    String? yearSemester,
    String? programId,
    String? theorySection,
  }) {
    return StudentProfile(
      id: id,
      name: name,
      shortName: shortName,
      department: department,
      program: program ?? this.program,
      yearSemester: yearSemester ?? this.yearSemester,
      section: section,
      advisor: advisor,
      email: email,
      phone: phone,
      bloodGroup: bloodGroup,
      batch: batch ?? this.batch,
      cgpa: cgpa ?? this.cgpa,
      cgpaDelta: cgpaDelta ?? this.cgpaDelta,
      completedCredits: completedCredits ?? this.completedCredits,
      totalCredits: totalCredits ?? this.totalCredits,
      standing: standing ?? this.standing,
      year: year ?? this.year,
      academicSemester: academicSemester ?? this.academicSemester,
      programId: programId ?? this.programId,
      theorySection: theorySection ?? this.theorySection,
    );
  }

  /// Advances an AUST semester label when all courses of the previous term
  /// have published results (e.g., `Fall, 2025` -> `Spring, 2026`).
  static String nextAcademicTerm(String current) {
    final trimmed = current.trim();
    final yearMatch = RegExp(r'(20\d{2})').firstMatch(trimmed);
    if (yearMatch == null) return 'Spring, 2026';
    final yr = int.tryParse(yearMatch.group(1)!) ?? 2025;
    final lower = trimmed.toLowerCase();
    if (lower.contains('fall')) {
      return 'Spring, ${yr + 1}';
    }
    if (lower.contains('spring')) {
      return 'Fall, $yr';
    }
    return 'Spring, 2026';
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'shortName': shortName,
        'department': department,
        'program': program,
        'yearSemester': yearSemester,
        'section': section,
        'advisor': advisor,
        'email': email,
        'phone': phone,
        'bloodGroup': bloodGroup,
        'batch': batch,
        'cgpa': cgpa,
        'cgpaDelta': cgpaDelta,
        'completedCredits': completedCredits,
        'totalCredits': totalCredits,
        'standing': standing,
        'year': year,
        'academicSemester': academicSemester,
        'programId': programId,
        'theorySection': theorySection,
      };

  static String formatYearSemester(int year, int semester) {
    if (year <= 0 || semester <= 0) return 'Active Student';
    return '${_ordinal(year)} Year · ${_ordinal(semester)} Semester';
  }

  static String _ordinal(int n) {
    return switch (n) {
      1 => '1st',
      2 => '2nd',
      3 => '3rd',
      _ => '${n}th',
    };
  }

  /// Returns `true` when [value] is null, empty, or a placeholder token such
  /// as `"-"`, `"—"`, `"N/A"`, `"NA"`, `"null"`, or `"none"`.
  static bool isBlankOrPlaceholder(Object? value) {
    if (value == null) return true;
    final clean = value.toString().trim().toLowerCase();
    return clean.isEmpty ||
        clean == '-' ||
        clean == '—' ||
        clean == 'n/a' ||
        clean == 'na' ||
        clean == 'null' ||
        clean == 'none';
  }

  factory StudentProfile.fromJson(Map<String, dynamic> json) {
    final combinedNames = [
      JsonParse.asString(json['firstName']),
      JsonParse.asString(json['lastName']),
    ].where((part) => part.isNotEmpty).join(' ');

    final fullName = JsonParse.asString(
      json['fullName'] ?? json['name'] ?? json['studentName'],
      fallback: combinedNames.isNotEmpty ? combinedNames : 'AUST Student',
    );
    final firstWord =
        fullName.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).firstOrNull ??
            'Student';

    final year = JsonParse.asInt(json['year'] ?? json['currentYear']);
    final sem = JsonParse.asInt(
      json['academicSemester'] ?? json['currentAcademicSemester'],
    );
    final computedYearSem = (year > 0 && sem > 0)
        ? formatYearSemester(year, sem)
        : JsonParse.asString(
            json['yearSemester'] ??
                json['currentEnrolledSemesterName'] ??
                json['currentSemester'],
            fallback: 'Active Student',
          );

    final rawTheorySec = JsonParse.asString(json['theorySection']).trim();
    final rawSessionalSec = JsonParse.asString(json['sessionalSection']).trim();
    final explicitSection = JsonParse.asString(json['section']).trim();
    final theorySec = isBlankOrPlaceholder(rawTheorySec) ? '' : rawTheorySec;
    final sessionalSec =
        isBlankOrPlaceholder(rawSessionalSec) ? '' : rawSessionalSec;
    final hasValidExplicitSection = !isBlankOrPlaceholder(explicitSection);

    String effectiveTheorySec = theorySec;
    if (effectiveTheorySec.isEmpty && sessionalSec.isNotEmpty) {
      final labLetter = RegExp(r'^([A-Za-z])\d').firstMatch(sessionalSec);
      if (labLetter != null) {
        effectiveTheorySec = labLetter.group(1)!.toUpperCase();
      }
    }
    if (effectiveTheorySec.isEmpty && hasValidExplicitSection) {
      final stripped = explicitSection
          .replaceFirst(
            RegExp(r'^(?:section|sec\.?)\s*[-:]?\s*', caseSensitive: false),
            '',
          )
          .trim();
      final secLetter =
          RegExp(r'^([A-Za-z])(?:\b|\d|\s|\(|-)').firstMatch(stripped);
      if (secLetter != null) {
        effectiveTheorySec = secLetter.group(1)!.toUpperCase();
      }
    }

    final String combinedSection;
    if (hasValidExplicitSection && sessionalSec.isEmpty) {
      combinedSection = explicitSection;
    } else if (effectiveTheorySec.isNotEmpty) {
      combinedSection = sessionalSec.isNotEmpty
          ? '$effectiveTheorySec (Lab $sessionalSec)'
          : effectiveTheorySec;
    } else if (hasValidExplicitSection) {
      combinedSection = explicitSection;
    } else if (sessionalSec.isNotEmpty) {
      combinedSection = sessionalSec;
    } else {
      combinedSection = 'N/A';
    }

    return StudentProfile(
      id: JsonParse.asString(json['id'] ?? json['studentId'], fallback: 'N/A'),
      name: fullName,
      shortName: JsonParse.asString(json['shortName'], fallback: firstWord),
      department: JsonParse.asString(
        json['departmentName'] ??
            json['department'] ??
            json['deptShortName'] ??
            json['departmentShortName'] ??
            json['deptName'],
        fallback: 'AUST',
      ),
      program: JsonParse.asString(
        json['programName'] ?? json['program'] ?? json['programShortName'],
        fallback: 'B.Sc. Engineering',
      ),
      yearSemester: computedYearSem,
      section: combinedSection,
      advisor: JsonParse.asString(
        json['adviserName'] ?? json['advisor'],
        fallback: 'Assigned Advisor',
      ),
      email: JsonParse.asString(
        json['email'] ?? json['personalEmail'],
        fallback: 'Not provided',
      ),
      phone: JsonParse.asString(
        json['mobileNo'] ?? json['phone'] ?? json['phoneNo'] ?? json['mobile'],
        fallback: 'N/A',
      ),
      bloodGroup: JsonParse.asString(json['bloodGroup'], fallback: 'N/A'),
      batch: JsonParse.asString(
        json['batch'] ?? json['currentEnrolledSemesterName'],
        fallback: 'AUST',
      ),
      cgpa: JsonParse.asDouble(json['cgpa']),
      cgpaDelta: JsonParse.asDouble(json['cgpaDelta']),
      completedCredits: JsonParse.asDouble(
        json['completedCredits'] ?? json['cumulativeCrHr'],
      ),
      totalCredits: JsonParse.asDouble(json['totalCredits'], fallback: 160),
      standing: JsonParse.asString(
        json['standing'],
        fallback: 'Active Student',
      ),
      year: year,
      academicSemester: sem,
      programId: JsonParse.asString(json['programId']),
      theorySection: effectiveTheorySec,
    );
  }
}
