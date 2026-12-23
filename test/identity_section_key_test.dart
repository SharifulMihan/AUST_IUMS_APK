import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/identity/app_identity.dart';
import 'package:aust_iums/core/identity/section_key.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/features/shared/domain/models/student_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

AppIdentity _identity({
  String studentId = '20230104088',
  String department = 'Computer Science & Engineering',
  String departmentCode = '',
  String yearSemester = '3rd Year · 2nd Semester',
  int year = 3,
  int academicSemester = 2,
  String section = 'A (Lab A1)',
  String theorySection = 'A',
  String termId = 'Spring, 2026',
}) {
  return AppIdentity(
    studentId: studentId,
    name: 'Tanvir Ahmed',
    department: department,
    departmentCode: departmentCode,
    yearSemester: yearSemester,
    section: section,
    year: year,
    academicSemester: academicSemester,
    theorySection: theorySection,
    programId: '11',
    termId: termId,
  );
}

void main() {
  group('SectionKey normalization', () {
    test('builds exact canonical key matching Firestore and FCM rules', () {
      final key = SectionKey.from(_identity(), 'spring2026');
      expect(key, 'spring2026_cse_3-2_a');
      expect(SectionKey.isValid(key), isTrue);
      expect(SectionKey.displayLabel(_identity()), 'CSE · 3-2 · A');
    });

    test('normalizes department names and short codes accurately', () {
      expect(SectionKey.normalizeDepartmentCode('CSE'), 'cse');
      expect(
        SectionKey.normalizeDepartmentCode('Computer Science & Engineering'),
        'cse',
      );
      expect(
        SectionKey.normalizeDepartmentCode('Computer Science and Engineering'),
        'cse',
      );
      expect(
        SectionKey.normalizeDepartmentCode('Electrical & Electronic Engineering'),
        'eee',
      );
      expect(SectionKey.normalizeDepartmentCode('EEE'), 'eee');
      expect(SectionKey.normalizeDepartmentCode('Civil Engineering'), 'ce');
      expect(SectionKey.normalizeDepartmentCode('Mechanical Engineering'), 'me');
      expect(
        SectionKey.normalizeDepartmentCode(
          'Industrial & Production Engineering',
        ),
        'ipe',
      );
      expect(SectionKey.normalizeDepartmentCode('Textile Engineering'), 'te');
      expect(SectionKey.normalizeDepartmentCode('Architecture'), 'arch');
      expect(SectionKey.normalizeDepartmentCode('School of Business'), 'bba');
      expect(SectionKey.normalizeDepartmentCode('BBA'), 'bba');
    });

    test('normalizes year/semester from numeric fields and text formats', () {
      expect(
        SectionKey.normalizeYearSemester(year: 3, semester: 2),
        '3-2',
      );
      expect(
        SectionKey.normalizeYearSemester(
          rawYearSemester: '3rd Year · 2nd Semester',
        ),
        '3-2',
      );
      expect(
        SectionKey.normalizeYearSemester(
          rawYearSemester: '1st Year 1st Semester',
        ),
        '1-1',
      );
      expect(
        SectionKey.normalizeYearSemester(rawYearSemester: '4.1'),
        '4-1',
      );
      expect(
        SectionKey.normalizeYearSemester(rawYearSemester: '2-2'),
        '2-2',
      );
      expect(
        SectionKey.normalizeYearSemester(rawYearSemester: 'Active Student'),
        'all',
      );
    });

    test('normalizes section strings including lab sub-groups', () {
      expect(SectionKey.normalizeSection('A'), 'a');
      expect(SectionKey.normalizeSection('A (Lab A1)'), 'a');
      expect(SectionKey.normalizeSection('Section B'), 'b');
      expect(SectionKey.normalizeSection('Sec. C'), 'c');
      expect(SectionKey.normalizeSection('B2'), 'b');
      expect(SectionKey.normalizeSection('N/A'), 'all');
      expect(SectionKey.normalizeSection('—'), 'all');
    });

    test('normalizes term strings cleanly', () {
      expect(SectionKey.normalizeTermId('Spring, 2026'), 'spring2026');
      expect(SectionKey.normalizeTermId('Fall 2025'), 'fall2025');
      expect(SectionKey.normalizeTermId('spring2026'), 'spring2026');
      expect(SectionKey.normalizeTermId('AUST'), 'current');
    });

    test('derives valid key from full profile with verbose department name', () {
      const profile = StudentProfile(
        id: '20230104088',
        name: 'Tanvir Ahmed',
        shortName: 'Tanvir',
        department: 'Department of Mechanical and Production Engineering',
        program: 'B.Sc. in Industrial and Production Engineering',
        yearSemester: '2nd Year · 1st Semester',
        section: 'B (Lab B1)',
        advisor: 'Dr. Advisor',
        email: 'student@aust.edu',
        phone: '01700000000',
        bloodGroup: 'O+',
        batch: 'Fall, 2026',
        cgpa: 3.72,
        cgpaDelta: 0.05,
        completedCredits: 60,
        totalCredits: 160,
        standing: 'Good',
        year: 2,
        academicSemester: 1,
        programId: '22',
        theorySection: 'B',
      );

      final identity = AppIdentity.fromProfile(profile);
      expect(identity.departmentCode, 'IPE');
      expect(identity.termId, 'fall2026');
      final key = SectionKey.from(identity);
      expect(key, 'fall2026_ipe_2-1_b');
      expect(SectionKey.isValid(key), isTrue);
    });
  });

  group('AppIdentity persistence & AuthMode.cachedSession', () {
    test('round-trips AppIdentity through JSON and AppPreferences', () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final prefs = AppPreferences(await SharedPreferences.getInstance());

      final identity = _identity(departmentCode: 'CSE', termId: 'spring2026');
      await prefs.saveAppIdentity(identity);

      expect(prefs.appIdentity, identity);
      expect(prefs.lastStudentId, '20230104088');

      await prefs.clearSession();
      expect(prefs.appIdentity, isNull);
      expect(prefs.lastStudentId, isNull);
    });

    test('treats saved identity without token as AuthMode.cachedSession',
        () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      FlutterSecureStorage.setMockInitialValues(const <String, String>{});
      final prefs = AppPreferences(await SharedPreferences.getInstance());
      final identity = _identity(departmentCode: 'CSE', termId: 'spring2026');
      await prefs.saveAppIdentity(identity);

      final container = ProviderContainer(
        overrides: [
          appPreferencesProvider.overrideWithValue(prefs),
          initialAccessTokenProvider.overrideWithValue(null),
          webViewSessionCleanerProvider.overrideWithValue(() async {}),
        ],
      );
      addTearDown(container.dispose);

      final session = container.read(appSessionProvider);
      expect(session.authMode, AuthMode.cachedSession);
      expect(session.isAuthenticated, isTrue);
      expect(session.isCachedSession, isTrue);
      expect(session.hasLiveIumsSession, isFalse);
      expect(session.studentId, '20230104088');
      expect(container.read(sectionKeyProvider), 'spring2026_cse_3-2_a');

      await container.read(appSessionProvider.notifier).signOut();
      final afterSignOut = container.read(appSessionProvider);
      expect(afterSignOut.authMode, AuthMode.unauthenticated);
      expect(afterSignOut.isAuthenticated, isFalse);
      expect(prefs.appIdentity, isNull);
    });
  });
}
