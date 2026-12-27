import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../exams/domain/exam_models.dart';

/// Allowed report reasons enforced by `backend/firestore.rules`.
enum QuizReportReason {
  wrongDate('wrong_date', 'Wrong date or time'),
  duplicate('duplicate', 'Duplicate quiz'),
  fake('fake', 'Fake or spam'),
  other('other', 'Other issue');

  const QuizReportReason(this.wireValue, this.label);

  final String wireValue;
  final String label;
}

/// Firestore document at `sections/{sectionKey}/quizzes/{quizId}`.
@immutable
class SharedQuizDoc {
  const SharedQuizDoc({
    required this.id,
    required this.sectionKey,
    required this.subjectName,
    required this.topic,
    this.room = '',
    required this.dateTime,
    required this.createdByUid,
    required this.status,
    required this.reportCount,
    this.createdAt,
    this.withdrawnAt,
    this.hasPendingWrites = false,
  });

  final String id;
  final String sectionKey;
  final String subjectName;
  final String topic;
  final String room;
  final DateTime dateTime;
  final String createdByUid;
  final String status; // 'active' | 'withdrawn'
  final int reportCount;
  final DateTime? createdAt;
  final DateTime? withdrawnAt;
  final bool hasPendingWrites;

  bool get isActive => status == 'active';
  bool get isWithdrawn => status == 'withdrawn';

  ScheduledQuiz toScheduledQuiz({
    required String? currentUid,
    required bool isPinned,
    bool isKnownMine = false,
  }) {
    final isMine = isKnownMine ||
        (currentUid != null &&
            currentUid.isNotEmpty &&
            createdByUid == currentUid);
    return ScheduledQuiz(
      id: 'shared_${sectionKey}_$id',
      subjectName: subjectName,
      dateTime: dateTime,
      topic: topic,
      room: room,
      source: isPinned ? QuizSource.pinned : QuizSource.shared,
      remoteId: id,
      sectionKey: sectionKey,
      isMine: isMine,
      reportCount: reportCount,
      isPinned: isPinned,
      isPendingUpload: hasPendingWrites,
      wasRemovedByPoster: false,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'sectionKey': sectionKey,
    'subjectName': subjectName,
    'topic': topic,
    'room': room,
    'dateTime': dateTime.toUtc().toIso8601String(),
    'createdByUid': createdByUid,
    'status': status,
    'reportCount': reportCount,
    'createdAt': createdAt?.toUtc().toIso8601String(),
    'withdrawnAt': withdrawnAt?.toUtc().toIso8601String(),
  };

  static SharedQuizDoc? fromJson(Map<String, dynamic> json) {
    final id = (json['id'] ?? '').toString().trim();
    final sectionKey = (json['sectionKey'] ?? '').toString().trim().toLowerCase();
    final subjectName = (json['subjectName'] ?? '').toString().trim();
    final dtRaw = (json['dateTime'] ?? '').toString().trim();
    final dt = DateTime.tryParse(dtRaw)?.toLocal();
    if (id.isEmpty || sectionKey.isEmpty || subjectName.isEmpty || dt == null) {
      return null;
    }
    return SharedQuizDoc(
      id: id,
      sectionKey: sectionKey,
      subjectName: subjectName,
      room: (json['room'] ?? '').toString(),
      topic: (json['topic'] ?? '').toString().trim(),
      dateTime: dt,
      createdByUid: (json['createdByUid'] ?? '').toString().trim(),
      status: (json['status'] ?? 'active').toString().trim(),
      reportCount: json['reportCount'] is int ? json['reportCount'] as int : 0,
      createdAt: DateTime.tryParse((json['createdAt'] ?? '').toString())?.toLocal(),
      withdrawnAt:
          DateTime.tryParse((json['withdrawnAt'] ?? '').toString())?.toLocal(),
    );
  }

  static String encodeList(List<SharedQuizDoc> items) =>
      jsonEncode(items.map((e) => e.toJson()).toList(growable: false));

  static List<SharedQuizDoc> decodeList(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const <SharedQuizDoc>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <SharedQuizDoc>[];
      final out = <SharedQuizDoc>[];
      for (final item in decoded) {
        if (item is Map) {
          final parsed = SharedQuizDoc.fromJson(Map<String, dynamic>.from(item));
          if (parsed != null) out.add(parsed);
        }
      }
      return out;
    } catch (_) {
      return const <SharedQuizDoc>[];
    }
  }
}

