import 'dart:async';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/providers.dart';
import '../data/club_coordinator_api.dart';
import '../domain/coordinator_models.dart';

typedef PosterImagePickerFn = Future<Uint8List?> Function();

final clubCoordinatorApiProvider = Provider<ClubCoordinatorApi>((ref) {
  final session = ref.watch(appSessionProvider);
  return WorkerClubCoordinatorApi(
    isDemo: session.isDemo,
    iumsTokenReader: session.isDemo
        ? null
        : () => ref.read(iumsApiClientProvider).accessToken,
    silentLogin: session.isDemo
        ? null
        : () => ref.read(iumsApiClientProvider).silentLogin(),
  );
});

final posterImagePickerProvider = Provider<PosterImagePickerFn>((ref) {
  final picker = ImagePicker();
  return () async {
    final file = await picker.pickImage(source: ImageSource.gallery);
    if (file == null) return null;
    return file.readAsBytes();
  };
});

class MyCoordinatedClubsNotifier extends AsyncNotifier<List<CoordinatedClub>> {
  Future<List<String>>? _recoveryInFlight;

  String? _buildMarkerKey() {
    final session = ref.read(appSessionProvider);
    final prefs = ref.read(appPreferencesProvider);
    final studentId = (ref.read(appIdentityProvider)?.studentId ??
            session.studentId ??
            prefs?.lastStudentId ??
            '')
        .trim()
        .toLowerCase();
    if (studentId.isEmpty || studentId == 'n/a') return null;
    String uid = 'nouid';
    try {
      if (Firebase.apps.isNotEmpty) {
        uid = FirebaseAuth.instance.currentUser?.uid ?? 'nouid';
      }
    } catch (_) {}
    if (uid == 'nouid') return null;
    return '$uid|$studentId';
  }

  String? _buildDeptLabel() {
    final identity = ref.read(appIdentityProvider);
    if (identity == null) return null;
    if (identity.departmentCode.isNotEmpty &&
        identity.year > 0 &&
        identity.academicSemester > 0) {
      return '${identity.departmentCode} ${identity.year}.${identity.academicSemester}';
    }
    final dept = identity.department.trim();
    return dept.isEmpty ? null : dept;
  }

  Future<List<String>> _maybeRecover() async {
    final existing = _recoveryInFlight;
    if (existing != null) return existing;

    final session = ref.read(appSessionProvider);
    if (!session.isAuthenticated || session.isDemo) {
      return const <String>[];
    }
    if (!ref.read(iumsApiClientProvider).hasToken) {
      return const <String>[];
    }
    final markerKey = _buildMarkerKey();
    final prefs = ref.read(appPreferencesProvider);
    if (markerKey != null && prefs?.coordinatorRecoveredKey == markerKey) {
      return const <String>[];
    }

    final future = () async {
      try {
        final identity = ref.read(appIdentityProvider);
        final recovered = await ref
            .read(clubCoordinatorApiProvider)
            .recoverCoordinatorAccess(
              displayName: identity?.name,
              department: _buildDeptLabel(),
            );
        final postMarker = _buildMarkerKey() ?? markerKey;
        if (postMarker != null) {
          await prefs?.setCoordinatorRecoveredKey(postMarker);
        }
        return recovered;
      } catch (_) {
        return const <String>[];
      } finally {
        _recoveryInFlight = null;
      }
    }();
    _recoveryInFlight = future;
    return future;
  }

  Future<void> recoverIfNeeded({bool forceRefresh = false}) async {
    final recovered = await _maybeRecover();
    if (recovered.isNotEmpty || forceRefresh) {
      await refresh();
    }
  }

  @override
  Future<List<CoordinatedClub>> build() async {
    final sessionInfo = ref.watch(
      appSessionProvider.select(
        (s) => (s.isAuthenticated, s.isDemo, s.sessionRevision),
      ),
    );
    final api = ref.watch(clubCoordinatorApiProvider);
    if (sessionInfo.$1 && !sessionInfo.$2) {
      await _maybeRecover();
    }
    try {
      return await api.fetchMyClubs();
    } catch (_) {
      return const <CoordinatedClub>[];
    }
  }

  Future<void> refresh() async {
    state = const AsyncLoading<List<CoordinatedClub>>();
    state = await AsyncValue.guard(
      () => ref.read(clubCoordinatorApiProvider).fetchMyClubs(),
    );
  }
}

final myCoordinatedClubsProvider =
    AsyncNotifierProvider<MyCoordinatedClubsNotifier, List<CoordinatedClub>>(
  MyCoordinatedClubsNotifier.new,
);
