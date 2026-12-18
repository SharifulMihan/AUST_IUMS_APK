import 'dart:typed_data';

import '../domain/models/attendance_models.dart';
import '../domain/models/notice_models.dart';
import '../domain/models/payment_models.dart';
import '../domain/models/result_models.dart';
import '../domain/models/routine_models.dart';
import '../domain/models/student_profile.dart';

/// Contract implemented by [LiveIumsRepository] (and [DemoIumsRepository] for tests).
abstract interface class IumsRepository {
  bool get isDemo;

  Future<StudentProfile> fetchProfile();
  Future<Uint8List?> fetchProfilePhoto(String studentId);
  Future<AcademicResults> fetchResults();
  Future<List<RoutineClass>> fetchRoutine();
  Future<PaymentSummary> fetchPayments();
  Future<List<CourseAttendance>> fetchAttendance();
  Future<List<NoticeItem>> fetchNotices();
}
