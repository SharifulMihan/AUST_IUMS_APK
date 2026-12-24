import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:uuid/uuid.dart';

import '../models/admin_models.dart';

class AdminFirestoreRepository {
  AdminFirestoreRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    Dio? workerDio,
    String? workerBaseUrl,
    Uuid? uuid,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance,
        _workerBaseUrl = (workerBaseUrl ?? defaultWorkerBaseUrl).trim(),
        _workerDio = workerDio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 12),
                headers: const <String, String>{
                  'Content-Type': 'application/json',
                  'Accept': 'application/json',
                },
                validateStatus: (status) => status != null && status < 600,
              ),
            ),
        _uuid = uuid ?? const Uuid();

  static const String defaultWorkerBaseUrl = String.fromEnvironment(
    'AUST_WORKER_URL',
    defaultValue: 'https://aust-iums-worker.mihanshariful.workers.dev',
  );

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final String _workerBaseUrl;
  final Dio _workerDio;
  final Uuid _uuid;

  static const int _maxBatchOps = 450;

  Future<void> _commitDeletesInChunks(
    List<DocumentReference<Map<String, dynamic>>> refs,
  ) async {
    for (var i = 0; i < refs.length; i += _maxBatchOps) {
      final end = (i + _maxBatchOps < refs.length) ? i + _maxBatchOps : refs.length;
      final batch = _firestore.batch();
      for (var j = i; j < end; j++) {
        batch.delete(refs[j]);
      }
      await batch.commit();
    }
  }

  Stream<List<StudentDeviceDoc>> watchUsers() {
    return _firestore
        .collection('users')
        .orderBy('lastSeenAt', descending: true)
        .limit(500)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = doc.data();
        final lastSeenRaw = data['lastSeenAt'];
        final isLoggedInRaw = data['isLoggedIn'];
        return StudentDeviceDoc(
          uid: doc.id,
          sectionKey: (data['sectionKey'] ?? '').toString().trim().toLowerCase(),
          isLoggedIn: isLoggedInRaw is bool ? isLoggedInRaw : null,
          lastSeenAt: lastSeenRaw is Timestamp ? lastSeenRaw.toDate() : null,
          appVersion: data['appVersion'] is String
              ? (data['appVersion'] as String).trim()
              : null,
          platform: data['platform'] is String
              ? (data['platform'] as String).trim()
              : null,
          quizCreatesToday: data['quizCreatesToday'] is int
              ? data['quizCreatesToday'] as int
              : 0,
        );
      }).toList(growable: false);
    });
  }

  Stream<List<AdminQuizDoc>> watchQuizzes() {
    return _firestore
        .collectionGroup('quizzes')
        .orderBy('dateTime')
        .limit(300)
        .snapshots()
        .map((snapshot) {
      final result = <AdminQuizDoc>[];
      for (final doc in snapshot.docs) {
        final data = doc.data();
        final sectionKey = doc.reference.parent.parent?.id ?? '';
        final dtRaw = data['dateTime'];
        if (sectionKey.isEmpty || dtRaw is! Timestamp) continue;

        final createdRaw = data['createdAt'];
        final withdrawnRaw = data['withdrawnAt'];
        result.add(
          AdminQuizDoc(
            id: doc.id,
            sectionKey: sectionKey,
            subjectName: (data['subjectName'] ?? '').toString().trim(),
            topic: (data['topic'] ?? '').toString().trim(),
            dateTime: dtRaw.toDate(),
            createdByUid: (data['createdByUid'] ?? '').toString().trim(),
            status: (data['status'] ?? 'active').toString().trim(),
            reportCount: data['reportCount'] is int ? data['reportCount'] as int : 0,
            createdAt: createdRaw is Timestamp ? createdRaw.toDate() : null,
            withdrawnAt: withdrawnRaw is Timestamp ? withdrawnRaw.toDate() : null,
          ),
        );
      }
      return result;
    });
  }

  /// Creates a quiz in any section and optionally triggers a section push.
  /// Returns `(quizId, pushStatusMessage)`.
  Future<({String quizId, String? pushStatus})> createQuiz({
    required String sectionKey,
    required String subjectName,
    required String topic,
    required DateTime dateTime,
    bool sendPush = true,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('Not signed in.');
    }

    final cleanKey = sectionKey.trim().toLowerCase();
    final cleanSubject = subjectName.trim();
    final cleanTopic = topic.trim();

    if (!SectionKeyHelper.isValid(cleanKey)) {
      throw ArgumentError('Invalid section key format.');
    }
    if (cleanSubject.isEmpty || cleanSubject.length > 60) {
      throw ArgumentError('Subject must be 1–60 characters.');
    }
    if (cleanTopic.length > 120) {
      throw ArgumentError('Topic must be 120 characters or less.');
    }
    if (!dateTime.isAfter(DateTime.now())) {
      throw ArgumentError('Quiz date & time must be in the future.');
    }

    final quizId = _uuid.v4().replaceAll('-', '');
    await _firestore
        .collection('sections')
        .doc(cleanKey)
        .collection('quizzes')
        .doc(quizId)
        .set(<String, dynamic>{
      'subjectName': cleanSubject,
      'topic': cleanTopic,
      'dateTime': Timestamp.fromDate(dateTime),
      'createdByUid': user.uid,
      'createdAt': FieldValue.serverTimestamp(),
      'status': 'active',
      'reportCount': 0,
    });

    String? pushStatus;
    if (sendPush) {
      pushStatus = await notifySectionForQuiz(
        sectionKey: cleanKey,
        quizId: quizId,
      );
    }
    return (quizId: quizId, pushStatus: pushStatus);
  }

  Future<void> updateQuiz({
    required String sectionKey,
    required String quizId,
    required String subjectName,
    required String topic,
    required DateTime dateTime,
  }) async {
    final cleanSubject = subjectName.trim();
    final cleanTopic = topic.trim();
    if (cleanSubject.isEmpty || cleanSubject.length > 60) {
      throw ArgumentError('Subject must be 1–60 characters.');
    }
    if (cleanTopic.length > 120) {
      throw ArgumentError('Topic must be 120 characters or less.');
    }

    await _firestore
        .collection('sections')
        .doc(sectionKey)
        .collection('quizzes')
        .doc(quizId)
        .update(<String, dynamic>{
      'subjectName': cleanSubject,
      'topic': cleanTopic,
      'dateTime': Timestamp.fromDate(dateTime),
    });
  }

  Future<void> setQuizStatus({
    required String sectionKey,
    required String quizId,
    required bool active,
  }) async {
    await _firestore
        .collection('sections')
        .doc(sectionKey)
        .collection('quizzes')
        .doc(quizId)
        .update(<String, dynamic>{
      'status': active ? 'active' : 'withdrawn',
      'withdrawnAt': active ? null : FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteQuizPermanently({
    required String sectionKey,
    required String quizId,
  }) async {
    final quizRef = _firestore
        .collection('sections')
        .doc(sectionKey)
        .collection('quizzes')
        .doc(quizId);

    final reports = await quizRef.collection('reports').get();
    await _commitDeletesInChunks([
      for (final doc in reports.docs) doc.reference,
      quizRef,
    ]);
  }

  /// Atomically moves an upcoming quiz from its current section key to
  /// [targetSectionKey], deleting the old quiz and any attached reports.
  Future<String> moveQuizSection({
    required AdminQuizDoc quiz,
    required String targetSectionKey,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('Not signed in.');
    }

    final cleanTarget = targetSectionKey.trim().toLowerCase();
    if (!SectionKeyHelper.isValid(cleanTarget)) {
      throw ArgumentError('Invalid target section key.');
    }
    if (cleanTarget == quiz.sectionKey) {
      throw ArgumentError('Target section is the same as the current section.');
    }
    if (!quiz.dateTime.isAfter(DateTime.now())) {
      throw ArgumentError('Only upcoming quizzes can be moved.');
    }

    final oldQuizRef = _firestore
        .collection('sections')
        .doc(quiz.sectionKey)
        .collection('quizzes')
        .doc(quiz.id);
    final reports = await oldQuizRef.collection('reports').get();

    final newId = _uuid.v4().replaceAll('-', '');
    final newQuizRef = _firestore
        .collection('sections')
        .doc(cleanTarget)
        .collection('quizzes')
        .doc(newId);

    await newQuizRef.set(<String, dynamic>{
      'subjectName': quiz.subjectName.trim(),
      'topic': quiz.topic.trim(),
      'dateTime': Timestamp.fromDate(quiz.dateTime),
      'createdByUid': user.uid,
      'createdAt': FieldValue.serverTimestamp(),
      'status': 'active',
      'reportCount': 0,
    });
    await _commitDeletesInChunks([
      for (final doc in reports.docs) doc.reference,
      oldQuizRef,
    ]);
    return newId;
  }

  Future<List<QuizReportDoc>> fetchQuizReports({
    required String sectionKey,
    required String quizId,
  }) async {
    final snap = await _firestore
        .collection('sections')
        .doc(sectionKey)
        .collection('quizzes')
        .doc(quizId)
        .collection('reports')
        .get();

    final list = snap.docs.map((doc) {
      final data = doc.data();
      final createdRaw = data['createdAt'];
      return QuizReportDoc(
        uid: doc.id,
        reason: (data['reason'] ?? 'other').toString(),
        createdAt: createdRaw is Timestamp ? createdRaw.toDate() : null,
      );
    }).toList();
    list.sort((a, b) {
      final ad = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bd = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bd.compareTo(ad);
    });
    return list;
  }

  Future<void> clearQuizReports({
    required String sectionKey,
    required String quizId,
  }) async {
    final quizRef = _firestore
        .collection('sections')
        .doc(sectionKey)
        .collection('quizzes')
        .doc(quizId);

    final reports = await quizRef.collection('reports').get();
    await _commitDeletesInChunks([
      for (final doc in reports.docs) doc.reference,
    ]);
    await quizRef.update(<String, dynamic>{'reportCount': 0});
  }

  Future<String> notifySectionForQuiz({
    required String sectionKey,
    required String quizId,
    bool force = false,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      return 'Quiz saved, but push skipped (not signed in).';
    }
    final idToken = await user.getIdToken();
    if (idToken == null || idToken.isEmpty) {
      return 'Quiz saved, but push skipped (missing token).';
    }

    final endpoint =
        '${_workerBaseUrl.replaceAll(RegExp(r'/+$'), '')}/admin/quiz/notify';
    try {
      final res = await _workerDio.post<dynamic>(
        endpoint,
        data: <String, dynamic>{
          'sectionKey': sectionKey.trim().toLowerCase(),
          'quizId': quizId.trim(),
          'force': force,
        },
        options: Options(
          headers: <String, String>{
            'Authorization': 'Bearer $idToken',
          },
        ),
      );
      final code = res.statusCode ?? 0;
      if (code == 200) {
        final data = res.data;
        if (data is Map && data['deduplicated'] == true) {
          return 'Push already sent earlier (deduplicated).';
        }
        return 'Push notification sent to section.';
      }
      if (code == 404) {
        return 'Push endpoint not found (deploy updated Cloudflare Worker).';
      }
      if (res.data is Map && res.data['error'] != null) {
        return 'Push failed (HTTP $code): ${res.data['error']}';
      }
      return 'Push failed (HTTP $code).';
    } catch (e) {
      return 'Quiz saved, but push failed: $e';
    }
  }
}
