import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kDebugMode;

import '../../../core/network/aust_notice_service.dart';
import '../domain/models/attendance_models.dart';
import '../domain/models/notice_models.dart';
import '../domain/models/payment_models.dart';
import '../domain/models/result_models.dart';
import '../domain/models/routine_models.dart';
import '../domain/models/student_profile.dart';
import 'iums_repository.dart';
import 'routine_catalog_service.dart';

/// Sample AUST CSE dataset used only by automated widget tests.
class DemoIumsRepository implements IumsRepository {
  const DemoIumsRepository({this.catalog});
  final RoutineCatalogService? catalog;

  @override
  bool get isDemo => true;

  @override
  Future<Uint8List?> fetchProfilePhoto(String studentId) async => null;

  @override
  Future<StudentProfile> fetchProfile() async {
    return const StudentProfile(
      id: '20230104088',
      name: 'Tanvir Ahmed Chowdhury',
      shortName: 'Tanvir',
      department: 'Computer Science & Engineering (CSE)',
      program: 'B.Sc. in Computer Science and Engineering',
      yearSemester: '3rd Year · 2nd Semester',
      section: 'B (Group B1)',
      advisor: 'Dr. Farhan Sadik, Associate Professor',
      email: '20230104088@aust.edu',
      phone: '+880 1711-000088',
      bloodGroup: 'O+',
      batch: '51st Batch (Spring 2023)',
      cgpa: 3.74,
      cgpaDelta: 0.06,
      completedCredits: 103.5,
      totalCredits: 160.0,
      standing: 'Good Academic Standing',
    );
  }

