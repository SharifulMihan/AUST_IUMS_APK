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
  static const String refreshToken = 'refreshToken';
  static const String userHome = 'userHome';
  static const String studentProfile = 'academic/student/profile';
  static const String studentSummary = 'academic/student';
  static const String activeUgSemester = 'academic/semester/ug/active';
  static const String studentsRoutine = 'academic/routine/studentsRoutine';
  static const String studentDues = 'student-dues';
  static const String notifications = 'notification/10/';

  static String userImage(String studentId) => 'academic/userImage/$studentId';

  static String routineForSemester({
    required String semesterId,
    required String programId,
    required int year,
    required int semester,
    required String section,
  }) =>
      'academic/routine/semester/$semesterId/program/$programId/year/$year/semester/$semester/section/$section';

  static String gradesheetsByStudent(String studentId) =>
      'academic/gradesheet/$studentId';

  static String attendedSemesters(String studentId) =>
      'academic/studentrecord/attended-semesters/studentId/$studentId';

  static String gradesheetBySemester(String semesterId) =>
      'academic/gradesheet/semester/$semesterId';

  static String allPaymentsByStudent(String studentId) =>
      'student-payment/allPayments/student-id/$studentId';
}
