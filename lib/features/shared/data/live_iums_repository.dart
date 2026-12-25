import 'dart:typed_data';

import '../../../core/errors/app_failure.dart';
import '../../../core/identity/section_key.dart';
import '../../../core/network/aust_notice_service.dart';
import '../../../core/network/iums_api_client.dart';
import '../../../core/network/iums_endpoints.dart';
import '../../../core/utils/json_parse.dart';
import '../domain/models/attendance_models.dart';
import '../domain/models/notice_models.dart';
import '../domain/models/payment_models.dart';
import '../domain/models/result_models.dart';
import '../domain/models/routine_models.dart';
import '../domain/models/student_profile.dart';
import 'iums_repository.dart';
import 'routine_catalog_service.dart';

/// Live repository connected to AUST's `/ums-webservice-academic/` JSON endpoints,
/// official public notices on `https://aust.edu/notice`, and the bundled
/// 6-department routine database (`assets/data/aust_routines.json`).
class LiveIumsRepository implements IumsRepository {
  LiveIumsRepository(
    this._client, {
    AustNoticeService? noticeService,
    RoutineCatalogService? routineCatalog,
    DateTime Function()? clock,
  })  : _noticeService = noticeService ?? AustNoticeService(),
        _routineCatalog = routineCatalog ?? RoutineCatalogService(),
        _clock = clock ?? DateTime.now;

  final IumsApiClient _client;
  final AustNoticeService _noticeService;
  final RoutineCatalogService _routineCatalog;
  final DateTime Function() _clock;

  String? _cachedStudentId;
  StudentProfile? _cachedProfile;

  @override
  bool get isDemo => false;

  void _ensureSession() {
    if (!_client.hasToken) {
      throw const SessionExpiredFailure(
        'Please sign in with your AUST IUMS account to view live data.',
      );
    }
  }

  Future<String?> _resolveStudentId() async {
    if (_cachedStudentId != null && _cachedStudentId!.isNotEmpty) {
      return _cachedStudentId;
    }
    try {
      final res = await _client.getJson(IumsEndpoints.studentSummary);
      final map = JsonParse.asMap(res.data);
      final id = JsonParse.asString(map['id'] ?? map['studentId']);
      if (id.isNotEmpty) {
        _cachedStudentId = id;
        return id;
      }
    } catch (_) {}

    try {
      final homeRes = await _client.getJson(IumsEndpoints.userHome);
      final homeMap = JsonParse.asMap(homeRes.data);
      final userId = JsonParse.asString(homeMap['userId']);
      if (userId.isNotEmpty) {
        _cachedStudentId = userId;
        return userId;
      }
      final infoList = JsonParse.asMapList(homeMap['infoList']);
      for (final item in infoList) {
        if (JsonParse.asString(item['key']).toLowerCase() == 'studentid') {
          final val = JsonParse.asString(item['value']);
          if (val.isNotEmpty) {
            _cachedStudentId = val;
            return val;
          }
        }
      }
    } catch (_) {}

    return null;
  }