  @override
  Future<AcademicResults> fetchResults() async {
    const semesters = <SemesterResult>[
      SemesterResult(
        semesterName: '3rd Year · 1st Semester (Spring 2026)',
        shortLabel: '3-1',
        gpa: 3.84,
        cumulativeCgpa: 3.74,
        credits: 21.0,
        courses: <CourseGrade>[
          CourseGrade(
            courseCode: 'CSE3101',
            courseTitle: 'Database Management Systems',
            credits: 3.0,
            gradeLetter: 'A+',
            gradePoint: 4.00,
          ),
          CourseGrade(
            courseCode: 'CSE3102',
            courseTitle: 'Database Management Systems Lab',
            credits: 1.5,
            gradeLetter: 'A+',
            gradePoint: 4.00,
          ),
          CourseGrade(
            courseCode: 'CSE3103',
            courseTitle: 'Microprocessors & Microcontrollers',
            credits: 3.0,
            gradeLetter: 'A',
            gradePoint: 3.75,
          ),
          CourseGrade(
            courseCode: 'CSE3107',
            courseTitle: 'Operating Systems',
            credits: 3.0,
            gradeLetter: 'A',
            gradePoint: 3.75,
          ),
          CourseGrade(
            courseCode: 'CSE3109',
            courseTitle: 'Digital System Design',
            credits: 3.0,
            gradeLetter: 'A-',
            gradePoint: 3.50,
          ),
          CourseGrade(
            courseCode: 'CSE3110',
            courseTitle: 'Software Development IV (Mobile)',
            credits: 1.5,
            gradeLetter: 'A+',
            gradePoint: 4.00,
          ),
          CourseGrade(
            courseCode: 'HUM3115',
            courseTitle: 'Economics & Accounting',
            credits: 3.0,
            gradeLetter: 'A',
            gradePoint: 3.75,
          ),
          CourseGrade(
            courseCode: 'CSE3100',
            courseTitle: 'Technical Writing & Presentation',
            credits: 3.0,
            gradeLetter: 'A+',
            gradePoint: 4.00,
          ),
        ],
      ),
      SemesterResult(
        semesterName: '2nd Year · 2nd Semester (Fall 2025)',
        shortLabel: '2-2',
        gpa: 3.76,
        cumulativeCgpa: 3.68,
        credits: 21.0,
        courses: <CourseGrade>[
          CourseGrade(
            courseCode: 'CSE2201',
            courseTitle: 'Algorithms',
            credits: 3.0,
            gradeLetter: 'A+',
            gradePoint: 4.00,
          ),
          CourseGrade(
            courseCode: 'CSE2202',
            courseTitle: 'Algorithms Lab',
            credits: 1.5,
            gradeLetter: 'A+',
            gradePoint: 4.00,
          ),
          CourseGrade(
            courseCode: 'CSE2207',
            courseTitle: 'Digital Logic Design',
            credits: 3.0,
            gradeLetter: 'A',
            gradePoint: 3.75,
          ),
          CourseGrade(
            courseCode: 'CSE2209',
            courseTitle: 'Numerical Methods',
            credits: 3.0,
            gradeLetter: 'A-',
            gradePoint: 3.50,
          ),
          CourseGrade(
            courseCode: 'CSE2213',
            courseTitle: 'Computer Architecture',
            credits: 3.0,
            gradeLetter: 'A',
            gradePoint: 3.75,
          ),
          CourseGrade(
            courseCode: 'MATH2201',
            courseTitle: 'Complex Variables & Statistics',
            credits: 3.0,
            gradeLetter: 'B+',
            gradePoint: 3.25,
          ),
        ],
      ),
      SemesterResult(
        semesterName: '2nd Year · 1st Semester (Spring 2025)',
        shortLabel: '2-1',
        gpa: 3.71,
        cumulativeCgpa: 3.65,
        credits: 20.5,
        courses: <CourseGrade>[
          CourseGrade(
            courseCode: 'CSE2103',
            courseTitle: 'Data Structures',
            credits: 3.0,
            gradeLetter: 'A',
            gradePoint: 3.75,
          ),
          CourseGrade(
            courseCode: 'CSE2104',
            courseTitle: 'Data Structures Lab',
            credits: 1.5,
            gradeLetter: 'A+',
            gradePoint: 4.00,
          ),
          CourseGrade(
            courseCode: 'CSE2105',
            courseTitle: 'Digital Electronics & Pulse Tech',
            credits: 3.0,
            gradeLetter: 'A-',
            gradePoint: 3.50,
          ),
          CourseGrade(
            courseCode: 'MATH2101',
            courseTitle: 'Matrices & Vector Analysis',
            credits: 3.0,
            gradeLetter: 'A',
            gradePoint: 3.75,
          ),
        ],
      ),
      SemesterResult(
        semesterName: '1st Year · 2nd Semester (Fall 2024)',
        shortLabel: '1-2',
        gpa: 3.64,
        cumulativeCgpa: 3.61,
        credits: 20.5,
        courses: <CourseGrade>[
          CourseGrade(
            courseCode: 'CSE1205',
            courseTitle: 'Object Oriented Programming',
            credits: 3.0,
            gradeLetter: 'A',
            gradePoint: 3.75,
          ),
          CourseGrade(
            courseCode: 'CSE1206',
            courseTitle: 'Object Oriented Programming Lab',
            credits: 1.5,
            gradeLetter: 'A+',
            gradePoint: 4.00,
          ),
          CourseGrade(
            courseCode: 'CSE1203',
            courseTitle: 'Discrete Mathematics',
            credits: 3.0,
            gradeLetter: 'A-',
            gradePoint: 3.50,
          ),
          CourseGrade(
            courseCode: 'EEE1241',
            courseTitle: 'Basic Electronics',
            credits: 3.0,
            gradeLetter: 'B+',
            gradePoint: 3.25,
          ),
        ],
      ),
      SemesterResult(
        semesterName: '1st Year · 1st Semester (Spring 2024)',
        shortLabel: '1-1',
        gpa: 3.58,
        cumulativeCgpa: 3.58,
        credits: 20.5,
        courses: <CourseGrade>[
          CourseGrade(
            courseCode: 'CSE1101',
            courseTitle: 'Elementary Structured Programming',
            credits: 3.0,
            gradeLetter: 'A',
            gradePoint: 3.75,
          ),
          CourseGrade(
            courseCode: 'CSE1102',
            courseTitle: 'Structured Programming Lab',
            credits: 1.5,
            gradeLetter: 'A+',
            gradePoint: 4.00,
          ),
          CourseGrade(
            courseCode: 'MATH1115',
            courseTitle: 'Calculus & Differential Equations',
            credits: 3.0,
            gradeLetter: 'A-',
            gradePoint: 3.50,
          ),
          CourseGrade(
            courseCode: 'PHY1115',
            courseTitle: 'Physics',
            credits: 3.0,
            gradeLetter: 'B+',
            gradePoint: 3.25,
          ),
        ],
      ),
    ];

    return const AcademicResults(
      cgpa: 3.74,
      completedCredits: 103.5,
      totalCredits: 160.0,
      standing: 'Good Academic Standing',
      semesters: semesters,
    );
  }

