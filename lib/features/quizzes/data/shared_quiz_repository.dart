import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/identity/section_key.dart';
import '../../../core/identity/user_section_coordinator.dart';
import '../../../core/storage/app_preferences.dart';
import '../../exams/domain/exam_models.dart';
import '../domain/shared_quiz.dart';

/// Firestore + Cloudflare Worker repository for shared section quizzes.
///
/// Privacy: stores ONLY the anonymous Firebase `uid` and normalized
/// `sectionKey` — never student ID, name, or email.
class SharedQuizRepository {
  SharedQuizRepository({
    this._prefs,
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    UserSectionCoordinator? coordinator,
    Dio? workerDio,
    String? workerBaseUrl,
    Uuid? uuid,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance,
        _coordinator = coordinator ?? UserSectionCoordinator(),
        _workerBaseUrl = (workerBaseUrl ?? defaultWorkerBaseUrl).trim(),
        _workerDio = workerDio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 8),
                receiveTimeout: const Duration(seconds: 8),
                headers: const <String, String>{
                  'Content-Type': 'application/json',
                  'Accept': 'application/json',
                },
                validateStatus: (status) => status != null && status < 500,
              ),
            ),
        _uuid = uuid ?? const Uuid();

  /// Cloudflare Worker base URL for `/quiz/notify` pushes (overridable via
  /// `--dart-define=AUST_WORKER_URL=...`).
  static const String defaultWorkerBaseUrl = String.fromEnvironment(
    'AUST_WORKER_URL',
    defaultValue: 'https://aust-iums-worker.mihanshariful.workers.dev',
  );

  final AppPreferences? _prefs;
  static const int maxCreatesPerDay = 10;
  static const int queryLimit = 30;

  /// Privacy-preserving deterministic key derived from the student ID so the
  /// Worker can recover quiz ownership across logout/reinstall using an HMAC
  /// without ever storing the raw student ID in Firestore.
  static String? computeOwnerKey(String? studentId) {
    final clean = (studentId ?? '').trim().toLowerCase();
    if (clean.isEmpty ||
        clean == 'n/a' ||
        clean == 'na' ||
        clean == 'null' ||
        clean == 'unknown' ||
        clean == 'guest') {
      return null;
    }
    return sha256.convert(utf8.encode('amraust-quiz-owner:v1:$clean')).toString();
  }

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final UserSectionCoordinator _coordinator;
  final String _workerBaseUrl;
  final Dio _workerDio;
  final Uuid _uuid;

  String? get currentUid {
    try {
      if (Firebase.apps.isEmpty) return null;
      return _auth.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  static String _utcDayString(DateTime dt) {
    final u = dt.toUtc();
    final y = u.year.toString().padLeft(4, '0');
    final m = u.month.toString().padLeft(2, '0');
    final d = u.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Signs in anonymously (zero friction for students) and ensures
  /// `users/{uid}.sectionKey` matches [sectionKey] via the shared coordinator.
  Future<String> ensureAnonymousUser({
    required String sectionKey,
    bool forceServerSync = false,
  }) async {
    final cleanKey = sectionKey.trim().toLowerCase();
    if (!SectionKey.isValid(cleanKey)) {
      throw const ServerFailure('Invalid section key.');
    }

    try {
      return await _coordinator.ensureUserSection(
        auth: _auth,
        firestore: _firestore,
        sectionKey: cleanKey,
        forceServerSync: forceServerSync,
      );
    } on ArgumentError {
      throw const ServerFailure('Invalid section key.');
    } on StateError {
      throw const ServerFailure('Could not initialize anonymous session.');
    }
  }

  static Duration _defaultRetryBackoff(int attempt, Object error) {
    if (error is FirebaseException && error.code == 'permission-denied') {
      const seconds = [2, 10, 30, 90, 300, 600];
      return Duration(seconds: seconds[attempt.clamp(0, seconds.length - 1)]);
    }
    const schedule = <Duration>[
      Duration(seconds: 2),
      Duration(seconds: 4),
      Duration(seconds: 8),
      Duration(seconds: 15),
    ];
    if (attempt < schedule.length) return schedule[attempt];
    return const Duration(seconds: 30);
  }

  /// Resiliently synchronizes `users/{uid}.sectionKey` and attaches a stream
  /// listener, re-syncing with backoff on transient errors and stopping after
  /// repeated permission denials.
  static Stream<T> resilientWatch<T>({
    required String sectionKey,
    required Future<void> Function(bool forceServerSync) ensureUser,
    required Stream<T> Function() openStream,
    required bool Function() isStale,
    void Function()? onErrorReset,
    Duration Function(int attempt, Object error)? backoffBuilder,
  }) {
    final resolveBackoff = backoffBuilder ?? _defaultRetryBackoff;
    late final StreamController<T> controller;
    StreamSubscription<T>? innerSub;
    Timer? retryTimer;
    var cancelled = false;
    var attempt = 0;
    var permissionRetries = 0;

    late final Future<void> Function({required bool forceServerSync}) connect;

    void scheduleRetry(Object error) {
      if (cancelled || controller.isClosed || isStale()) return;
      onErrorReset?.call();
      retryTimer?.cancel();
      final denied =
          error is FirebaseException && error.code == 'permission-denied';
      if (denied && permissionRetries >= 6) {
        controller.addError(error);
        unawaited(controller.close());
        return;
      }
      final delay = resolveBackoff(
        denied ? permissionRetries++ : attempt++,
        error,
      );
      retryTimer = Timer(delay, () {
        if (cancelled || controller.isClosed || isStale()) return;
        unawaited(connect(forceServerSync: true));
      });
    }

    connect = ({required bool forceServerSync}) async {
      if (cancelled || controller.isClosed || isStale()) return;
      try {
        await ensureUser(forceServerSync);
      } catch (e) {
        debugPrint('[SharedQuiz] watchSectionQuizzes($sectionKey) ensure error: $e');
        scheduleRetry(e);
        return;
      }
      if (cancelled || controller.isClosed || isStale()) return;

      await innerSub?.cancel();
      innerSub = null;
      if (cancelled || controller.isClosed || isStale()) return;

      innerSub = openStream().listen(
        (data) {
          // An initial cached Firestore snapshot can precede permission denial.
          attempt = 0;
          if (!cancelled && !controller.isClosed) {
            controller.add(data);
          }
        },
        onError: (Object error, StackTrace stack) {
          debugPrint('[SharedQuiz] watchSectionQuizzes($sectionKey) error: $error');
          final subToCancel = innerSub;
          innerSub = null;
          unawaited(subToCancel?.cancel());
          scheduleRetry(error);
        },
        onDone: () {
          innerSub = null;
        },
      );
    };

    controller = StreamController<T>(
      onListen: () {
        unawaited(connect(forceServerSync: false));
      },
      onCancel: () async {
        cancelled = true;
        retryTimer?.cancel();
        retryTimer = null;
        await innerSub?.cancel();
        innerSub = null;
      },
    );

    return controller.stream;
  }

  /// Real-time stream of upcoming active quizzes for [sectionKey] (limit 30).
  Stream<List<SharedQuizDoc>> watchSectionQuizzes(String sectionKey) {
    final cleanKey = sectionKey.trim().toLowerCase();
    if (!SectionKey.isValid(cleanKey)) {
      return Stream<List<SharedQuizDoc>>.value(const <SharedQuizDoc>[]);
    }

    _coordinator.setDesiredSectionKey(cleanKey);

    return resilientWatch<List<SharedQuizDoc>>(
      sectionKey: cleanKey,
      ensureUser: (forceServerSync) async {
        await ensureAnonymousUser(
          sectionKey: cleanKey,
          forceServerSync: forceServerSync,
        );
      },
      openStream: () {
        final startThreshold = Timestamp.fromDate(
          DateTime.now().subtract(const Duration(minutes: 5)),
        );

        final query = _firestore
            .collection('sections')
            .doc(cleanKey)
            .collection('quizzes')
            .where('status', isEqualTo: 'active')
            .where('dateTime', isGreaterThanOrEqualTo: startThreshold)
            .orderBy('dateTime')
            .limit(queryLimit);

        return query.snapshots(includeMetadataChanges: true).where((snapshot) {
          // A cold Firestore disk cache can be empty even when our saved
          // section has quizzes. Only a server result may clear that list.
          return !snapshot.metadata.isFromCache ||
              snapshot.docs.isNotEmpty ||
              (_prefs?.getCachedSharedQuizzes(cleanKey).isEmpty ?? true);
        }).map((snapshot) {
          final withdrawn = _prefs?.withdrawnQuizIds(cleanKey) ?? const <String>{};
          if (!snapshot.metadata.isFromCache && withdrawn.isNotEmpty) {
            unawaited(_prefs?.confirmActiveQuizzes(cleanKey, snapshot.docs.map((doc) => doc.id)));
          }
          return snapshot.docs
              .where((doc) => !snapshot.metadata.isFromCache || !withdrawn.contains(doc.id))
              .map((doc) => _fromFirestore(doc, cleanKey))
              .whereType<SharedQuizDoc>()
              .toList(growable: false);
        });
      },
      isStale: () => _coordinator.isStaleSectionKey(cleanKey),
      onErrorReset: _coordinator.clearServerConfirmation,
    );
  }

  static SharedQuizDoc? _fromFirestore(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
    String sectionKey,
  ) {
    final data = doc.data();
    final subject = (data['subjectName'] ?? '').toString().trim();
    final dtRaw = data['dateTime'];
    if (subject.isEmpty || dtRaw is! Timestamp) return null;

    final createdRaw = data['createdAt'];
    final withdrawnRaw = data['withdrawnAt'];
    return SharedQuizDoc(
      id: doc.id,
      sectionKey: sectionKey,
      subjectName: subject,
      room: (data['room'] ?? '').toString(),
      topic: (data['topic'] ?? '').toString().trim(),
      dateTime: dtRaw.toDate(),
      createdByUid: (data['createdByUid'] ?? '').toString().trim(),
      status: (data['status'] ?? 'active').toString().trim(),
      reportCount: data['reportCount'] is int ? data['reportCount'] as int : 0,
      createdAt: createdRaw is Timestamp ? createdRaw.toDate() : null,
      withdrawnAt: withdrawnRaw is Timestamp ? withdrawnRaw.toDate() : null,
      hasPendingWrites: doc.metadata.hasPendingWrites,
    );
  }

  /// Creates a shared section quiz in an atomic batch with `users/{uid}`
  /// daily rate-limit accounting, then triggers `/quiz/notify` (fire-and-forget).
  Future<String> createSharedQuiz({
    required String sectionKey,
    required String subjectName,
    required String topic,
    required DateTime dateTime,
    String? studentId,
  }) async {
    final cleanKey = sectionKey.trim().toLowerCase();
    final cleanSubject = subjectName.trim();
    final cleanTopic = topic.trim();

    if (!SectionKey.isValid(cleanKey)) {
      throw const ServerFailure('Could not determine your AUST section.');
    }
    if (cleanSubject.isEmpty || cleanSubject.length > 60) {
      throw const ServerFailure('Subject name must be 1–60 characters.');
    }
    if (cleanTopic.length > 120) {
      throw const ServerFailure('Topic must be 120 characters or less.');
    }
    final now = DateTime.now();
    if (!dateTime.isAfter(now)) {
      throw const ServerFailure('Quiz date & time must be in the future.');
    }
    if (dateTime.isAfter(now.add(const Duration(days: 119)))) {
      throw const ServerFailure('Quiz date must be within 120 days.');
    }

    _coordinator.setDesiredSectionKey(cleanKey);
    final uid = await ensureAnonymousUser(sectionKey: cleanKey);
    final userRef = _firestore.collection('users').doc(uid);
    final today = _utcDayString(now);
    final quizId = _uuid.v4().replaceAll('-', '');

    await _coordinator.runSerialized<void>(() async {
      var nextCount = 1;
      try {
        final snap = await userRef.get();
        final data = snap.data();
        if (data != null && data['quizCreateDay'] == today) {
          final currentCount = data['quizCreatesToday'] is int
              ? data['quizCreatesToday'] as int
              : 0;
          if (currentCount >= maxCreatesPerDay) {
            throw const ServerFailure(
              'Daily shared quiz limit (10) reached. You can still add a private quiz.',
            );
          }
          nextCount = currentCount + 1;
        }
      } on AppFailure {
        rethrow;
      } catch (_) {
        // Offline fallback: assume first create of the day.
        nextCount = 1;
      }

      final quizRef = _firestore
          .collection('sections')
          .doc(cleanKey)
          .collection('quizzes')
          .doc(quizId);

      final batch = _firestore.batch();
      batch.set(
        userRef,
        <String, dynamic>{
          'sectionKey': cleanKey,
          'quizCreatesToday': nextCount,
          'quizCreateDay': today,
        },
        SetOptions(merge: true),
      );
      batch.set(quizRef, <String, dynamic>{
        'subjectName': cleanSubject,
        'topic': cleanTopic,
        'dateTime': Timestamp.fromDate(dateTime),
        'createdByUid': uid,
        'createdAt': FieldValue.serverTimestamp(),
        'status': 'active',
        'reportCount': 0,
      });

      await batch.commit();
      _coordinator.markServerConfirmed(uid: uid, sectionKey: cleanKey);
    });

    unawaited(
      _notifyWorker(
        sectionKey: cleanKey,
        quizId: quizId,
        ownerKey: computeOwnerKey(studentId),
      ),
    );
    return quizId;
  }

  Future<void> editSharedQuiz(
    ScheduledQuiz original, {
    required DateTime dateTime,
    required String topic,
    required String room,
  }) async {
    final section = original.sectionKey ?? '';
    final id = original.remoteId ?? '';
    final now = DateTime.now();
    if (!SectionKey.isValid(section) ||
        id.isEmpty ||
        id.contains('/') ||
        !original.isUpcomingAt(now) ||
        !dateTime.isAfter(now) ||
        !dateTime.isBefore(now.add(const Duration(days: 120))) ||
        topic.trim().length > 120 ||
        room.trim().length > 60) {
      throw const ServerFailure('Check the quiz date, room and topic.');
    }
    final uid = await ensureAnonymousUser(sectionKey: section);
    final doc = _firestore
        .collection('sections')
        .doc(section)
        .collection('quizzes')
        .doc(id);
    await _firestore.runTransaction((tx) async {
      final data = (await tx.get(doc)).data();
      if (data == null ||
          data['status'] != 'active' ||
          data['subjectName'] != original.subjectName ||
          (data['room'] ?? '') != original.room ||
          data['topic'] != original.topic ||
          data['dateTime'] != Timestamp.fromDate(original.dateTime)) {
        throw const ServerFailure(
          'This quiz changed. Reopen it before editing.',
        );
      }
      if (data['createdByUid'] != uid) {
        throw const ServerFailure(
          'Only the original posting account can edit this quiz.',
        );
      }
      tx.update(doc, {
        'dateTime': Timestamp.fromDate(dateTime),
        'topic': topic.trim(),
        'room': room.trim(),
      });
    });
  }

  /// Withdraws a quiz created by the current user (`status: active -> withdrawn`).
  /// Falls back to the Worker `/quiz/withdraw` endpoint (verified by hashed
  /// ownerKey) when a student's anonymous Firebase UID changed after re-login.
  Future<void> withdrawQuiz({
    required String sectionKey,
    required String quizId,
    String? studentId,
  }) async {
    final cleanKey = sectionKey.trim().toLowerCase();
    await ensureAnonymousUser(sectionKey: cleanKey);
    final quizRef = _firestore
        .collection('sections')
        .doc(cleanKey)
        .collection('quizzes')
        .doc(quizId);

    try {
      await quizRef.update(<String, dynamic>{
        'status': 'withdrawn',
        'withdrawnAt': FieldValue.serverTimestamp(),
      });
      return;
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
    }

    final idToken = await _auth.currentUser?.getIdToken();
    if (idToken == null || idToken.isEmpty) {
      throw const ServerFailure('Could not verify your session.');
    }
    final ownerKey = computeOwnerKey(studentId);
    final endpoint =
        '${_workerBaseUrl.replaceAll(RegExp(r'/+$'), '')}/quiz/withdraw';
    final res = await _workerDio.post<dynamic>(
      endpoint,
      data: <String, dynamic>{
        'sectionKey': cleanKey,
        'quizId': quizId,
        'ownerKey': ?ownerKey,
      },
      options: Options(
        headers: <String, String>{'Authorization': 'Bearer $idToken'},
      ),
    );
    if (res.statusCode != 200) {
      final msg = res.data is Map ? (res.data['error']?.toString() ?? '') : '';
      throw ServerFailure(
        msg.isNotEmpty ? msg : 'Only the creator can remove this quiz.',
      );
    }
  }

  /// Best-effort server recovery of quiz IDs owned by [studentId] in
  /// [sectionKey] (survives reinstalls, cache clears, and rotated UIDs).
  Future<Set<String>> fetchMyOwnedQuizIds({
    required String sectionKey,
    required String studentId,
  }) async {
    final cleanKey = sectionKey.trim().toLowerCase();
    final ownerKey = computeOwnerKey(studentId);
    if (!SectionKey.isValid(cleanKey) || ownerKey == null) {
      return const <String>{};
    }
    try {
      await ensureAnonymousUser(sectionKey: cleanKey);
      final idToken = await _auth.currentUser?.getIdToken();
      if (idToken == null || idToken.isEmpty) return const <String>{};
      final endpoint =
          '${_workerBaseUrl.replaceAll(RegExp(r'/+$'), '')}/quiz/mine';
      final res = await _workerDio.post<dynamic>(
        endpoint,
        data: <String, dynamic>{
          'sectionKey': cleanKey,
          'ownerKey': ownerKey,
        },
        options: Options(
          headers: <String, String>{'Authorization': 'Bearer $idToken'},
        ),
      );
      if (res.statusCode != 200 || res.data is! Map) {
        return const <String>{};
      }
      final rawIds = (res.data as Map<dynamic, dynamic>)['quizIds'];
      if (rawIds is! List) return const <String>{};
      return rawIds
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toSet();
    } catch (_) {
      return const <String>{};
    }
  }

  /// Reports a classmate's quiz once in an atomic batch (`reports/{uid}` +
  /// `reportCount + 1`).
  Future<void> reportQuiz({
    required String sectionKey,
    required String quizId,
    required QuizReportReason reason,
  }) async {
    final cleanKey = sectionKey.trim().toLowerCase();
    final uid = await ensureAnonymousUser(sectionKey: cleanKey);

    final quizRef = _firestore
        .collection('sections')
        .doc(cleanKey)
        .collection('quizzes')
        .doc(quizId);
    final reportRef = quizRef.collection('reports').doc(uid);

    final batch = _firestore.batch();
    batch.set(reportRef, <String, dynamic>{
      'reason': reason.wireValue,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.update(quizRef, <String, dynamic>{
      'reportCount': FieldValue.increment(1),
    });

    await batch.commit();
  }

  /// Fire-and-forget ping to Cloudflare Worker `/quiz/notify` (retries with
  /// backoff so Firestore server-timestamp visibility never races the push).
  Future<void> _notifyWorker({
    required String sectionKey,
    required String quizId,
    String? ownerKey,
  }) async {
    if (_workerBaseUrl.isEmpty) return;
    final uri = Uri.tryParse(_workerBaseUrl);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return;

    final endpoint =
        '${_workerBaseUrl.replaceAll(RegExp(r'/+$'), '')}/quiz/notify';
    const backoff = <Duration>[
      Duration(seconds: 1),
      Duration(seconds: 3),
    ];

    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final idToken = await _auth.currentUser?.getIdToken();
        if (idToken == null || idToken.isEmpty) return;

        final res = await _workerDio.post<dynamic>(
          endpoint,
          data: <String, dynamic>{
            'sectionKey': sectionKey,
            'quizId': quizId,
            'ownerKey': ?ownerKey,
          },
          options: Options(
            headers: <String, String>{
              'Authorization': 'Bearer $idToken',
            },
          ),
        );
        if (res.statusCode == 200) return;
      } catch (_) {}

      if (attempt < backoff.length) {
        await Future<void>.delayed(backoff[attempt]);
      }
    }
  }
}
