import 'dart:convert';

import 'package:aust_iums/features/exams/domain/exam_models.dart';
import 'package:aust_iums/features/quizzes/domain/shared_quiz.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final future1 = DateTime(2027, 2, 10, 10, 0);
  final future2 = DateTime(2027, 2, 12, 11, 0);
  final future3 = DateTime(2027, 2, 14, 9, 0);

  group('ScheduledQuiz backward compatibility (v1.0.3 -> v2.0)', () {
    test('decodes legacy v1.0.3 JSON without source field as QuizSource.private',
        () {
      final legacyJson = jsonEncode(<Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'q_legacy_1',
          'subjectName': 'CSE 3201',
          'dateTime': future1.toIso8601String(),
          'topic': 'Chapter 3',
        },
      ]);

      final decoded = ScheduledQuiz.decodeList(legacyJson);
      expect(decoded.length, 1);
      expect(decoded.first.source, QuizSource.private);
      expect(decoded.first.isMine, isTrue);
      expect(decoded.first.isPinned, isFalse);
      expect(decoded.first.remoteId, isNull);
    });
  });

  group('QuizListMerger', () {
    test('merges private + active shared quizzes, honors local hide and report >= 3 auto-hide',
        () {
      final privateQuiz = ScheduledQuiz(
        id: 'priv_1',
        subjectName: 'Math 2101',
        dateTime: future2,
      );

      final remote = <SharedQuizDoc>[
        SharedQuizDoc(
          id: 'rem_ok',
          sectionKey: 'spring2026_cse_3-2_a',
          subjectName: 'CSE 3201',
          topic: 'Normalization',
          dateTime: future1,
          createdByUid: 'uid_alice',
          status: 'active',
          reportCount: 1,
        ),
        SharedQuizDoc(
          id: 'rem_hidden',
          sectionKey: 'spring2026_cse_3-2_a',
          subjectName: 'EEE 2141',
          topic: 'Circuits',
          dateTime: future3,
          createdByUid: 'uid_alice',
          status: 'active',
          reportCount: 0,
        ),
        SharedQuizDoc(
          id: 'rem_reported',
          sectionKey: 'spring2026_cse_3-2_a',
          subjectName: 'Fake Quiz',
          topic: 'Spam',
          dateTime: future3,
          createdByUid: 'uid_alice',
          status: 'active',
          reportCount: 3,
        ),
      ];

      // Classmate (Bob) hides rem_hidden and does not see rem_reported (>= 3 reports).
      final bobList = QuizListMerger.merge(
        privateQuizzes: <ScheduledQuiz>[privateQuiz],
        remoteQuizzes: remote,
        pinnedSnapshots: const <ScheduledQuiz>[],
        hiddenRemoteIds: const <String>{'rem_hidden'},
        currentUid: 'uid_bob',
      );
      expect(
        bobList.map((q) => q.subjectName).toList(),
        ['CSE 3201', 'Math 2101'],
      );
      expect(bobList.first.source, QuizSource.shared);
      expect(bobList.first.isMine, isFalse);

      // Creator (Alice) STILL sees her reported quiz so she sees the warning.
      final aliceList = QuizListMerger.merge(
        privateQuizzes: const <ScheduledQuiz>[],
        remoteQuizzes: remote,
        pinnedSnapshots: const <ScheduledQuiz>[],
        hiddenRemoteIds: const <String>{},
        currentUid: 'uid_alice',
      );
      expect(aliceList.any((q) => q.remoteId == 'rem_reported'), isTrue);
      final reportedForAlice =
          aliceList.firstWhere((q) => q.remoteId == 'rem_reported');
      expect(reportedForAlice.isMine, isTrue);
      expect(reportedForAlice.reportCount, 3);
    });

    test('withdraw rule: withdrawn quiz vanishes for non-pinners, stays for pinners with label',
        () {
      final pinnedCopy = ScheduledQuiz(
        id: 'shared_spring2026_cse_3-2_a_q_pin',
        subjectName: 'CSE 3203',
        dateTime: future1,
        topic: 'Trees',
        source: QuizSource.pinned,
        remoteId: 'q_pin',
        sectionKey: 'spring2026_cse_3-2_a',
        isMine: false,
        isPinned: true,
      );

      // Creator withdrew q_pin so it's no longer in active remote docs.
      final pinnerList = QuizListMerger.merge(
        privateQuizzes: const <ScheduledQuiz>[],
        remoteQuizzes: const <SharedQuizDoc>[],
        pinnedSnapshots: <ScheduledQuiz>[pinnedCopy],
        hiddenRemoteIds: const <String>{},
        currentUid: 'uid_bob',
      );
      expect(pinnerList.length, 1);
      expect(pinnerList.first.isPinned, isTrue);
      expect(pinnerList.first.wasRemovedByPoster, isTrue);

      final nonPinnerList = QuizListMerger.merge(
        privateQuizzes: const <ScheduledQuiz>[],
        remoteQuizzes: const <SharedQuizDoc>[],
        pinnedSnapshots: const <ScheduledQuiz>[],
        hiddenRemoteIds: const <String>{},
        currentUid: 'uid_charlie',
      );
      expect(nonPinnerList, isEmpty);
    });

    test('detects potential duplicate shared quiz for same subject within +/- 2h',
        () {
      final existing = <ScheduledQuiz>[
        ScheduledQuiz(
          id: 'shared_1',
          subjectName: 'CSE 3201',
          dateTime: future1,
          source: QuizSource.shared,
          remoteId: 'rem_1',
        ),
      ];

      expect(
        QuizListMerger.findPotentialDuplicate(
          subjectName: '  cse   3201 ',
          dateTime: future1.add(const Duration(hours: 1, minutes: 30)),
          existingShared: existing,
        )?.remoteId,
        'rem_1',
      );
      expect(
        QuizListMerger.findPotentialDuplicate(
          subjectName: 'CSE 3201',
          dateTime: future1.add(const Duration(hours: 3)),
          existingShared: existing,
        ),
        isNull,
      );
      expect(
        QuizListMerger.findPotentialDuplicate(
          subjectName: 'EEE 2141',
          dateTime: future1,
          existingShared: existing,
        ),
        isNull,
      );
    });
  });
}
