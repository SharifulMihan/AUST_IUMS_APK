import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

enum AdminAccessStatus { authorized, unauthorized, error }

@immutable
class AdminAccessResult {
  const AdminAccessResult({
    required this.status,
    this.message,
    this.hasClaim = false,
    this.hasAllowlistDoc = false,
  });

  final AdminAccessStatus status;
  final String? message;
  final bool hasClaim;
  final bool hasAllowlistDoc;

  bool get isAuthorized => status == AdminAccessStatus.authorized;
}

class AdminAuthRepository {
  AdminAuthRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  User? get currentUser => _auth.currentUser;

  Stream<User?> authStateChanges() => _auth.authStateChanges();

  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) {
    return _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> sendPasswordResetEmail(String email) {
    return _auth.sendPasswordResetEmail(email: email.trim());
  }

  Future<void> signOut() => _auth.signOut();

  /// Checks whether [user] is a non-anonymous admin via either the `admin: true`
  /// custom claim OR `admins/{uid}` with `active == true`.
  Future<AdminAccessResult> checkAdminAccess(
    User user, {
    bool forceRefreshToken = false,
  }) async {
    if (user.isAnonymous) {
      return const AdminAccessResult(
        status: AdminAccessStatus.unauthorized,
        message: 'Anonymous accounts cannot access the admin console.',
      );
    }

    try {
      var hasClaim = false;
      final tokenResult = await user.getIdTokenResult(forceRefreshToken);
      if (tokenResult.claims?['admin'] == true) {
        hasClaim = true;
      }

      var hasDoc = false;
      try {
        final snap = await _firestore.collection('admins').doc(user.uid).get();
        if (snap.exists && snap.data()?['active'] == true) {
          hasDoc = true;
        }
      } catch (_) {
        // Ignore doc read failure if custom claim already authorizes the user.
        if (!hasClaim) rethrow;
      }

      if (hasClaim || hasDoc) {
        return AdminAccessResult(
          status: AdminAccessStatus.authorized,
          hasClaim: hasClaim,
          hasAllowlistDoc: hasDoc,
        );
      }

      return const AdminAccessResult(
        status: AdminAccessStatus.unauthorized,
        message: 'This account is not listed as an active admin yet.',
      );
    } catch (e) {
      return AdminAccessResult(
        status: AdminAccessStatus.error,
        message: 'Could not verify admin access: $e',
      );
    }
  }
}
