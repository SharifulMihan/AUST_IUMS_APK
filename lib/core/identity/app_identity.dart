import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../features/shared/data/routine_catalog_service.dart';
import '../../features/shared/domain/models/student_profile.dart';
import '../utils/json_parse.dart';
import 'section_key.dart';

/// Persistent, non-secret student identity representing the long-lived
/// **App session** (separate from the short-lived ~30 min IUMS API token).
///
/// Stored locally in `AppPreferences` until the student explicitly signs out.
@immutable
class AppIdentity {
  const AppIdentity({
    required this.studentId,
    required this.name,
    required this.department,
    required this.departmentCode,
    required this.yearSemester,
    required this.section,
    this.year = 0,
    this.academicSemester = 0,
    this.theorySection = '',
    this.programId = '',
    this.termId = '',
  });

  final String studentId;
  final String name;
  final String department;
  final String departmentCode;
  final String yearSemester;
  final String section;
  final int year;
  final int academicSemester;
  final String theorySection;
  final String programId;
  final String termId;

  bool get isValid {
    final clean = studentId.trim();
    final lower = clean.toLowerCase();
    return clean.isNotEmpty &&
        lower != 'n/a' &&
        lower != 'na' &&
        lower != 'null' &&
        lower != 'unknown';
  }

  factory AppIdentity.fromProfile(
    StudentProfile profile, {
    String? termId,
  }) {
    final detectedCode = RoutineCatalog.detectDepartmentCode(profile) ??
        SectionKey.normalizeDepartmentCode(
          profile.program.isNotEmpty ? profile.program : profile.department,
        ).toUpperCase();

    final normalizedTerm = SectionKey.normalizeTermId(
      (termId != null && termId.trim().isNotEmpty) ? termId : profile.batch,
    );

    return AppIdentity(
      studentId: profile.id.trim(),
      name: profile.name.trim(),
      department: profile.department.trim(),
      departmentCode: detectedCode,
      yearSemester: profile.yearSemester.trim(),
      section: profile.section.trim(),
      year: profile.year,
      academicSemester: profile.academicSemester,
      theorySection: profile.theorySection.trim(),
      programId: profile.programId.trim(),
      termId: normalizedTerm,
    );
  }

  AppIdentity copyWith({
    String? studentId,
    String? name,
    String? department,
    String? departmentCode,
    String? yearSemester,
    String? section,
    int? year,
    int? academicSemester,
    String? theorySection,
    String? programId,
    String? termId,
  }) {
    return AppIdentity(
      studentId: studentId ?? this.studentId,
      name: name ?? this.name,
      department: department ?? this.department,
      departmentCode: departmentCode ?? this.departmentCode,
      yearSemester: yearSemester ?? this.yearSemester,
      section: section ?? this.section,
      year: year ?? this.year,
      academicSemester: academicSemester ?? this.academicSemester,
      theorySection: theorySection ?? this.theorySection,
      programId: programId ?? this.programId,
      termId: termId ?? this.termId,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'studentId': studentId,
        'name': name,
        'department': department,
        'departmentCode': departmentCode,
        'yearSemester': yearSemester,
        'section': section,
        'year': year,
        'academicSemester': academicSemester,
        'theorySection': theorySection,
        'programId': programId,
        'termId': termId,
      };

  factory AppIdentity.fromJson(Map<String, dynamic> json) {
    return AppIdentity(
      studentId: JsonParse.asString(json['studentId']),
      name: JsonParse.asString(json['name']),
      department: JsonParse.asString(json['department']),
      departmentCode: JsonParse.asString(json['departmentCode']),
      yearSemester: JsonParse.asString(json['yearSemester']),
      section: JsonParse.asString(json['section']),
      year: JsonParse.asInt(json['year']),
      academicSemester: JsonParse.asInt(json['academicSemester']),
      theorySection: JsonParse.asString(json['theorySection']),
      programId: JsonParse.asString(json['programId']),
      termId: JsonParse.asString(json['termId']),
    );
  }

  String encode() => jsonEncode(toJson());

  static AppIdentity? tryDecode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final map = decoded.map((k, v) => MapEntry(k.toString(), v));
      final identity = AppIdentity.fromJson(map);
      return identity.isValid ? identity : null;
    } catch (_) {
      return null;
    }
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is AppIdentity &&
            other.studentId == studentId &&
            other.name == name &&
            other.department == department &&
            other.departmentCode == departmentCode &&
            other.yearSemester == yearSemester &&
            other.section == section &&
            other.year == year &&
            other.academicSemester == academicSemester &&
            other.theorySection == theorySection &&
            other.programId == programId &&
            other.termId == termId);
  }

  @override
  int get hashCode => Object.hash(
        studentId,
        name,
        department,
        departmentCode,
        yearSemester,
        section,
        year,
        academicSemester,
        theorySection,
        programId,
        termId,
      );
}
