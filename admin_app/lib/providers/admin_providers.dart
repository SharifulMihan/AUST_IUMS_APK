import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/admin_auth_repository.dart';
import '../data/admin_firestore_repository.dart';
import '../models/admin_models.dart';
import '../update/admin_update_models.dart';
import '../update/admin_update_platform.dart';
import '../update/admin_update_prefs.dart';
import '../update/admin_update_service.dart';

enum QuizStatusFilter { upcoming, active, withdrawn, past, all }

final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.system);

final selectedTabProvider = StateProvider<int>((ref) => 0);

final adminUpdatePrefsProvider = Provider<AdminUpdatePrefs?>((ref) => null);

final adminUpdatePlatformProvider = Provider<AdminUpdatePlatform>(
  (ref) => const MethodChannelAdminUpdatePlatform(),
);

final adminUpdateServiceProvider = Provider<AdminUpdateService>((ref) {
  return AdminUpdateService(
    platform: ref.watch(adminUpdatePlatformProvider),
    prefs: ref.watch(adminUpdatePrefsProvider),
  );
});

final availableAdminUpdateProvider =
    StateProvider<AppUpdateInfo?>((ref) => null);

final adminAuthRepositoryProvider = Provider<AdminAuthRepository>(
  (ref) => AdminAuthRepository(),
);

final adminFirestoreRepositoryProvider = Provider<AdminFirestoreRepository>(
  (ref) => AdminFirestoreRepository(),
);

final authStateProvider = StreamProvider<User?>((ref) {
  return ref.watch(adminAuthRepositoryProvider).authStateChanges();
});

final adminAccessProvider = FutureProvider<AdminAccessResult?>((ref) async {
  final user = ref.watch(authStateProvider).valueOrNull;
  if (user == null) return null;
  return ref.watch(adminAuthRepositoryProvider).checkAdminAccess(user);
});

final usersStreamProvider = StreamProvider<List<StudentDeviceDoc>>((ref) {
  final access = ref.watch(adminAccessProvider).valueOrNull;
  if (access == null || !access.isAuthorized) {
    return Stream<List<StudentDeviceDoc>>.value(const <StudentDeviceDoc>[]);
  }
  return ref.watch(adminFirestoreRepositoryProvider).watchUsers();
});

final studentStatsProvider = Provider<StudentStatsSummary>((ref) {
  final users = ref.watch(usersStreamProvider).valueOrNull ?? const <StudentDeviceDoc>[];
  return StudentStatsSummary.fromDocs(users);
});

final quizzesStreamProvider = StreamProvider<List<AdminQuizDoc>>((ref) {
  final access = ref.watch(adminAccessProvider).valueOrNull;
  if (access == null || !access.isAuthorized) {
    return Stream<List<AdminQuizDoc>>.value(const <AdminQuizDoc>[]);
  }
  return ref.watch(adminFirestoreRepositoryProvider).watchQuizzes();
});

final quizSearchProvider = StateProvider<String>((ref) => '');
final quizStatusFilterProvider = StateProvider<QuizStatusFilter>(
  (ref) => QuizStatusFilter.upcoming,
);
final quizSectionFilterProvider = StateProvider<String?>((ref) => null);

final filteredQuizzesProvider = Provider<List<AdminQuizDoc>>((ref) {
  final all = ref.watch(quizzesStreamProvider).valueOrNull ?? const <AdminQuizDoc>[];
  final query = ref.watch(quizSearchProvider).trim().toLowerCase();
  final filter = ref.watch(quizStatusFilterProvider);
  final sectionFilter = ref.watch(quizSectionFilterProvider);
  final now = DateTime.now();

  final filtered = all.where((q) {
    if (sectionFilter != null && q.sectionKey != sectionFilter) return false;

    final matchesFilter = switch (filter) {
      QuizStatusFilter.upcoming => q.isActive && q.isUpcomingAt(now),
      QuizStatusFilter.active => q.isActive,
      QuizStatusFilter.withdrawn => q.isWithdrawn,
      QuizStatusFilter.past => !q.isUpcomingAt(now),
      QuizStatusFilter.all => true,
    };
    if (!matchesFilter) return false;

    if (query.isEmpty) return true;
    final formatted = SectionKeyHelper.formatDisplay(q.sectionKey).label.toLowerCase();
    return q.subjectName.toLowerCase().contains(query) ||
        q.topic.toLowerCase().contains(query) ||
        q.sectionKey.toLowerCase().contains(query) ||
        formatted.contains(query);
  }).toList();

  if (filter == QuizStatusFilter.past) {
    filtered.sort((a, b) => b.dateTime.compareTo(a.dateTime));
  } else {
    filtered.sort((a, b) => a.dateTime.compareTo(b.dateTime));
  }
  return filtered;
});

final reportedQuizzesProvider = Provider<List<AdminQuizDoc>>((ref) {
  final all = ref.watch(quizzesStreamProvider).valueOrNull ?? const <AdminQuizDoc>[];
  final reported = all.where((q) => q.reportCount > 0).toList()
    ..sort((a, b) {
      final byCount = b.reportCount.compareTo(a.reportCount);
      if (byCount != 0) return byCount;
      return a.dateTime.compareTo(b.dateTime);
    });
  return reported;
});

final activeReportedCountProvider = Provider<int>((ref) {
  return ref
      .watch(reportedQuizzesProvider)
      .where((q) => q.isActive)
      .length;
});

final knownSectionsProvider = Provider<List<String>>((ref) {
  final users = ref.watch(usersStreamProvider).valueOrNull ?? const <StudentDeviceDoc>[];
  final quizzes = ref.watch(quizzesStreamProvider).valueOrNull ?? const <AdminQuizDoc>[];
  final set = <String>{
    for (final u in users)
      if (SectionKeyHelper.isValid(u.sectionKey)) u.sectionKey,
    for (final q in quizzes)
      if (SectionKeyHelper.isValid(q.sectionKey)) q.sectionKey,
  };
  final list = set.toList()..sort();
  return list;
});
