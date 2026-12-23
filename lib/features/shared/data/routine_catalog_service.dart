import 'dart:convert';

import 'package:flutter/services.dart';

import '../../../core/identity/app_identity.dart';
import '../domain/models/routine_models.dart';
import '../domain/models/student_profile.dart';

typedef RoutineRemoteDataSource = Future<String?> Function();

/// Structured offline-first database of AUST department-wise class routines.
///
/// Resolution order: **downloaded remote cache → bundled asset
/// (`assets/data/aust_routines.json`) → empty catalog**.
class RoutineCatalogService {
  RoutineCatalogService({
    AssetBundle? bundle,
    this._remoteDataSource,
  }) : _bundle = bundle ?? rootBundle;

  static const String assetPath = 'assets/data/aust_routines.json';

  final AssetBundle _bundle;
  final RoutineRemoteDataSource? _remoteDataSource;
  RoutineCatalog? _cache;

  void clearMemoryCache() {
    _cache = null;
  }

  Future<RoutineCatalog> loadCatalog({
    RoutineRemoteDataSource? dataSource,
    bool forceReload = false,
  }) async {
    if (_cache != null && !forceReload) return _cache!;

    final source = dataSource ?? _remoteDataSource;
    if (source != null) {
      try {
        final remoteRaw = await source();
        if (remoteRaw != null && remoteRaw.trim().isNotEmpty) {
          final parsed = RoutineCatalog.fromJsonString(remoteRaw);
          if (parsed.departments.isNotEmpty) {
            _cache = parsed;
            return parsed;
          }
        }
      } catch (_) {}
    }

    try {
      final raw = await _bundle.loadString(assetPath);
      _cache = RoutineCatalog.fromJsonString(raw);
      return _cache!;
    } catch (_) {
      return const RoutineCatalog(
        updatedAt: '',
        departments: <DepartmentRoutine>[],
      );
    }
  }
}

class RoutineCatalog {
  const RoutineCatalog({
    required this.updatedAt,
    required this.departments,
  });

  final String updatedAt;
  final List<DepartmentRoutine> departments;

  factory RoutineCatalog.fromJsonString(String raw) {
    final map = jsonDecode(raw) as Map<String, dynamic>;
    final depts = (map['departments'] as List<dynamic>? ?? const <dynamic>[])
        .whereType<Map<String, dynamic>>()
        .map(DepartmentRoutine.fromJson)
        .toList(growable: false);
    return RoutineCatalog(
      updatedAt: (map['updatedAt'] as String?) ?? 'Spring 2026',
      departments: depts,
    );
  }

  DepartmentRoutine? findDepartment(String code) {
    final upper = code.trim().toUpperCase();
    for (final d in departments) {
      if (d.code.toUpperCase() == upper) return d;
    }
    return null;
  }

  /// Detects a student's department code (`BBA`, `CE`, `CSE`, `EEE`, `IPE`, `ME`)
  /// from their IUMS profile program/department text.
  ///
  /// Checks `program` before `department` so both ME and IPE students under
  /// the shared Department of Mechanical and Production Engineering (MPE)
  /// resolve accurately.
  static String? detectDepartmentCode(StudentProfile profile) {
    final programMatch = _matchDeptText(profile.program.toUpperCase());
    if (programMatch != null) return programMatch;
    return _matchDeptText(profile.department.toUpperCase());
  }

  static String? _matchDeptText(String text) {
    if (text.trim().isEmpty) return null;
    if (text.contains('COMPUTER SCIENCE') || RegExp(r'\bCSE\b').hasMatch(text)) {
      return 'CSE';
    }
    if (text.contains('ELECTRICAL') || RegExp(r'\bEEE\b').hasMatch(text)) {
      return 'EEE';
    }
    if (text.contains('CIVIL') || RegExp(r'\bCE\b').hasMatch(text)) {
      return 'CE';
    }
    final hasIndustrial = text.contains('INDUSTRIAL') ||
        text.contains('PRODUCTION') ||
        RegExp(r'\bIPE\b').hasMatch(text);
    final hasMechanical =
        text.contains('MECHANICAL') || RegExp(r'\bME\b').hasMatch(text);
    if (hasIndustrial && !hasMechanical) {
      return 'IPE';
    }
    if (hasMechanical && !hasIndustrial) {
      return 'ME';
    }
    if (text.contains('BUSINESS') || RegExp(r'\bBBA\b').hasMatch(text)) {
      return 'BBA';
    }
    return null;
  }

