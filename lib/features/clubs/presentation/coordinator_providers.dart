import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/providers.dart';
import '../data/club_coordinator_api.dart';
import '../domain/coordinator_models.dart';

typedef PosterImagePickerFn = Future<Uint8List?> Function();

final clubCoordinatorApiProvider = Provider<ClubCoordinatorApi>((ref) {
  final session = ref.watch(appSessionProvider);
  return WorkerClubCoordinatorApi(isDemo: session.isDemo);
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
  @override
  Future<List<CoordinatedClub>> build() async {
    try {
      return await ref.watch(clubCoordinatorApiProvider).fetchMyClubs();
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
