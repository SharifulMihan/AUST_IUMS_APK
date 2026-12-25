import 'package:cloud_firestore/cloud_firestore.dart';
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
    this.isDemo = false,
  });

  final FirebaseFirestore? firestore;
  final bool isDemo;

  FirebaseFirestore? _resolveDb() {
    if (isDemo) return null;
    if (firestore != null) return firestore;
    if (Firebase.apps.isEmpty) return null;
    return FirebaseFirestore.instance;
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
    final db = _resolveDb();
    if (db == null) {
      return Stream<List<ClubInfo>>.value(ClubInfo.defaults);
    }
    return db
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
    });
  }

  @override
  Stream<List<ClubPost>> watchRecentPosts({int limit = 30}) {
    final db = _resolveDb();
    if (db == null) {
      return Stream<List<ClubPost>>.value(const <ClubPost>[]);
    }
    return db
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
    });
  }

  @override
  Future<ClubPostFetchResult> fetchPost(String clubId, String postId) async {
    final db = _resolveDb();
    if (db == null) {
      return const ClubPostFetchResult(post: null, wasRemoved: true);
    }
    try {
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
