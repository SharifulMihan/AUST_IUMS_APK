import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';

import '../../../core/network/aust_notice_service.dart';
import '../../bus/domain/bus_timetable.dart';
import '../../exams/domain/exam_models.dart';
import '../../holidays/domain/holiday_models.dart';
import '../../quizzes/domain/shared_quiz.dart';
import '../domain/models/attendance_models.dart';
import '../domain/models/notice_models.dart';
import '../domain/models/payment_models.dart';
import '../domain/models/result_models.dart';
import '../domain/models/routine_models.dart';
import '../domain/models/student_profile.dart';
import 'iums_repository.dart';
import 'routine_catalog_service.dart';

/// Sample AUST CSE dataset used for Guest Mode previews and automated tests.
class DemoIumsRepository implements IumsRepository {
  const DemoIumsRepository({this.catalog});
  final RoutineCatalogService? catalog;

  static const String demoStudentId = '20230104088';
  static const String demoStudentName = 'Saber';
  static const String demoCgpaPin = '1234';
  static const String demoProfilePhotoAsset = 'assets/demo/saber_profile.jpg';
  static Uint8List? _cachedDemoPhoto;

  @override
  bool get isDemo => true;

  @override
  Future<Uint8List?> fetchProfilePhoto(String studentId) async {
    final cached = _cachedDemoPhoto;
    if (cached != null) return cached;
    try {
      final data = await rootBundle.load(demoProfilePhotoAsset);
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      _cachedDemoPhoto = bytes;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<StudentProfile> fetchProfile() async {
    return const StudentProfile(
      id: demoStudentId,
      name: demoStudentName,
      shortName: demoStudentName,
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
      year: 3,
      academicSemester: 2,
      theorySection: 'B',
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

  static const List<RoutineClass> _builtInCse32Routine = <RoutineClass>[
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
      groupTag: 'B1',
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
      groupTag: 'B1',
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
      groupTag: 'B1',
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
      groupTag: 'B1',
    ),
  ];

  @override
  Future<List<RoutineClass>> fetchRoutine() async {
    final source = catalog;
    if (source != null) {
      final loaded = (await source.loadCatalog()).findRoutineForProfile(
        await fetchProfile(),
        allGroups: true,
      );
      if (loaded != null && loaded.isNotEmpty) {
        return loaded;
      }
    }
    return _builtInCse32Routine;
  }

  @override
  Future<PaymentSummary> fetchPayments() async {
    final dueDate = DateTime.now().add(const Duration(days: 12));
    final deadlineLabel = DateFormat('d MMM yyyy').format(dueDate);
    return PaymentSummary(
      totalDueBdt: 38500,
      totalPaidThisYearBdt: 142000,
      nextDeadlineLabel: deadlineLabel,
      records: <PaymentRecord>[
        PaymentRecord(
          id: 'INV-2026-32-02',
          title: '3rd Year 2nd Sem · Tuition (2nd Installment)',
          semester: 'Fall 2026',
          amountBdt: 38500,
          dueDateLabel: 'Due $deadlineLabel',
          status: PaymentStatus.due,
        ),
        const PaymentRecord(
          id: 'INV-2026-32-01',
          title: '3rd Year 2nd Sem · Registration & 1st Installment',
          semester: 'Fall 2026',
          amountBdt: 48000,
          dueDateLabel: '12 Oct 2026',
          status: PaymentStatus.paid,
          receiptNo: 'AUST-882419',
          paidDateLabel: 'Paid 10 Oct 2026',
        ),
        const PaymentRecord(
          id: 'INV-2026-31-02',
          title: '3rd Year 1st Sem · Final Exam & Lab Fee',
          semester: 'Spring 2026',
          amountBdt: 45500,
          dueDateLabel: '20 Jun 2026',
          status: PaymentStatus.paid,
          receiptNo: 'AUST-819044',
          paidDateLabel: 'Paid 18 Jun 2026',
        ),
        const PaymentRecord(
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
    final conflictDate = DateFormat('d MMMM yyyy').format(
      now.add(const Duration(days: 8)),
    );
    final dueDate = DateFormat('d MMM yyyy').format(
      now.add(const Duration(days: 12)),
    );
    final holidayDate = DateFormat('d MMMM yyyy').format(
      now.add(const Duration(days: 6)),
    );
    final resumeDate = DateFormat('d MMMM yyyy').format(
      now.add(const Duration(days: 7)),
    );
    final notices = <NoticeItem>[
      NoticeItem(
        id: 'N-2026-104',
        title: 'Semester Final Examination Routine (Draft)',
        summary:
            'Draft examination schedule for B.Sc. Engineering programs is published for review.',
        body:
            'The Office of the Controller of Examinations has published the draft schedule for the upcoming Semester Final Examinations.\n\n'
            'Students who notice any overlapping course slots or scheduling conflicts must submit an application through their respective Departmental Office before $conflictDate.\n\n'
            'Admit cards will be available in IUMS three days prior to the first examination once tuition dues are cleared.',
        publishedAtLabel: '2 hours ago',
        publishedAt: now.subtract(const Duration(hours: 2)),
        category: NoticeCategory.exam,
        isUnread: true,
        attachmentLabel: 'Final_Exam_Routine_Draft.pdf',
      ),
      NoticeItem(
        id: 'N-2026-103',
        title: '2nd Installment Tuition Fee Payment Deadline Reminder',
        summary:
            'Clear your remaining semester tuition installment by $dueDate to avoid late fine.',
        body:
            'Students of all undergraduate engineering and architecture programs are reminded that the last date for paying the 2nd installment of semester tuition fees without late fine is $dueDate.\n\n'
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
        title: 'Campus Holiday Notice: University Recess',
        summary:
            'Academic classes remain suspended on $holidayDate. Campus offices resume $resumeDate.',
        body:
            'In observance of the scheduled public holiday on $holidayDate, all classes and laboratory sessions at AUST will remain suspended.\n\n'
            'Regular academic activities will resume on $resumeDate as per the routine.',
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

  static List<ScheduledQuiz> demoPrivateQuizzes({DateTime? now}) {
    final base = now ?? DateTime.now();
    return <ScheduledQuiz>[
      ScheduledQuiz(
        id: 'demo_private_quiz_1',
        subjectName: 'CSE3201 · Software Engineering',
        topic: 'Quiz 1 · Agile & UML Diagrams',
        room: '7A04',
        dateTime: DateTime(base.year, base.month, base.day + 5, 8, 30),
        source: QuizSource.private,
        isMine: true,
      ),
    ];
  }

  static List<SharedQuizDoc> demoSharedQuizzes({DateTime? now}) {
    final base = now ?? DateTime.now();
    return <SharedQuizDoc>[
      SharedQuizDoc(
        id: 'demo_shared_quiz_1',
        sectionKey: 'spring2026_cse_3-2_b',
        subjectName: 'CSE3207 · Artificial Intelligence',
        topic: 'Quiz 2 · Heuristic Search & A*',
        room: '7A04',
        dateTime: DateTime(base.year, base.month, base.day + 2, 9, 25),
        createdByUid: 'demo_classmate',
        createdAt: base.subtract(const Duration(hours: 6)),
        status: 'active',
        reportCount: 0,
      ),
    ];
  }

  static AcademicCalendar demoAcademicCalendar({DateTime? now}) {
    final base = now ?? DateTime.now();
    DateTime dayAt(int offset, [int hour = 0, int minute = 0]) =>
        DateTime(base.year, base.month, base.day + offset, hour, minute);
    String rangeLabel(DateTime start, DateTime end) =>
        '${DateFormat('d MMM').format(start)} – ${DateFormat('d MMM yyyy').format(end)}';

    final midBreakStart = dayAt(18);
    final midBreakEnd = dayAt(24, 23, 59);
    final midStart = dayAt(26, 9, 0);
    final midEnd = dayAt(32, 23, 59);
    final plStart = dayAt(68);
    final plEnd = dayAt(81, 23, 59);
    final finalStart = dayAt(83, 9, 0);
    final finalEnd = dayAt(100, 23, 59);
    final resultDay = dayAt(112, 9, 0);

    return AcademicCalendar(
      termId: 'demo_current',
      termLabel: 'Current Semester',
      events: <AcademicExamEvent>[
        AcademicExamEvent(
          id: 'demo_midterm_break',
          title: 'Midterm Break',
          shortTitle: 'Midterm Break',
          dateRangeLabel: rangeLabel(midBreakStart, midBreakEnd),
          details: '1 week break before Midterm Examinations',
          startDate: midBreakStart,
          endDate: midBreakEnd,
          isMajorExam: false,
        ),
        AcademicExamEvent(
          id: 'demo_midterm',
          title: 'Midterm Examinations',
          shortTitle: 'Midterm Exam',
          dateRangeLabel: rangeLabel(midStart, midEnd),
          details: '5 working days + Saturday',
          startDate: midStart,
          endDate: midEnd,
          isMajorExam: true,
        ),
        AcademicExamEvent(
          id: 'demo_prep_leave',
          title: 'Preparatory Leave (PL)',
          shortTitle: 'Prep Leave',
          dateRangeLabel: rangeLabel(plStart, plEnd),
          details: '2 weeks study leave before Semester Final',
          startDate: plStart,
          endDate: plEnd,
          isMajorExam: false,
        ),
        AcademicExamEvent(
          id: 'demo_final',
          title: 'Semester Final Examinations',
          shortTitle: 'Final Exam',
          dateRangeLabel: rangeLabel(finalStart, finalEnd),
          details: 'All undergraduate programs',
          startDate: finalStart,
          endDate: finalEnd,
          isMajorExam: true,
        ),
        AcademicExamEvent(
          id: 'demo_result_pub',
          title: 'Final Result Publication',
          shortTitle: 'Result Publication',
          dateRangeLabel: DateFormat('d MMM yyyy').format(resultDay),
          details: 'Publication of final examination results',
          startDate: resultDay,
          endDate: dayAt(112, 23, 59),
          isMajorExam: false,
        ),
      ],
    );
  }

  static HolidayCalendar demoHolidayCalendar({DateTime? now}) {
    final base = now ?? DateTime.now();
    AustHoliday buildHoliday({
      required String id,
      required String name,
      required int startOffset,
      int spanDays = 1,
      bool subjectToMoon = false,
    }) {
      final start = DateTime(base.year, base.month, base.day + startOffset);
      final end = DateTime(
        base.year,
        base.month,
        base.day + startOffset + spanDays - 1,
      );
      final monthShort = DateFormat('MMM').format(start).toUpperCase();
      final dayBadge = spanDays == 1
          ? start.day.toString().padLeft(2, '0')
          : '${start.day.toString().padLeft(2, '0')}-${end.day.toString().padLeft(2, '0')}';
      final dateLabel = spanDays == 1
          ? DateFormat('dd MMMM yyyy').format(start)
          : '${DateFormat('dd').format(start)} – ${DateFormat('dd MMMM yyyy').format(end)}';
      final dayLabel = spanDays == 1
          ? DateFormat('EEEE').format(start)
          : '${DateFormat('EEEE').format(start)} – ${DateFormat('EEEE').format(end)}';
      return AustHoliday(
        id: id,
        name: name,
        startDate: start,
        endDate: end,
        dateLabel: dateLabel,
        dayLabel: dayLabel,
        monthShort: monthShort,
        dayBadge: dayBadge,
        subjectToMoon: subjectToMoon,
      );
    }

    final holidays = <AustHoliday>[
      buildHoliday(
        id: 'demo_h1',
        name: 'Shab-e-Meraj',
        startOffset: 6,
        subjectToMoon: true,
      ),
      buildHoliday(
        id: 'demo_h2',
        name: 'Shab-e-Barat',
        startOffset: 24,
        subjectToMoon: true,
      ),
      buildHoliday(
        id: 'demo_h3',
        name: 'International Mother Language Day',
        startOffset: 51,
      ),
      buildHoliday(
        id: 'demo_h4',
        name: 'Eid-ul-Fitr',
        startOffset: 66,
        spanDays: 7,
        subjectToMoon: true,
      ),
      buildHoliday(
        id: 'demo_h5',
        name: 'Independence and National Day',
        startOffset: 84,
      ),
      buildHoliday(
        id: 'demo_h6',
        name: "Bengali New Year's Day",
        startOffset: 103,
      ),
    ];

    return HolidayCalendar(
      year: holidays.first.startDate.year,
      title: 'AUST Holidays ${holidays.first.startDate.year}',
      holidays: holidays,
    );
  }

  static RoutineCatalog demoRoutineCatalog() {
    CatalogSlot toCatalogSlot(RoutineClass slot) => CatalogSlot(
          dayIndex: slot.dayIndex,
          startMinutes: slot.startMinutes,
          endMinutes: slot.endMinutes,
          displayCode: slot.courseCode,
          baseCode: slot.courseCode,
          groupTag: slot.groupTag,
          title: slot.courseTitle,
          room: slot.room,
          instructor: slot.instructor,
          isLab: slot.isLab,
        );

    final cseSectionB = _builtInCse32Routine.map(toCatalogSlot).toList();
    final cseSectionA = _builtInCse32Routine
        .map(
          (slot) => CatalogSlot(
            dayIndex: (slot.dayIndex + 1) % 6,
            startMinutes: slot.startMinutes,
            endMinutes: slot.endMinutes,
            displayCode: slot.courseCode,
            baseCode: slot.courseCode,
            groupTag: slot.isLab ? 'A1' : '',
            title: slot.courseTitle,
            room: slot.room == 'Room 7A04' ? 'Room 7A02' : slot.room,
            instructor: slot.instructor,
            isLab: slot.isLab,
          ),
        )
        .toList();

    const eeeSectionA = <CatalogSlot>[
      CatalogSlot(
        dayIndex: 0,
        startMinutes: 8 * 60 + 30,
        endMinutes: 9 * 60 + 20,
        displayCode: 'EEE3201',
        baseCode: 'EEE3201',
        groupTag: '',
        title: 'Power System II',
        room: 'Room 5A03',
        instructor: 'Dr. Mahmudul Karim',
        isLab: false,
      ),
      CatalogSlot(
        dayIndex: 1,
        startMinutes: 9 * 60 + 25,
        endMinutes: 10 * 60 + 15,
        displayCode: 'EEE3205',
        baseCode: 'EEE3205',
        groupTag: '',
        title: 'Microprocessor & Interfacing',
        room: 'Room 5A03',
        instructor: 'Farzana Yasmin',
        isLab: false,
      ),
      CatalogSlot(
        dayIndex: 2,
        startMinutes: 10 * 60 + 30,
        endMinutes: 13 * 60 + 0,
        displayCode: 'EEE3206',
        baseCode: 'EEE3206',
        groupTag: 'A1',
        title: 'Microprocessor Lab',
        room: 'EEE Lab 2 (5B04)',
        instructor: 'Farzana Yasmin',
        isLab: true,
      ),
      CatalogSlot(
        dayIndex: 3,
        startMinutes: 11 * 60 + 15,
        endMinutes: 12 * 60 + 5,
        displayCode: 'EEE3209',
        baseCode: 'EEE3209',
        groupTag: '',
        title: 'Communication Theory',
        room: 'Room 5A05',
        instructor: 'Tanmoy Roy',
        isLab: false,
      ),
    ];

    const eeeSectionB = <CatalogSlot>[
      CatalogSlot(
        dayIndex: 0,
        startMinutes: 9 * 60 + 25,
        endMinutes: 10 * 60 + 15,
        displayCode: 'EEE3201',
        baseCode: 'EEE3201',
        groupTag: '',
        title: 'Power System II',
        room: 'Room 5A05',
        instructor: 'Dr. Mahmudul Karim',
        isLab: false,
      ),
      CatalogSlot(
        dayIndex: 2,
        startMinutes: 8 * 60 + 30,
        endMinutes: 9 * 60 + 20,
        displayCode: 'EEE3205',
        baseCode: 'EEE3205',
        groupTag: '',
        title: 'Microprocessor & Interfacing',
        room: 'Room 5A05',
        instructor: 'Farzana Yasmin',
        isLab: false,
      ),
      CatalogSlot(
        dayIndex: 4,
        startMinutes: 14 * 60 + 0,
        endMinutes: 16 * 60 + 30,
        displayCode: 'EEE3202',
        baseCode: 'EEE3202',
        groupTag: 'B1',
        title: 'Power System Lab',
        room: 'Power Lab (5B01)',
        instructor: 'Dr. Mahmudul Karim',
        isLab: true,
      ),
    ];

    return RoutineCatalog(
      updatedAt: 'demo',
      departments: <DepartmentRoutine>[
        DepartmentRoutine(
          code: 'CSE',
          program: 'B.Sc. in Computer Science and Engineering',
          term: 'Demo Term',
          semesters: <SemesterSchedule>[
            SemesterSchedule(
              id: 'cse_3_2',
              year: 3,
              semester: 2,
              sections: <String, List<CatalogSlot>>{
                'A': cseSectionA,
                'B': cseSectionB,
              },
            ),
          ],
        ),
        const DepartmentRoutine(
          code: 'EEE',
          program: 'B.Sc. in Electrical and Electronic Engineering',
          term: 'Demo Term',
          semesters: <SemesterSchedule>[
            SemesterSchedule(
              id: 'eee_3_2',
              year: 3,
              semester: 2,
              sections: <String, List<CatalogSlot>>{
                'A': eeeSectionA,
                'B': eeeSectionB,
              },
            ),
          ],
        ),
      ],
    );
  }

  static BusTimetable demoBusTimetable() {
    return BusTimetable(
      const <BusService>[
        BusService(
          id: 1,
          name: 'Korotoa',
          bangla: 'করতোয়া',
          fromCampus: true,
          shuttle: false,
          stops: <String>[
            'Campus',
            'Mohakhali',
            'Banani',
            'Airport',
            'Uttara',
          ],
          trips: <BusTrip>[
            BusTrip(810, 885, 'demo_k1'),
            BusTrip(945, 1020, 'demo_k2'),
            BusTrip(1035, 1110, 'demo_k3'),
          ],
        ),
        BusService(
          id: 2,
          name: 'Modhumoti',
          bangla: 'মধুমতী',
          fromCampus: true,
          shuttle: false,
          stops: <String>[
            'Campus',
            'Farmgate',
            'Agargaon',
            'Kazipara',
            'Mirpur 10',
          ],
          trips: <BusTrip>[
            BusTrip(820, 890, 'demo_m1'),
            BusTrip(955, 1025, 'demo_m2'),
            BusTrip(1050, 1120, 'demo_m3'),
          ],
        ),
        BusService(
          id: 3,
          name: 'Surma',
          bangla: 'সুরমা',
          fromCampus: false,
          shuttle: false,
          stops: <String>[
            'Mohammadpur',
            'Dhanmondi',
            'Panthapath',
            'Campus',
          ],
          trips: <BusTrip>[
            BusTrip(435, 495, 'demo_s1'),
            BusTrip(515, 575, 'demo_s2'),
            BusTrip(610, 670, 'demo_s3'),
          ],
        ),
        BusService(
          id: 4,
          name: 'Tejgaon Shuttle',
          bangla: 'তেজগাঁও শাটল',
          fromCampus: true,
          shuttle: true,
          stops: <String>[
            'Campus',
            'Nabisco',
            'Mohakhali',
          ],
          trips: <BusTrip>[
            BusTrip(600, 620, 'demo_t1'),
            BusTrip(720, 740, 'demo_t2'),
            BusTrip(870, 890, 'demo_t3'),
            BusTrip(990, 1010, 'demo_t4'),
          ],
        ),
      ],
    );
  }
}
