import 'package:aust_iums_admin/models/admin_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SectionKeyHelper', () {
    test('validates canonical section keys', () {
      expect(SectionKeyHelper.isValid('spring2026_cse_3-2_a'), isTrue);
      expect(SectionKeyHelper.isValid('fall2025_eee_1-1_b'), isTrue);
      expect(SectionKeyHelper.isValid('BAD KEY!'), isFalse);
      expect(SectionKeyHelper.isValid('abc'), isFalse);
    });

    test('builds normalized section keys', () {
      expect(
        SectionKeyHelper.build(
          term: 'Spring 2026',
          dept: 'CSE',
          yearSem: '3-2',
          section: 'A',
        ),
        'spring2026_cse_3-2_a',
      );
    });

    test('formats section display label and term', () {
      final fmt = SectionKeyHelper.formatDisplay('spring2026_cse_3-2_a');
      expect(fmt.label, 'CSE · 3-2 · A');
      expect(fmt.term, 'Spring 2026');
    });

    test('supports Architecture 5th year semesters (5-1 and 5-2)', () {
      expect(SectionKeyHelper.yearSemesters, containsAll(<String>['5-1', '5-2']));
      final key = SectionKeyHelper.build(
        term: 'spring2026',
        dept: 'arch',
        yearSem: '5-2',
        section: 'a',
      );
      expect(key, 'spring2026_arch_5-2_a');
      expect(SectionKeyHelper.isValid(key), isTrue);
      final fmt = SectionKeyHelper.formatDisplay(key);
      expect(fmt.label, 'ARCH · 5-2 · A');
      expect(fmt.term, 'Spring 2026');
    });

    test('parseParts extracts term, dept, yearSem, and section', () {
      final parts = SectionKeyHelper.parseParts('spring2026_eee_2-1_b');
      expect(parts, isNotNull);
      expect(parts!.term, 'spring2026');
      expect(parts.dept, 'eee');
      expect(parts.yearSem, '2-1');
      expect(parts.section, 'b');
      expect(SectionKeyHelper.parseParts('invalid'), isNull);
    });
  });

  group('StudentStatsSummary', () {
    test('aggregates logged-in, signed-out, legacy, active windows, sections, and versions', () {
      final now = DateTime.utc(2026, 12, 24, 12, 0);
      final docs = <StudentDeviceDoc>[
        StudentDeviceDoc(
          uid: 'u1',
          sectionKey: 'spring2026_cse_3-2_a',
          isLoggedIn: true,
          lastSeenAt: now.subtract(const Duration(hours: 2)),
          appVersion: '2.1.4',
          platform: 'android',
        ),
        StudentDeviceDoc(
          uid: 'u2',
          sectionKey: 'spring2026_cse_3-2_a',
          isLoggedIn: false,
          lastSeenAt: now.subtract(const Duration(days: 3)),
          appVersion: '2.1.4',
          platform: 'android',
        ),
        const StudentDeviceDoc(
          uid: 'u3',
          sectionKey: 'spring2026_eee_2-1_b',
        ),
        StudentDeviceDoc(
          uid: 'u4',
          sectionKey: 'spring2026_eee_2-1_b',
          isLoggedIn: true,
          lastSeenAt: now.subtract(const Duration(days: 10)),
          appVersion: '2.1.3',
          platform: 'android',
        ),
      ];

      final summary = StudentStatsSummary.fromDocs(docs, now: now);
      expect(summary.totalDevices, 4);
      expect(summary.loggedInCount, 2);
      expect(summary.signedOutCount, 1);
      expect(summary.legacyCount, 1);
      expect(summary.active24hCount, 1);
      expect(summary.active7dCount, 2);
      expect(summary.sectionSummaries, hasLength(2));
      expect(summary.sectionSummaries.first.sectionKey, 'spring2026_cse_3-2_a');
      expect(summary.sectionSummaries.first.loggedIn, 1);
      expect(summary.sectionSummaries.first.active24h, 1);
      expect(summary.versionCounts.first.key, 'v2.1.4');
      expect(summary.versionCounts.first.value, 2);
      expect(summary.versionCounts.last.key, 'Legacy / unknown');
      expect(summary.versionCounts.last.value, 1);
    });

    test('sorts App Versions newest-first sequentially regardless of count', () {
      final docs = <StudentDeviceDoc>[
        const StudentDeviceDoc(uid: 'u1', sectionKey: 'spring2026_cse_2-1_b', appVersion: '2.1.6'),
        const StudentDeviceDoc(uid: 'u2', sectionKey: 'spring2026_cse_2-1_b', appVersion: '2.1.6'),
        const StudentDeviceDoc(uid: 'u3', sectionKey: 'spring2026_cse_2-1_b', appVersion: '2.1.6'),
        const StudentDeviceDoc(uid: 'u4', sectionKey: 'spring2026_cse_2-1_b', appVersion: '2.2.0'),
        const StudentDeviceDoc(uid: 'u5', sectionKey: 'spring2026_cse_2-1_b', appVersion: '2.1.4'),
        const StudentDeviceDoc(uid: 'u6', sectionKey: 'spring2026_cse_2-1_b', appVersion: '2.1.5'),
        const StudentDeviceDoc(uid: 'u7', sectionKey: 'spring2026_cse_2-1_b'),
        const StudentDeviceDoc(uid: 'u8', sectionKey: 'spring2026_cse_2-1_b'),
        const StudentDeviceDoc(uid: 'u9', sectionKey: 'spring2026_cse_2-1_b', appVersion: '2.10.0'),
      ];

      final summary = StudentStatsSummary.fromDocs(docs);
      expect(
        summary.versionCounts.map((e) => e.key).toList(),
        <String>['v2.10.0', 'v2.2.0', 'v2.1.6', 'v2.1.5', 'v2.1.4', 'Legacy / unknown'],
      );
    });
  });
}