  static String? detectTheorySection(StudentProfile profile) {
    final raw = profile.theorySection.isNotEmpty
        ? profile.theorySection
        : profile.section;
    return _parseTheorySection(raw);
  }

  static String? _parseTheorySection(String raw) {
    final cleaned = raw
        .trim()
        .toUpperCase()
        .replaceFirst(RegExp(r'^(?:SECTION|SEC\.?)\s*[-:]?\s*'), '')
        .trim();
    if (cleaned.isEmpty || cleaned == '—' || cleaned == 'N/A') return null;
    final match = RegExp(r'^([A-Z])').firstMatch(cleaned);
    return match?.group(1);
  }

  static String? detectLabGroup(StudentProfile profile) =>
      _parseLabGroup('${profile.section} ${profile.theorySection}');

  static String? _parseLabGroup(String combined) {
    final upper = combined.toUpperCase();
    final matches = RegExp(r'\b([A-Z][12])\b')
        .allMatches(upper)
        .map((m) => m.group(1)!)
        .toSet();
    if (matches.length == 1) return matches.first;
    return null;
  }

  static ({int year, int semester})? _resolveYearSemester({
    required int year,
    required int semester,
    required String rawYearSemester,
  }) {
    if (year > 0 && semester > 0) {
      return (year: year, semester: semester);
    }

    final text = rawYearSemester.trim().toLowerCase();
    if (text.isEmpty) return null;

    final explicit = RegExp(
      r'(\d)\s*(?:st|nd|rd|th)?\s*year\D+(\d)\s*(?:st|nd|rd|th)?\s*sem',
    ).firstMatch(text);
    if (explicit != null) {
      final y = int.tryParse(explicit.group(1)!);
      final s = int.tryParse(explicit.group(2)!);
      if (y != null && s != null && y > 0 && s > 0) {
        return (year: y, semester: s);
      }
    }

    final pair = RegExp(r'\b([1-5])\s*[-./]\s*([1-3])\b').firstMatch(text);
    if (pair != null) {
      final y = int.tryParse(pair.group(1)!);
      final s = int.tryParse(pair.group(2)!);
      if (y != null && s != null && y > 0 && s > 0) {
        return (year: y, semester: s);
      }
    }

    final yearFirst = RegExp(
      r'year\s*[:#-]?\s*([1-5])\D+sem(?:ester)?\s*[:#-]?\s*([1-3])',
    ).firstMatch(text);
    if (yearFirst != null) {
      final y = int.tryParse(yearFirst.group(1)!);
      final s = int.tryParse(yearFirst.group(2)!);
      if (y != null && s != null && y > 0 && s > 0) {
        return (year: y, semester: s);
      }
    }

    return null;
  }

  /// Looks up the exact department + year/semester + section schedule for a
  /// logged-in student profile, automatically filtering lab groups (e.g. B1/B2).
  List<RoutineClass>? findRoutineForProfile(StudentProfile profile) {
    final deptCode = detectDepartmentCode(profile);
    if (deptCode == null) return null;

    final yearSem = _resolveYearSemester(
      year: profile.year,
      semester: profile.academicSemester,
      rawYearSemester: profile.yearSemester,
    );
    if (yearSem == null) return null;

    final section = detectTheorySection(profile);
    if (section == null) return null;

    final dept = findDepartment(deptCode);
    if (dept == null) return null;

    final sem = dept.findSemester(yearSem.year, yearSem.semester);
    if (sem == null) return null;

    final labGroup = detectLabGroup(profile);
    final slots = sem.slotsForSection(section, labGroup: labGroup);
    return slots.isEmpty ? null : slots;
  }

