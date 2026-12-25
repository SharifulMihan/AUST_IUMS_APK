import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'section_key.dart';

/// Serializes all client mutations to `users/{uid}` and tracks the latest
/// desired `sectionKey` so cold-start term/profile updates never let a stale
/// presence heartbeat overwrite a newer section key or race with
/// `quizCreatesToday` batch writes.
class UserSectionCoordinator {
  UserSectionCoordinator();

  String? _desiredSectionKey;
  String? _serverConfirmedUid;
  String? _serverConfirmedSectionKey;
  Future<void> _serialQueue = Future<void>.value();

  String? get desiredSectionKey => _desiredSectionKey;
  String? get serverConfirmedUid => _serverConfirmedUid;
  String? get serverConfirmedSectionKey => _serverConfirmedSectionKey;

  static String _utcDayString(DateTime dt) {
    final u = dt.toUtc();
    final y = u.year.toString().padLeft(4, '0');
    final m = u.month.toString().padLeft(2, '0');
    final d = u.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Returns `[today, yesterday, tomorrow]` formatted as `YYYY-MM-DD` in UTC
  /// to tolerate ±24h client clock skew when creating initial `users/{uid}` docs.
  static List<String> utcDayCandidates(DateTime now) {
    final u = now.toUtc();
    return <String>[
      _utcDayString(u),
      _utcDayString(u.subtract(const Duration(days: 1))),
      _utcDayString(u.add(const Duration(days: 1))),
    ];
  }

  Future<void> _createUserDoc({
    required DocumentReference<Map<String, dynamic>> userRef,
    required String sectionKey,
    required DateTime now,
    int quizCreatesToday = 0,
  }) async {
    FirebaseException? lastPermissionError;
    for (final candidateDay in utcDayCandidates(now)) {
      try {
        await userRef.set(
          <String, dynamic>{
            'sectionKey': sectionKey,
            'quizCreatesToday': quizCreatesToday,
            'quizCreateDay': candidateDay,
          },
          SetOptions(merge: true),
        );
        return;
      } on FirebaseException catch (e) {
        if (e.code != 'permission-denied') rethrow;
        lastPermissionError = e;
      }
    }
    throw lastPermissionError!;
  }

  /// Updates the latest desired section key. Calls with invalid/empty keys
  /// clear the desired key.
  void setDesiredSectionKey(String? sectionKey) {
    final clean = sectionKey?.trim().toLowerCase() ?? '';
    if (clean.isEmpty || !SectionKey.isValid(clean)) {
      _desiredSectionKey = null;
      return;
    }
    if (_desiredSectionKey != clean) {
      _desiredSectionKey = clean;
      if (_serverConfirmedSectionKey != clean) {
        _serverConfirmedSectionKey = null;
      }
    }
  }

  /// Returns `true` when [sectionKey] is superseded by a newer desired key.
  bool isStaleSectionKey(String sectionKey) {
    final desired = _desiredSectionKey;
    if (desired == null) return false;
    return desired != sectionKey.trim().toLowerCase();
  }

  /// Records that the Firestore server has confirmed `users/{uid}.sectionKey`.
  void markServerConfirmed({
    required String uid,
    required String sectionKey,
  }) {
    final clean = sectionKey.trim().toLowerCase();
    if (uid.isEmpty || !SectionKey.isValid(clean)) return;
    if (isStaleSectionKey(clean)) return;
    _serverConfirmedUid = uid;
    _serverConfirmedSectionKey = clean;
  }

  /// Clears server confirmation so the next sync re-verifies with Firestore.
  void clearServerConfirmation() {
    _serverConfirmedUid = null;
    _serverConfirmedSectionKey = null;
  }

  /// Clears desired key and confirmation state (called on explicit sign-out).
  void reset() {
    _desiredSectionKey = null;
    _serverConfirmedUid = null;
    _serverConfirmedSectionKey = null;
  }

  /// Executes [task] after any previously queued `users/{uid}` task finishes.
  /// Errors are propagated to the caller without breaking subsequent tasks.
  Future<T> runSerialized<T>(Future<T> Function() task) {
    final completer = Completer<T>();
    _serialQueue = _serialQueue.then((_) async {
      try {
        final result = await task();
        completer.complete(result);
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  /// Ensures Firebase anonymous auth is initialized and `users/{uid}.sectionKey`
  /// matches [sectionKey] on the Firestore server.
  Future<String> ensureUserSection({
    required FirebaseAuth auth,
    required FirebaseFirestore firestore,
    required String sectionKey,
    bool forceServerSync = false,
    DateTime Function()? nowProvider,
  }) async {
    final cleanKey = sectionKey.trim().toLowerCase();
    if (!SectionKey.isValid(cleanKey)) {
      throw ArgumentError.value(sectionKey, 'sectionKey', 'Invalid section key.');
    }

    var user = auth.currentUser;
    if (user == null) {
      final cred = await auth.signInAnonymously();
      user = cred.user;
    }
    if (user == null) {
      throw StateError('Could not initialize anonymous session.');
    }
    final uid = user.uid;

    return runSerialized<String>(() async {
      if (isStaleSectionKey(cleanKey)) {
        return uid;
      }
      if (!forceServerSync &&
          _serverConfirmedUid == uid &&
          _serverConfirmedSectionKey == cleanKey) {
        return uid;
      }

      final userRef = firestore.collection('users').doc(uid);
      final now = (nowProvider ?? DateTime.now)();
      final today = _utcDayString(now);

      DocumentSnapshot<Map<String, dynamic>>? snap;
      var readFromServer = false;
      try {
        snap = await userRef.get(const GetOptions(source: Source.server));
        readFromServer = true;
      } catch (_) {
        try {
          snap = await userRef.get();
        } catch (_) {
          snap = null;
        }
      }

      if (isStaleSectionKey(cleanKey)) {
        return uid;
      }

      final data = snap?.data();
      final exists = snap?.exists ?? false;
      final existingSection = (data?['sectionKey'] ?? '').toString().trim().toLowerCase();
      final existingDay = (data?['quizCreateDay'] ?? '').toString().trim();
      final existingCount = data?['quizCreatesToday'] is int
          ? (data!['quizCreatesToday'] as int).clamp(0, 10)
          : 0;
      final isFromCache = snap?.metadata.isFromCache ?? true;

      final needsWrite = !exists ||
          existingSection != cleanKey ||
          (forceServerSync && (!readFromServer || isFromCache));

      if (needsWrite) {
        if (exists) {
          final updatePayload = <String, dynamic>{
            'sectionKey': cleanKey,
            if (existingSection != cleanKey)
              'sectionChangedAt': FieldValue.serverTimestamp(),
          };
          try {
            await userRef.set(updatePayload, SetOptions(merge: true));
          } on FirebaseException catch (e) {
            if (e.code == 'permission-denied' &&
                !updatePayload.containsKey('sectionChangedAt')) {
              await userRef.set(
                <String, dynamic>{
                  ...updatePayload,
                  'sectionChangedAt': FieldValue.serverTimestamp(),
                },
                SetOptions(merge: true),
              );
            } else {
              rethrow;
            }
          }
          markServerConfirmed(uid: uid, sectionKey: cleanKey);
        } else if (readFromServer) {
          await _createUserDoc(
            userRef: userRef,
            sectionKey: cleanKey,
            now: now,
            quizCreatesToday: existingDay == today ? existingCount : 0,
          );
          markServerConfirmed(uid: uid, sectionKey: cleanKey);
        } else {
          // Offline/unverified read: avoid overwriting quizCreatesToday on an
          // existing server document.
          try {
            await userRef.update(<String, dynamic>{
              'sectionKey': cleanKey,
              'sectionChangedAt': FieldValue.serverTimestamp(),
            });
            markServerConfirmed(uid: uid, sectionKey: cleanKey);
          } on FirebaseException catch (e) {
            if (e.code != 'not-found') rethrow;
            await _createUserDoc(
              userRef: userRef,
              sectionKey: cleanKey,
              now: now,
            );
            markServerConfirmed(uid: uid, sectionKey: cleanKey);
          }
        }
      } else if (readFromServer && !isFromCache && existingSection == cleanKey) {
        markServerConfirmed(uid: uid, sectionKey: cleanKey);
      }

      return uid;
    });
  }
}
