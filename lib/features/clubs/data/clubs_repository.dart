import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../domain/club_models.dart';

abstract interface class ClubsRepository {
  Stream<List<ClubInfo>> watchClubs();
  Stream<List<ClubPost>> watchRecentPosts({int limit = 30});
  Future<ClubPostFetchResult> fetchPost(String clubId, String postId);
}

/// Read-only Firestore implementation for student club discovery and posts.
/// Falls back gracefully to [ClubInfo.defaults] and an empty feed when
/// Firebase is uninitialized (e.g. demo mode or unit tests).
class FirestoreClubsRepository implements ClubsRepository {
  FirestoreClubsRepository({
    this.firestore,
    this.auth,
    this.isDemo = false,
  });

  final FirebaseFirestore? firestore;
  final FirebaseAuth? auth;
  final bool isDemo;

  FirebaseFirestore? _resolveDb() {
    if (isDemo) return null;
    if (firestore != null) return firestore;
    if (Firebase.apps.isEmpty) return null;
    return FirebaseFirestore.instance;
  }

  Future<bool> _ensureAuthenticated({bool forceTokenRefresh = false}) async {
    if (isDemo) return false;
    if (auth == null && firestore != null && Firebase.apps.isEmpty) {
      return true;
    }
    if (auth == null && Firebase.apps.isEmpty) {
      return false;
    }
    final resolvedAuth = auth ?? FirebaseAuth.instance;
    var user = resolvedAuth.currentUser;
    if (user == null) {
      final cred = await resolvedAuth.signInAnonymously();
      user = cred.user;
    }
    if (user == null) return false;
    if (forceTokenRefresh) {
      await user.getIdToken(true);
    }
    return true;
  }

  Stream<T> _watchWithAuthRetry<T>({
    required Stream<T> Function(FirebaseFirestore db) openStream,
    required T fallback,
  }) {
    final db = _resolveDb();
    if (db == null) {
      return Stream<T>.value(fallback);
    }

    late final StreamController<T> controller;
    StreamSubscription<T>? innerSub;
    Timer? retryTimer;
    var cancelled = false;
    var retryCount = 0;
    const retryDelays = <Duration>[
      Duration(milliseconds: 800),
      Duration(seconds: 2),
    ];

    late final Future<void> Function({required bool forceTokenRefresh}) connect;

    void scheduleRetryOrError(Object error, StackTrace stack) {
      if (cancelled || controller.isClosed) return;
      final isPermissionDenied =
          error is FirebaseException && error.code == 'permission-denied';
      if (isPermissionDenied && retryCount < retryDelays.length) {
        final delay = retryDelays[retryCount];
        retryCount++;
        retryTimer?.cancel();
        retryTimer = Timer(delay, () {
          if (cancelled || controller.isClosed) return;
          unawaited(connect(forceTokenRefresh: true));
        });
        return;
      }
      controller.addError(error, stack);
    }

    connect = ({required bool forceTokenRefresh}) async {
      if (cancelled || controller.isClosed) return;
      try {
        final ready = await _ensureAuthenticated(
          forceTokenRefresh: forceTokenRefresh,
        );
        if (!ready) {
          if (!cancelled && !controller.isClosed) {
            controller.add(fallback);
          }
          return;
        }
      } catch (e, st) {
        scheduleRetryOrError(e, st);
        return;
      }
      if (cancelled || controller.isClosed) return;

      await innerSub?.cancel();
      innerSub = null;
      if (cancelled || controller.isClosed) return;

      innerSub = openStream(db).listen(
        (data) {
          retryCount = 0;
          if (!cancelled && !controller.isClosed) {
            controller.add(data);
          }
        },
        onError: (Object error, StackTrace stack) {
          final subToCancel = innerSub;
          innerSub = null;
          unawaited(subToCancel?.cancel());
          scheduleRetryOrError(error, stack);
        },
        onDone: () {
          innerSub = null;
        },
      );
    };

    controller = StreamController<T>(
      onListen: () {
        unawaited(connect(forceTokenRefresh: false));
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

  static List<ClubInfo> _sortClubs(List<ClubInfo> clubs) {
    const order = <String, int>{
      'austpic': 0,
      'austidc': 1,
      'austrc': 2,
    };
    final copy = List<ClubInfo>.from(clubs);
    copy.sort((a, b) {
      final oa = order[a.id] ?? 99;
      final ob = order[b.id] ?? 99;
      if (oa != ob) return oa.compareTo(ob);
      return a.name.compareTo(b.name);
    });
    return copy;
  }

  @override
  Stream<List<ClubInfo>> watchClubs() {
    return _watchWithAuthRetry<List<ClubInfo>>(
      fallback: ClubInfo.defaults,
      openStream: (db) => db
          .collection('clubs')
          .where('active', isEqualTo: true)
          .snapshots()
          .map((snap) {
        if (snap.docs.isEmpty) return ClubInfo.defaults;
        final parsed = snap.docs
            .map(ClubInfo.fromFirestore)
            .where((c) => c.active)
            .toList(growable: false);
        return parsed.isEmpty ? ClubInfo.defaults : _sortClubs(parsed);
      }),
    );
  }

  @override
  Stream<List<ClubPost>> watchRecentPosts({int limit = 30}) {
    return _watchWithAuthRetry<List<ClubPost>>(
      fallback: const <ClubPost>[],
      openStream: (db) => db
          .collectionGroup('posts')
          .where('status', isEqualTo: 'active')
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .snapshots()
          .map((snap) {
        return snap.docs
            .map(ClubPost.fromFirestore)
            .where((p) => !p.isRemoved)
            .toList(growable: false);
      }),
    );
  }

  /// A denied or unavailable server read cannot confirm removal.
  Future<ClubPostFetchResult?> confirmReminderPost(
    String clubId,
    String postId,
  ) async {
    final db = _resolveDb();
    if (db == null) return null;
    try {
      if (!await _ensureAuthenticated()) return null;
      final doc = await db
          .collection('clubs')
          .doc(clubId)
          .collection('posts')
          .doc(postId)
          .get(const GetOptions(source: Source.server));
      final post = doc.exists ? ClubPost.fromFirestore(doc) : null;
      return ClubPostFetchResult(
        post: post,
        wasRemoved: post == null || post.isRemoved,
      );
    } on FirebaseException {
      return null;
    }
  }

  @override
  Future<ClubPostFetchResult> fetchPost(String clubId, String postId) async {
    final db = _resolveDb();
    if (db == null) {
      return const ClubPostFetchResult(post: null, wasRemoved: true);
    }
    try {
      final ready = await _ensureAuthenticated();
      if (!ready) {
        return const ClubPostFetchResult(post: null, wasRemoved: true);
      }
      final doc = await db
          .collection('clubs')
          .doc(clubId.trim().toLowerCase())
          .collection('posts')
          .doc(postId.trim())
          .get();
      if (!doc.exists) {
        return const ClubPostFetchResult(post: null, wasRemoved: true);
      }
      final post = ClubPost.fromFirestore(doc);
      if (post.isRemoved) {
        return const ClubPostFetchResult(post: null, wasRemoved: true);
      }
      return ClubPostFetchResult(post: post, wasRemoved: false);
    } on FirebaseException catch (e) {
      // Firestore rules deny students from reading `status == 'removed'` posts.
      if (e.code == 'permission-denied' || e.code == 'not-found') {
        return const ClubPostFetchResult(post: null, wasRemoved: true);
      }
      rethrow;
    }
  }
}
