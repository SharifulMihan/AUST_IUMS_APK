import 'schedule_fixtures.dart';
import 'dart:convert';
import 'dart:io';

import 'package:aust_iums/core/errors/app_failure.dart';
import 'package:aust_iums/core/network/aust_notice_service.dart';
import 'package:aust_iums/core/network/feedback_service.dart';
import 'package:aust_iums/core/network/iums_api_client.dart';
import 'package:aust_iums/core/network/iums_endpoints.dart';
import 'package:aust_iums/core/identity/app_identity.dart';
import 'package:aust_iums/core/identity/section_key.dart';
import 'package:aust_iums/core/notifications/exam_notification_service.dart';
import 'package:aust_iums/core/security/biometric_auth_service.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/core/storage/cgpa_pin_store.dart';
import 'package:aust_iums/core/update/app_update_models.dart';
import 'package:aust_iums/core/update/app_update_platform.dart';
import 'package:aust_iums/core/update/app_update_service.dart';
import 'package:aust_iums/features/exams/domain/exam_models.dart';
import 'package:aust_iums/features/portal/presentation/iums_portal_screen.dart';
import 'package:aust_iums/features/shared/data/live_iums_repository.dart';
import 'package:aust_iums/features/shared/data/routine_catalog_service.dart';
import 'package:aust_iums/features/shared/domain/models/attendance_models.dart';
import 'package:aust_iums/features/shared/domain/models/notice_models.dart';
import 'package:aust_iums/features/shared/domain/models/payment_models.dart';
import 'package:aust_iums/features/shared/domain/models/result_models.dart';
import 'package:aust_iums/features/shared/domain/models/routine_models.dart';
import 'package:aust_iums/features/shared/domain/models/student_profile.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('AUST live JSON parsing', () {
    test('StudentProfile parses AUST academic/student/profile schema', () {
      final profile = StudentProfile.fromJson(<String, dynamic>{
        'id': '20230104088',
        'fullName': '  Farhan Sadik  ',
        'departmentName': 'Computer Science and Engineering',
        'programName': 'B.Sc. in CSE',
        'programId': '110500',
        'year': 3,
        'academicSemester': 2,
        'theorySection': 'B',
        'sessionalSection': 'B1',
        'adviserName': 'Dr. Kamrul Hasan',
        'email': '20230104088@aust.edu',
        'mobileNo': '+8801711000088',
        'bloodGroup': 'O+',
        'cgpa': '3.82',
      });

      expect(profile.id, '20230104088');
      expect(profile.name, 'Farhan Sadik');
      expect(profile.shortName, 'Farhan');
      expect(profile.initials, 'FS');
      expect(profile.programId, '110500');
      expect(profile.year, 3);
      expect(profile.academicSemester, 2);
      expect(profile.theorySection, 'B');
      expect(profile.yearSemester, '3rd Year · 2nd Semester');
      expect(profile.section, 'B (Lab B1)');
      expect(profile.advisor, 'Dr. Kamrul Hasan');
      expect(profile.cgpa, closeTo(3.82, 0.001));
    });

    test('StudentProfile.formatYearSemester formats 2.1 properly', () {
      expect(
        StudentProfile.formatYearSemester(2, 1),
        '2nd Year · 1st Semester',
      );
      expect(
        StudentProfile.formatYearSemester(1, 2),
        '1st Year · 2nd Semester',
      );
    });

    test('StudentProfile handles empty payload without throwing', () {
      final profile = StudentProfile.fromJson(const <String, dynamic>{});

      expect(profile.id, 'N/A');
      expect(profile.name, 'AUST Student');
      expect(profile.cgpa, 0.0);
      expect(profile.totalCredits, 160.0);
    });

    test('RoutineClass parses AUST 1-based day and 12h time strings', () {
      final slot = RoutineClass.fromJson(<String, dynamic>{
        'day': 1, // Saturday in AUST
        'startTime': '08:30 AM',
        'endTime': '09:20 AM',
        'section': 'B',
        'course': <String, dynamic>{
          'no': 'CSE3201',
          'title': 'Software Engineering',
          'courseType': '1',
        },
        'room': <String, dynamic>{'roomNo': '7A04'},
      });

      expect(slot.dayIndex, 0);
      expect(slot.startMinutes, 8 * 60 + 30);
      expect(slot.endMinutes, 9 * 60 + 20);
      expect(slot.startTimeLabel, '8:30 AM');
      expect(slot.courseCode, 'CSE3201');
      expect(slot.room, 'Room 7A04');
      expect(slot.classType, 'Theory');
    });

    test('SemesterResult parses AUST gradesheet regular & clearance override',
        () {
      final sem = SemesterResult.fromJson(<String, dynamic>{
        'semesterId': 202601,
        'semesterName': 'Spring, 2026',
        'year': 3,
        'semester': 1,
        'gpa': 3.84,
        'cgpa': 3.74,
        'semesterCrHr': 21.0,
        'cumulativeCrHr': 103.5,
        'regular': <Map<String, dynamic>>[
          <String, dynamic>{
            'no': 'CSE3101',
            'title': 'DBMS',
            'crhr': '3.0',
            'letterGrade': 'F',
            'gradePoint': 0.0,
            'clearance': <String, dynamic>{
              'letterGrade': 'B',
              'gradePoint': 3.0,
            },
          },
        ],
      });

      expect(sem.shortLabel, '3-1');
      expect(sem.year, 3);
      expect(sem.semester, 1);
      expect(sem.allCoursesGraded, isTrue);
      expect(sem.gpa, closeTo(3.84, 0.001));
      expect(sem.cumulativeCgpa, closeTo(3.74, 0.001));
      expect(sem.cumulativeCredits, closeTo(103.5, 0.001));
      expect(sem.courses.length, 1);
      expect(sem.courses.first.gradeLetter, 'B');
      expect(sem.courses.first.gradePoint, 3.0);
    });

    test('PaymentRecord parses AUST student-dues entry', () {
      final due = PaymentRecord.fromJson(
        <String, dynamic>{
          'id': '991',
          'feeCategoryName': 'Semester Tuition Fee',
          'payBefore': '28 Dec 2026',
          'amount': '38500',
          'transactionStatus': 'Pending',
        },
        defaultStatus: PaymentStatus.due,
      );

      expect(due.status, PaymentStatus.due);
      expect(due.amountBdt, 38500);
      expect(due.title, 'Semester Tuition Fee');
      expect(due.dueDateLabel, 'Due 28 Dec 2026');
    });

    test('NoticeItem parses AUST notification/10/ entry', () {
      final item = NoticeItem.fromJson(<String, dynamic>{
        'id': '42',
        'payload': 'Final exam routine published for Spring 2026',
        'producedOnJs': '2 hours ago',
        'consumedOn': null,
      });

      expect(item.title, contains('Final exam routine'));
      expect(item.category, NoticeCategory.exam);
      expect(item.isUnread, isTrue);
    });
  });

  group('CgpaCalculator.enrichSemesters', () {
    test(
        'computes missing Fall 25 GPA, cumulative CGPA, and credits when all 9 courses are published',
        () {
      final sem11 = SemesterResult.fromJson(<String, dynamic>{
        'semesterId': 11012025,
        'semesterName': 'Spring, 2025',
        'year': 1,
        'semester': 1,
        'gpa': 3.43,
        'cgpa': 3.43,
        'semesterCrHr': 20.25,
        'cumulativeCrHr': 20.25,
        'regular': List<Map<String, dynamic>>.generate(
          9,
          (i) => <String, dynamic>{
            'no': 'CSE110$i',
            'title': 'Course $i',
            'crhr': 2.25,
            'letterGrade': 'A-',
            'gradePoint': 3.5,
          },
        ),
      });

      // Fall 25: server has not finalized GPA/CGPA/credits yet (all 0),
      // but all 9 courses have published grades totaling 20.25 credits.
      final sem12 = SemesterResult.fromJson(<String, dynamic>{
        'semesterId': 11022025,
        'semesterName': 'Fall, 2025',
        'year': 1,
        'semester': 2,
        'gpa': 0.0,
        'cgpa': 0.0,
        'semesterCrHr': 0.0,
        'cumulativeCrHr': 0.0,
        'regular': <Map<String, dynamic>>[
          for (var i = 0; i < 6; i++)
            <String, dynamic>{
              'no': 'CSE120$i',
              'title': 'Theory $i',
              'crhr': 3.0,
              'letterGrade': 'A',
              'gradePoint': 3.75,
            },
          for (var i = 0; i < 3; i++)
            <String, dynamic>{
              'no': 'CSE121$i',
              'title': 'Lab $i',
              'crhr': 0.75,
              'letterGrade': 'A+',
              'gradePoint': 4.00,
            },
        ],
      });

      final enriched = CgpaCalculator.enrichSemesters([sem12, sem11]);
      expect(enriched.length, 2);

      // Newest first (1.2 · Fall, 2025)
      final latest = enriched.first;
      expect(latest.shortLabel, '1-2');
      expect(latest.allCoursesGraded, isTrue);
      expect(latest.isCalculatedLocally, isTrue);
      expect(latest.credits, closeTo(20.25, 0.01));
      // 18 cr * 3.75 + 2.25 cr * 4.0 = 67.5 + 9.0 = 76.5 / 20.25 = 3.7778
      expect(latest.gpa, closeTo(3.7778, 0.001));
      // Cumulative: (20.25 * 3.43 + 76.5) / 40.5 = (69.4575 + 76.5) / 40.5 = 3.6039
      expect(latest.cumulativeCgpa, closeTo(3.6039, 0.001));
      expect(latest.cumulativeCredits, closeTo(40.5, 0.01));
    });

    test('CourseGrade defaults missing credit hours to 0.0 and deduplicates retakes',
        () {
      final missingCr = CourseGrade.fromJson(<String, dynamic>{
        'no': 'CSE1100',
        'title': 'Seminar',
        'letterGrade': 'A',
        'gradePoint': 3.75,
      });
      expect(missingCr.credits, 0.0);

      final sem1 = SemesterResult.fromJson(<String, dynamic>{
        'semesterId': 202501,
        'semesterName': 'Spring, 2025',
        'year': 1,
        'semester': 1,
        'gpa': 3.0,
        'cgpa': 3.0,
        'semesterCrHr': 3.0,
        'cumulativeCrHr': 3.0,
        'regular': <Map<String, dynamic>>[
          <String, dynamic>{
            'no': 'CSE 1101',
            'title': 'Programming',
            'crhr': 3.0,
            'letterGrade': 'B',
            'gradePoint': 3.0,
          },
          <String, dynamic>{
            'no': 'MATH 1101',
            'title': 'Calculus',
            'crhr': 3.0,
            'letterGrade': 'F',
            'gradePoint': 0.0,
          },
        ],
      });

      final sem2 = SemesterResult.fromJson(<String, dynamic>{
        'semesterId': 202502,
        'semesterName': 'Fall, 2025',
        'year': 1,
        'semester': 2,
        'gpa': 0.0,
        'cgpa': 0.0,
        'semesterCrHr': 0.0,
        'cumulativeCrHr': 0.0,
        'regular': <Map<String, dynamic>>[
          // Retake CSE 1101 (improves B -> A, replaces 3 cr instead of doubling).
          <String, dynamic>{
            'no': 'CSE1101',
            'title': 'Programming',
            'crhr': 3.0,
            'letterGrade': 'A',
            'gradePoint': 3.75,
          },
          // Still failed -> should not inflate earned credits.
          <String, dynamic>{
            'no': 'MATH 1101',
            'title': 'Calculus',
            'crhr': 3.0,
            'letterGrade': 'F',
            'gradePoint': 0.0,
          },
        ],
      });

      final enriched = CgpaCalculator.enrichSemesters([sem2, sem1]);
      final latest = enriched.first;
      expect(latest.cumulativeCredits, closeTo(3.0, 0.001));
      expect(latest.cumulativeCgpa, closeTo(3.75, 0.001));
    });
  });

  group('AustNoticeService.parseNoticeListHtml', () {
    test('extracts official AUST notice cards with date, title, summary, and URL',
        () {
      const sampleHtml = '''
      <div class="single_notice_wrapper">
        <a href="https://aust.edu/notice/3536">
          <div class="notice_date">
            <span class="month">Dec</span>
            <span class="day">17</span>
            <span class="year">2026</span>
          </div>
          <h4 class="news_title_homepage">Revised Final Examination Schedule (Spring 2026)</h4>
          <p class="news_excerpt">Updated schedule for all undergraduate departments. Read More</p>
        </a>
      </div>
      <div class="single_notice_wrapper">
        <a href="/notice/3535">
          <div class="notice_date">
            <span class="month">Dec</span>
            <span class="day">15</span>
            <span class="year">2026</span>
          </div>
          <h4 class="news_title_homepage">Tuition Fee Payment Deadline Notice</h4>
          <p class="news_excerpt">Students are requested to clear dues before 25 Dec. Read More</p>
        </a>
      </div>
      ''';

      final notices = AustNoticeService.parseNoticeListHtml(sampleHtml);
      expect(notices.length, 2);

      expect(notices[0].id, '3536');
      expect(notices[0].publishedAtLabel, '17 Dec 2026');
      expect(notices[0].publishedAt, DateTime(2026, 12, 17));
      expect(notices[0].title, contains('Final Examination Schedule'));
      expect(notices[0].summary, isNot(endsWith('Read More')));
      expect(notices[0].url, 'https://aust.edu/notice/3536');
      expect(notices[0].category, NoticeCategory.exam);

      expect(notices[1].id, '3535');
      expect(notices[1].url, 'https://aust.edu/notice/3535');
      expect(notices[1].category, NoticeCategory.admin);
    });

    test('falls back to Worker GET /notices when direct aust.edu fails',
        () async {
      final dio = Dio();
      final requestedUrls = <String>[];
      dio.httpClientAdapter = _StubDioAdapter((options) async {
        requestedUrls.add(options.uri.toString());
        if (options.uri.host == 'aust.edu') {
          return ResponseBody.fromString('Forbidden', 403);
        }
        if (options.uri.path == '/notices') {
          return ResponseBody.fromString(
            jsonEncode(<String, dynamic>{
              'fetchedAtMs': DateTime.utc(2026, 12, 24).millisecondsSinceEpoch,
              'notices': <Map<String, dynamic>>[
                <String, dynamic>{
                  'id': '3540',
                  'title': 'Spring 2026 Class Schedule Notice',
                  'summary': 'Classes resume next week.',
                  'url': 'https://aust.edu/notice/3540',
                  'publishedAtMs':
                      DateTime.utc(2026, 12, 23).millisecondsSinceEpoch,
                },
              ],
            }),
            200,
            headers: const <String, List<String>>{
              Headers.contentTypeHeader: <String>['application/json'],
            },
          );
        }
        return ResponseBody.fromString('Not found', 404);
      });

      final service = AustNoticeService(
        dio: dio,
        workerBaseUrl: 'https://aust-iums-worker.example.workers.dev',
      );
      final notices = await service.fetchOfficialNotices();

      expect(requestedUrls, <String>[
        'https://aust.edu/notice',
        'https://aust-iums-worker.example.workers.dev/notices',
      ]);
      expect(notices, hasLength(1));
      expect(notices.first.id, '3540');
      expect(notices.first.title, 'Spring 2026 Class Schedule Notice');
      expect(notices.first.publishedAtLabel, '23 Dec 2026');
      expect(notices.first.publishedAt, DateTime(2026, 12, 23));
      expect(notices.first.url, 'https://aust.edu/notice/3540');
    });

    test('throws NetworkFailure when both direct aust.edu and Worker fail',
        () async {
      final dio = Dio();
      dio.httpClientAdapter = _StubDioAdapter((options) async {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          message: 'Network unreachable',
        );
      });

      final service = AustNoticeService(
        dio: dio,
        workerBaseUrl: 'https://aust-iums-worker.example.workers.dev',
      );
      await expectLater(
        service.fetchOfficialNotices(),
        throwsA(isA<NetworkFailure>()),
      );
    });

    test('retries direct aust.edu once when direct #1 and Worker both fail',
        () async {
      final dio = Dio();
      final requestedUrls = <String>[];
      var directAttempts = 0;
      dio.httpClientAdapter = _StubDioAdapter((options) async {
        requestedUrls.add(options.uri.toString());
        if (options.uri.host == 'aust.edu') {
          directAttempts++;
          if (directAttempts == 1) {
            throw DioException(
              requestOptions: options,
              type: DioExceptionType.receiveTimeout,
              message: 'First attempt timed out',
            );
          }
          return ResponseBody.fromString(
            '''
            <div class="single_notice_wrapper">
              <a href="/notice/3555">
                <div class="notice_date">
                  <span class="month">Dec</span>
                  <span class="day">31</span>
                  <span class="year">2026</span>
                </div>
                <h4 class="news_title_homepage">Retry Success Notice</h4>
              </a>
            </div>
            ''',
            200,
          );
        }
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
          message: 'Worker timed out',
        );
      });

      final service = AustNoticeService(
        dio: dio,
        workerBaseUrl: 'https://aust-iums-worker.example.workers.dev',
      );
      final notices = await service.fetchOfficialNotices();

      expect(requestedUrls, <String>[
        'https://aust.edu/notice',
        'https://aust-iums-worker.example.workers.dev/notices',
        'https://aust.edu/notice',
      ]);
      expect(notices.single.id, '3555');
      expect(notices.single.title, 'Retry Success Notice');
    });

    test(
        'LiveIumsRepository.fetchNotices does not fall back to personal IUMS notifications when official sources fail',
        () async {
      final dio = Dio();
      final requestedPaths = <String>[];
      dio.httpClientAdapter = _StubDioAdapter((options) async {
        requestedPaths.add(options.uri.toString());
        if (options.uri.path.contains('notifications')) {
          return ResponseBody.fromString(
            jsonEncode(<Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'personal-1',
                'payload': 'Grade Sheet Application Status: WAITING FOR PAYMENT',
                'producedOnJs': '05-11-2026 10:',
              },
            ]),
            200,
            headers: const <String, List<String>>{
              Headers.contentTypeHeader: <String>['application/json'],
            },
          );
        }
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          message: 'No route to host',
        );
      });

      final client = IumsApiClient(
        initialAccessToken: 'live_test_token',
        dioOverride: dio,
      );
      final noticeService = AustNoticeService(
        dio: dio,
        workerBaseUrl: 'https://aust-iums-worker.example.workers.dev',
      );
      final repo = LiveIumsRepository(client, noticeService: noticeService);

      await expectLater(
        repo.fetchNotices(),
        throwsA(isA<NetworkFailure>()),
      );
      expect(
        requestedPaths.any((u) => u.contains('notifications')),
        isFalse,
      );
    });
  });

  group('CgpaCalculator.projectCgpa', () {
    test('returns 0 when completed and planned credits are 0', () {
      final projected = CgpaCalculator.projectCgpa(
        currentCgpa: 0,
        completedCredits: 0,
        plannedCourses: const <PlannedCourse>[],
      );
      expect(projected, 0.0);
    });

    test('increases CGPA when adding A+ (4.00) courses', () {
      final projected = CgpaCalculator.projectCgpa(
        currentCgpa: 3.50,
        completedCredits: 100,
        plannedCourses: const <PlannedCourse>[
          PlannedCourse(title: 'Course A', credits: 10, targetGradePoint: 4.00),
        ],
      );
      expect(projected, closeTo(3.5454, 0.001));
    });

    test('lowers CGPA when adding F (0.00) course', () {
      final projected = CgpaCalculator.projectCgpa(
        currentCgpa: 3.60,
        completedCredits: 90,
        plannedCourses: const <PlannedCourse>[
          PlannedCourse(title: 'Course F', credits: 10, targetGradePoint: 0.00),
        ],
      );
      expect(projected, closeTo(3.24, 0.001));
    });
  });

  group('CgpaCalculator.recalculateCgpaReplacingSemester & CourseGrade.effectiveGradePoint', () {
    test('returns exact current CGPA when immediate previous semester is unchanged', () {
      const orig = <PlannedCourse>[
        PlannedCourse(title: 'A', credits: 3.0, targetGradePoint: 3.50),
        PlannedCourse(title: 'B', credits: 3.0, targetGradePoint: 3.75),
        PlannedCourse(title: 'Lab', credits: 1.5, targetGradePoint: 4.00),
      ];
      final res = CgpaCalculator.recalculateCgpaReplacingSemester(
        currentCgpa: 3.50,
        completedCredits: 40.5,
        originalSemesterCourses: orig,
        editedSemesterCourses: orig,
      );
      expect(res, closeTo(3.50, 0.0001));
    });

    test('raises and lowers CGPA accurately when editing one or more grades including F', () {
      const orig = <PlannedCourse>[
        PlannedCourse(title: 'Theory 1', credits: 3.0, targetGradePoint: 3.00),
        PlannedCourse(title: 'Theory 2', credits: 3.0, targetGradePoint: 3.50),
      ];
      const raised = <PlannedCourse>[
        PlannedCourse(title: 'Theory 1', credits: 3.0, targetGradePoint: 4.00),
        PlannedCourse(title: 'Theory 2', credits: 3.0, targetGradePoint: 3.50),
      ];
      // Prior: 30 - 6 = 24 cr, 105 - 19.5 = 85.5 pts. Edited: 6 cr, 22.5 pts.
      // Total: 108 / 30 = 3.60.
      expect(
        CgpaCalculator.recalculateCgpaReplacingSemester(
          currentCgpa: 3.50,
          completedCredits: 30.0,
          originalSemesterCourses: orig,
          editedSemesterCourses: raised,
        ),
        closeTo(3.60, 0.0001),
      );

      const loweredToFail = <PlannedCourse>[
        PlannedCourse(title: 'Theory 1', credits: 3.0, targetGradePoint: 0.00),
        PlannedCourse(title: 'Theory 2', credits: 3.0, targetGradePoint: 3.50),
      ];
      // Prior: 24 cr, 85.5 pts. Edited: 3 cr passing + 3 cr F = 6 cr, 10.5 pts.
      // Total: 96 / 30 = 3.20.
      expect(
        CgpaCalculator.recalculateCgpaReplacingSemester(
          currentCgpa: 3.50,
          completedCredits: 30.0,
          originalSemesterCourses: orig,
          editedSemesterCourses: loweredToFail,
        ),
        closeTo(3.20, 0.0001),
      );
    });

    test('CourseGrade falls back to letter scale when gradePoint is 0 for passing grade', () {
      final parsed = CourseGrade.fromJson(<String, dynamic>{
        'no': 'CSE2101',
        'title': 'Discrete Math',
        'crhr': 3.0,
        'letterGrade': 'A-',
        'gradePoint': 0.0,
      });
      expect(parsed.gradePoint, closeTo(3.50, 0.001));
      expect(parsed.effectiveGradePoint, closeTo(3.50, 0.001));
    });
  });

  group('CourseAttendance.classesNeededFor75Percent', () {
    test('returns 0 when already >= 75%', () {
      const att = CourseAttendance(
        courseCode: 'CSE3201',
        courseTitle: 'SE',
        attended: 15,
        total: 20,
        colorIndex: 0,
      );
      expect(att.percentage, 75.0);
      expect(att.isEligible, isTrue);
      expect(att.classesNeededFor75Percent, 0);
    });

    test('calculates exact consecutive classes for 68% (17/25)', () {
      const att = CourseAttendance(
        courseCode: 'HUM3201',
        courseTitle: 'Management',
        attended: 17,
        total: 25,
        colorIndex: 4,
      );
      expect(att.classesNeededFor75Percent, 7);
    });
  });

  group('RoutineCatalog (7-Department Spring 2026 Database)', () {
    test('loads all 7 departments and resolves profiles by dept, semester & section',
        () {
      final raw = File('assets/data/aust_routines.json').readAsStringSync();
      final catalog = RoutineCatalog.fromJsonString(raw);

      expect(
        catalog.departments.map((d) => d.code).toList(),
        containsAll(<String>['BBA', 'CE', 'CSE', 'EEE', 'IPE', 'ME', 'TE']),
      );

      expect(catalog.findDepartment('BBA')!.term, 'Spring 2026');
      expect(catalog.findDepartment('BBA')!.findSemester(1, 2)!.sectionNames,
          <String>['A', 'B', 'C']);
      expect(catalog.findDepartment('TE')!.term, 'Spring 2026');
      expect(catalog.findDepartment('TE')!.findSemester(1, 1)!.sectionNames,
          <String>['A', 'B', 'C']);

      final meDept = catalog.findDepartment('ME')!;
      expect(meDept.term, 'Spring 2026');
      expect(meDept.semesters.length, 8);
      for (final sem in meDept.semesters) {
        expect(sem.sectionNames, <String>['A', 'B']);
      }

      // ME 1/2 A Sunday has ME 1220 starting at 12:10 PM and NO HUM theory class
      final me12ASunday = meDept
          .findSemester(1, 2)!
          .slotsForSection('A')
          .where((s) => s.dayIndex == 1)
          .toList();
      expect(me12ASunday.any((s) => s.courseCode.startsWith('HUM')), isFalse);
      expect(
        me12ASunday.any(
          (s) =>
              s.courseCode.startsWith('ME 1220') &&
              s.startMinutes == 730 &&
              s.endMinutes == 930,
        ),
        isTrue,
      );

      // Ambiguous MPE department defaults to ME
      final mpeProfile = StudentProfile.fromJson(<String, dynamic>{
        'id': '20260108999',
        'fullName': 'MPE Student',
        'departmentName': 'Department of Mechanical and Production Engineering',
        'year': 1,
        'academicSemester': 2,
        'theorySection': 'A',
      });
      expect(RoutineCatalog.detectDepartmentCode(mpeProfile), 'ME');

      final cseProfile = StudentProfile.fromJson(<String, dynamic>{
        'id': '00725105101069',
        'fullName': 'Shariful Islam Mihan',
        'departmentName': 'Computer Science and Engineering',
        'year': 2,
        'academicSemester': 1,
        'theorySection': 'B',
        'sessionalSection': 'B1',
      });
      final cseSlots = catalog.findRoutineForProfile(cseProfile);
      expect(cseSlots, isNotNull);
      expect(cseSlots!.any((s) => s.courseCode.contains('CSE 2103')), isTrue);
      expect(cseSlots.any((s) => s.courseCode.contains('(B2)')), isFalse);

      final eeeProfile = StudentProfile.fromJson(<String, dynamic>{
        'id': '20240105001',
        'fullName': 'EEE Student',
        'departmentName': 'Electrical and Electronic Engineering',
        'year': 1,
        'academicSemester': 1,
        'theorySection': 'A',
      });
      final eeeSlots = catalog.findRoutineForProfile(eeeProfile);
      expect(eeeSlots, isNotNull);
      expect(eeeSlots, isNotEmpty);

      // MPE disambiguation: ME student resolves to ME (not IPE)
      final me11A1 = StudentProfile.fromJson(<String, dynamic>{
        'id': '20260108001',
        'fullName': 'ME Student',
        'departmentName': 'Department of Mechanical and Production Engineering',
        'programName': 'B.Sc. in Mechanical Engineering',
        'year': 1,
        'academicSemester': 1,
        'theorySection': 'A',
        'sessionalSection': 'A1',
      });
      expect(RoutineCatalog.detectDepartmentCode(me11A1), 'ME');
      final me11A1Slots = catalog.findRoutineForProfile(me11A1)!;
      expect(me11A1Slots.any((s) => s.courseCode == 'PHY 1181'), isTrue);
      expect(
        me11A1Slots.any(
          (s) => s.courseCode == 'CHEM 1182 (A1)' && s.room == 'Room 5B01',
        ),
        isTrue,
      );
      expect(
        me11A1Slots.any((s) => s.courseCode.contains('(A2)')),
        isFalse,
      );

      // MPE disambiguation: IPE student still resolves to IPE
      final ipeProfile = StudentProfile.fromJson(<String, dynamic>{
        'id': '20260107001',
        'fullName': 'IPE Student',
        'departmentName': 'Department of Mechanical and Production Engineering',
        'programName': 'B.Sc. in Industrial and Production Engineering',
        'year': 1,
        'academicSemester': 1,
        'theorySection': 'A',
      });
      expect(RoutineCatalog.detectDepartmentCode(ipeProfile), 'IPE');

      // ME 4/2 B source lists ME 4202 A1/A2; B1 student must still see it
      final me42B1 = StudentProfile.fromJson(<String, dynamic>{
        'id': '20220108002',
        'fullName': 'ME Senior',
        'departmentName': 'Department of Mechanical and Production Engineering',
        'programName': 'B.Sc. in Mechanical Engineering',
        'year': 4,
        'academicSemester': 2,
        'theorySection': 'B',
        'sessionalSection': 'B1',
      });
      final me42B1Slots = catalog.findRoutineForProfile(me42B1)!;
      expect(
        me42B1Slots.any(
          (s) => s.dayIndex == 5 && s.courseCode.startsWith('ME 4202'),
        ),
        isTrue,
      );

      // ME 4/1 A keeps both concurrent elective choices
      final me41A = meDept.findSemester(4, 1)!.slotsForSection('A');
      expect(me41A.any((s) => s.courseCode == 'ME 4059'), isTrue);
      expect(me41A.any((s) => s.courseCode == 'ME 4051'), isTrue);

      // ME 3/1 A preserves teacher note and ME 3/2 B expands BM/AM notes
      final me31A = meDept.findSemester(3, 1)!.slotsForSection('A');
      expect(
        me31A.any(
          (s) =>
              s.courseCode == 'IPE 3181' && s.instructor == 'Prattusha Mam',
        ),
        isTrue,
      );
      final me32B = meDept.findSemester(3, 2)!.slotsForSection('B');
      expect(
        me32B.any((s) => s.instructor == 'Before Mid (BM)'),
        isTrue,
      );
      expect(
        me32B.any((s) => s.instructor == 'After Mid (AM)'),
        isTrue,
      );
    });
  });

  group('PaymentSummary.groupBySemester', () {
    test('separates transactions by semester ordered newest first', () {
      final r1 = PaymentRecord.fromJson(<String, dynamic>{
        'id': '1',
        'feeCategoryName': 'Spring Tuition',
        'semesterName': 'Spring, 2026',
        'amount': 40000,
        'status': 'Due',
      });
      final r2 = PaymentRecord.fromJson(<String, dynamic>{
        'id': '2',
        'feeCategoryName': 'Fall Tuition',
        'semesterName': 'Fall, 2025',
        'amount': 38000,
        'status': 'Paid',
      });
      final r3 = PaymentRecord.fromJson(<String, dynamic>{
        'id': '3',
        'feeCategoryName': 'Lab Fee',
        'semesterName': 'Spring, 2026',
        'amount': 3500,
        'status': 'Paid',
      });

      final groups = PaymentSummary.groupBySemester([r2, r1, r3]);
      expect(groups.length, 2);
      expect(groups.first.semester, 'Spring, 2026');
      expect(groups.first.records.length, 2);
      expect(groups.first.totalAmountBdt, 43500);
      expect(groups.last.semester, 'Fall, 2025');
      expect(groups.last.records.length, 1);
    });
  });

  group('AustAcademicCalendar & Quiz Timeline Sorting', () {
    test('tracks Midterm -> Ongoing -> Final transition accurately', () {
      final beforeMid = DateTime(2026, 12, 18, 22, 0);
      final next1 = testCalendar.nextMajorExam(beforeMid)!;
      expect(next1.id, 'spring26_midterm');
      expect(next1.statusAt(beforeMid), ExamStatus.upcoming);

      final duringMid = DateTime(2027, 2, 2, 11, 0);
      final next2 = testCalendar.nextMajorExam(duringMid)!;
      expect(next2.id, 'spring26_midterm');
      expect(next2.statusAt(duringMid), ExamStatus.ongoing);

      final afterMid = DateTime(2027, 2, 8, 9, 0);
      final next3 = testCalendar.nextMajorExam(afterMid)!;
      expect(next3.id, 'spring26_final');
      expect(next3.statusAt(afterMid), ExamStatus.upcoming);
    });

    test('places quizzes before Midterm above it and quizzes after Midterm below it',
        () {
      final now = DateTime(2026, 12, 18, 22, 0);
      final quizBefore = ScheduledQuiz(
        id: 'q1',
        subjectName: 'CSE 2103 Quiz 1',
        dateTime: DateTime(2027, 1, 10, 10, 0),
      );
      final quizAfter = ScheduledQuiz(
        id: 'q2',
        subjectName: 'CSE 2105 Quiz 2',
        dateTime: DateTime(2027, 3, 5, 11, 0),
      );
      final pastQuiz = ScheduledQuiz(
        id: 'q_old',
        subjectName: 'Old Quiz',
        dateTime: DateTime(2026, 12, 10, 10, 0),
      );

      final timeline = testCalendar.buildHomeTimeline(
        now: now,
        quizzes: [quizAfter, pastQuiz, quizBefore],
      );

      expect(timeline.length, 3);
      expect((timeline[0] as QuizCountdownItem).quiz.id, 'q1');
      expect((timeline[1] as MajorExamCountdownItem).exam.id, 'spring26_midterm');
      expect((timeline[2] as QuizCountdownItem).quiz.id, 'q2');
    });
  });

  group('Per-account local storage isolation', () {
    test('separates scheduled quizzes per student ID and persists seen notices',
        () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final sp = await SharedPreferences.getInstance();
      final prefs = AppPreferences(sp);

      final qA = ScheduledQuiz(
        id: 'a1',
        subjectName: 'CSE 2103 Quiz',
        dateTime: DateTime(2027, 1, 12, 10, 0),
      );
      final qB = ScheduledQuiz(
        id: 'b1',
        subjectName: 'EEE 2141 Quiz',
        dateTime: DateTime(2027, 1, 15, 10, 0),
      );

      await prefs.saveScheduledQuizzesJson(
        '00725105101069',
        ScheduledQuiz.encodeList([qA]),
      );
      await prefs.saveScheduledQuizzesJson(
        '20230104088',
        ScheduledQuiz.encodeList([qB]),
      );

      final loadedA = ScheduledQuiz.decodeList(
        prefs.getScheduledQuizzesJson('00725105101069'),
      );
      final loadedB = ScheduledQuiz.decodeList(
        prefs.getScheduledQuizzesJson('20230104088'),
      );

      expect(loadedA.length, 1);
      expect(loadedA.first.subjectName, 'CSE 2103 Quiz');
      expect(loadedB.length, 1);
      expect(loadedB.first.subjectName, 'EEE 2141 Quiz');

      // Seen notice IDs persist cleanly
      await prefs.markNoticesSeen(['3536', '3535']);
      expect(prefs.seenNoticeIds, containsAll(<String>['3536', '3535']));
    });
  });

  group('ExamNotificationPlanner (3d + 24h auto reminders)', () {
    test('schedules reminders 3 days and 24 hours before quizzes, and 24 hours before major exams', () {
      final now = DateTime(2026, 12, 18, 22, 0);
      final quizFar = ScheduledQuiz(
        id: 'quiz_far',
        subjectName: 'CSE 2103 Quiz 1',
        dateTime: DateTime(2027, 1, 10, 10, 30),
        topic: 'Linked Lists',
      );
      final quizSoon = ScheduledQuiz(
        id: 'quiz_soon',
        subjectName: 'EEE 2141 Surprise Quiz',
        dateTime: DateTime(2026, 12, 19, 10, 0), // 12 hours away -> 1h fallback
      );

      final reminders = ExamNotificationPlanner.buildReminders(
        now: now,
        quizzes: [quizFar, quizSoon],
        majorExams: testCalendar.majorExams,
      );

      // Expect 5 reminders: quizSoon (1h), quizFar (3d), quizFar (24h), Midterm (24h), Final (24h)
      expect(reminders.length, 5);
      expect(reminders[0].scheduledAt, DateTime(2026, 12, 19, 9, 0));
      expect(reminders[0].title, contains('Quiz in 1 Hour'));

      expect(reminders[1].scheduledAt, DateTime(2027, 1, 7, 10, 30));
      expect(reminders[1].title, 'Quiz in 3 Days: CSE 2103 Quiz 1');
      expect(reminders[1].body, contains('Linked Lists'));
      expect(reminders[1].id, isNot(equals(reminders[2].id)));

      expect(reminders[2].scheduledAt, DateTime(2027, 1, 9, 10, 30));
      expect(reminders[2].title, 'Quiz Tomorrow: CSE 2103 Quiz 1');
      expect(reminders[2].body, contains('Linked Lists'));

      expect(reminders[3].scheduledAt, DateTime(2027, 1, 30, 9, 0));
      expect(reminders[3].title, 'Midterm Examinations Tomorrow');

      expect(reminders[4].scheduledAt, DateTime(2027, 4, 17, 9, 0));
      expect(reminders[4].title, 'Semester Final Examinations Tomorrow');
    });

    test('uses 15-minute fallback for quizzes under 1 hour away and computes lead labels', () {
      final now = DateTime(2026, 12, 23, 10, 0);
      final urgentQuiz = ScheduledQuiz(
        id: 'quiz_urgent',
        subjectName: 'MATH 2101 Quiz',
        dateTime: DateTime(2026, 12, 23, 10, 30),
        topic: 'Laplace',
      );
      final reminders = ExamNotificationPlanner.buildReminders(
        now: now,
        quizzes: [urgentQuiz],
        majorExams: const <AcademicExamEvent>[],
      );
      expect(reminders.length, 1);
      expect(reminders.first.scheduledAt, DateTime(2026, 12, 23, 10, 15));
      expect(reminders.first.title, 'Quiz in 15 Minutes: MATH 2101 Quiz');
      expect(
        ExamNotificationPlanner.reminderLeadLabel(
          DateTime(2026, 12, 27, 10, 0),
          now,
        ),
        '3d & 24h before',
      );
      expect(
        ExamNotificationPlanner.reminderLeadLabel(
          DateTime(2026, 12, 25, 10, 0),
          now,
        ),
        '24h before',
      );
      expect(
        ExamNotificationPlanner.reminderLeadLabel(
          DateTime(2026, 12, 23, 12, 0),
          now,
        ),
        '1h before',
      );
      expect(
        ExamNotificationPlanner.reminderLeadLabel(
          DateTime(2026, 12, 23, 10, 30),
          now,
        ),
        '15m before',
      );
      expect(
        ExamNotificationPlanner.reminderLeadLabel(
          DateTime(2026, 12, 23, 10, 10),
          now,
        ),
        isNull,
      );
    });

    test('CgpaCalculator computes semesterGpa and nearestLetterForGradePoint', () {
      final gpa = CgpaCalculator.semesterGpa(const <PlannedCourse>[
        PlannedCourse(title: 'A', credits: 3.0, targetGradePoint: 4.0),
        PlannedCourse(title: 'B', credits: 1.5, targetGradePoint: 3.5),
      ]);
      expect(gpa, closeTo((12.0 + 5.25) / 4.5, 0.0001));
      expect(CgpaCalculator.semesterGpa(const <PlannedCourse>[]), 0.0);
      expect(CgpaCalculator.nearestLetterForGradePoint(3.75), 'A');
      expect(CgpaCalculator.nearestLetterForGradePoint(3.68), 'A');
      expect(CgpaCalculator.nearestLetterForGradePoint(2.2), 'C');
      expect(CgpaCalculator.nearestLetterForGradePoint(0.0), 'A');
    });
  });

  group('CgpaPinStore (Per-Account 4-Digit PIN)', () {
    test('validates 4-digit PINs and isolates PINs per student ID', () async {
      final store = CgpaPinStore(useMemoryFallbackForTest: true);

      expect(await store.hasPin('00725105101069'), isFalse);
      expect(CgpaPinStore.isValidPin('1234'), isTrue);
      expect(CgpaPinStore.isValidPin('123'), isFalse);
      expect(CgpaPinStore.isValidPin('12ab'), isFalse);

      await store.savePin('00725105101069', '2580');
      expect(await store.hasPin('00725105101069'), isTrue);
      expect(await store.verifyPin('00725105101069', '2580'), isTrue);
      expect(await store.verifyPin('00725105101069', '0000'), isFalse);

      // Separate student account has no PIN yet
      expect(await store.hasPin('20230104088'), isFalse);
      await store.savePin('20230104088', '9999');
      expect(await store.verifyPin('20230104088', '9999'), isTrue);
      expect(await store.verifyPin('00725105101069', '9999'), isFalse);

      // Biometric preference is isolated per student ID
      expect(await store.isBiometricEnabled('00725105101069'), isFalse);
      await store.setBiometricEnabled('00725105101069', true);
      expect(await store.isBiometricEnabled('00725105101069'), isTrue);
      expect(await store.isBiometricEnabled('20230104088'), isFalse);

      // Next academic term promotion
      expect(
        StudentProfile.nextAcademicTerm('1.2 · Fall, 2025'),
        'Spring, 2026',
      );
      expect(
        StudentProfile.nextAcademicTerm('Spring, 2026'),
        'Fall, 2026',
      );
    });

    test('monotonic lockout cannot be bypassed by advancing wall clock', () async {
      final store = CgpaPinStore(useMemoryFallbackForTest: true);
      await store.savePin('20230104088', '1234');
      final base = DateTime(2026, 12, 24, 10, 0);
      for (var i = 0; i < CgpaPinStore.maxAttemptsBeforeLockout; i++) {
        await store.verifyPin('20230104088', '0000', now: base);
      }
      final jumpedClock = base.add(const Duration(minutes: 10));
      expect(
        store.remainingLockout('20230104088', now: jumpedClock),
        greaterThan(const Duration(seconds: 20)),
      );
    });
  });

  group('AustHolidayCalendar (Official 2027 Holidays)', () {
    test('contains all 20 official holidays and computes next holiday cleanly',
        () {
      expect(testHolidays.holidays.length, 20);

      final dec2026 = DateTime(2026, 12, 19);
      final next = testHolidays.nextHoliday(dec2026)!;
      expect(next.name, 'Shab-e-Meraj');
      expect(next.dateLabel, '06 January 2027');
      expect(next.daysUntil(dec2026), 18);

      final eidFitr = testHolidays.holidays
          .firstWhere((h) => h.name == 'Eid-ul-Fitr');
      expect(eidFitr.durationDays, 7);

      final eidAzha = testHolidays.holidays
          .firstWhere((h) => h.name.contains('Eid-ul-Azha'));
      expect(eidAzha.durationDays, 5);
    });
  });

  group('Security & Bug Fix Regressions', () {
    test('FeedbackService.buildPayload includes sender name only and omits PII',
        () {
      final payload = FeedbackService.buildPayload(
        senderName: 'Tanvir Ahmed',
        category: 'Bug Report',
        subject: 'Routine filter',
        message: 'Everything works smoothly now.',
      );

      expect(payload, contains('Sender: Tanvir Ahmed'));
      expect(payload, contains('Category: Bug Report'));
      expect(payload, isNot(contains('---')));
      expect(payload, isNot(contains('Subject:')));
      expect(payload, isNot(contains('Contact:')));
      expect(payload, isNot(contains('Email')));
      expect(payload, isNot(contains('@')));
      expect(payload, isNot(contains('20230104088')));

      final blankPayload = FeedbackService.buildPayload(
        senderName: '   ',
        category: 'General',
        subject: 'Hi',
        message: 'Nice app!',
      );
      expect(blankPayload, contains('Sender: AUST Student'));
      expect(blankPayload, contains('Category: General'));
    });

    test('LiveIumsRepository promotes when gpa > 0 with ungraded carry and disambiguates MPE via gradesheet courses',
        () async {
      final dio = Dio(
        BaseOptions(
          baseUrl: IumsEndpoints.serviceBaseUrl,
          validateStatus: (status) => status != null && status < 500,
        ),
      );
      dio.httpClientAdapter = _StubDioAdapter((options) async {
        final path = options.uri.path;
        Object payload;
        if (path.endsWith(IumsEndpoints.studentProfile)) {
          payload = <String, dynamic>{
            'id': '20240108011',
            'fullName': 'ME Test Student',
            'departmentName': 'Department of Mechanical and Production Engineering',
            'year': 1,
            'academicSemester': 2,
            'theorySection': 'A',
            'sessionalSection': 'A1',
            'currentEnrolledSemesterName': 'Fall, 2025',
          };
        } else if (path.endsWith(IumsEndpoints.studentSummary)) {
          payload = <String, dynamic>{
            'id': '20240108011',
            'programId': '110800',
          };
        } else if (path.contains('academic/gradesheet/')) {
          payload = <Map<String, dynamic>>[
            <String, dynamic>{
              'semesterId': 202502,
              'semesterName': 'Fall, 2025',
              'year': 1,
              'semester': 2,
              'gpa': 3.55,
              'cgpa': 3.55,
              'semesterCrHr': 18.0,
              'cumulativeCrHr': 36.0,
              'regular': <Map<String, dynamic>>[
                <String, dynamic>{
                  'no': 'ME 1201',
                  'title': 'Engineering Mechanics',
                  'crhr': 3.0,
                  'letterGrade': 'A',
                  'gradePoint': 3.75,
                },
                <String, dynamic>{
                  'no': 'ME 1203',
                  'title': 'Thermodynamics',
                  'crhr': 3.0,
                  'letterGrade': 'A-',
                  'gradePoint': 3.50,
                },
                <String, dynamic>{
                  'no': 'IPE 1281',
                  'title': 'Shop Practice',
                  'crhr': 1.5,
                  'letterGrade': 'A',
                  'gradePoint': 3.75,
                },
              ],
              'carry': <Map<String, dynamic>>[
                <String, dynamic>{
                  'no': 'MATH 1101',
                  'title': 'Carry Math',
                  'crhr': 3.0,
                  'letterGrade': '',
                  'gradePoint': 0.0,
                },
              ],
            },
          ];
        } else {
          payload = const <String, dynamic>{};
        }
        return ResponseBody.fromString(
          jsonEncode(payload),
          200,
          headers: const <String, List<String>>{
            Headers.contentTypeHeader: <String>['application/json'],
          },
        );
      });

      final client = IumsApiClient(
        dioOverride: dio,
        initialAccessToken: 'test_token',
      );
      final repo = LiveIumsRepository(client);
      final profile = await repo.fetchProfile();

      expect(profile.year, 2);
      expect(profile.academicSemester, 1);
      expect(profile.yearSemester, '2nd Year · 1st Semester');
      expect(profile.batch, 'Spring, 2026');
      expect(profile.program, 'B.Sc. in Mechanical Engineering');
      expect(
        SectionKey.from(AppIdentity.fromProfile(profile, termId: 'spring2026')),
        'spring2026_me_2-1_a',
      );
    });

    test('LiveIumsRepository caps auto-promotion at 4-2 for CSE and 5-2 for ARCH',
        () async {
      Future<StudentProfile> fetchWith({
        required String department,
        required String program,
        required int year,
        required int semester,
        required String semesterName,
      }) async {
        final dio = Dio(
          BaseOptions(
            baseUrl: IumsEndpoints.serviceBaseUrl,
            validateStatus: (status) => status != null && status < 500,
          ),
        );
        dio.httpClientAdapter = _StubDioAdapter((options) async {
          final path = options.uri.path;
          Object payload;
          if (path.endsWith(IumsEndpoints.studentProfile)) {
            payload = <String, dynamic>{
              'id': '20210104001',
              'fullName': 'Senior Student',
              'departmentName': department,
              'programName': program,
              'year': year,
              'academicSemester': semester,
              'theorySection': 'A',
              'sessionalSection': 'A1',
              'currentEnrolledSemesterName': semesterName,
            };
          } else if (path.endsWith(IumsEndpoints.studentSummary)) {
            payload = <String, dynamic>{
              'id': '20210104001',
              'programId': '110500',
            };
          } else if (path.contains('academic/gradesheet/')) {
            payload = <Map<String, dynamic>>[
              <String, dynamic>{
                'semesterId': 202502,
                'semesterName': semesterName,
                'year': year,
                'semester': semester,
                'gpa': 3.70,
                'cgpa': 3.65,
                'semesterCrHr': 20.0,
                'cumulativeCrHr': 160.0,
                'regular': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'no': 'CS4201',
                    'title': 'Thesis',
                    'crhr': 3.0,
                    'letterGrade': 'A',
                    'gradePoint': 3.75,
                  },
                ],
              },
            ];
          } else {
            payload = const <String, dynamic>{};
          }
          return ResponseBody.fromString(
            jsonEncode(payload),
            200,
            headers: const <String, List<String>>{
              Headers.contentTypeHeader: <String>['application/json'],
            },
          );
        });
        final client = IumsApiClient(
          dioOverride: dio,
          initialAccessToken: 'test_token',
        );
        return LiveIumsRepository(client).fetchProfile();
      }

      final cseFinal = await fetchWith(
        department: 'Computer Science and Engineering',
        program: 'B.Sc. in CSE',
        year: 4,
        semester: 2,
        semesterName: 'Fall, 2025',
      );
      expect(cseFinal.year, 4);
      expect(cseFinal.academicSemester, 2);
      expect(cseFinal.yearSemester, '4th Year · 2nd Semester');
      expect(cseFinal.batch, 'Fall, 2025');

      final archPromoted = await fetchWith(
        department: 'Architecture',
        program: 'Bachelor of Architecture',
        year: 4,
        semester: 2,
        semesterName: 'Fall, 2025',
      );
      expect(archPromoted.year, 5);
      expect(archPromoted.academicSemester, 1);
      expect(archPromoted.yearSemester, '5th Year · 1st Semester');
      expect(archPromoted.batch, 'Spring, 2026');

      final archFinal = await fetchWith(
        department: 'Architecture',
        program: 'Bachelor of Architecture',
        year: 5,
        semester: 2,
        semesterName: 'Fall, 2026',
      );
      expect(archFinal.year, 5);
      expect(archFinal.academicSemester, 2);
      expect(archFinal.yearSemester, '5th Year · 2nd Semester');
      expect(archFinal.batch, 'Fall, 2026');
    });

    test('CgpaCalculator.enrichSemesters sorts AUST 1101/1102 semesterIds chronologically and promotes accurately', () async {
      SemesterResult makeSem(int id, String name, int y, int s, double gpa) {
        return SemesterResult.fromJson(<String, dynamic>{
          'semesterId': id,
          'semesterName': name,
          'year': y,
          'semester': s,
          'gpa': gpa,
          'cgpa': gpa,
          'semesterCrHr': 18.0,
          'cumulativeCrHr': 18.0 * ((y - 1) * 2 + s),
          'regular': <Map<String, dynamic>>[
            <String, dynamic>{
              'no': 'EEE$y${s}01',
              'title': 'Course $y.$s',
              'crhr': 3.0,
              'letterGrade': 'A',
              'gradePoint': 3.75,
            },
          ],
        });
      }

      final enriched = CgpaCalculator.enrichSemesters(<SemesterResult>[
        makeSem(11022024, 'Fall, 2024', 1, 1, 3.4),
        makeSem(11012025, 'Spring, 2025', 1, 2, 3.5),
        makeSem(11022025, 'Fall, 2025', 2, 1, 3.6),
        makeSem(11012026, 'Spring, 2026', 2, 2, 3.7),
      ]);

      expect(
        enriched.map((s) => s.semesterIdNumber).toList(),
        <int>[11012026, 11022025, 11012025, 11022024],
      );
      expect(enriched.first.shortLabel, '2-2');

      // LiveIumsRepository must promote from Spring 2026 (2-2) -> 3-1,
      // not pick Fall 2025 (2-1) because 11022025 > 11012026 numerically.
      final dio = Dio(
        BaseOptions(
          baseUrl: IumsEndpoints.serviceBaseUrl,
          validateStatus: (status) => status != null && status < 500,
        ),
      );
      dio.httpClientAdapter = _StubDioAdapter((options) async {
        final path = options.uri.path;
        Object payload;
        if (path.endsWith(IumsEndpoints.studentProfile)) {
          payload = <String, dynamic>{
            'id': '20240105022',
            'fullName': 'EEE Student',
            'departmentName': 'Electrical and Electronic Engineering',
            'programName': 'B.Sc. in EEE',
            'programId': '110300',
            'year': 2,
            'academicSemester': 2,
            'theorySection': 'C',
            'sessionalSection': 'C1',
            'currentEnrolledSemesterName': 'Spring, 2026',
          };
        } else if (path.contains('academic/gradesheet/')) {
          payload = <Map<String, dynamic>>[
            <String, dynamic>{
              'semesterId': 11022025,
              'semesterName': 'Fall, 2025',
              'year': 2,
              'semester': 1,
              'gpa': 3.60,
              'cgpa': 3.60,
              'semesterCrHr': 18.0,
              'cumulativeCrHr': 54.0,
              'regular': const <Map<String, dynamic>>[],
            },
            <String, dynamic>{
              'semesterId': 11012026,
              'semesterName': 'Spring, 2026',
              'year': 2,
              'semester': 2,
              'gpa': 3.70,
              'cgpa': 3.63,
              'semesterCrHr': 18.0,
              'cumulativeCrHr': 72.0,
              'regular': const <Map<String, dynamic>>[],
            },
          ];
        } else {
          payload = const <String, dynamic>{};
        }
        return ResponseBody.fromString(
          jsonEncode(payload),
          200,
          headers: const <String, List<String>>{
            Headers.contentTypeHeader: <String>['application/json'],
          },
        );
      });
      final repo = LiveIumsRepository(
        IumsApiClient(dioOverride: dio, initialAccessToken: 'test_token'),
      );
      final profile = await repo.fetchProfile();
      expect(profile.year, 3);
      expect(profile.academicSemester, 1);
      expect(
        SectionKey.from(AppIdentity.fromProfile(profile, termId: 'spring2026')),
        'spring2026_eee_3-1_c',
      );
    });

    test('LiveIumsRepository disambiguates 1-1 IPE student from live routine when gradesheets are empty', () async {
      final dio = Dio(
        BaseOptions(
          baseUrl: IumsEndpoints.serviceBaseUrl,
          validateStatus: (status) => status != null && status < 500,
        ),
      );
      dio.httpClientAdapter = _StubDioAdapter((options) async {
        final path = options.uri.path;
        Object payload;
        if (path.endsWith(IumsEndpoints.studentProfile)) {
          payload = <String, dynamic>{
            'id': '20260107015',
            'fullName': 'Fresher IPE Student',
            'departmentName': 'Department of Mechanical and Production Engineering',
            'programName': 'B.Sc. Engineering',
            'programId': '110700',
            'year': 1,
            'academicSemester': 1,
            'theorySection': 'B',
            'sessionalSection': 'B1',
            'currentEnrolledSemesterName': 'Spring, 2026',
          };
        } else if (path.contains('academic/gradesheet/')) {
          payload = const <Map<String, dynamic>>[];
        } else if (path.endsWith(IumsEndpoints.studentsRoutine)) {
          payload = <Map<String, dynamic>>[
            <String, dynamic>{
              'day': 1,
              'startTime': '08:30 AM',
              'endTime': '09:20 AM',
              'course': <String, dynamic>{'no': 'IPE 1101', 'title': 'Intro to IPE'},
            },
            <String, dynamic>{
              'day': 1,
              'startTime': '09:20 AM',
              'endTime': '10:10 AM',
              'course': <String, dynamic>{'no': 'IPE 1103', 'title': 'Manufacturing'},
            },
            <String, dynamic>{
              'day': 2,
              'startTime': '10:10 AM',
              'endTime': '11:00 AM',
              'course': <String, dynamic>{'no': 'ME 1181', 'title': 'Engg Drawing'},
            },
          ];
        } else {
          payload = const <String, dynamic>{};
        }
        return ResponseBody.fromString(
          jsonEncode(payload),
          200,
          headers: const <String, List<String>>{
            Headers.contentTypeHeader: <String>['application/json'],
          },
        );
      });
      final repo = LiveIumsRepository(
        IumsApiClient(dioOverride: dio, initialAccessToken: 'test_token'),
      );
      final profile = await repo.fetchProfile();
      expect(profile.program, 'B.Sc. in Industrial and Production Engineering');
      expect(
        SectionKey.from(AppIdentity.fromProfile(profile, termId: 'spring2026')),
        'spring2026_ipe_1-1_b',
      );
    });

    test('IumsPortalScreen validates initialUrl and trusted portal host', () {
      expect(
        IumsPortalScreen.isTrustedIumsPortalUrl(
          'https://iums.aust.edu/ums-web/iums/#/userHome',
        ),
        isTrue,
      );
      expect(
        IumsPortalScreen.isTrustedIumsPortalUrl(
          'https://evil.example/ums-web/iums/#/userHome',
        ),
        isFalse,
      );
      expect(
        IumsPortalScreen.isTrustedIumsPortalUrl(
          'http://iums.aust.edu/ums-web/iums/#/userHome',
        ),
        isFalse,
      );

      final blocked = IumsPortalScreen.resolveInitialUri(
        captureSessionMode: false,
        initialUrl: 'https://evil.example/phish',
      );
      expect(blocked.toString(), IumsEndpoints.portalUrl);

      final allowed = IumsPortalScreen.resolveInitialUri(
        captureSessionMode: false,
        initialUrl: 'https://aust.edu/notice/3536',
      );
      expect(allowed.toString(), 'https://aust.edu/notice/3536');

      final httpRejected = IumsPortalScreen.resolveInitialUri(
        captureSessionMode: false,
        initialUrl: 'http://aust.edu/notice/3536',
      );
      expect(httpRejected.toString(), IumsEndpoints.portalUrl);
    });

    test('IumsEndpoints encodes special characters in path parameters', () {
      expect(
        IumsEndpoints.userImage('id/with space'),
        'academic/userImage/id%2Fwith%20space',
      );
      expect(
        IumsEndpoints.routineForSemester(
          semesterId: '11 22',
          programId: 'a/b',
          year: 2,
          semester: 1,
          section: 'B 1',
        ),
        'academic/routine/semester/11%2022/program/a%2Fb/year/2/semester/1/section/B%201',
      );
      expect(
        IumsEndpoints.gradesheetsByStudent('2023/01'),
        'academic/gradesheet/2023%2F01',
      );
      expect(
        IumsEndpoints.allPaymentsByStudent('2023 01'),
        'student-payment/allPayments/student-id/2023%2001',
      );
    });

    test(
        'CgpaPinStore hashes PINs, migrates legacy plaintext, enforces lockout, and clears PIN',
        () async {
      final store = CgpaPinStore(useMemoryFallbackForTest: true);
      await store.savePin('20230104088', '4826');

      final raw = await store.debugReadRawPinRecord('20230104088');
      expect(raw, isNotNull);
      expect(raw!.startsWith('v2:'), isTrue);
      expect(raw, isNot(contains('4826')));
      expect(await store.verifyPin('20230104088', '4826'), isTrue);

      // Transparent legacy plaintext migration
      await store.debugSeedLegacyPlaintextPin('legacy_user', '1357');
      expect(await store.hasPin('legacy_user'), isTrue);
      expect(await store.verifyPin('legacy_user', '1357'), isTrue);
      final migrated = await store.debugReadRawPinRecord('legacy_user');
      expect(migrated!.startsWith('v2:'), isTrue);
      expect(migrated, isNot(contains('1357')));

      // Lockout after 5 failed attempts
      final t0 = DateTime(2026, 12, 19, 2, 0);
      for (var i = 0; i < CgpaPinStore.maxAttemptsBeforeLockout; i++) {
        expect(await store.verifyPin('20230104088', '0000', now: t0), isFalse);
      }
      expect(store.remainingLockout('20230104088', now: t0),
          greaterThan(Duration.zero));
      // Correct PIN is rejected while locked out
      expect(await store.verifyPin('20230104088', '4826', now: t0), isFalse);
      // Succeeds again after both monotonic and wall-clock cooldown expire
      store.debugExpireMonotonicLockout('20230104088');
      final afterCooldown = t0.add(const Duration(seconds: 31));
      expect(
        await store.verifyPin('20230104088', '4826', now: afterCooldown),
        isTrue,
      );
      expect(store.failedAttempts('20230104088'), 0);

      // Forgot PIN reset clears stored PIN
      await store.clearPin('20230104088');
      expect(await store.hasPin('20230104088'), isFalse);
    });

    test('PaymentRecord.resolveSemester advances December dates to next Spring',
        () {
      final (label, sortKey) = PaymentRecord.resolveSemester(
        const <String, dynamic>{},
        '18 Dec 2026',
      );
      expect(label, 'Spring, 2027');
      expect(sortKey, 20271);
    });

    test('AppPreferences persists lastStudentId and isolates seen notices',
        () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final sp = await SharedPreferences.getInstance();
      final prefs = AppPreferences(sp);

      await prefs.setLastStudentId('20230104088');
      expect(prefs.lastStudentId, '20230104088');

      await prefs.markNoticesSeenFor('20230104088', ['101', '102']);
      await prefs.markNoticesSeenFor('20230104099', ['201']);
      expect(prefs.seenNoticeIdsFor('20230104088'), {'101', '102'});
      expect(prefs.seenNoticeIdsFor('20230104099'), {'201'});

      await prefs.clearSession();
      expect(prefs.lastStudentId, isNull);
    });
  });

  group('CgpaPinStore Low-End Android Persistence Regressions', () {
    test(
        'persists hashed PIN and biometric preference across restart when Keystore throws PlatformException',
        () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final sp = await SharedPreferences.getInstance();

      final storeLaunch1 = CgpaPinStore(
        storage: const _FailingSecureStorage(),
        prefs: sp,
      );
      await storeLaunch1.savePin('20230104088', '4826');
      await storeLaunch1.setBiometricEnabled('20230104088', true);

      final rawInPrefs = sp.getString('cgpa_pin_v1_20230104088');
      expect(rawInPrefs, isNotNull);
      expect(rawInPrefs!.startsWith('v2:'), isTrue);
      expect(rawInPrefs, isNot(contains('4826')));

      // Simulate cold restart with fresh CgpaPinStore instance
      final storeLaunch2 = CgpaPinStore(
        storage: const _FailingSecureStorage(),
        prefs: sp,
      );
      expect(await storeLaunch2.hasPin('20230104088'), isTrue);
      expect(await storeLaunch2.verifyPin('20230104088', '4826'), isTrue);
      expect(await storeLaunch2.isBiometricEnabled('20230104088'), isTrue);
    });

    test(
        'persists PIN across restart when FlutterSecureStorage silently drops writes',
        () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final sp = await SharedPreferences.getInstance();

      final storeLaunch1 = CgpaPinStore(
        storage: const _NoOpWriteSecureStorage(),
        prefs: sp,
      );
      await storeLaunch1.savePin('20230104088', '7391');

      final storeLaunch2 = CgpaPinStore(
        storage: const _NoOpWriteSecureStorage(),
        prefs: sp,
      );
      expect(await storeLaunch2.hasPin('20230104088'), isTrue);
      expect(await storeLaunch2.verifyPin('20230104088', '7391'), isTrue);
    });

    test(
        'self-heals existing v1.0.0 hashed PIN from Keystore into SharedPreferences and does not mirror plaintext',
        () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final sp = await SharedPreferences.getInstance();
      final backing = <String, String>{};
      final secure = _InMemorySecureStorage(backing);

      // Seed a v1.0.0 hashed record solely in secure storage
      final seedStore = CgpaPinStore(
        storage: secure,
        prefsLoader: () async => throw Exception('prefs unavailable'),
      );
      await seedStore.savePin('20230104088', '2468');
      expect(sp.getString('cgpa_pin_v1_20230104088'), isNull);
      expect(backing['cgpa_pin_v1_20230104088']!.startsWith('v2:'), isTrue);

      // First read with healthy prefs self-heals hashed record into prefs
      final upgradedStore = CgpaPinStore(storage: secure, prefs: sp);
      expect(await upgradedStore.hasPin('20230104088'), isTrue);
      expect(
        sp.getString('cgpa_pin_v1_20230104088'),
        backing['cgpa_pin_v1_20230104088'],
      );

      // Even if Keystore later fails permanently, PIN survives in prefs
      final afterKeystoreFailure = CgpaPinStore(
        storage: const _FailingSecureStorage(),
        prefs: sp,
      );
      expect(await afterKeystoreFailure.hasPin('20230104088'), isTrue);
      expect(
        await afterKeystoreFailure.verifyPin('20230104088', '2468'),
        isTrue,
      );

      // Legacy plaintext PIN in Keystore must NOT be mirrored into prefs
      final legacyStore = CgpaPinStore(storage: secure, prefs: sp);
      await legacyStore.debugSeedLegacyPlaintextPin('legacy_id', '1357');
      expect(await legacyStore.hasPin('legacy_id'), isTrue);
      expect(sp.getString('cgpa_pin_v1_legacy_id'), isNull);

      // Upon successful verify, it upgrades to v2: hash and persists in prefs
      expect(await legacyStore.verifyPin('legacy_id', '1357'), isTrue);
      final upgradedLegacy = sp.getString('cgpa_pin_v1_legacy_id');
      expect(upgradedLegacy, isNotNull);
      expect(upgradedLegacy!.startsWith('v2:'), isTrue);
      expect(upgradedLegacy, isNot(contains('1357')));
    });

    test(
        'clearPin clears biometric preference, tombstones failed Keystore delete, and allows saving a new PIN',
        () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final sp = await SharedPreferences.getInstance();
      final backing = <String, String>{};
      final secure = _InMemorySecureStorage(backing);

      final store = CgpaPinStore(storage: secure, prefs: sp);
      await store.savePin('20230104088', '1111');
      await store.setBiometricEnabled('20230104088', true);

      // Simulate Keystore delete failing while prefs remain writable
      secure.failDelete = true;
      await store.clearPin('20230104088');

      // Stale Keystore record must NOT resurrect across restarts
      final afterRestart = CgpaPinStore(storage: secure, prefs: sp);
      expect(await afterRestart.hasPin('20230104088'), isFalse);
      expect(await afterRestart.isBiometricEnabled('20230104088'), isFalse);

      // Setting a new PIN overwrites the tombstone cleanly
      await afterRestart.savePin('20230104088', '2222');
      expect(await afterRestart.hasPin('20230104088'), isTrue);
      expect(await afterRestart.verifyPin('20230104088', '2222'), isTrue);
      expect(await afterRestart.verifyPin('20230104088', '1111'), isFalse);
    });

    test(
        'throws CgpaPinPersistenceException when both storage layers fail without phantom RAM state',
        () async {
      final store = CgpaPinStore(
        storage: const _FailingSecureStorage(),
        prefsLoader: () async => throw Exception('storage unavailable'),
      );

      await expectLater(
        store.savePin('20230104088', '1234'),
        throwsA(isA<CgpaPinPersistenceException>()),
      );
      expect(await store.hasPin('20230104088'), isFalse);
      expect(await store.verifyPin('20230104088', '1234'), isFalse);
    });

    test(
        'migrates default and N/A fallback PIN and biometric preference to real studentId while preserving isolation',
        () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final sp = await SharedPreferences.getInstance();

      final store = CgpaPinStore(
        storage: const _FailingSecureStorage(),
        prefs: sp,
      );
      await store.savePin('N/A', '5678');
      await store.setBiometricEnabled('N/A', true);
      expect(sp.getString('cgpa_pin_v1_default'), isNotNull);
      expect(sp.getString('cgpa_pin_v1_n_a'), isNull);

      // Next check with real student ID migrates and cleans up default keys
      expect(await store.hasPin('20230104088'), isTrue);
      expect(await store.verifyPin('20230104088', '5678'), isTrue);
      expect(await store.isBiometricEnabled('20230104088'), isTrue);
      expect(await store.hasPin('default'), isFalse);
      expect(await store.isBiometricEnabled('default'), isFalse);
      expect(sp.getString('cgpa_pin_v1_default'), anyOf(isNull, '__cleared__'));
      expect(sp.getString('cgpa_bio_v1_default'), anyOf(isNull, '__cleared__'));

      // Another student ID stays isolated with no PIN
      expect(await store.hasPin('20230104099'), isFalse);
      expect(await store.isBiometricEnabled('20230104099'), isFalse);
    });

    test(
        'persists brute-force lockout across cold restart and clamps backward clock skew',
        () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final sp = await SharedPreferences.getInstance();
      final t0 = DateTime(2026, 12, 22, 10, 0);

      final storeLaunch1 = CgpaPinStore(
        storage: const _FailingSecureStorage(),
        prefs: sp,
      );
      await storeLaunch1.savePin('20230104088', '4826');
      for (var i = 0; i < CgpaPinStore.maxAttemptsBeforeLockout; i++) {
        expect(
          await storeLaunch1.verifyPin('20230104088', '0000', now: t0),
          isFalse,
        );
      }

      // Cold restart preserves lockout state
      final storeLaunch2 = CgpaPinStore(
        storage: const _FailingSecureStorage(),
        prefs: sp,
      );
      expect(
        await storeLaunch2.verifyPin('20230104088', '4826', now: t0),
        isFalse,
      );
      expect(
        storeLaunch2.failedAttempts('20230104088'),
        CgpaPinStore.maxAttemptsBeforeLockout,
      );
      expect(
        storeLaunch2.remainingLockout('20230104088', now: t0),
        greaterThan(Duration.zero),
      );

      // Backward clock jump clamps remaining lockout to <= 300 seconds
      final skewedClock = t0.subtract(const Duration(days: 2));
      expect(
        storeLaunch2.remainingLockout('20230104088', now: skewedClock),
        lessThanOrEqualTo(const Duration(seconds: 300)),
      );

      // Succeeds once cooldown expires
      expect(
        await storeLaunch2.verifyPin(
          '20230104088',
          '4826',
          now: t0.add(const Duration(seconds: 31)),
        ),
        isTrue,
      );
      expect(storeLaunch2.failedAttempts('20230104088'), 0);
    });
  });

  group('AppUpdateService (GitHub Releases In-App Updater)', () {
    test('AppVersion parses tags and compares semantic versions and build numbers accurately', () {
      final v100b1 = AppVersion.tryParse('1.0.0+1')!;
      final v100Tag = AppVersion.tryParse('v1.0.0')!;
      final v100b2 = AppVersion.tryParse('v1.0.0+2')!;
      final v101 = AppVersion.tryParse('release-1.0.1')!;
      final v199 = AppVersion.tryParse('v1.9.9')!;
      final v200 = AppVersion.tryParse('v2.0.0-beta.1')!;

      expect(v100Tag.isNewerThan(v100b1), isFalse);
      expect(v100b2.isNewerThan(v100b1), isTrue);
      expect(v101.isNewerThan(v100b1), isTrue);
      expect(v200.isNewerThan(v199), isTrue);
      expect(AppVersion.tryParse('latest'), isNull);
    });

    test('isTrustedGitHubDownloadUri allows only HTTPS GitHub hosts', () {
      expect(
        AppUpdateService.isTrustedGitHubDownloadUri(
          Uri.parse('https://github.com/SharifulMihan/AUST_IUMS_APK/releases/download/v1.0.1/app.apk'),
        ),
        isTrue,
      );
      expect(
        AppUpdateService.isTrustedGitHubDownloadUri(
          Uri.parse('https://objects.githubusercontent.com/some/path/app.apk'),
        ),
        isTrue,
      );
      expect(
        AppUpdateService.isTrustedGitHubDownloadUri(
          Uri.parse('http://github.com/SharifulMihan/AUST_IUMS_APK/releases/download/v1.0.1/app.apk'),
        ),
        isFalse,
      );
      expect(
        AppUpdateService.isTrustedGitHubDownloadUri(
          Uri.parse('https://github.com.evil.example/app.apk'),
        ),
        isFalse,
      );
      expect(
        AppUpdateService.isTrustedGitHubDownloadUri(
          Uri.parse('https://evilgithub.com/app.apk'),
        ),
        isFalse,
      );
    });

    test('selectBestApkAsset chooses best matching ABI, universal fallback, or null', () {
      const arm64 = ReleaseAsset(
        name: 'AUST IUMS (arm64-v8a).apk',
        downloadUrl: 'https://github.com/SharifulMihan/AUST_IUMS_APK/releases/download/v1.0.1/arm64.apk',
        sizeBytes: 22000000,
      );
      const arm32 = ReleaseAsset(
        name: 'AUST IUMS (armeabi-v7a).apk',
        downloadUrl: 'https://github.com/SharifulMihan/AUST_IUMS_APK/releases/download/v1.0.1/armv7.apk',
        sizeBytes: 20000000,
      );
      const universal = ReleaseAsset(
        name: 'AUST-IUMS.apk',
        downloadUrl: 'https://github.com/SharifulMihan/AUST_IUMS_APK/releases/download/v1.0.1/universal.apk',
        sizeBytes: 30000000,
      );

      expect(
        AppUpdateService.selectBestApkAsset(
          [arm32, arm64],
          ['arm64-v8a', 'armeabi-v7a'],
        )?.matchedAbi,
        'arm64-v8a',
      );
      expect(
        AppUpdateService.selectBestApkAsset(
          [arm32],
          ['arm64-v8a', 'armeabi-v7a'],
        )?.matchedAbi,
        'armeabi-v7a',
      );
      expect(
        AppUpdateService.selectBestApkAsset(
          [universal],
          ['x86_64'],
        )?.matchedAbi,
        'universal',
      );
      expect(
        AppUpdateService.selectBestApkAsset(
          [arm64],
          ['x86_64'],
        ),
        isNull,
      );
    });

    test('parseLatestReleaseJson skips draft/prerelease and extracts asset digest and release notes checksum', () {
      const current = AppVersion(major: 1, minor: 0, patch: 0, buildNumber: 1);
      final shaA = 'a' * 64;
      final shaB = 'b' * 64;

      expect(
        AppUpdateService.parseLatestReleaseJson(
          <String, dynamic>{
            'tag_name': 'v1.0.1',
            'draft': true,
            'assets': const <dynamic>[],
          },
          currentVersion: current,
          supportedAbis: const ['arm64-v8a'],
        ),
        isNull,
      );
      expect(
        AppUpdateService.parseLatestReleaseJson(
          <String, dynamic>{
            'tag_name': 'v1.0.1',
            'prerelease': true,
            'assets': const <dynamic>[],
          },
          currentVersion: current,
          supportedAbis: const ['arm64-v8a'],
        ),
        isNull,
      );

      final parsedWithDigest = AppUpdateService.parseLatestReleaseJson(
        <String, dynamic>{
          'tag_name': 'v1.0.1',
          'name': 'AUST IUMS v1.0.1',
          'body': 'Fixed CGPA lock persistence.',
          'html_url': 'https://github.com/SharifulMihan/AUST_IUMS_APK/releases/tag/v1.0.1',
          'assets': <Map<String, dynamic>>[
            <String, dynamic>{
              'name': 'app-arm64-v8a-release.apk',
              'browser_download_url':
                  'https://github.com/SharifulMihan/AUST_IUMS_APK/releases/download/v1.0.1/app-arm64-v8a-release.apk',
              'size': 22744211,
              'digest': 'sha256:$shaA',
            },
          ],
        },
        currentVersion: current,
        supportedAbis: const ['arm64-v8a'],
      );
      expect(parsedWithDigest, isNotNull);
      expect(parsedWithDigest!.asset.sha256Hex, shaA);

      final parsedWithNotesHash = AppUpdateService.parseLatestReleaseJson(
        <String, dynamic>{
          'tag_name': 'v1.0.2',
          'body': 'Checksums:\n$shaB  app-armeabi-v7a-release.apk',
          'assets': <Map<String, dynamic>>[
            <String, dynamic>{
              'name': 'app-armeabi-v7a-release.apk',
              'browser_download_url':
                  'https://github.com/SharifulMihan/AUST_IUMS_APK/releases/download/v1.0.2/app-armeabi-v7a-release.apk',
              'size': 20000000,
            },
          ],
        },
        currentVersion: current,
        supportedAbis: const ['armeabi-v7a'],
      );
      expect(parsedWithNotesHash, isNotNull);
      expect(parsedWithNotesHash!.asset.sha256Hex, shaB);
    });

    test('streams, verifies SHA-256 & ZIP header, caches APK, and rejects tampering/HTML/untrusted redirects', () async {
      final tempDir = await Directory.systemTemp.createTemp('aust_iums_update_test_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final validApkBytes = <int>[0x50, 0x4B, 0x03, 0x04, ...List<int>.filled(60, 0x41)];
      final validSha = sha256.convert(validApkBytes).toString();
      final htmlBytes = utf8.encode('<html>captive portal login</html>');

      var validHits = 0;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      server.listen((req) async {
        switch (req.uri.path) {
          case '/valid.apk':
            validHits++;
            req.response.statusCode = 200;
            req.response.headers.contentLength = validApkBytes.length;
            req.response.add(validApkBytes);
          case '/html.apk':
            req.response.statusCode = 200;
            req.response.headers.contentLength = htmlBytes.length;
            req.response.add(htmlBytes);
          case '/evil-redirect.apk':
            req.response.statusCode = 302;
            req.response.headers.set('location', 'https://evil.example/malware.apk');
          default:
            req.response.statusCode = 404;
        }
        await req.response.close();
      });

      final baseUrl = 'http://127.0.0.1:${server.port}';
      final platform = _FakeUpdatePlatform(updatesDir: tempDir.path);
      final service = AppUpdateService(
        platform: platform,
        minApkBytes: 16,
        allowLoopbackForTest: true,
      );

      AppUpdateInfo makeUpdate(String url, {String? digest, int? size}) => AppUpdateInfo(
            tagName: 'v1.0.1',
            version: const AppVersion(major: 1, minor: 0, patch: 1),
            currentVersion: const AppVersion(major: 1, minor: 0, patch: 0, buildNumber: 1),
            title: 'AUST IUMS v1.0.1',
            releaseNotes: 'Fix',
            releasePageUrl: AppUpdateService.defaultReleasePageUrl,
            asset: ReleaseAsset(
              name: 'app-arm64-v8a-release.apk',
              downloadUrl: url,
              sizeBytes: size ?? validApkBytes.length,
              sha256Hex: digest,
              matchedAbi: 'arm64-v8a',
            ),
          );

      // Valid download succeeds and reports progress
      final progressUpdates = <int>[];
      final path1 = await service.downloadAndVerifyUpdate(
        makeUpdate('$baseUrl/valid.apk', digest: validSha),
        onProgress: (received, _) => progressUpdates.add(received),
      );
      expect(File(path1).existsSync(), isTrue);
      expect(progressUpdates.last, validApkBytes.length);
      expect(validHits, 1);

      // Second call reuses verified cached APK without hitting network
      final path2 = await service.downloadAndVerifyUpdate(
        makeUpdate('$baseUrl/valid.apk', digest: validSha),
      );
      expect(path2, path1);
      expect(validHits, 1);

      // SHA-256 mismatch deletes file and throws
      await File(path1).delete();
      await expectLater(
        service.downloadAndVerifyUpdate(
          makeUpdate('$baseUrl/valid.apk', digest: '0' * 64),
        ),
        throwsA(isA<AppUpdateException>()),
      );
      expect(File('$path1.part').existsSync(), isFalse);
      expect(File(path1).existsSync(), isFalse);

      // HTML captive portal rejected immediately
      await expectLater(
        service.downloadAndVerifyUpdate(
          makeUpdate('$baseUrl/html.apk', size: htmlBytes.length),
        ),
        throwsA(isA<AppUpdateException>()),
      );
      expect(File('$path1.part').existsSync(), isFalse);

      // Redirect to untrusted host blocked
      await expectLater(
        service.downloadAndVerifyUpdate(
          makeUpdate('$baseUrl/evil-redirect.apk'),
        ),
        throwsA(isA<AppUpdateException>()),
      );
    });

    test('checkForUpdate enforces 5m cooldown, caches update during cooldown, supports bypassCooldown & 24h snooze, force override, and HTTP 404 upToDate', () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final sp = await SharedPreferences.getInstance();
      final prefs = AppPreferences(sp);
      var statusCode = 200;
      var hits = 0;

      final dio = Dio()
        ..httpClientAdapter = _StubDioAdapter((options) async {
          hits++;
          if (statusCode == 404) {
            return ResponseBody.fromString('{"message":"Not Found"}', 404, headers: {
              Headers.contentTypeHeader: ['application/json'],
            });
          }
          final body = jsonEncode(<String, dynamic>{
            'tag_name': 'v1.1.0',
            'name': 'AUST IUMS v1.1.0',
            'body': 'In-app updater added.',
            'assets': <Map<String, dynamic>>[
              <String, dynamic>{
                'name': 'AUST IUMS (arm64-v8a).apk',
                'browser_download_url':
                    'https://github.com/SharifulMihan/AUST_IUMS_APK/releases/download/v1.1.0/app-arm64-v8a.apk',
                'size': 22000000,
              },
            ],
          });
          return ResponseBody.fromString(body, 200, headers: {
            Headers.contentTypeHeader: ['application/json'],
          });
        });

      final service = AppUpdateService(
        platform: _FakeUpdatePlatform(updatesDir: '/tmp'),
        prefs: prefs,
        dio: dio,
      );

      final t0 = DateTime(2026, 12, 22, 10, 0);
      final first = await service.checkForUpdate(now: t0);
      expect(first.status, AppUpdateCheckStatus.updateAvailable);
      expect(first.isSnoozed, isFalse);
      expect(hits, 1);

      // Within 5m auto-check interval -> skipped network call, cached update preserved!
      final throttled = await service.checkForUpdate(now: t0.add(const Duration(minutes: 2)));
      expect(throttled.status, AppUpdateCheckStatus.updateAvailable);
      expect(throttled.update!.tagName, 'v1.1.0');
      expect(hits, 1);

      // bypassCooldown hits server immediately while still honoring snooze.
      await service.snoozeUpdate('v1.1.0', now: t0);
      final bypassedSnoozed = await service.checkForUpdate(
        bypassCooldown: true,
        now: t0.add(const Duration(minutes: 3)),
      );
      expect(bypassedSnoozed.status, AppUpdateCheckStatus.updateAvailable);
      expect(bypassedSnoozed.isSnoozed, isTrue);
      expect(hits, 2);

      // After 5m cooldown expires -> fetches fresh again and keeps snooze flag.
      final snoozed = await service.checkForUpdate(now: t0.add(const Duration(minutes: 9)));
      expect(snoozed.status, AppUpdateCheckStatus.updateAvailable);
      expect(snoozed.isSnoozed, isTrue);
      expect(hits, 3);

      // force: true ignores both cooldown and snooze
      final forced = await service.checkForUpdate(
        force: true,
        now: t0.add(const Duration(minutes: 10)),
      );
      expect(forced.status, AppUpdateCheckStatus.updateAvailable);
      expect(forced.isSnoozed, isFalse);
      expect(hits, 4);

      // After 24h snooze expires -> no longer snoozed
      final unsnoozed = await service.checkForUpdate(now: t0.add(const Duration(hours: 25)));
      expect(unsnoozed.status, AppUpdateCheckStatus.updateAvailable);
      expect(unsnoozed.isSnoozed, isFalse);
      expect(hits, 5);

      // HTTP 404 on both CDN manifests & both GitHub APIs clears cache & returns upToDate
      statusCode = 404;
      final none = await service.checkForUpdate(force: true, now: t0.add(const Duration(hours: 26)));
      expect(none.status, AppUpdateCheckStatus.upToDate);
      expect(prefs.cachedUpdateJson, isNull);
      expect(hits, 9);
    });

    test('checkForUpdate uses CDN text/plain manifest without calling rate-limited GitHub API and adds cache-buster when forced', () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final sp = await SharedPreferences.getInstance();
      final prefs = AppPreferences(sp);
      var manifestHits = 0;
      var apiHits = 0;
      final seenUrls = <Uri>[];

      final dio = Dio()
        ..httpClientAdapter = _StubDioAdapter((options) async {
          seenUrls.add(options.uri);
          if (options.uri.host == 'raw.githubusercontent.com') {
            manifestHits++;
            final body = jsonEncode(<String, dynamic>{
              'tag_name': 'v1.2.0',
              'name': 'AUST IUMS v1.2.0',
              'body': 'CDN manifest update.',
              'assets': <Map<String, dynamic>>[
                <String, dynamic>{
                  'name': 'app-arm64-v8a-release.apk',
                  'browser_download_url':
                      'https://github.com/SharifulMihan/AUST_IUMS_APK/releases/download/v1.2.0/app-arm64-v8a-release.apk',
                  'size': 22000000,
                },
              ],
            });
            // Mimic raw.githubusercontent.com serving .json as text/plain
            return ResponseBody.fromString(body, 200, headers: {
              Headers.contentTypeHeader: ['text/plain; charset=utf-8'],
            });
          }
          apiHits++;
          return ResponseBody.fromString('{"message":"API rate limit exceeded"}', 403, headers: {
            Headers.contentTypeHeader: ['application/json'],
          });
        });

      final service = AppUpdateService(
        platform: _FakeUpdatePlatform(updatesDir: '/tmp'),
        prefs: prefs,
        dio: dio,
      );

      final t0 = DateTime(2026, 12, 23, 17, 0);
      final autoRes = await service.checkForUpdate(now: t0);
      expect(autoRes.status, AppUpdateCheckStatus.updateAvailable);
      expect(autoRes.update!.tagName, 'v1.2.0');
      expect(manifestHits, 1);
      expect(apiHits, 0);
      expect(seenUrls.first.queryParameters.containsKey('t'), isFalse);

      final forcedRes = await service.checkForUpdate(force: true, now: t0.add(const Duration(seconds: 10)));
      expect(forcedRes.status, AppUpdateCheckStatus.updateAvailable);
      expect(manifestHits, 2);
      expect(apiHits, 0);
      expect(seenUrls.last.queryParameters.containsKey('t'), isTrue);

      final bypassedRes = await service.checkForUpdate(bypassCooldown: true, now: t0.add(const Duration(seconds: 20)));
      expect(bypassedRes.status, AppUpdateCheckStatus.updateAvailable);
      expect(manifestHits, 3);
      expect(apiHits, 0);
      expect(seenUrls.last.queryParameters.containsKey('t'), isTrue);
    });

    test('checkForUpdate falls back to GitHub Releases API when CDN manifest fails or is stale on force check', () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final sp = await SharedPreferences.getInstance();
      final prefs = AppPreferences(sp);
      var manifestHits = 0;
      var apiHits = 0;
      var manifestReturnsStale = false;

      final dio = Dio()
        ..httpClientAdapter = _StubDioAdapter((options) async {
          if (options.uri.host == 'raw.githubusercontent.com') {
            manifestHits++;
            if (!manifestReturnsStale) {
              return ResponseBody.fromString('Not Found', 404);
            }
            final stale = jsonEncode(<String, dynamic>{
              'tag_name': 'v1.0.0',
              'name': 'AUST IUMS v1.0.0',
              'body': 'Old release.',
              'assets': <Map<String, dynamic>>[
                <String, dynamic>{
                  'name': 'app-arm64-v8a-release.apk',
                  'browser_download_url':
                      'https://github.com/SharifulMihan/AUST_IUMS_APK/releases/download/v1.0.0/app-arm64-v8a-release.apk',
                  'size': 22000000,
                },
              ],
            });
            return ResponseBody.fromString(stale, 200, headers: {
              Headers.contentTypeHeader: ['text/plain; charset=utf-8'],
            });
          }
          apiHits++;
          final body = jsonEncode(<String, dynamic>{
            'tag_name': 'v1.3.0',
            'name': 'AUST IUMS v1.3.0',
            'body': 'Fallback API update.',
            'assets': <Map<String, dynamic>>[
              <String, dynamic>{
                'name': 'app-arm64-v8a-release.apk',
                'browser_download_url':
                    'https://github.com/SharifulMihan/AUST_IUMS_APK/releases/download/v1.3.0/app-arm64-v8a-release.apk',
                'size': 22000000,
              },
            ],
          });
          return ResponseBody.fromString(body, 200, headers: {
            Headers.contentTypeHeader: ['application/json'],
          });
        });

      final service = AppUpdateService(
        platform: _FakeUpdatePlatform(updatesDir: '/tmp'),
        prefs: prefs,
        dio: dio,
      );

      final res = await service.checkForUpdate(now: DateTime(2026, 12, 23, 17, 5));
      expect(res.status, AppUpdateCheckStatus.updateAvailable);
      expect(res.update!.tagName, 'v1.3.0');
      expect(manifestHits, 2);
      expect(apiHits, 1);

      // Force check falls back to GitHub API when CDN manifests are stale (v1.0.0).
      manifestReturnsStale = true;
      final forced = await service.checkForUpdate(
        force: true,
        now: DateTime(2026, 12, 23, 17, 6),
      );
      expect(forced.status, AppUpdateCheckStatus.updateAvailable);
      expect(forced.update!.tagName, 'v1.3.0');
      expect(manifestHits, 4);
      expect(apiHits, 2);

      // Cached update is immediately hydrated by getCachedUpdate().
      final cached = await service.getCachedUpdate(now: DateTime(2026, 12, 23, 17, 7));
      expect(cached.status, AppUpdateCheckStatus.updateAvailable);
      expect(cached.update!.tagName, 'v1.3.0');
    });

    test('Option A dual-repo bridge uses legacy CDN while amraust returns 404, then prefers amraust CDN directly', () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final sp = await SharedPreferences.getInstance();
      final prefs = AppPreferences(sp);
      var amraustExists = false;
      final requestedUrls = <String>[];

      String manifestJson(String repo, String tag) => jsonEncode(<String, dynamic>{
            'tag_name': tag,
            'name': 'amraust $tag',
            'body': 'Mega rebrand update.',
            'assets': <Map<String, dynamic>>[
              <String, dynamic>{
                'name': 'app-arm64-v8a-release.apk',
                'browser_download_url':
                    'https://github.com/SharifulMihan/$repo/releases/download/$tag/app-arm64-v8a-release.apk',
                'size': 22000000,
              },
            ],
          });

      final dio = Dio()
        ..httpClientAdapter = _StubDioAdapter((options) async {
          requestedUrls.add(options.uri.toString());
          if (options.uri.host == 'raw.githubusercontent.com') {
            if (options.uri.path.contains('/amraust/')) {
              if (!amraustExists) {
                return ResponseBody.fromString('Not Found', 404);
              }
              return ResponseBody.fromString(
                manifestJson('amraust', 'v3.1.0'),
                200,
                headers: {Headers.contentTypeHeader: ['text/plain; charset=utf-8']},
              );
            }
            if (options.uri.path.contains('/AUST_IUMS_APK/')) {
              return ResponseBody.fromString(
                manifestJson('AUST_IUMS_APK', 'v3.0.0'),
                200,
                headers: {Headers.contentTypeHeader: ['text/plain; charset=utf-8']},
              );
            }
          }
          return ResponseBody.fromString('{"message":"should not call REST API"}', 403, headers: {
            Headers.contentTypeHeader: ['application/json'],
          });
        });

      final service = AppUpdateService(
        platform: _FakeUpdatePlatform(updatesDir: '/tmp'),
        prefs: prefs,
        dio: dio,
      );

      // Phase 1 (before GitHub rename): amraust 404 -> seamlessly uses legacy CDN, 0 API calls.
      final preRename = await service.checkForUpdate(
        force: true,
        now: DateTime(2026, 12, 26, 3, 10),
      );
      expect(preRename.status, AppUpdateCheckStatus.updateAvailable);
      expect(preRename.update!.tagName, 'v3.0.0');
      expect(
        requestedUrls.any((u) => u.contains('api.github.com')),
        isFalse,
      );
      expect(
        requestedUrls.any((u) => u.contains('raw.githubusercontent.com/SharifulMihan/AUST_IUMS_APK/')),
        isTrue,
      );

      // Phase 2 (after GitHub rename): hits amraust CDN directly, never touches legacy or REST API.
      requestedUrls.clear();
      amraustExists = true;
      final postRename = await service.checkForUpdate(
        force: true,
        now: DateTime(2026, 12, 26, 3, 15),
      );
      expect(postRename.status, AppUpdateCheckStatus.updateAvailable);
      expect(postRename.update!.tagName, 'v3.1.0');
      expect(requestedUrls.length, 1);
      expect(
        requestedUrls.single.startsWith(
          'https://raw.githubusercontent.com/SharifulMihan/amraust/main/releases/latest.json',
        ),
        isTrue,
      );
    });

    test('AppUpdateInfo.extractHighlights formats clean concise bullets and strips checksums', () {
      const githubBody = '''
### What's New in AUST IUMS v2.0.0

- **Stay Signed In & Encrypted Offline Cache:** Opens straight to your Home dashboard with your cached Profile, Results, and Payments even offline — no more re-logging in on every restart.
- **Section-Shared Quizzes:** Share any quiz with your department & section so classmates automatically receive it on Home with duplicate detection, Pin, Hide, Report, and Withdraw controls.
- **Fast Sync:** Improved background refresh speed.

### SHA-256 Checksums

```
a9df0c3b5860ff8793051e98b9e991267f1bbadaead3eded95ebb80f89c3c9c6  app-arm64-v8a-release.apk
14891d7d206996cf6d0efd3345690f3a72b7aeb4381d15c3e4ec060f57380137  app-armeabi-v7a-release.apk
```
''';

      final highlights = AppUpdateInfo.extractHighlights(githubBody);
      expect(highlights, const <String>[
        'Stay Signed In & Encrypted Offline Cache',
        'Section-Shared Quizzes',
        'Fast Sync: Improved background refresh speed.',
      ]);

      expect(
        AppUpdateInfo.extractHighlights('• Fixed login issue\n* Faster routine load'),
        const <String>['Fixed login issue', 'Faster routine load'],
      );
      expect(
        AppUpdateInfo.extractHighlights('### Heading only\n\n---\n'),
        const <String>['Bug fixes and performance improvements.'],
      );
    });

    test('checkForUpdate times out promptly, skips retrying timed-out host, and preserves upToDate if manifest already confirmed latest', () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final sp = await SharedPreferences.getInstance();
      final prefs = AppPreferences(sp);
      final requestedHosts = <String>[];
      var manifestUpToDate = false;

      final dio = Dio()
        ..httpClientAdapter = _StubDioAdapter((options) async {
          requestedHosts.add(options.uri.host);
          if (manifestUpToDate && options.uri.host == 'raw.githubusercontent.com') {
            final body = jsonEncode(<String, dynamic>{
              'tag_name': 'v1.0.0',
              'name': 'AUST IUMS v1.0.0',
              'body': 'Already on latest.',
              'assets': <Map<String, dynamic>>[
                <String, dynamic>{
                  'name': 'app-arm64-v8a-release.apk',
                  'browser_download_url':
                      'https://github.com/SharifulMihan/AUST_IUMS_APK/releases/download/v1.0.0/app-arm64-v8a-release.apk',
                  'size': 22000000,
                },
              ],
            });
            return ResponseBody.fromString(body, 200, headers: {
              Headers.contentTypeHeader: ['text/plain; charset=utf-8'],
            });
          }
          await Future<void>.delayed(const Duration(milliseconds: 500));
          return ResponseBody.fromString('{}', 200, headers: {
            Headers.contentTypeHeader: ['application/json'],
          });
        });

      final service = AppUpdateService(
        platform: _FakeUpdatePlatform(updatesDir: '/tmp'),
        prefs: prefs,
        dio: dio,
        checkRequestTimeout: const Duration(milliseconds: 80),
        checkTotalTimeout: const Duration(milliseconds: 250),
      );

      final sw = Stopwatch()..start();
      final timedOut = await service.checkForUpdate(
        force: true,
        now: DateTime(2026, 12, 31, 12, 0),
      );
      sw.stop();

      expect(timedOut.status, AppUpdateCheckStatus.error);
      expect(timedOut.errorMessage?.toLowerCase(), contains('timed out'));
      expect(sw.elapsedMilliseconds, lessThan(450));
      // Each unreachable host is only attempted once instead of retrying legacy URL.
      expect(
        requestedHosts.where((h) => h == 'raw.githubusercontent.com').length,
        1,
      );
      expect(
        requestedHosts.where((h) => h == 'api.github.com').length,
        1,
      );

      // When CDN manifest confirmed up-to-date and Tier 2 API hangs/times out,
      // force check promptly returns upToDate with currentVersion.
      requestedHosts.clear();
      manifestUpToDate = true;
      final sw2 = Stopwatch()..start();
      final upToDate = await service.checkForUpdate(
        force: true,
        now: DateTime(2026, 12, 31, 12, 1),
      );
      sw2.stop();

      expect(upToDate.status, AppUpdateCheckStatus.upToDate);
      expect(upToDate.currentVersion, isNotNull);
      expect(sw2.elapsedMilliseconds, lessThan(400));
      expect(
        requestedHosts.where((h) => h == 'api.github.com').length,
        1,
      );
    });
  });

  group('BiometricAuthService fingerprint capability checks', () {
    test('respects explicit overrideBiometricAvailable and overrideAuthResult',
        () async {
      final unavailable = BiometricAuthService(
        overrideBiometricAvailable: false,
        overrideAuthResult: false,
      );
      expect(await unavailable.hasEnrolledBiometrics(), isFalse);
      expect(await unavailable.authenticate(), isFalse);

      final available = BiometricAuthService(
        overrideBiometricAvailable: true,
        overrideAuthResult: true,
      );
      expect(await available.hasEnrolledBiometrics(), isTrue);
      expect(await available.authenticate(), isTrue);
    });

    test(
        'Android device without fingerprint hardware reports unavailable even if checker returns false',
        () async {
      final previous = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        var checkedHardware = false;
        final service = BiometricAuthService(
          fingerprintHardwareChecker: () async {
            checkedHardware = true;
            return false;
          },
        );
        expect(await service.hasEnrolledBiometrics(), isFalse);
        expect(checkedHardware, isTrue);
      } finally {
        debugDefaultTargetPlatformOverride = previous;
      }
    });
  });
}

