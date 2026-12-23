/// Verified AUST IUMS URLs, webservice endpoints, and official public notice URL.
abstract final class IumsEndpoints {
  static const String baseUrl = 'https://iums.aust.edu';
  static const String serviceBaseUrl =
      'https://iums.aust.edu/ums-webservice-academic/';

  static const String loginPortalUrl = 'https://iums.aust.edu/ums-web/login/';
  static const String portalUrl =
      'https://iums.aust.edu/ums-web/iums/#/userHome';
  static const String officialNoticeUrl = 'https://aust.edu/notice';

  static const String sessionStorageTokenKey = 'ums.token';
  static const Set<String> allowedHosts = <String>{
    'iums.aust.edu',
    'aust.edu',
    'www.aust.edu',
  };

  static const bool isConfigured = true;

  // Relative to [serviceBaseUrl] (/ums-webservice-academic/)
  static const String login = 'login';
  static const String loginAttemptCount = 'loginAttemptCount';
  static const String refreshToken = 'refreshToken';
  static const String userHome = 'userHome';
  static const String studentProfile = 'academic/student/profile';
  static const String studentSummary = 'academic/student';
  static const String activeUgSemester = 'academic/semester/ug/active';
  static const String studentsRoutine = 'academic/routine/studentsRoutine';
  static const String studentDues = 'student-dues';
  static const String notifications = 'notification/10/';

  static String profilePicture([String id = '0']) =>
      'profilePicture/${Uri.encodeComponent(id)}';

  static String userImage(String studentId) =>
      'academic/userImage/${Uri.encodeComponent(studentId)}';

  static String routineForSemester({
    required String semesterId,
    required String programId,
    required int year,
    required int semester,
    required String section,
  }) =>
      'academic/routine/semester/${Uri.encodeComponent(semesterId)}'
      '/program/${Uri.encodeComponent(programId)}'
      '/year/$year/semester/$semester'
      '/section/${Uri.encodeComponent(section)}';

  static String gradesheetsByStudent(String studentId) =>
      'academic/gradesheet/${Uri.encodeComponent(studentId)}';

  static String attendedSemesters(String studentId) =>
      'academic/studentrecord/attended-semesters/studentId/${Uri.encodeComponent(studentId)}';

  static String gradesheetBySemester(String semesterId) =>
      'academic/gradesheet/semester/${Uri.encodeComponent(semesterId)}';

  static String allPaymentsByStudent(String studentId) =>
      'student-payment/allPayments/student-id/${Uri.encodeComponent(studentId)}';
}