/// Pure merger combining private local quizzes, shared Firestore section
/// quizzes, hidden IDs, and pinned snapshots into the Home/Exams visible list.
abstract final class QuizListMerger {
  /// Auto-hide threshold confirmed by owner (§6 #3).
  static const int reportAutoHideThreshold = 3;

  /// Duplicate warning window (±2 hours for same normalized subject).
  static const Duration duplicateWindow = Duration(hours: 2);

  static String _normalizeSubject(String raw) =>
      raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  /// Finds an existing visible shared quiz for the same subject within ±2h.
  static ScheduledQuiz? findPotentialDuplicate({
    required String subjectName,
    required DateTime dateTime,
    required List<ScheduledQuiz> existingShared,
  }) {
    final target = _normalizeSubject(subjectName);
    if (target.isEmpty) return null;
    for (final q in existingShared) {
      if (q.source == QuizSource.private) continue;
      if (_normalizeSubject(q.subjectName) == target &&
          q.dateTime.difference(dateTime).abs() <= duplicateWindow) {
        return q;
      }
    }
    return null;
  }

  /// Merges:
  /// 1. Private local quizzes (`source == QuizSource.private`).
  /// 2. Active shared Firestore quizzes (excluding `hiddenQuizIds`, and hiding
  ///    quizzes with `reportCount >= 3` for everyone except the creator).
  /// 3. Pinned snapshot copies whose remote doc is withdrawn or gone (kept with
  ///    `wasRemovedByPoster: true`).
  static List<ScheduledQuiz> merge({
    required List<ScheduledQuiz> privateQuizzes,
    required List<SharedQuizDoc> remoteQuizzes,
    required List<ScheduledQuiz> pinnedSnapshots,
    required Set<String> hiddenRemoteIds,
    required String? currentUid,
    Set<String> myCreatedRemoteIds = const <String>{},
  }) {
    final pinnedByRemoteId = <String, ScheduledQuiz>{
      for (final p in pinnedSnapshots)
        if ((p.remoteId ?? '').isNotEmpty) p.remoteId!: p,
    };

    final merged = <ScheduledQuiz>[
      ...privateQuizzes.where((q) => q.source == QuizSource.private),
    ];

    final activeRemoteIds = <String>{};

    for (final doc in remoteQuizzes) {
      if (!doc.isActive) continue;
      activeRemoteIds.add(doc.id);

      final isKnownMine = myCreatedRemoteIds.contains(doc.id);
      final isMine = isKnownMine ||
          (currentUid != null &&
              currentUid.isNotEmpty &&
              doc.createdByUid == currentUid);
      final isPinned = pinnedByRemoteId.containsKey(doc.id);

      // Local hide (unless pinned? Hide always hides from home).
      if (hiddenRemoteIds.contains(doc.id)) continue;

      // Auto-hide at >= 3 reports for everyone except the creator (who sees a warning).
      if (doc.reportCount >= reportAutoHideThreshold && !isMine && !isPinned) {
        continue;
      }

      merged.add(
        doc.toScheduledQuiz(
          currentUid: currentUid,
          isPinned: isPinned,
          isKnownMine: isKnownMine,
        ),
      );
    }

    // Keep local pinned snapshots whose remote quiz was withdrawn or deleted.
    for (final pinned in pinnedSnapshots) {
      final remoteId = pinned.remoteId ?? '';
      if (remoteId.isEmpty) continue;
      if (hiddenRemoteIds.contains(remoteId)) continue;
      if (activeRemoteIds.contains(remoteId)) continue;

      merged.add(
        pinned.copyWith(
          source: QuizSource.pinned,
          isPinned: true,
          wasRemovedByPoster: true,
          isPendingUpload: false,
        ),
      );
    }

    merged.sort((a, b) => a.dateTime.compareTo(b.dateTime));
    return merged;
  }
}