class _FakeUpdatePlatform implements AppUpdatePlatform {
  _FakeUpdatePlatform({required this.updatesDir});

  final String updatesDir;

  @override
  bool get isSupported => true;

  @override
  Future<AppUpdateEnvironment> getEnvironment() async => AppUpdateEnvironment(
        versionName: '1.0.0',
        versionCode: 1,
        supportedAbis: const ['arm64-v8a', 'armeabi-v7a'],
        updatesDir: updatesDir,
        canRequestPackageInstalls: true,
        sdkInt: 34,
      );

  @override
  Future<bool> canRequestPackageInstalls() async => true;

  @override
  Future<bool> openUnknownAppSourcesSettings() async => true;

  @override
  Future<ApkInstallResult> installApk(String filePath) async =>
      const ApkInstallResult(status: ApkInstallStatus.launched);

  @override
  Future<void> cleanupOldApks() async {}
}

class _StubDioAdapter implements HttpClientAdapter {
  _StubDioAdapter(this._handler);

  final Future<ResponseBody> Function(RequestOptions options) _handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      _handler(options);

  @override
  void close({bool force = false}) {}
}

class _FailingSecureStorage extends FlutterSecureStorage {
  const _FailingSecureStorage();

  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    throw PlatformException(
      code: 'keystore_error',
      message: 'EncryptedSharedPreferences initialization failed',
    );
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    throw PlatformException(
      code: 'keystore_error',
      message: 'KeyStoreException',
    );
  }

  @override
  Future<void> delete({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    throw PlatformException(
      code: 'keystore_error',
      message: 'KeyStoreException',
    );
  }
}

class _NoOpWriteSecureStorage extends FlutterSecureStorage {
  const _NoOpWriteSecureStorage();

  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      null;

  @override
  Future<void> write({
    required String key,
    required String? value,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {}

  @override
  Future<void> delete({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {}
}

class _InMemorySecureStorage extends FlutterSecureStorage {
  _InMemorySecureStorage(this._data);

  final Map<String, String> _data;
  bool failDelete = false;

  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      _data[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      _data.remove(key);
    } else {
      _data[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (failDelete) {
      throw PlatformException(
        code: 'keystore_error',
        message: 'Delete failed',
      );
    }
    _data.remove(key);
  }
}