  @override
  Future<List<RoutineClass>> fetchRoutine() async {
    final source = catalog;
    if (source != null) {
      return (await source.loadCatalog()).findRoutineForProfile(
            await fetchProfile(), allGroups: true) ?? const [];
    }
    // Only standalone test fixtures omit the catalog.
    if (!kDebugMode) return const [];
    return const <RoutineClass>[
      // Saturday (dayIndex: 0)
      RoutineClass(
        dayIndex: 0,
        startMinutes: 8 * 60 + 30,
        endMinutes: 9 * 60 + 20,
        courseCode: 'CSE3201',
        courseTitle: 'Software Engineering & IS Design',
        room: 'Room 7A04',
        instructor: 'Nafisa Tabassum',
        classType: 'Theory',
        colorIndex: 0,
      ),
      RoutineClass(
        dayIndex: 0,
        startMinutes: 9 * 60 + 25,
        endMinutes: 10 * 60 + 15,
        courseCode: 'CSE3207',
        courseTitle: 'Artificial Intelligence',
        room: 'Room 7A04',
        instructor: 'Dr. Kamrul Hasan',
        classType: 'Theory',
        colorIndex: 1,
      ),
      RoutineClass(
        dayIndex: 0,
        startMinutes: 10 * 60 + 30,
        endMinutes: 13 * 60 + 0,
        courseCode: 'CSE3214',
        courseTitle: 'Operating Systems Lab',
        room: 'CSE Lab 2 (7B03)',
        instructor: 'Mahmudul Islam',
        classType: 'Lab',
        colorIndex: 2,
      ),

      // Sunday (dayIndex: 1)
      RoutineClass(
        dayIndex: 1,
        startMinutes: 9 * 60 + 25,
        endMinutes: 10 * 60 + 15,
        courseCode: 'CSE3211',
        courseTitle: 'Computer Networks',
        room: 'Room 7A06',
        instructor: 'Sadia Afrin',
        classType: 'Theory',
        colorIndex: 3,
      ),
      RoutineClass(
        dayIndex: 1,
        startMinutes: 10 * 60 + 20,
        endMinutes: 11 * 60 + 10,
        courseCode: 'HUM3201',
        courseTitle: 'Industrial Management & Ethics',
        room: 'Room 7A06',
        instructor: 'Tariq Mahmud',
        classType: 'Theory',
        colorIndex: 4,
      ),
      RoutineClass(
        dayIndex: 1,
        startMinutes: 14 * 60 + 0,
        endMinutes: 16 * 60 + 30,
        courseCode: 'CSE3202',
        courseTitle: 'Software Engineering Lab',
        room: 'CSE Lab 1 (7B02)',
        instructor: 'Nafisa Tabassum',
        classType: 'Lab',
        colorIndex: 0,
      ),

      // Monday (dayIndex: 2)
      RoutineClass(
        dayIndex: 2,
        startMinutes: 8 * 60 + 30,
        endMinutes: 9 * 60 + 20,
        courseCode: 'CSE3207',
        courseTitle: 'Artificial Intelligence',
        room: 'Room 7A04',
        instructor: 'Dr. Kamrul Hasan',
        classType: 'Theory',
        colorIndex: 1,
      ),
      RoutineClass(
        dayIndex: 2,
        startMinutes: 9 * 60 + 25,
        endMinutes: 10 * 60 + 15,
        courseCode: 'CSE3203',
        courseTitle: 'Data Communication',
        room: 'Room 7A04',
        instructor: 'Rafiul Karim',
        classType: 'Theory',
        colorIndex: 5,
      ),
      RoutineClass(
        dayIndex: 2,
        startMinutes: 11 * 60 + 15,
        endMinutes: 12 * 60 + 5,
        courseCode: 'CSE3201',
        courseTitle: 'Software Engineering & IS Design',
        room: 'Room 7C01',
        instructor: 'Nafisa Tabassum',
        classType: 'Theory',
        colorIndex: 0,
      ),

      // Tuesday (dayIndex: 3)
      RoutineClass(
        dayIndex: 3,
        startMinutes: 10 * 60 + 20,
        endMinutes: 11 * 60 + 10,
        courseCode: 'CSE3211',
        courseTitle: 'Computer Networks',
        room: 'Room 7A04',
        instructor: 'Sadia Afrin',
        classType: 'Theory',
        colorIndex: 3,
      ),
      RoutineClass(
        dayIndex: 3,
        startMinutes: 11 * 60 + 15,
        endMinutes: 12 * 60 + 5,
        courseCode: 'HUM3201',
        courseTitle: 'Industrial Management & Ethics',
        room: 'Room 7A04',
        instructor: 'Tariq Mahmud',
        classType: 'Theory',
        colorIndex: 4,
      ),
      RoutineClass(
        dayIndex: 3,
        startMinutes: 14 * 60 + 0,
        endMinutes: 16 * 60 + 30,
        courseCode: 'CSE3212',
        courseTitle: 'Computer Networks Lab',
        room: 'Networking Lab (7B05)',
        instructor: 'Sadia Afrin',
        classType: 'Lab',
        colorIndex: 3,
      ),

      // Wednesday (dayIndex: 4)
      RoutineClass(
        dayIndex: 4,
        startMinutes: 9 * 60 + 25,
        endMinutes: 10 * 60 + 15,
        courseCode: 'CSE3203',
        courseTitle: 'Data Communication',
        room: 'Room 7A06',
        instructor: 'Rafiul Karim',
        classType: 'Theory',
        colorIndex: 5,
      ),
      RoutineClass(
        dayIndex: 4,
        startMinutes: 10 * 60 + 20,
        endMinutes: 11 * 60 + 10,
        courseCode: 'CSE3207',
        courseTitle: 'Artificial Intelligence',
        room: 'Room 7A06',
        instructor: 'Dr. Kamrul Hasan',
        classType: 'Theory',
        colorIndex: 1,
      ),

      // Thursday (dayIndex: 5)
      RoutineClass(
        dayIndex: 5,
        startMinutes: 8 * 60 + 30,
        endMinutes: 9 * 60 + 20,
        courseCode: 'CSE3201',
        courseTitle: 'Software Engineering & IS Design',
        room: 'Room 7A04',
        instructor: 'Nafisa Tabassum',
        classType: 'Theory',
        colorIndex: 0,
      ),
      RoutineClass(
        dayIndex: 5,
        startMinutes: 10 * 60 + 30,
        endMinutes: 13 * 60 + 0,
        courseCode: 'CSE3208',
        courseTitle: 'Artificial Intelligence Lab',
        room: 'AI & Robotics Lab',
        instructor: 'Dr. Kamrul Hasan',
        classType: 'Lab',
        colorIndex: 1,
      ),
    ];
  }

