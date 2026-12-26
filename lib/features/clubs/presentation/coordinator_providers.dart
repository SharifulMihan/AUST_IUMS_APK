import 'dart:async';
import 'dart:typed_data';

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
  ({AppSessionState session, Future<List<String>> future})? _recoveryInFlight;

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
    final session = ref.read(appSessionProvider);
    final existing = _recoveryInFlight;
    if (existing?.session == session) return existing!.future;
    if (!session.isAuthenticated || session.isDemo) {
      return const <String>[];
    }
    final future = () async {
      try {
        final identity = ref.read(appIdentityProvider);
        final recovered =
            await ref.read(clubCoordinatorApiProvider).recoverCoordinatorAccess(
                  displayName: identity?.name,
                  department: _buildDeptLabel(),
                );
        return recovered;
      } catch (_) {
        return const <String>[];
      } finally {
        if (_recoveryInFlight?.session == session) _recoveryInFlight = null;
      }
    }();
    _recoveryInFlight = (session: session, future: future);
    return future;
  }

  Future<void> recoverIfNeeded({bool forceRefresh = false}) async {
    final recovered = await _maybeRecover();
    if (recovered.isNotEmpty || forceRefresh) {
      await refresh(recover: false);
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

  Future<void> refresh({bool recover = true}) async {
    final session = ref.read(appSessionProvider);
    if (recover) await _maybeRecover();
    if (session != ref.read(appSessionProvider)) return;
    final api = ref.read(clubCoordinatorApiProvider);
    state = const AsyncLoading<List<CoordinatedClub>>();
    final result = await AsyncValue.guard(api.fetchMyClubs);
    if (session == ref.read(appSessionProvider)) state = result;
  }
}

final myCoordinatedClubsProvider =
    AsyncNotifierProvider<MyCoordinatedClubsNotifier, List<CoordinatedClub>>(
  MyCoordinatedClubsNotifier.new,
);
