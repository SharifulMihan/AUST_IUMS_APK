import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'section_key.dart';

/// Privacy-preserving login & activity heartbeat writer for `users/{uid}`.
///
/// Never stores student ID, name, or email — only `sectionKey`, `isLoggedIn`,
/// `lastSeenAt`, `platform`, and optional `appVersion` so the Admin app can
/// count active/logged-in devices per section.
class StudentPresenceService {
  StudentPresenceService({
    this._auth,
    this._firestore,
    this.throttle = const Duration(minutes: 15),
    DateTime Function()? nowProvider,
    this._onWriteActive,
    this._onWriteSignedOut,
  }) : _nowProvider = nowProvider ?? DateTime.now;

  final FirebaseAuth? _auth;
  final FirebaseFirestore? _firestore;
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

  static String _utcDayString(DateTime dt) {
    final u = dt.toUtc();
    final y = u.year.toString().padLeft(4, '0');
    final m = u.month.toString().padLeft(2, '0');
    final d = u.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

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

    try {
      final auth = _auth ?? FirebaseAuth.instance;
      final firestore = _firestore ?? FirebaseFirestore.instance;

      var user = auth.currentUser;
      if (user == null) {
        final cred = await auth.signInAnonymously();
        user = cred.user;
      }
      if (user == null) return;

      final userRef = firestore.collection('users').doc(user.uid);
      final today = _utcDayString(now);

      var quizCreatesToday = 0;
      var quizCreateDay = today;
      try {
        final snap = await userRef.get();
        final data = snap.data();
        if (data != null) {
          final existingDay = (data['quizCreateDay'] ?? '').toString();
          final existingCount = data['quizCreatesToday'] is int
              ? data['quizCreatesToday'] as int
              : 0;
          if (existingDay.isNotEmpty &&
              RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$').hasMatch(existingDay)) {
            quizCreateDay = existingDay;
            quizCreatesToday =
                existingCount.clamp(0, 10);
          }
        }
      } catch (_) {
        // Offline or cold cache: fall back to safe defaults for merge write.
      }

      final payload = <String, dynamic>{
        'sectionKey': cleanKey,
        'quizCreatesToday': quizCreatesToday,
        'quizCreateDay': quizCreateDay,
        'isLoggedIn': true,
        'lastSeenAt': FieldValue.serverTimestamp(),
        'platform': platform,
        'appVersion': ?normalizedVersion,
      };

      await userRef.set(payload, SetOptions(merge: true));
      _lastHeartbeatAt = now;
      _lastSectionKey = cleanKey;
    } catch (_) {
      // Presence tracking is strictly best-effort and must never disrupt UX.
    }
  }

  /// Marks the current device as signed out (best-effort with 3s timeout).
  Future<void> recordSignedOut({String? sectionKey}) async {
    _lastHeartbeatAt = null;
    _lastSectionKey = null;

    if (_onWriteSignedOut != null) {
      await _onWriteSignedOut();
      return;
    }

    if (!_hasFirebaseReady) return;

    try {
      final auth = _auth ?? FirebaseAuth.instance;
      final user = auth.currentUser;
      if (user == null) return;

      final firestore = _firestore ?? FirebaseFirestore.instance;
      final userRef = firestore.collection('users').doc(user.uid);
      await userRef.update(<String, dynamic>{
        'isLoggedIn': false,
        'lastSeenAt': FieldValue.serverTimestamp(),
      }).timeout(const Duration(seconds: 3));
    } catch (_) {
      // No-op if offline, doc does not exist, or request times out.
    }
  }
}