  @override
  Future<PaymentSummary> fetchPayments() async {
    return const PaymentSummary(
      totalDueBdt: 38500,
      totalPaidThisYearBdt: 142000,
      nextDeadlineLabel: '28 Dec 2026',
      records: <PaymentRecord>[
        PaymentRecord(
          id: 'INV-2026-32-02',
          title: '3rd Year 2nd Sem · Tuition (2nd Installment)',
          semester: 'Fall 2026',
          amountBdt: 38500,
          dueDateLabel: 'Due 28 Dec 2026',
          status: PaymentStatus.due,
        ),
        PaymentRecord(
          id: 'INV-2026-32-01',
          title: '3rd Year 2nd Sem · Registration & 1st Installment',
          semester: 'Fall 2026',
          amountBdt: 48000,
          dueDateLabel: '12 Oct 2026',
          status: PaymentStatus.paid,
          receiptNo: 'AUST-882419',
          paidDateLabel: 'Paid 10 Oct 2026',
        ),
        PaymentRecord(
          id: 'INV-2026-31-02',
          title: '3rd Year 1st Sem · Final Exam & Lab Fee',
          semester: 'Spring 2026',
          amountBdt: 45500,
          dueDateLabel: '20 Jun 2026',
          status: PaymentStatus.paid,
          receiptNo: 'AUST-819044',
          paidDateLabel: 'Paid 18 Jun 2026',
        ),
        PaymentRecord(
          id: 'INV-2026-31-01',
          title: '3rd Year 1st Sem · Admission & Tuition',
          semester: 'Spring 2026',
          amountBdt: 48500,
          dueDateLabel: '15 Feb 2026',
          status: PaymentStatus.paid,
          receiptNo: 'AUST-774102',
          paidDateLabel: 'Paid 12 Feb 2026',
        ),
      ],
    );
  }