  /// Looks up the schedule using a persistent [AppIdentity] when the encrypted
  /// profile snapshot is unavailable or the IUMS session is expired.
  List<RoutineClass>? findRoutineForIdentity(AppIdentity identity) {
    final deptCode = _matchDeptText(identity.departmentCode.toUpperCase()) ??
        _matchDeptText(identity.department.toUpperCase());
    if (deptCode == null) return null;

    final yearSem = _resolveYearSemester(
      year: identity.year,
      semester: identity.academicSemester,
      rawYearSemester: identity.yearSemester,
    );
    if (yearSem == null) return null;

    final rawSection = identity.theorySection.isNotEmpty
        ? identity.theorySection
        : identity.section;
    final section = _parseTheorySection(rawSection);
    if (section == null) return null;

    final dept = findDepartment(deptCode);
    if (dept == null) return null;

    final sem = dept.findSemester(yearSem.year, yearSem.semester);
    if (sem == null) return null;

    final labGroup = _parseLabGroup('${identity.section} ${identity.theorySection}');
    final slots = sem.slotsForSection(section, labGroup: labGroup);
    return slots.isEmpty ? null : slots;
  }

  /// Checks whether a live server routine already matches the student's current
  /// `(year, semester)` course numbering (e.g., `21xx` for 2.1, `32xx` for 3.2).
  static bool matchesYearSemesterCourses(
    List<RoutineClass> slots, {
    required int year,
    required int semester,
  }) {
    if (slots.isEmpty || year <= 0 || semester <= 0) return false;
    final prefix = '$year$semester';
    final pattern = RegExp('(?:^|\\D)$prefix\\d{2}(?:\\D|\$)');
    return slots.any((s) => pattern.hasMatch(s.courseCode));
  }
}

class DepartmentRoutine {
  const DepartmentRoutine({
    required this.code,
    required this.program,
    required this.term,
    required this.semesters,
  });

  final String code;
  final String program;
  final String term;
  final List<SemesterSchedule> semesters;

  factory DepartmentRoutine.fromJson(Map<String, dynamic> json) {
    final sems = (json['semesters'] as List<dynamic>? ?? const <dynamic>[])
        .whereType<Map<String, dynamic>>()
        .map(SemesterSchedule.fromJson)
        .toList(growable: false)
      ..sort((a, b) {
        final y = a.year.compareTo(b.year);
        return y != 0 ? y : a.semester.compareTo(b.semester);
      });
    return DepartmentRoutine(
      code: (json['code'] as String?) ?? '',
      program: (json['program'] as String?) ?? '',
      term: (json['term'] as String?) ?? '',
      semesters: sems,
    );
  }

  SemesterSchedule? findSemester(int year, int semester) {
    for (final s in semesters) {
      if (s.year == year && s.semester == semester) return s;
    }
    return null;
  }
}

class SemesterSchedule {
  const SemesterSchedule({
    required this.id,
    required this.year,
    required this.semester,
    required this.sections,
  });

  final String id;
  final int year;
  final int semester;
  final Map<String, List<CatalogSlot>> sections;

  String get shortLabel => '$year.$semester';

  String get fullLabel => StudentProfile.formatYearSemester(year, semester);

  List<String> get sectionNames {
    final names = sections.keys.toList()..sort();
    return names;
  }

  factory SemesterSchedule.fromJson(Map<String, dynamic> json) {
    final rawSections =
        json['sections'] as Map<String, dynamic>? ?? const <String, dynamic>{};
    final mapped = <String, List<CatalogSlot>>{};
    rawSections.forEach((secName, value) {
      final list = (value as List<dynamic>? ?? const <dynamic>[])
          .whereType<Map<String, dynamic>>()
          .map(CatalogSlot.fromJson)
          .toList(growable: false);
      mapped[secName] = list;
    });
    return SemesterSchedule(
      id: (json['id'] as String?) ?? '',
      year: (json['year'] as num?)?.toInt() ?? 0,
      semester: (json['semester'] as num?)?.toInt() ?? 0,
      sections: mapped,
    );
  }

