import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../storage/app_preferences.dart';
import 'firebase_session.dart';
import 'section_key.dart';
import 'user_section_coordinator.dart';

/// Privacy-preserving login & activity heartbeat writer for `users/{uid}`.
///
/// Never stores student ID, name, or email — only `sectionKey`, `isLoggedIn`,
/// `lastSeenAt`, `signedOutAt`, `installId`, `platform`, and optional
/// `appVersion` so the Admin app can count active/signed-in devices accurately.
class StudentPresenceService {
  StudentPresenceService({
    this._auth,
    this._firestore,
    this._coordinator,
    this._prefs,
    this.throttle = const Duration(minutes: 15),
    DateTime Function()? nowProvider,
    this._appVersionResolver,
    this._onWriteActive,
    this._onWriteSignedOut,
  }) : _nowProvider = nowProvider ?? DateTime.now;

  final FirebaseAuth? _auth;
  final FirebaseFirestore? _firestore;
  final UserSectionCoordinator? _coordinator;
  final AppPreferences? _prefs;
  final Duration throttle;
  final DateTime Function() _nowProvider;
  final Future<String?> Function()? _appVersionResolver;
  final Future<void> Function({
    required String sectionKey,
    String? appVersion,
    required String platform,
  })? _onWriteActive;
  final Future<void> Function()? _onWriteSignedOut;

  DateTime? _lastHeartbeatAt;
  String? _lastSectionKey;
  String? _lastAppVersion;
  int _generation = 0;
  String? _confirmedSignedOutUid;

  static String? _normalizeVersion(String? raw) {
    final cleaned = raw
        ?.trim()
        .replaceFirst(RegExp(r'^v+', caseSensitive: false), '')
        .trim();
    if (cleaned == null || cleaned.isEmpty || cleaned.length > 32) {
      return null;
    }
    return cleaned;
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

  Future<String?> _resolveInstallId() async {
    final prefs = _prefs;
    if (prefs == null) return null;
    try {
      return await prefs.getOrCreateInstallId();
    } catch (_) {
      return null;
    }
  }

  Future<void> _setPendingSignedOutUidSafely(String? uid) async {
    final prefs = _prefs;
    if (prefs == null) return;
    try {
      await prefs.setPendingSignedOutUid(uid);
    } catch (_) {}
  }

  Future<void> _updateActiveDoc({
    required DocumentReference<Map<String, dynamic>> userRef,
    required Map<String, dynamic> payload,
    required bool includeSectionChangedRetry,
  }) async {
    try {
      await userRef.update(payload);
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied' && includeSectionChangedRetry) {
        // If the server-side sectionKey differs from cleanKey, Firestore
        // requires sectionChangedAt == request.time on section updates.
        await userRef.update(<String, dynamic>{
          ...payload,
          'sectionChangedAt': FieldValue.serverTimestamp(),
        });
      } else {
        rethrow;
      }
    }
  }

  Future<void> _createActiveDoc({
    required DocumentReference<Map<String, dynamic>> userRef,
    required DateTime now,
    required Map<String, dynamic> basePayload,
  }) async {
    FirebaseException? lastPermissionError;
    for (final candidateDay in UserSectionCoordinator.utcDayCandidates(now)) {
      try {
        await userRef.set(
          <String, dynamic>{
            ...basePayload,
            'quizCreatesToday': 0,
            'quizCreateDay': candidateDay,
          },
          SetOptions(merge: true),
        );
        return;
      } on FirebaseException catch (err) {
        if (err.code != 'permission-denied') rethrow;
        lastPermissionError = err;
      }
    }
    if (lastPermissionError != null) {
      throw lastPermissionError;
    }
  }

