import 'package:aust_iums/core/identity/student_presence_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('StudentPresenceService', () {
    test('ignores invalid section keys', () async {
      var writes = 0;
      final service = StudentPresenceService(
        onWriteActive: ({
          required sectionKey,
          appVersion,
          required platform,
        }) async {
          writes++;
        },
      );

      await service.recordActive(sectionKey: 'BAD KEY!');
      await service.recordActive(sectionKey: 'a');
      await service.recordActive(sectionKey: '');
      expect(writes, 0);
    });

    test('safely no-ops when Firebase is uninitialized', () async {
      final service = StudentPresenceService();
      await expectLater(
        service.recordActive(sectionKey: 'spring2026_cse_3-2_a'),
        completes,
      );
      await expectLater(service.recordSignedOut(), completes);
    });

    test('throttles heartbeats per section and resets on sign-out or force', () async {
      var now = DateTime.utc(2026, 12, 24, 10, 0);
      final calls = <String>[];

      final service = StudentPresenceService(
        throttle: const Duration(minutes: 15),
        nowProvider: () => now,
        onWriteActive: ({
          required sectionKey,
          appVersion,
          required platform,
        }) async {
          calls.add('$sectionKey|$appVersion|$platform');
        },
        onWriteSignedOut: () async {
          calls.add('signed_out');
        },
      );

      await service.recordActive(
        sectionKey: 'spring2026_cse_3-2_a',
        appVersion: '2.1.3',
      );
      expect(calls, hasLength(1));

      // Within 15 min for same section -> throttled.
      now = now.add(const Duration(minutes: 5));
      await service.recordActive(
        sectionKey: 'spring2026_cse_3-2_a',
        appVersion: '2.1.3',
      );
      expect(calls, hasLength(1));

      // Force bypasses throttle.
      await service.recordActive(
        sectionKey: 'spring2026_cse_3-2_a',
        appVersion: '2.1.3',
        force: true,
      );
      expect(calls, hasLength(2));

      // Section change bypasses throttle.
      await service.recordActive(
        sectionKey: 'spring2026_cse_3-2_b',
        appVersion: '2.1.3',
      );
      expect(calls, hasLength(3));

      // After throttle window passes -> writes again.
      now = now.add(const Duration(minutes: 16));
      await service.recordActive(
        sectionKey: 'spring2026_cse_3-2_b',
        appVersion: '2.1.3',
      );
      expect(calls, hasLength(4));

      // Sign out resets throttle state.
      await service.recordSignedOut();
      expect(calls.last, 'signed_out');
      await service.recordActive(
        sectionKey: 'spring2026_cse_3-2_b',
        appVersion: '2.1.3',
      );
      expect(calls, hasLength(6));
    });
  });
}