  List<RoutineClass> slotsForSection(String section, {String? labGroup}) {
    final upperSec = section.trim().toUpperCase();
    final rawSlots = sections[upperSec] ??
        sections[section] ??
        const <CatalogSlot>[];
    if (rawSlots.isEmpty) return const <RoutineClass>[];

    final normalizedGroup = labGroup?.trim().toUpperCase();
    final subGroupRe = RegExp(r'^[A-Z][12]$');

    bool includeSlot(CatalogSlot s) {
      if (normalizedGroup == null || normalizedGroup.isEmpty) return true;
      final tag = s.groupTag.trim().toUpperCase();
      if (tag.isEmpty) return true;
      // Shared group like "B1/B2" or section-wide tag like "B" -> include.
      // If a source schedule lists another section's alternating group tag
      // (e.g. ME 4/2 B listing "A1/A2"), keep it visible instead of dropping it.
      if (tag.contains('/')) {
        final parts = tag.split('/').map((p) => p.trim()).toList();
        final sameSection = parts.any(
          (p) => p.isNotEmpty && p[0] == normalizedGroup[0],
        );
        return !sameSection || parts.contains(normalizedGroup);
      }
      if (subGroupRe.hasMatch(tag)) {
        return tag == normalizedGroup;
      }
      return true;
    }

    final list = rawSlots
        .where(includeSlot)
        .map((s) => s.toRoutineClass())
        .toList(growable: false)
      ..sort((a, b) {
        final dayCmp = a.dayIndex.compareTo(b.dayIndex);
        if (dayCmp != 0) return dayCmp;
        return a.startMinutes.compareTo(b.startMinutes);
      });
    return list;
  }
}

class CatalogSlot {
  const CatalogSlot({
    required this.dayIndex,
    required this.startMinutes,
    required this.endMinutes,
    required this.displayCode,
    required this.baseCode,
    required this.groupTag,
    required this.title,
    required this.room,
    required this.instructor,
    required this.isLab,
  });

  final int dayIndex;
  final int startMinutes;
  final int endMinutes;
  final String displayCode;
  final String baseCode;
  final String groupTag;
  final String title;
  final String room;
  final String instructor;
  final bool isLab;

  factory CatalogSlot.fromJson(Map<String, dynamic> json) {
    return CatalogSlot(
      dayIndex: (json['d'] as num?)?.toInt() ?? 0,
      startMinutes: (json['s'] as num?)?.toInt() ?? 0,
      endMinutes: (json['e'] as num?)?.toInt() ?? 0,
      displayCode: (json['c'] as String?) ?? '',
      baseCode: (json['b'] as String?) ?? '',
      groupTag: (json['g'] as String?) ?? '',
      title: (json['t'] as String?) ?? '',
      room: (json['r'] as String?) ?? 'TBA',
      instructor: (json['i'] as String?) ?? 'TBA',
      isLab: (json['l'] as bool?) ?? false,
    );
  }

  RoutineClass toRoutineClass() {
    final roomLabel = room.isEmpty || room.toUpperCase() == 'TBA'
        ? 'Room TBA'
        : (room.toLowerCase().startsWith('room') ||
                room.toLowerCase().contains('lab') ||
                room.toLowerCase().contains('basement')
            ? room
            : 'Room $room');

    return RoutineClass(
      dayIndex: dayIndex,
      startMinutes: startMinutes,
      endMinutes: endMinutes,
      courseCode: displayCode,
      courseTitle: title,
      room: roomLabel,
      instructor: instructor,
      classType: isLab ? 'Lab' : 'Theory',
      colorIndex: baseCode.hashCode.abs() % 6,
    );
  }
}