  @override
  Future<List<CourseAttendance>> fetchAttendance() async {
    return const <CourseAttendance>[
      CourseAttendance(
        courseCode: 'CSE3203',
        courseTitle: 'Data Communication',
        attended: 14,
        total: 25,
        colorIndex: 5,
      ),
      CourseAttendance(
        courseCode: 'HUM3201',
        courseTitle: 'Industrial Management & Ethics',
        attended: 17,
        total: 25,
        colorIndex: 4,
      ),
      CourseAttendance(
        courseCode: 'CSE3211',
        courseTitle: 'Computer Networks',
        attended: 19,
        total: 24,
        colorIndex: 3,
      ),
      CourseAttendance(
        courseCode: 'CSE3207',
        courseTitle: 'Artificial Intelligence',
        attended: 21,
        total: 25,
        colorIndex: 1,
      ),
      CourseAttendance(
        courseCode: 'CSE3201',
        courseTitle: 'Software Engineering & IS Design',
        attended: 23,
        total: 26,
        colorIndex: 0,
      ),
      CourseAttendance(
        courseCode: 'CSE3214',
        courseTitle: 'Operating Systems Lab',
        attended: 11,
        total: 12,
        colorIndex: 2,
      ),
    ];
  }

  @override
  Future<List<NoticeItem>> fetchNotices() async {
    final now = DateTime.now();
    final notices = <NoticeItem>[
      NoticeItem(
        id: 'N-2026-104',
        title: 'Fall 2026 Semester Final Examination Routine (Draft)',
        summary:
            'Draft examination schedule for B.Sc. Engineering programs is published for review.',
        body:
            'The Office of the Controller of Examinations has published the draft schedule for the Fall 2026 Semester Final Examinations.\n\n'
            'Students who notice any overlapping course slots or scheduling conflicts must submit an application through their respective Departmental Office before 24 December 2026.\n\n'
            'Admit cards will be available in IUMS three days prior to the first examination once tuition dues are cleared.',
        publishedAtLabel: '2 hours ago',
        publishedAt: now.subtract(const Duration(hours: 2)),
        category: NoticeCategory.exam,
        isUnread: true,
        attachmentLabel: 'Fall_2026_Final_Routine_Draft.pdf',
      ),
      NoticeItem(
        id: 'N-2026-103',
        title: '2nd Installment Tuition Fee Payment Deadline Reminder',
        summary:
            'Clear your remaining semester tuition installment by 28 Dec 2026 to avoid late fine.',
        body:
            'Students of all undergraduate engineering and architecture programs are reminded that the last date for paying the 2nd installment of Fall 2026 tuition fees without late fine is 28 December 2026.\n\n'
            'Payments can be completed via the designated bank booths or online payment gateway inside the official IUMS portal.',
        publishedAtLabel: 'Yesterday',
        publishedAt: now.subtract(const Duration(days: 1)),
        category: NoticeCategory.admin,
        isUnread: true,
      ),
      NoticeItem(
        id: 'N-2026-102',
        title: 'CSE 3.2 Software Engineering Project Showcase Guidelines',
        summary:
            'Team registration and proposal slide submission closes next Sunday at 5:00 PM.',
        body:
            'All 3rd Year 2nd Semester CSE teams enrolled in CSE3202 are requested to finalize their 3-member project groups and upload the 1-page architecture brief.\n\n'
            'Evaluation rubrics prioritize working prototypes, clean documentation, and live demonstration.',
        publishedAtLabel: '3 days ago',
        publishedAt: now.subtract(const Duration(days: 3)),
        category: NoticeCategory.academic,
        isUnread: false,
        attachmentLabel: 'CSE3202_Showcase_Rubric.pdf',
      ),
      NoticeItem(
        id: 'N-2026-101',
        title: 'Campus Holiday Notice: Winter Recess',
        summary:
            'Academic classes remain suspended on 25 December 2026. Campus offices resume 26 December.',
        body:
            'In observance of the scheduled public holiday on 25 December 2026, all classes and laboratory sessions at AUST will remain suspended.\n\n'
            'Regular academic activities will resume on Saturday, 26 December 2026 as per the routine.',
        publishedAtLabel: '5 days ago',
        publishedAt: now.subtract(const Duration(days: 5)),
        category: NoticeCategory.holiday,
        isUnread: false,
      ),
      NoticeItem(
        id: 'N-2026-090',
        title: 'Earlier Semester Registration Archive Notice',
        summary:
            'Archived sample notice older than 14 days to verify recent-only filtering.',
        body:
            'This archived notice is older than the 14-day display window and should be filtered out by default.',
        publishedAtLabel: '20 days ago',
        publishedAt: now.subtract(const Duration(days: 20)),
        category: NoticeCategory.admin,
        isUnread: false,
      ),
    ];
    return AustNoticeService.filterRecent(notices, now);
  }
}