  /// Records that the current student device is logged in and active.
  Future<void> recordActive({
    required String sectionKey,
    String? appVersion,
    bool force = false,
  }) async {
    final cleanKey = sectionKey.trim().toLowerCase();
    if (!SectionKey.isValid(cleanKey)) return;
    if (_coordinator?.isStaleSectionKey(cleanKey) == true) return;

    final generation = _generation;
    var normalizedVersion = _normalizeVersion(appVersion);
    if (normalizedVersion == null && _appVersionResolver != null) {
      try {
        normalizedVersion = _normalizeVersion(await _appVersionResolver());
      } catch (_) {}
      if (_generation != generation) return;
      if (_coordinator?.isStaleSectionKey(cleanKey) == true) return;
    }

    final now = _nowProvider();
    final versionNeedsSync =
        normalizedVersion != null && _lastAppVersion != normalizedVersion;
    if (!force &&
        !versionNeedsSync &&
        _lastSectionKey == cleanKey &&
        _lastHeartbeatAt != null &&
        now.difference(_lastHeartbeatAt!) < throttle) {
      return;
    }

    _confirmedSignedOutUid = null;
    final platform = _resolvePlatform();

    if (_onWriteActive != null) {
      await _onWriteActive(
        sectionKey: cleanKey,
        appVersion: normalizedVersion,
        platform: platform,
      );
      if (_generation != generation) return;
      _lastHeartbeatAt = now;
      _lastSectionKey = cleanKey;
      if (normalizedVersion != null) {
        _lastAppVersion = normalizedVersion;
      }
      return;
    }

    if (!_hasFirebaseReady) return;

    final installId = await _resolveInstallId();
    if (_generation != generation) return;

    Future<void> writePresence() async {
      if (_generation != generation) return;
      if (_coordinator?.isStaleSectionKey(cleanKey) == true) return;

      final auth = _auth ?? FirebaseAuth.instance;
      final firestore = _firestore ?? FirebaseFirestore.instance;

      final user = await ensureFirebaseUser(auth);
      if (user == null) return;
      if (_generation != generation) return;
      if (_coordinator?.isStaleSectionKey(cleanKey) == true) return;

      if (_prefs?.pendingSignedOutUid == user.uid) {
        await _setPendingSignedOutUidSafely(null);
      }

      final userRef = firestore.collection('users').doc(user.uid);
      final legacyPayload = <String, dynamic>{
        'sectionKey': cleanKey,
        'isLoggedIn': true,
        'lastSeenAt': FieldValue.serverTimestamp(),
        'platform': platform,
        'appVersion': ?normalizedVersion,
      };
      final updatePayload = <String, dynamic>{
        ...legacyPayload,
        'installId': ?installId,
      };

      try {
        await _updateActiveDoc(
          userRef: userRef,
          payload: updatePayload,
          includeSectionChangedRetry: true,
        );
      } on FirebaseException catch (e) {
        if (e.code == 'permission-denied' && installId != null) {
          // Graceful fallback if APK ships before updated firestore.rules deploy.
          await _updateActiveDoc(
            userRef: userRef,
            payload: legacyPayload,
            includeSectionChangedRetry: true,
          );
        } else if (e.code == 'not-found') {
          try {
            await _createActiveDoc(
              userRef: userRef,
              now: now,
              basePayload: updatePayload,
            );
          } on FirebaseException catch (createErr) {
            if (createErr.code == 'permission-denied' && installId != null) {
              await _createActiveDoc(
                userRef: userRef,
                now: now,
                basePayload: legacyPayload,
              );
            } else {
              rethrow;
            }
          }
        } else {
          rethrow;
        }
      }

      if (_generation != generation) return;
      _coordinator?.markServerConfirmed(uid: user.uid, sectionKey: cleanKey);
      _lastHeartbeatAt = now;
      _lastSectionKey = cleanKey;
      if (normalizedVersion != null) {
        _lastAppVersion = normalizedVersion;
      }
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

  /// Marks the current device as signed out (best-effort with 4s timeout).
  Future<void> recordSignedOut({
    String? sectionKey,
    String? appVersion,
  }) async {
    final previousVersion = _lastAppVersion;
    _generation++;
    _lastHeartbeatAt = null;
    _lastSectionKey = null;
    _lastAppVersion = null;
    _coordinator?.reset();

    if (_onWriteSignedOut != null) {
      await _onWriteSignedOut();
      return;
    }

    if (!_hasFirebaseReady) return;

    final auth = _auth ?? FirebaseAuth.instance;
    final uid = auth.currentUser?.uid;
    if (uid == null) return;
    if (_confirmedSignedOutUid == uid && _prefs?.pendingSignedOutUid != uid) {
      return;
    }

    await _setPendingSignedOutUidSafely(uid);
    final installId = await _resolveInstallId();

    Future<void> writeSignOut() async {
      if (auth.currentUser?.uid != uid) return;

      var resolvedVersion = _normalizeVersion(appVersion) ?? previousVersion;
      if (resolvedVersion == null && _appVersionResolver != null) {
        try {
          resolvedVersion = _normalizeVersion(await _appVersionResolver());
        } catch (_) {}
        if (auth.currentUser?.uid != uid) return;
      }

      final firestore = _firestore ?? FirebaseFirestore.instance;
      final userRef = firestore.collection('users').doc(uid);
      final payload = <String, dynamic>{
        'isLoggedIn': false,
        'lastSeenAt': FieldValue.serverTimestamp(),
        'signedOutAt': FieldValue.serverTimestamp(),
        'installId': ?installId,
        'appVersion': ?resolvedVersion,
      };
      try {
        await userRef.update(payload).timeout(const Duration(seconds: 4));
      } on FirebaseException catch (e) {
        if (e.code == 'permission-denied') {
          // Graceful fallback if APK ships before updated firestore.rules deploy.
          await userRef.update(<String, dynamic>{
            'isLoggedIn': false,
            'lastSeenAt': FieldValue.serverTimestamp(),
          }).timeout(const Duration(seconds: 4));
        } else if (e.code == 'not-found') {
          _confirmedSignedOutUid = uid;
          await _setPendingSignedOutUidSafely(null);
          return;
        } else {
          rethrow;
        }
      }
      _confirmedSignedOutUid = uid;
      await _setPendingSignedOutUidSafely(null);
    }

    try {
      final coordinator = _coordinator;
      if (coordinator != null) {
        await coordinator.runSerialized(writeSignOut);
      } else {
        await writeSignOut();
      }
    } catch (_) {
      // Leave pendingSignedOutUid persisted so the next cold start can retry.
    }
  }

  /// Retries any sign-out presence write that failed while offline.
  Future<void> flushPendingSignOut() async {
    final pendingUid = _prefs?.pendingSignedOutUid;
    if (pendingUid == null || !_hasFirebaseReady) return;
    final currentUid = (_auth ?? FirebaseAuth.instance).currentUser?.uid;
    if (currentUid == null || currentUid != pendingUid) {
      await _setPendingSignedOutUidSafely(null);
      return;
    }
    await recordSignedOut();
  }
}
