import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../../core/identity/firebase_session.dart';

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
    final user = await ensureFirebaseUser(resolvedAuth);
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

/// Offline sample clubs feed used in Guest Mode so visitors can browse posts
/// and open details without connecting to Firebase.
class DemoClubsRepository implements ClubsRepository {
  DemoClubsRepository({DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  List<ClubPost> _samplePosts() {
    final base = _clock();
    final day = DateTime(base.year, base.month, base.day);
    return <ClubPost>[
      ClubPost(
        id: 'demo_post_austpic_1',
        clubId: 'austpic',
        kind: ClubPostKind.announcement,
        title: 'Intra-AUST Programming Contest Warmup',
        details:
            'Practice contest covering graphs, dynamic programming, and greedy strategies. Open to all semesters and departments.',
        eventAt: DateTime(day.year, day.month, day.day + 1, 15, 30),
        hasTime: true,
        place: 'AUST Auditorium',
        createdAt: base.subtract(const Duration(hours: 3)),
        updatedAt: base.subtract(const Duration(hours: 3)),
      ),
      ClubPost(
        id: 'demo_post_austidc_1',
        clubId: 'austidc',
        kind: ClubPostKind.announcement,
        title: 'UI/UX & Product Design Bootcamp',
        details:
            'Hands-on session on design systems, rapid prototyping, and building student portfolios that stand out.',
        eventAt: DateTime(day.year, day.month, day.day + 3, 14, 0),
        hasTime: true,
        place: 'Room 7C01',
        createdAt: base.subtract(const Duration(days: 1)),
        updatedAt: base.subtract(const Duration(days: 1)),
      ),
      ClubPost(
        id: 'demo_post_austrc_1',
        clubId: 'austrc',
        kind: ClubPostKind.announcement,
        title: 'Line Follower Robotics Showcase',
        details:
            'Live track trials and hardware Q&A with senior club engineers ahead of the national robotics championship.',
        eventAt: DateTime(day.year, day.month, day.day + 6, 11, 0),
        hasTime: true,
        place: 'AUST Courtyard',
        createdAt: base.subtract(const Duration(days: 2)),
        updatedAt: base.subtract(const Duration(days: 2)),
      ),
    ];
  }

  @override
  Stream<List<ClubInfo>> watchClubs() =>
      Stream<List<ClubInfo>>.value(ClubInfo.defaults);

  @override
  Stream<List<ClubPost>> watchRecentPosts({int limit = 30}) =>
      Stream<List<ClubPost>>.value(_samplePosts().take(limit).toList());

  @override
  Future<ClubPostFetchResult> fetchPost(String clubId, String postId) async {
    final cleanClub = clubId.trim().toLowerCase();
    final cleanPost = postId.trim();
    for (final post in _samplePosts()) {
      if (post.clubId == cleanClub && post.id == cleanPost) {
        return ClubPostFetchResult(post: post, wasRemoved: false);
      }
    }
    return const ClubPostFetchResult(post: null, wasRemoved: true);
  }
}
