import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'section_key.dart';
import 'user_section_coordinator.dart';

/// Privacy-preserving login & activity heartbeat writer for `users/{uid}`.
///
/// Never stores student ID, name, or email — only `sectionKey`, `isLoggedIn`,
/// `lastSeenAt`, `platform`, and optional `appVersion` so the Admin app can
/// count active/logged-in devices per section.
class StudentPresenceService {
  StudentPresenceService({
    this._auth,
    this._firestore,
    this._coordinator,
    this.throttle = const Duration(minutes: 15),
    DateTime Function()? nowProvider,
    this._onWriteActive,
    this._onWriteSignedOut,
  }) : _nowProvider = nowProvider ?? DateTime.now;

  final FirebaseAuth? _auth;
  final FirebaseFirestore? _firestore;
  final UserSectionCoordinator? _coordinator;
  final Duration throttle;
  final DateTime Function() _nowProvider;
  final Future<void> Function({
    required String sectionKey,
    String? appVersion,
    required String platform,
  })? _onWriteActive;
  final Future<void> Function()? _onWriteSignedOut;

  DateTime? _lastHeartbeatAt;
  String? _lastSectionKey;

  static String _resolvePlatform() {
    if (kIsWeb) return 'web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.iOS => 'ios',
      _ => 'android',
    };
  }

  bool get _hasFirebaseReady =>
      _auth != null || _firestore != null || Firebase.apps.isNotEmpty;

  /// Records that the current student device is logged in and active.
  Future<void> recordActive({
    required String sectionKey,
    String? appVersion,
    bool force = false,
  }) async {
    final cleanKey = sectionKey.trim().toLowerCase();
    if (!SectionKey.isValid(cleanKey)) return;
    if (_coordinator?.isStaleSectionKey(cleanKey) == true) return;

    final now = _nowProvider();
    if (!force &&
        _lastSectionKey == cleanKey &&
        _lastHeartbeatAt != null &&
        now.difference(_lastHeartbeatAt!) < throttle) {
      return;
    }

    final cleanVersion = appVersion?.trim();
    final normalizedVersion = (cleanVersion != null &&
            cleanVersion.isNotEmpty &&
            cleanVersion.length <= 32)
        ? cleanVersion
        : null;
    final platform = _resolvePlatform();

    if (_onWriteActive != null) {
      await _onWriteActive(
        sectionKey: cleanKey,
        appVersion: normalizedVersion,
        platform: platform,
      );
      _lastHeartbeatAt = now;
      _lastSectionKey = cleanKey;
      return;
    }

    if (!_hasFirebaseReady) return;

    Future<void> writePresence() async {
      if (_coordinator?.isStaleSectionKey(cleanKey) == true) return;

      final auth = _auth ?? FirebaseAuth.instance;
      final firestore = _firestore ?? FirebaseFirestore.instance;

      var user = auth.currentUser;
      if (user == null) {
        final cred = await auth.signInAnonymously();
        user = cred.user;
      }
      if (user == null) return;
      if (_coordinator?.isStaleSectionKey(cleanKey) == true) return;

      final userRef = firestore.collection('users').doc(user.uid);
      final updatePayload = <String, dynamic>{
        'sectionKey': cleanKey,
        'isLoggedIn': true,
        'lastSeenAt': FieldValue.serverTimestamp(),
        'platform': platform,
        'appVersion': ?normalizedVersion,
      };

      try {
        await userRef.update(updatePayload);
      } on FirebaseException catch (e) {
        if (e.code == 'permission-denied') {
          // If the server-side sectionKey differs from cleanKey, Firestore
          // requires sectionChangedAt == request.time on section updates.
          await userRef.update(<String, dynamic>{
            ...updatePayload,
            'sectionChangedAt': FieldValue.serverTimestamp(),
          });
        } else if (e.code == 'not-found') {
          FirebaseException? lastPermissionError;
          var created = false;
          for (final candidateDay in UserSectionCoordinator.utcDayCandidates(now)) {
            try {
              await userRef.set(
                <String, dynamic>{
                  'sectionKey': cleanKey,
                  'quizCreatesToday': 0,
                  'quizCreateDay': candidateDay,
                  'isLoggedIn': true,
                  'lastSeenAt': FieldValue.serverTimestamp(),
                  'platform': platform,
                  'appVersion': ?normalizedVersion,
                },
                SetOptions(merge: true),
              );
              created = true;
              break;
            } on FirebaseException catch (err) {
              if (err.code != 'permission-denied') rethrow;
              lastPermissionError = err;
            }
          }
          if (!created && lastPermissionError != null) {
            throw lastPermissionError;
          }
        } else {
          rethrow;
        }
      }

      _coordinator?.markServerConfirmed(uid: user.uid, sectionKey: cleanKey);
      _lastHeartbeatAt = now;
      _lastSectionKey = cleanKey;
    }

    try {
      final coordinator = _coordinator;
      if (coordinator != null) {
        await coordinator.runSerialized(writePresence);
      } else {
        await writePresence();
      }
    } catch (_) {
      // Presence tracking is strictly best-effort and must never disrupt UX.
    }
  }

  /// Marks the current device as signed out (best-effort with 3s timeout).
  Future<void> recordSignedOut({String? sectionKey}) async {
    _lastHeartbeatAt = null;
    _lastSectionKey = null;
    _coordinator?.reset();

    if (_onWriteSignedOut != null) {
      await _onWriteSignedOut();
      return;
    }

    if (!_hasFirebaseReady) return;

    Future<void> writeSignOut() async {
      final auth = _auth ?? FirebaseAuth.instance;
      final user = auth.currentUser;
      if (user == null) return;

      final firestore = _firestore ?? FirebaseFirestore.instance;
      final userRef = firestore.collection('users').doc(user.uid);
      await userRef.update(<String, dynamic>{
        'isLoggedIn': false,
        'lastSeenAt': FieldValue.serverTimestamp(),
      }).timeout(const Duration(seconds: 3));
    }

    try {
      final coordinator = _coordinator;
      if (coordinator != null) {
        await coordinator.runSerialized(writeSignOut);
      } else {
        await writeSignOut();
      }
    } catch (_) {
      // No-op if offline, doc does not exist, or request times out.
    }
  }
}
