import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/cache/snapshot_cache.dart';
import 'package:aust_iums/core/identity/app_identity.dart';
import 'package:aust_iums/core/identity/section_key.dart';
import 'package:aust_iums/core/push/topic_names.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/core/storage/secure_credential_store.dart';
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
      expect(SectionKey.normalizeSection('null'), 'all');
      expect(SectionKey.normalizeSection('none'), 'all');
      expect(SectionKey.normalizeSection('NA'), 'all');
      expect(SectionKey.normalizeSection('TBA'), 'all');
    });

    test('detects dotted department codes and SoB alias', () {
      expect(SectionKey.tryDetectDepartmentCode('SoB'), 'bba');
      expect(SectionKey.tryDetectDepartmentCode('S.O.B.'), 'bba');
      expect(SectionKey.tryDetectDepartmentCode('C.S.E.'), 'cse');
      expect(SectionKey.tryDetectDepartmentCode('E.E.E.'), 'eee');
      expect(SectionKey.tryDetectDepartmentCode('C.E.'), 'ce');
      expect(SectionKey.tryDetectDepartmentCode('I.P.E.'), 'ipe');
      expect(SectionKey.tryDetectDepartmentCode('T.E.'), 'te');
      expect(SectionKey.tryDetectDepartmentCode('B.B.A.'), 'bba');
      expect(SectionKey.tryDetectDepartmentCode('M.E.'), 'me');
    });

    test('validates full matrix across all 8 departments, all semesters, and sections A-D', () {
      const depts = <String>['arch', 'bba', 'ce', 'cse', 'eee', 'ipe', 'me', 'te'];
      const secs = <String>['A', 'B', 'C', 'D'];
      for (final dept in depts) {
        final maxYear = dept == 'arch' ? 5 : 4;
        for (var year = 1; year <= maxYear; year++) {
          for (var sem = 1; sem <= 2; sem++) {
            for (final sec in secs) {
              final id = AppIdentity(
                studentId: '20240100001',
                name: 'Student',
                department: dept.toUpperCase(),
                departmentCode: dept.toUpperCase(),
                yearSemester: '$year-$sem',
                section: '$sec (Lab ${sec}1)',
                year: year,
                academicSemester: sem,
                theorySection: sec,
                termId: 'spring2026',
              );
              final key = SectionKey.from(id, 'spring2026');
              final expected = 'spring2026_${dept}_$year-${sem}_${sec.toLowerCase()}';
              expect(key, expected);
              expect(SectionKey.isValid(key), isTrue);
              expect(TopicNames.forSection(key), 'sec_$key');
              expect(
                SectionKey.displayLabel(id),
                '${dept.toUpperCase()} · $year-$sem · $sec',
              );
            }
          }
        }
      }
    });

    test('self-heals cached AppIdentity with placeholder theorySection and invalid numeric year/sem', () {
      const cached = AppIdentity(
        studentId: '20240104099',
        name: 'Cached Student',
        department: 'Computer Science & Engineering',
        departmentCode: 'CSE',
        yearSemester: '2nd Year · 1st Semester',
        section: 'B (Lab B1)',
        year: 9,
        academicSemester: 0,
        theorySection: 'N/A',
        termId: 'spring2026',
      );
      expect(SectionKey.from(cached, 'spring2026'), 'spring2026_cse_2-1_b');
      expect(SectionKey.displayLabel(cached), 'CSE · 2-1 · B');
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
      // Firebase UID owner persists across sign-out so the same student retains
      // quiz ownership ("Added by you" / "Remove for everyone") upon re-login.
      expect(prefs.firebaseUidOwnerStudentId, '20230104088');
    });

    test('an explicit sign-out prevents a restart from restoring stale data',
        () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final prefs = AppPreferences(await SharedPreferences.getInstance());
      await prefs.saveAppIdentity(
        _identity(departmentCode: 'CSE', termId: 'spring2026'),
      );
      await prefs.setIsSignedIn(false);
      final container = ProviderContainer(
        overrides: [
          appPreferencesProvider.overrideWithValue(prefs),
          initialAccessTokenProvider.overrideWithValue('old-token'),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(appSessionProvider).isAuthenticated, isFalse);
      expect(container.read(iumsApiClientProvider).hasToken, isFalse);
    });

    test('resolves all 8 AUST departments, self-heals BSCENGIN, and handles lab-only section', () {
      // ME with explicit program under MPE
      const meProfile = StudentProfile(
        id: '20240108001',
        name: 'ME Student',
        shortName: 'ME',
        department: 'Department of Mechanical and Production Engineering',
        program: 'B.Sc. in Mechanical Engineering',
        yearSemester: '2nd Year · 1st Semester',
        section: 'A (Lab A1)',
        advisor: 'Dr. Advisor',
        email: 'me@aust.edu',
        phone: '01700000000',
        bloodGroup: 'A+',
        batch: 'Fall, 2025',
        cgpa: 3.5,
        cgpaDelta: 0.0,
        completedCredits: 40,
        totalCredits: 160,
        standing: 'Good',
        year: 2,
        academicSemester: 1,
        programId: '21',
        theorySection: 'A',
      );
      final meIdentity = AppIdentity.fromProfile(meProfile, termId: 'spring2026');
      expect(meIdentity.departmentCode, 'ME');
      expect(SectionKey.from(meIdentity, 'spring2026'), 'spring2026_me_2-1_a');

      // MPE with generic fallback program never produces bscengin
      const mpeGeneric = StudentProfile(
        id: '20240108002',
        name: 'MPE Student',
        shortName: 'MPE',
        department: 'Department of Mechanical and Production Engineering',
        program: 'B.Sc. Engineering',
        yearSemester: '2nd Year · 1st Semester',
        section: 'A',
        advisor: 'Dr. Advisor',
        email: 'mpe@aust.edu',
        phone: '01700000000',
        bloodGroup: 'B+',
        batch: 'Fall, 2025',
        cgpa: 0.0,
        cgpaDelta: 0.0,
        completedCredits: 0,
        totalCredits: 160,
        standing: 'Active',
        year: 2,
        academicSemester: 1,
        theorySection: 'A',
      );
      expect(AppIdentity.fromProfile(mpeGeneric).departmentCode, 'MPE');

      // TE and ARCH with generic fallback program
      const teProfile = StudentProfile(
        id: '20240106001',
        name: 'TE Student',
        shortName: 'TE',
        department: 'Department of Textile Engineering',
        program: 'B.Sc. Engineering',
        yearSemester: '1st Year · 2nd Semester',
        section: 'B',
        advisor: 'Dr. Advisor',
        email: 'te@aust.edu',
        phone: '01700000000',
        bloodGroup: 'O+',
        batch: 'AUST',
        cgpa: 0.0,
        cgpaDelta: 0.0,
        completedCredits: 0,
        totalCredits: 160,
        standing: 'Active',
        year: 1,
        academicSemester: 2,
        theorySection: 'B',
      );
      expect(AppIdentity.fromProfile(teProfile, termId: 'spring2026').departmentCode, 'TE');
      expect(
        SectionKey.from(AppIdentity.fromProfile(teProfile, termId: 'spring2026')),
        'spring2026_te_1-2_b',
      );

      const archProfile = StudentProfile(
        id: '20220101001',
        name: 'ARCH Student',
        shortName: 'ARCH',
        department: 'Department of Architecture',
        program: 'B.Sc. Engineering',
        yearSemester: '5th Year · 1st Semester',
        section: 'A',
        advisor: 'Dr. Advisor',
        email: 'arch@aust.edu',
        phone: '01700000000',
        bloodGroup: 'AB+',
        batch: 'AUST',
        cgpa: 0.0,
        cgpaDelta: 0.0,
        completedCredits: 0,
        totalCredits: 200,
        standing: 'Active',
        year: 5,
        academicSemester: 1,
        theorySection: 'A',
      );
      expect(AppIdentity.fromProfile(archProfile, termId: 'spring2026').departmentCode, 'ARCH');
      expect(
        SectionKey.from(AppIdentity.fromProfile(archProfile, termId: 'spring2026')),
        'spring2026_arch_5-1_a',
      );

      // Self-heal persisted broken BSCENGIN code using identity.department
      const brokenIdentity = AppIdentity(
        studentId: '20240106001',
        name: 'TE Student',
        department: 'Department of Textile Engineering',
        departmentCode: 'BSCENGIN',
        yearSemester: '2nd Year · 1st Semester',
        section: 'A',
        year: 2,
        academicSemester: 1,
        theorySection: 'A',
        termId: 'fall2025',
      );
      expect(SectionKey.from(brokenIdentity, 'spring2026'), 'spring2026_te_2-1_a');
      expect(SectionKey.displayLabel(brokenIdentity), 'TE · 2-1 · A');

      // Empty theorySection with sessionalSection A1 derives theory section A
      final labOnly = StudentProfile.fromJson(const <String, dynamic>{
        'id': '20240108005',
        'fullName': 'Lab Only ME',
        'departmentName': 'Mechanical Engineering',
        'year': 2,
        'academicSemester': 1,
        'theorySection': '',
        'sessionalSection': 'A1',
      });
      expect(labOnly.theorySection, 'A');
      expect(labOnly.section, 'A (Lab A1)');
      expect(
        SectionKey.from(AppIdentity.fromProfile(labOnly), 'spring2026'),
        'spring2026_me_2-1_a',
      );

      // Placeholder theorySection ('N/A') falls back to sessionalSection B1 -> B
      final naTheory = StudentProfile.fromJson(const <String, dynamic>{
        'id': '20240104010',
        'fullName': 'CSE Sec B Student',
        'departmentName': 'Computer Science & Engineering',
        'year': 2,
        'academicSemester': 1,
        'theorySection': 'N/A',
        'sessionalSection': 'B1',
      });
      expect(naTheory.theorySection, 'B');
      expect(naTheory.section, 'B (Lab B1)');
      expect(
        SectionKey.from(AppIdentity.fromProfile(naTheory), 'spring2026'),
        'spring2026_cse_2-1_b',
      );

      // Placeholder theorySection ('-') falls back to explicit section field
      final dashTheory = StudentProfile.fromJson(const <String, dynamic>{
        'id': '20240104011',
        'fullName': 'CSE Sec B Student 2',
        'departmentName': 'Computer Science & Engineering',
        'year': 2,
        'academicSemester': 1,
        'theorySection': '-',
        'sessionalSection': 'N/A',
        'section': 'Section B',
      });
      expect(dashTheory.theorySection, 'B');
      expect(
        SectionKey.from(AppIdentity.fromProfile(dashTheory), 'spring2026'),
        'spring2026_cse_2-1_b',
      );
    });

    test('currentTermIdProvider waits for the first release and restores subsequent terms', () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final prefs = AppPreferences(await SharedPreferences.getInstance());

      final defaultContainer = ProviderContainer(
        overrides: [appPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(defaultContainer.dispose);
      expect(defaultContainer.read(currentTermIdProvider), isNull);

      await prefs.setCachedCurrentTermId('fall2026');
      final persistedContainer = ProviderContainer(
        overrides: [appPreferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(persistedContainer.dispose);
      expect(persistedContainer.read(currentTermIdProvider), 'fall2026');

      await prefs.clearSession();
      expect(prefs.cachedCurrentTermId, 'fall2026');
    });

    test('enterLiveSession clears cached data and resets CGPA lock on account switch',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      FlutterSecureStorage.setMockInitialValues(<String, String>{});
      final prefs = AppPreferences(await SharedPreferences.getInstance());
      final cache = SnapshotCache();
      final credStore = SecureCredentialStore();

      final studentAIdentity = _identity(
        studentId: '20230104088',
        departmentCode: 'CSE',
        termId: 'spring2026',
      );
      await prefs.saveAppIdentity(studentAIdentity);
      await prefs.setAutoSyncEnabled(true);
      await credStore.saveCredentials(
        studentId: '20230104088',
        password: 'pwA',
      );
      await cache.writeProfile(
        const StudentProfile(
          id: '20230104088',
          name: 'Student A',
          shortName: 'A',
          department: 'CSE',
          program: 'B.Sc. CSE',
          yearSemester: '3rd Year · 2nd Semester',
          section: 'A',
          advisor: 'Advisor',
          email: 'a@aust.edu',
          phone: '01700000000',
          bloodGroup: 'O+',
          batch: 'Spring, 2026',
          cgpa: 3.9,
          cgpaDelta: 0.1,
          completedCredits: 100,
          totalCredits: 160,
          standing: 'Good',
        ),
        studentId: '20230104088',
      );

      final container = ProviderContainer(
        overrides: [
          appPreferencesProvider.overrideWithValue(prefs),
          snapshotCacheProvider.overrideWithValue(cache),
          secureCredentialStoreProvider.overrideWithValue(credStore),
          initialAccessTokenProvider.overrideWithValue(null),
          webViewSessionCleanerProvider.overrideWithValue(() async {}),
        ],
      );
      addTearDown(container.dispose);

      container.read(cgpaUnlockedProvider.notifier).state = true;
      expect(container.read(appSessionProvider).studentId, '20230104088');

      // Switch to Student B -> must wipe Student A cache, identity, credentials, and CGPA unlock.
      await container.read(appSessionProvider.notifier).enterLiveSession(
            accessToken: 'Bearer student-b-token',
            studentId: '20230104099',
          );

      expect(container.read(appSessionProvider).studentId, '20230104099');
      expect(container.read(appSessionProvider).identity, isNull);
      expect(container.read(cgpaUnlockedProvider), isFalse);
      expect(await cache.readProfile(), isNull);
      expect(await credStore.readCredentials(), isNull);
      expect(prefs.autoSyncEnabled, isFalse);

      // Re-auth with unknown identity clears previous student cache and studentId.
      await cache.writeProfile(
        const StudentProfile(
          id: '20230104099',
          name: 'Student B',
          shortName: 'B',
          department: 'EEE',
          program: 'B.Sc. EEE',
          yearSemester: '2nd Year · 1st Semester',
          section: 'B',
          advisor: 'Advisor',
          email: 'b@aust.edu',
          phone: '01700000001',
          bloodGroup: 'A+',
          batch: 'Spring, 2026',
          cgpa: 3.5,
          cgpaDelta: 0.0,
          completedCredits: 40,
          totalCredits: 160,
          standing: 'Good',
        ),
        studentId: '20230104099',
      );
      await container.read(appSessionProvider.notifier).enterLiveSession(
            accessToken: 'Bearer unknown-webview-token',
            studentId: null,
            clearCachedDataIfIdentityUnknown: true,
          );
      expect(container.read(appSessionProvider).studentId, isNull);
      expect(await cache.readProfile(), isNull);
    });
  });
}