  /// Returns true when [bytes] starts with a supported raster image signature
  /// (JPEG, PNG, GIF, WebP, or BMP) so HTML/JSON error responses are never cached.
  static bool isSupportedImageBytes(Uint8List bytes) {
    if (bytes.length < 32) return false;
    // JPEG: FF D8 FF
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
      return true;
    }
    // PNG: 89 50 4E 47 0D 0A 1A 0A
    if (bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return true;
    }
    // GIF: GIF8
    if (bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x38) {
      return true;
    }
    // WebP: RIFF....WEBP
    if (bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return true;
    }
    // BMP: BM
    if (bytes[0] == 0x42 && bytes[1] == 0x4D) {
      return true;
    }
    return false;
  }

  @override
  Future<Uint8List?> fetchProfilePhoto(String studentId) async {
    if (!_client.hasToken) return null;

    final cleanId = studentId.trim();
    final hasValidId = cleanId.isNotEmpty && cleanId != 'N/A';

    // IUMS User Home, header bar, and Student Profile all use `profilePicture/0`
    // for the logged-in user; fall back to student-ID routes if unavailable.
    final candidates = <String>[
      IumsEndpoints.profilePicture(),
      if (hasValidId) IumsEndpoints.profilePicture(cleanId),
      if (hasValidId) IumsEndpoints.userImage(cleanId),
    ];

    for (var i = 0; i < candidates.length; i++) {
      final bytes = await _client.getBytes(
        candidates[i],
        allowRefresh: i == 0,
      );
      if (bytes != null && isSupportedImageBytes(bytes)) {
        return bytes;
      }
    }
    return null;
  }

  @override
  Future<StudentProfile> fetchProfile() async {
    _ensureSession();

    Map<String, dynamic> profileMap = <String, dynamic>{};
    try {
      final response = await _client.getJson(IumsEndpoints.studentProfile);
      profileMap = Map<String, dynamic>.from(JsonParse.asMap(response.data));
    } on SessionExpiredFailure {
      rethrow;
    } catch (_) {
      final fallback = await _client.getJson(IumsEndpoints.studentSummary);
      profileMap = Map<String, dynamic>.from(JsonParse.asMap(fallback.data));
    }

    // Fill missing identity/section/program fields from summary endpoint when
    // the detailed profile endpoint omits them.
    bool isBlank(Object? v) => StudentProfile.isBlankOrPlaceholder(v);
    final needsSummary = isBlank(profileMap['programId']) ||
        (isBlank(profileMap['programName']) &&
            isBlank(profileMap['program']) &&
            isBlank(profileMap['programShortName'])) ||
        (isBlank(profileMap['departmentName']) &&
            isBlank(profileMap['department']) &&
            isBlank(profileMap['deptShortName']) &&
            isBlank(profileMap['departmentShortName']) &&
            isBlank(profileMap['deptName'])) ||
        isBlank(profileMap['theorySection']) ||
        isBlank(profileMap['sessionalSection']) ||
        isBlank(profileMap['section']) ||
        (JsonParse.asInt(profileMap['year'] ?? profileMap['currentYear']) <=
            0) ||
        (JsonParse.asInt(
              profileMap['academicSemester'] ??
                  profileMap['currentAcademicSemester'],
            ) <=
            0);

    Map<String, dynamic> summaryMap = const <String, dynamic>{};
    if (needsSummary) {
      try {
        final summaryRes = await _client.getJson(IumsEndpoints.studentSummary);
        summaryMap = JsonParse.asMap(summaryRes.data);
      } catch (_) {}
    }

    if (profileMap.isEmpty) {
      final home = await _client.getJson(IumsEndpoints.userHome);
      final homeMap = JsonParse.asMap(home.data);
      final infoList = JsonParse.asMapList(homeMap['infoList']);
      final flattened = <String, dynamic>{
        'id': homeMap['userId'],
      };
      for (final entry in infoList) {
        final key = JsonParse.asString(entry['key']);
        final value = JsonParse.asString(entry['value']);
        if (key == 'Name') flattened['fullName'] = value;
        if (key == 'StudentId') flattened['id'] = value;
        if (key == 'Dept./School') flattened['departmentName'] = value;
      }
      profileMap = flattened;
    }

    if (profileMap.isEmpty) throw const ParseFailure();

    if (summaryMap.isNotEmpty) {
      for (final key in const <String>[
        'programId',
        'programName',
        'program',
        'programShortName',
        'departmentName',
        'department',
        'deptShortName',
        'departmentShortName',
        'deptName',
        'theorySection',
        'sessionalSection',
        'section',
        'year',
        'currentYear',
        'academicSemester',
        'currentAcademicSemester',
        'currentEnrolledSemesterName',
      ]) {
        if (isBlank(profileMap[key]) && !isBlank(summaryMap[key])) {
          profileMap[key] = summaryMap[key];
        }
      }
    }

    var profile = StudentProfile.fromJson(profileMap);
    if (profile.id != 'N/A' && profile.id.isNotEmpty) {
      _cachedStudentId = profile.id;
    }

    // Enrich CGPA, credits, and auto-promote level when all courses of latest
    // semester already have published results (or published GPA > 0).
    try {
      final results = await fetchResults();
      if (results.semesters.isNotEmpty) {
        final latest = results.semesters.first;
        final previousCgpa = results.semesters.length >= 2
            ? results.semesters[1].cumulativeCgpa
            : latest.cumulativeCgpa;
        final liveCgpa = results.cgpa > 0 ? results.cgpa : profile.cgpa;

        var promotedYear = profile.year;
        var promotedSem = profile.academicSemester;
        var promotedLabel = profile.yearSemester;
        var promotedBatch = profile.batch;

        final deptCode = SectionKey.resolveDepartmentCode(
          program: profile.program,
          department: profile.department,
        );
        final maxYear = deptCode == 'arch' ? 5 : 4;
        final isFinalTermCompleted =
            latest.year >= maxYear && latest.semester >= 2;

        if (latest.year > 0 &&
            latest.semester > 0 &&
            !isFinalTermCompleted &&
            (latest.allCoursesGraded || latest.gpa > 0)) {
          final rawNextYear =
              latest.semester >= 2 ? latest.year + 1 : latest.year;
          final nextYear = rawNextYear > maxYear ? maxYear : rawNextYear;
          final nextSem = latest.semester >= 2 ? 1 : 2;
          final shouldPromote = (promotedYear == 0) ||
              (nextYear > promotedYear) ||
              (nextYear == promotedYear && nextSem > promotedSem);
          if (shouldPromote) {
            promotedYear = nextYear;
            promotedSem = nextSem;
            promotedLabel = StudentProfile.formatYearSemester(
              nextYear,
              nextSem,
            );
          }

          // Advance displayed active term (e.g. `Fall, 2025` -> `Spring, 2026`)
          // when the student's latest completed semester matches the stale term.
          final nextTerm = StudentProfile.nextAcademicTerm(latest.semesterName);
          if (shouldPromote ||
              latest.semesterName
                  .toLowerCase()
                  .contains(promotedBatch.toLowerCase()) ||
              promotedBatch.toLowerCase().contains('fall, 2025') ||
              promotedBatch.toLowerCase().contains('fall 2025')) {
            promotedBatch = nextTerm;
          }
        }

        // Disambiguate MPE students (ME vs IPE) from gradesheet course codes
        // when the profile payload omits an explicit program name.
        String? resolvedProgram;
        if (SectionKey.tryDetectDepartmentCode(profile.program) == null &&
            SectionKey.tryDetectDepartmentCode(profile.department) == null &&
            SectionKey.normalizeDepartmentCode(profile.department) == 'mpe') {
          resolvedProgram = _inferMpeProgramFromResults(results);
        }

        profile = profile.copyWith(
          program: resolvedProgram,
          cgpa: liveCgpa,
          cgpaDelta: results.semesters.length >= 2
              ? liveCgpa - previousCgpa
              : 0.0,
          completedCredits: results.completedCredits > 0
              ? results.completedCredits
              : profile.completedCredits,
          standing: results.standing,
          batch: promotedBatch,
          year: promotedYear,
          academicSemester: promotedSem,
          yearSemester: promotedLabel,
        );
      }
    } catch (_) {
      // Profile remains valid even if gradesheets fail or are unpublished.
    }

    // Disambiguate 1-1 MPE students (ME vs IPE) from their live routine course
    // codes when gradesheets are empty and the profile omits an explicit program.
    if (SectionKey.tryDetectDepartmentCode(profile.program) == null &&
        SectionKey.tryDetectDepartmentCode(profile.department) == null &&
        SectionKey.normalizeDepartmentCode(profile.department) == 'mpe') {
      try {
        final routineRes = await _client.getJson(IumsEndpoints.studentsRoutine);
        final slots = _parseRoutinePayload(routineRes.data);
        final inferred = _inferMpeProgramFromCourseCodes(
          slots.map((s) => s.courseCode),
        );
        if (inferred != null) {
          profile = profile.copyWith(program: inferred);
        }
      } catch (_) {}
    }

    _cachedProfile = profile;
    return profile;
  }

  /// Disambiguates `ME` vs `IPE` under the shared MPE department by counting
  /// major course codes (preferring non-service courses whose 3rd digit != `8`).
  static String? _inferMpeProgramFromResults(AcademicResults results) {
    return _inferMpeProgramFromCourseCodes(
      results.semesters.expand((sem) => sem.courses.map((c) => c.courseCode)),
    );
  }

  static String? _inferMpeProgramFromCourseCodes(Iterable<String> courseCodes) {
    final codeRe = RegExp(r'\b(ME|IPE)\s*-?\s*\d{2}(\d)\d\b', caseSensitive: false);
    var meMajor = 0;
    var ipeMajor = 0;
    var meAll = 0;
    var ipeAll = 0;
    for (final code in courseCodes) {
      final match = codeRe.firstMatch(code);
      if (match == null) continue;
      final prefix = match.group(1)!.toUpperCase();
      final thirdDigit = match.group(2)!;
      final isServiceCourse = thirdDigit == '8';
      if (prefix == 'ME') {
        meAll++;
        if (!isServiceCourse) meMajor++;
      } else if (prefix == 'IPE') {
        ipeAll++;
        if (!isServiceCourse) ipeMajor++;
      }
    }
    if (meMajor > ipeMajor) {
      return 'B.Sc. in Mechanical Engineering';
    }
    if (ipeMajor > meMajor) {
      return 'B.Sc. in Industrial and Production Engineering';
    }
    if (meAll > ipeAll) {
      return 'B.Sc. in Mechanical Engineering';
    }
    if (ipeAll > meAll) {
      return 'B.Sc. in Industrial and Production Engineering';
    }
    return null;
  }

  @override
  Future<AcademicResults> fetchResults() async {
    _ensureSession();
    final studentId = await _resolveStudentId();
    if (studentId == null || studentId.isEmpty) {
      return AcademicResults(
        cgpa: 0.0,
        completedCredits: 0.0,
        totalCredits: (_cachedProfile != null && _cachedProfile!.totalCredits > 0)
            ? _cachedProfile!.totalCredits
            : 160.0,
        standing: 'Active Student',
        semesters: const <SemesterResult>[],
      );
    }

    final rawList = <Map<String, dynamic>>[];
    try {
      final res = await _client.getJson(
        IumsEndpoints.gradesheetsByStudent(studentId),
      );
      if (res.data is List) {
        rawList.addAll(JsonParse.asMapList(res.data));
      } else {
        final map = JsonParse.asMap(res.data);
        rawList.addAll(JsonParse.asMapList(map['entries'] ?? map['semesters']));
      }
    } on SessionExpiredFailure {
      rethrow;
    } catch (_) {
      try {
        final semRes = await _client.getJson(
          IumsEndpoints.attendedSemesters(studentId),
        );
        final semItems = semRes.data is List
            ? JsonParse.asMapList(semRes.data)
            : JsonParse.asMapList(JsonParse.asMap(semRes.data)['entries']);
        for (final sem in semItems.take(16)) {
          final semId = JsonParse.asString(sem['semesterId'] ?? sem['id']);
          if (semId.isEmpty) continue;
          try {
            final gs = await _client.getJson(
              IumsEndpoints.gradesheetBySemester(semId),
            );
            final gsMap = JsonParse.asMap(gs.data);
            if (gsMap.isNotEmpty) rawList.add(gsMap);
          } catch (_) {}
        }
      } catch (_) {}
    }

    final parsedSemesters = rawList
        .map(SemesterResult.fromJson)
        .where((s) => s.courses.isNotEmpty || s.gpa > 0 || s.cumulativeCgpa > 0)
        .toList(growable: false);

    // Automatically compute GPA, cumulative CGPA, and earned credits whenever
    // all course grades are published before AUST finalizes semester summaries.
    final semesters = CgpaCalculator.enrichSemesters(parsedSemesters);

    final latest = semesters.firstOrNull;
    final cgpa = latest?.cumulativeCgpa ?? 0.0;
    final completedCredits = latest != null && latest.cumulativeCredits > 0
        ? latest.cumulativeCredits
        : semesters.fold<double>(0.0, (sum, s) => sum + s.credits);

    final standing = cgpa >= 3.75
        ? "Dean's List Standing"
        : cgpa >= 2.0 || cgpa == 0
            ? 'Good Academic Standing'
            : 'Academic Probation Watch';

    final totalCredits =
        (_cachedProfile != null && _cachedProfile!.totalCredits > 0)
            ? _cachedProfile!.totalCredits
            : 160.0;

    return AcademicResults(
      cgpa: cgpa,
      completedCredits: completedCredits,
      totalCredits: totalCredits,
      standing: standing,
      semesters: semesters,
    );
  }

  Future<String?> _fetchActiveUgSemesterId() async {
    try {
      final res = await _client.getJson(IumsEndpoints.activeUgSemester);
      if (res.data is List) {
        final items = JsonParse.asMapList(res.data);
        if (items.isNotEmpty) {
          return JsonParse.asString(items.first['id'] ?? items.first['semesterId']);
        }
      } else {
        final map = JsonParse.asMap(res.data);
        final entries = JsonParse.asMapList(map['entries']);
        if (entries.isNotEmpty) {
          return JsonParse.asString(
            entries.first['id'] ?? entries.first['semesterId'],
          );
        }
        final direct = JsonParse.asString(map['id'] ?? map['semesterId']);
        if (direct.isNotEmpty) return direct;
      }
    } catch (_) {}
    return null;
  }

  List<RoutineClass> _parseRoutinePayload(dynamic data) {
    final rawItems = data is List
        ? JsonParse.asMapList(data)
        : JsonParse.asMapList(JsonParse.asMap(data)['entries']);

    final slots = rawItems
        .map(RoutineClass.fromJson)
        .toList()
      ..sort((a, b) {
        final dayCmp = a.dayIndex.compareTo(b.dayIndex);
        if (dayCmp != 0) return dayCmp;
        return a.startMinutes.compareTo(b.startMinutes);
      });
    return slots;
  }

  @override
  Future<List<RoutineClass>> fetchRoutine() async {
    _ensureSession();

    // Ensure we know the student's promoted year/semester (e.g. 2.1 for Spring 26)
    // and programId + section so we can query the active semester's routine directly.
    var sawSessionExpired = false;
    StudentProfile? profile = _cachedProfile;
    if (profile == null) {
      try {
        profile = await fetchProfile();
      } on SessionExpiredFailure {
        sawSessionExpired = true;
      } catch (_) {}
    }

    if (!sawSessionExpired &&
        profile != null &&
        profile.programId.isNotEmpty &&
        profile.year > 0 &&
        profile.academicSemester > 0 &&
        profile.theorySection.isNotEmpty) {
      final activeSemId = await _fetchActiveUgSemesterId();
      if (activeSemId != null && activeSemId.isNotEmpty) {
        try {
          final res = await _client.getJson(
            IumsEndpoints.routineForSemester(
              semesterId: activeSemId,
              programId: profile.programId,
              year: profile.year,
              semester: profile.academicSemester,
              section: profile.theorySection,
            ),
          );
          final promotedSlots = _parseRoutinePayload(res.data);
          if (promotedSlots.isNotEmpty &&
              RoutineCatalog.matchesYearSemesterCourses(
                promotedSlots,
                year: profile.year,
                semester: profile.academicSemester,
              )) {
            return promotedSlots;
          }
        } on SessionExpiredFailure {
          sawSessionExpired = true;
        } catch (_) {
          // Fall back to catalog/student endpoint below.
        }
      }
    }

    // Check the live student routine first; if it already contains current
    // year/semester courses use it, otherwise serve the verified 6-department
    // Spring 2026 routine catalog matched by Department + Semester + Section.
    List<RoutineClass> serverSlots = const <RoutineClass>[];
    if (!sawSessionExpired) {
      try {
        final response = await _client.getJson(IumsEndpoints.studentsRoutine);
        serverSlots = _parseRoutinePayload(response.data);
      } on SessionExpiredFailure {
        sawSessionExpired = true;
      } catch (_) {}
    }

    if (profile != null) {
      if (RoutineCatalog.matchesYearSemesterCourses(
        serverSlots,
        year: profile.year,
        semester: profile.academicSemester,
      )) {
        return serverSlots;
      }

      try {
        final catalog = await _routineCatalog.loadCatalog();
        final catalogSlots = catalog.findRoutineForProfile(profile);
        if (catalogSlots != null && catalogSlots.isNotEmpty) {
          return catalogSlots;
        }
      } catch (_) {}
    }

    if (serverSlots.isEmpty && sawSessionExpired) {
      throw const SessionExpiredFailure(
        'Please sign in with your AUST IUMS account to sync live data.',
      );
    }

    return serverSlots;
  }

  @override
  Future<PaymentSummary> fetchPayments() async {
    _ensureSession();
    final studentId = await _resolveStudentId();

    final records = <PaymentRecord>[];
    final seenKeys = <String>{};

    try {
      final duesRes = await _client.getJson(IumsEndpoints.studentDues);
      final dueEntries = duesRes.data is List
          ? JsonParse.asMapList(duesRes.data)
          : JsonParse.asMapList(JsonParse.asMap(duesRes.data)['entries']);
      for (final raw in dueEntries) {
        final rec = PaymentRecord.fromJson(
          raw,
          defaultStatus: PaymentStatus.due,
        );
        final normReceipt = rec.receiptNo?.trim();
        final key = (normReceipt != null && normReceipt.isNotEmpty)
            ? 'receipt:$normReceipt'
            : '${rec.id}_${rec.title}_${rec.amountBdt}';
        if (seenKeys.add(key)) {
          records.add(rec);
        }
      }
    } on SessionExpiredFailure {
      rethrow;
    } catch (_) {}

    if (studentId != null && studentId.isNotEmpty) {
      try {
        final historyRes = await _client.getJson(
          IumsEndpoints.allPaymentsByStudent(studentId),
        );
        final historyEntries = historyRes.data is List
            ? JsonParse.asMapList(historyRes.data)
            : JsonParse.asMapList(JsonParse.asMap(historyRes.data)['entries']);
        for (final raw in historyEntries) {
          final rec = PaymentRecord.fromJson(
            raw,
            defaultStatus: PaymentStatus.paid,
          );
          final normReceipt = rec.receiptNo?.trim();
          final key = (normReceipt != null && normReceipt.isNotEmpty)
              ? 'receipt:$normReceipt'
              : '${rec.id}_${rec.title}_${rec.amountBdt}';
          if (seenKeys.add(key)) {
            records.add(rec);
          }
        }
      } on SessionExpiredFailure {
        rethrow;
      } catch (_) {}
    }

    var totalDue = 0.0;
    var totalPaid = 0.0;
    String? nextDeadline;

    for (final rec in records) {
      if (rec.status == PaymentStatus.paid) {
        totalPaid += rec.amountBdt;
      } else {
        totalDue += rec.amountBdt;
        nextDeadline ??= rec.dueDateLabel.replaceFirst(
          RegExp(r'^Due\s+', caseSensitive: false),
          '',
        );
      }
    }

    return PaymentSummary(
      totalDueBdt: totalDue,
      totalPaidThisYearBdt: totalPaid,
      nextDeadlineLabel: nextDeadline,
      records: records,
    );
  }

  @override
  Future<List<CourseAttendance>> fetchAttendance() async {
    _ensureSession();
    return const <CourseAttendance>[];
  }

  @override
  Future<List<NoticeItem>> fetchNotices() async {
    // Primary: live official notices from https://aust.edu/notice (with Worker fallback)
    Object? officialError;
    try {
      final official = await _noticeService.fetchOfficialNotices();
      if (official.isNotEmpty) {
        return AustNoticeService.filterRecent(official, _clock());
      }
    } catch (err) {
      officialError = err;
    }

    // Secondary fallback: IUMS personal notifications if aust.edu & Worker are unreachable
    if (_client.hasToken) {
      try {
        final response = await _client.getJson(IumsEndpoints.notifications);
        final entries = response.data is List
            ? JsonParse.asMapList(response.data)
            : JsonParse.asMapList(JsonParse.asMap(response.data)['entries']);
        final parsed = entries.map(NoticeItem.fromJson).toList(growable: false);
        if (parsed.isNotEmpty) {
          return AustNoticeService.filterRecent(parsed, _clock());
        }
      } on SessionExpiredFailure {
        rethrow;
      } catch (_) {}
    }

    if (officialError != null) {
      if (officialError is AppFailure) throw officialError;
      throw const NetworkFailure(
        'Could not load AUST notices. Check your connection and retry.',
      );
    }

    return const <NoticeItem>[];
  }
}
