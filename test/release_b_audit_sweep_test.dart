import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/security/biometric_auth_service.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/core/storage/cgpa_pin_store.dart';
import 'package:aust_iums/core/update/app_update_models.dart';
import 'package:aust_iums/core/update/app_update_platform.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/features/clubs/data/club_coordinator_api.dart';
import 'package:aust_iums/features/clubs/data/clubs_repository.dart';
import 'package:aust_iums/features/clubs/domain/club_models.dart';
import 'package:aust_iums/features/clubs/domain/coordinator_models.dart';
import 'package:aust_iums/features/clubs/presentation/club_post_detail_screen.dart';
import 'package:aust_iums/features/clubs/presentation/clubs_providers.dart';
import 'package:aust_iums/features/clubs/presentation/clubs_screen.dart';
import 'package:aust_iums/features/clubs/presentation/coordinator_hub_screen.dart';
import 'package:aust_iums/features/clubs/presentation/coordinator_providers.dart';
import 'package:aust_iums/features/clubs/presentation/follow_clubs_screen.dart';
import 'package:aust_iums/features/clubs/presentation/join_coordinator_screen.dart';
import 'package:aust_iums/features/clubs/presentation/post_composer_screen.dart';
import 'package:aust_iums/features/home/presentation/home_screen.dart';
import 'package:aust_iums/features/more/presentation/more_screen.dart';
import 'package:aust_iums/features/notifications/presentation/notifications_screen.dart';
import 'package:aust_iums/features/notifications/presentation/whats_new_screen.dart';
import 'package:aust_iums/features/quizzes/domain/shared_quiz.dart';
import 'package:aust_iums/features/settings/presentation/settings_screen.dart';
import 'package:aust_iums/features/shared/data/demo_iums_repository.dart';
import 'package:aust_iums/features/shared/data/routine_catalog_service.dart';
import 'package:aust_iums/features/shared/domain/models/notice_models.dart';
import 'package:aust_iums/features/shared/domain/models/payment_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeUpdatePlatform implements AppUpdatePlatform {
  @override
  bool get isSupported => true;

  @override
  Future<bool> canRequestPackageInstalls() async => true;

  @override
  Future<void> cleanupOldApks() async {}

  @override
  Future<AppUpdateEnvironment> getEnvironment() async =>
      const AppUpdateEnvironment(
        versionName: '3.2.0',
        versionCode: 15,
        supportedAbis: <String>['arm64-v8a'],
        updatesDir: '/cache/apk_updates',
        canRequestPackageInstalls: true,
        sdkInt: 34,
      );

  @override
  Future<ApkInstallResult> installApk(String filePath) async =>
      const ApkInstallResult(status: ApkInstallStatus.launched);

  @override
  Future<bool> openUnknownAppSourcesSettings() async => true;
}

class _FakeClubsRepository implements ClubsRepository {
  _FakeClubsRepository({
    this.posts = const <ClubPost>[],
    this.postsError,
    this.fetchResults = const <String, ClubPostFetchResult>{},
  });

  final List<ClubPost> posts;
  final Object? postsError;
  final Map<String, ClubPostFetchResult> fetchResults;

  @override
  Stream<List<ClubInfo>> watchClubs() =>
      Stream<List<ClubInfo>>.value(ClubInfo.defaults);

  @override
  Stream<List<ClubPost>> watchRecentPosts({int limit = 30}) {
    if (postsError != null) {
      return Stream<List<ClubPost>>.error(postsError!);
    }
    return Stream<List<ClubPost>>.value(posts);
  }

  @override
  Future<ClubPostFetchResult> fetchPost(String clubId, String postId) async {
    final key = '$clubId/$postId';
    if (fetchResults.containsKey(key)) return fetchResults[key]!;
    for (final p in posts) {
      if (p.clubId == clubId && p.id == postId) {
        return ClubPostFetchResult(post: p, wasRemoved: p.isRemoved);
      }
    }
    return const ClubPostFetchResult(post: null, wasRemoved: true);
  }
}

class _FakeCoordinatorApi implements ClubCoordinatorApi {
  _FakeCoordinatorApi({
    this.clubs = const <CoordinatedClub>[],
    this.nextCodeError,
  });

  final List<CoordinatedClub> clubs;
  final ClubCodeException? nextCodeError;

  @override
  Future<ClubInfo> checkCode(String code) async {
    if (nextCodeError != null) throw nextCodeError!;
    return ClubInfo.defaults.first;
  }

  @override
  Future<({ClubInfo club, bool alreadyJoined})> joinClub(
    String code, {
    String? displayName,
    String? studentId,
    String? department,
  }) async {
    if (nextCodeError != null) throw nextCodeError!;
    return (club: ClubInfo.defaults.first, alreadyJoined: false);
  }

  @override
  Future<List<String>> recoverCoordinatorAccess({
    String? displayName,
    String? department,
  }) async =>
      const <String>[];

  @override
  Future<void> syncFollowedClubs(Set<String> clubIds) async {}

  @override
  Future<void> leaveClub(String clubId) async {}

  @override
  Future<List<CoordinatedClub>> fetchMyClubs() async => clubs;

  @override
  Future<PosterUploadResult> uploadPoster({
    required String clubId,
    required Uint8List bytes,
    String filename = 'poster.jpg',
    void Function(double progress)? onProgress,
  }) async =>
      const PosterUploadResult(
        posterId: 'poster_1',
        posterUrl:
            'https://club.public.blob.vercel-storage.com/club-posters/austpic/poster_1.jpg',
      );

  @override
  Future<ClubPost> createPost({
    required String clubId,
    required ClubPostKind kind,
    required String title,
    required String details,
    required bool hasTime,
    required String place,
    required bool notify,
    required String requestId,
    DateTime? eventAt,
    String? posterId,
  }) async =>
      _posterPost;

  @override
  Future<ClubPost> updatePost({
    required String clubId,
    required String postId,
    required String title,
    required String details,
    required bool hasTime,
    required String place,
    DateTime? eventAt,
    String? posterId,
    bool removePoster = false,
  }) async =>
      _posterPost;

  @override
  Future<void> removePost({
    required String clubId,
    required String postId,
  }) async {}
}

final _now = DateTime(2026, 12, 27, 14, 5);

final _posterPost = ClubPost(
  id: 'post_pic_1',
  clubId: 'austpic',
  kind: ClubPostKind.poster,
  title: 'Software Engineering in the AI Era',
  details: 'Attend the seminar with industry speakers.',
  eventAt: DateTime(2026, 12, 27, 16, 0),
  hasTime: true,
  place: 'AUST Auditorium',
  posterUrl:
      'https://example.public.blob.vercel-storage.com/club-posters/austpic/p1.jpg',
  createdAt: DateTime(2026, 12, 27, 9, 0),
  updatedAt: DateTime(2026, 12, 27, 9, 0),
);

final _announcementPost = ClubPost(
  id: 'post_idc_1',
  clubId: 'austidc',
  kind: ClubPostKind.announcement,
  title: 'MindSparks 2027 Registration Open',
  details: 'Team slots are limited. Date coming soon.',
  eventAt: null,
  hasTime: false,
  place: '',
  createdAt: DateTime(2026, 12, 26, 15, 0),
  updatedAt: DateTime(2026, 12, 26, 15, 0),
);

final _rcPost = ClubPost(
  id: 'post_rc_1',
  clubId: 'austrc',
  kind: ClubPostKind.announcement,
  title: 'General meeting on Tuesday',
  details: 'All members are welcome.',
  createdAt: DateTime(2026, 12, 26, 10, 0),
  updatedAt: DateTime(2026, 12, 26, 10, 0),
);

List<CoordinatedClub> _twoClubs() => <CoordinatedClub>[
      CoordinatedClub(
        club: ClubInfo.defaults[0],
        joinedAt: _now,
        posts: <CoordinatorPost>[
          CoordinatorPost(post: _posterPost, mine: true),
        ],
      ),
      CoordinatedClub(
        club: ClubInfo.defaults[2],
        joinedAt: _now,
        posts: <CoordinatorPost>[
          CoordinatorPost(post: _rcPost, mine: false),
        ],
      ),
    ];

final _sampleNotices = <NoticeItem>[
  NoticeItem(
    id: 'n_1',
    title: 'Spring 2026 Semester Final Examination Schedule Published',
    summary: 'Check room allocations and bring your valid AUST ID card.',
    body: 'Check room allocations and bring your valid AUST ID card.',
    publishedAtLabel: '23 Dec 2026',
    publishedAt: DateTime(2026, 12, 23),
    category: NoticeCategory.exam,
    isUnread: true,
  ),
];

const _duePayments = PaymentSummary(
  totalDueBdt: 46500,
  totalPaidThisYearBdt: 112000,
  nextDeadlineLabel: '15 Jan 2027',
  records: <PaymentRecord>[
    PaymentRecord(
      id: 'INV-2',
      title: '3rd Year 2nd Sem · Tuition (2nd Installment)',
      semester: 'Fall 2026',
      amountBdt: 46500,
      dueDateLabel: '15 Jan 2027',
      status: PaymentStatus.due,
      semesterSortKey: 20262,
    ),
  ],
);

const _remoteUpdate = AppUpdateInfo(
  tagName: 'v3.2.0',
  version: AppVersion(major: 3, minor: 2, patch: 0),
  currentVersion: AppVersion(major: 3, minor: 1, patch: 0),
  title: 'Amraust v3.2.0',
  releaseNotes:
      '- Club posts from AUSTPIC, AUSTIDC and AUSTRC\n- Event reminders 1 hour before start\n- Coordinator tools with 2:1 poster crop',
  releasePageUrl: 'https://github.com/SharifulMihan/amraust/releases/tag/v3.2.0',
  asset: ReleaseAsset(
    name: 'app-arm64-v8a-release.apk',
    downloadUrl:
        'https://github.com/SharifulMihan/amraust/releases/download/v3.2.0/app-arm64-v8a-release.apk',
    sizeBytes: 26000000,
  ),
);

void main() {
  testWidgets(
    'Release B screens, states, and sheets have zero overflow or exceptions at 360/390/800/1024 light/dark 1.3x',
    (tester) async {
      final rawCatalog =
          File('assets/data/aust_routines.json').readAsStringSync();
      final catalog = RoutineCatalog.fromJsonString(rawCatalog);
      const repo = DemoIumsRepository();

      SharedPreferences.setMockInitialValues(<String, Object>{
        'is_signed_in': true,
        'is_demo_mode': true,
        'notification_prompt_shown_v1': true,
      });
      FlutterSecureStorage.setMockInitialValues(const <String, String>{});
      final prefs = AppPreferences(await SharedPreferences.getInstance());
      final pinStore = CgpaPinStore(useMemoryFallbackForTest: true);

      final sizes = <Size>[
        const Size(360, 800),
        const Size(390, 844),
        const Size(800, 1024),
        const Size(1024, 768),
      ];
      final themes = <(String, ThemeData)>[
        ('light', AppTheme.light),
        ('dark', AppTheme.dark),
      ];

      final errors = <String>[];
      final prevOnError = FlutterError.onError;
      var activeLabel = 'setup';
      FlutterError.onError = (FlutterErrorDetails details) {
        errors.add('[$activeLabel] ${details.exceptionAsString()}');
      };
      addTearDown(tester.view.reset);

      Future<void> pumpScreen({
        required String name,
        required Size size,
        required String themeName,
        required ThemeData theme,
        required Widget child,
        List<Override> extraOverrides = const <Override>[],
        bool useRouter = false,
        Duration wait = const Duration(milliseconds: 220),
        Future<void> Function()? afterPump,
      }) async {
        activeLabel =
            '$name @ ${size.width.toInt()}x${size.height.toInt()} $themeName 1.3x';
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        final scopeOverrides = <Override>[
          appPreferencesProvider.overrideWithValue(prefs),
          cgpaPinStoreProvider.overrideWithValue(pinStore),
          biometricAuthServiceProvider.overrideWithValue(
            BiometricAuthService(overrideBiometricAvailable: true),
          ),
          appUpdatePlatformProvider.overrideWithValue(_FakeUpdatePlatform()),
          iumsRepositoryProvider.overrideWithValue(repo),
          routineCatalogProvider.overrideWith((_) async => catalog),
          sectionSharedQuizzesProvider.overrideWith(
            (_) => const Stream<List<SharedQuizDoc>>.empty(),
          ),
          routineClockProvider.overrideWithValue(() => _now),
          noticesProvider.overrideWith((_) async => _sampleNotices),
          ...extraOverrides,
        ];

        Widget app;
        if (useRouter) {
          final router = GoRouter(
            initialLocation: '/',
            routes: <RouteBase>[
              GoRoute(path: '/', builder: (_, _) => child),
              GoRoute(
                path: '/clubs',
                builder: (_, _) => const Scaffold(body: Text('Clubs')),
              ),
              GoRoute(
                path: '/clubs/follow',
                builder: (_, _) => const Scaffold(body: Text('Follow')),
              ),
              GoRoute(
                path: '/clubs/join',
                builder: (_, _) => const Scaffold(body: Text('Join')),
              ),
              GoRoute(
                path: '/clubs/coordinator',
                builder: (_, _) => const Scaffold(body: Text('Coordinator')),
              ),
              GoRoute(
                path: '/clubs/post/new',
                builder: (_, _) => const Scaffold(body: Text('New Post')),
              ),
              GoRoute(
                path: '/notifications',
                builder: (_, _) => const Scaffold(body: Text('Notifications')),
              ),
              GoRoute(
                path: '/notifications/whats-new',
                builder: (_, _) => const Scaffold(body: Text('Whats New')),
              ),
              GoRoute(
                path: '/feedback',
                builder: (_, _) => const Scaffold(body: Text('Feedback')),
              ),
              GoRoute(
                path: '/payments',
                builder: (_, _) => const Scaffold(body: Text('Payments')),
              ),
            ],
          );
          app = MaterialApp.router(
            theme: theme,
            routerConfig: router,
            builder: (context, w) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.3),
              ),
              child: w!,
            ),
          );
        } else {
          app = MaterialApp(
            theme: theme,
            home: child,
            builder: (context, w) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.3),
              ),
              child: w!,
            ),
          );
        }

        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey<String>(activeLabel),
            overrides: scopeOverrides,
            child: app,
          ),
        );
        await tester.pump();
        await tester.pump(wait);
        if (afterPump != null) {
          await afterPump();
        }
        final ex = tester.takeException();
        if (ex != null) {
          errors.add('[$activeLabel] takeException: $ex');
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }

      final populatedClubsRepo = _FakeClubsRepository(
        posts: <ClubPost>[_posterPost, _announcementPost],
        fetchResults: <String, ClubPostFetchResult>{
          'austpic/gone':
              const ClubPostFetchResult(post: null, wasRemoved: true),
        },
      );
      final emptyClubsRepo = _FakeClubsRepository(posts: const <ClubPost>[]);
      final errorClubsRepo =
          _FakeClubsRepository(postsError: Exception('Offline'));
      final noCoordApi = _FakeCoordinatorApi(clubs: const <CoordinatedClub>[]);
      final twoClubsApi = _FakeCoordinatorApi(clubs: _twoClubs());
      final wrongCodeApi = _FakeCoordinatorApi(
        nextCodeError: const ClubCodeException(
          kind: ClubCodeErrorKind.wrongCode,
          message: 'Wrong code',
          triesLeft: 3,
        ),
      );
      final rateLimitApi = _FakeCoordinatorApi(
        nextCodeError: ClubCodeException(
          kind: ClubCodeErrorKind.rateLimited,
          message: 'Rate limited',
          triesLeft: 0,
          resetAt: _now.add(const Duration(minutes: 42)),
        ),
      );

      try {
        for (final size in sizes) {
          for (final (themeName, theme) in themes) {
            await pumpScreen(
              name: 'HomeScreen(poster+duePayment)',
              size: size,
              themeName: themeName,
              theme: theme,
              useRouter: true,
              extraOverrides: [
                clubsRepositoryProvider.overrideWithValue(populatedClubsRepo),
                paymentsProvider.overrideWith((_) async => _duePayments),
              ],
              child: const HomeScreen(),
            );
            await pumpScreen(
              name: 'MoreScreen',
              size: size,
              themeName: themeName,
              theme: theme,
              useRouter: true,
              extraOverrides: [
                clubsRepositoryProvider.overrideWithValue(populatedClubsRepo),
              ],
              child: const MoreScreen(),
            );
            await pumpScreen(
              name: 'SettingsScreen',
              size: size,
              themeName: themeName,
              theme: theme,
              extraOverrides: [
                clubsRepositoryProvider.overrideWithValue(populatedClubsRepo),
              ],
              child: const SettingsScreen(),
            );
            await pumpScreen(
              name: 'ClubsScreen(nonCoord-populated)',
              size: size,
              themeName: themeName,
              theme: theme,
              useRouter: true,
              extraOverrides: [
                clubsRepositoryProvider.overrideWithValue(populatedClubsRepo),
                clubCoordinatorApiProvider.overrideWithValue(noCoordApi),
              ],
              child: const ClubsScreen(),
            );
            await pumpScreen(
              name: 'ClubsScreen(nonCoord-empty)',
              size: size,
              themeName: themeName,
              theme: theme,
              useRouter: true,
              extraOverrides: [
                clubsRepositoryProvider.overrideWithValue(emptyClubsRepo),
                clubCoordinatorApiProvider.overrideWithValue(noCoordApi),
              ],
              child: const ClubsScreen(),
            );
            await pumpScreen(
              name: 'ClubsScreen(nonCoord-error)',
              size: size,
              themeName: themeName,
              theme: theme,
              useRouter: true,
              extraOverrides: [
                clubsRepositoryProvider.overrideWithValue(errorClubsRepo),
                clubCoordinatorApiProvider.overrideWithValue(noCoordApi),
              ],
              child: const ClubsScreen(),
            );
            await pumpScreen(
              name: 'ClubsScreen(coord-populated)',
              size: size,
              themeName: themeName,
              theme: theme,
              useRouter: true,
              extraOverrides: [
                clubsRepositoryProvider.overrideWithValue(populatedClubsRepo),
                clubCoordinatorApiProvider.overrideWithValue(twoClubsApi),
              ],
              child: const ClubsScreen(),
            );
            await pumpScreen(
              name: 'ClubPostDetail(activePoster)',
              size: size,
              themeName: themeName,
              theme: theme,
              extraOverrides: [
                clubsRepositoryProvider.overrideWithValue(populatedClubsRepo),
              ],
              child: ClubPostDetailScreen(
                clubId: _posterPost.clubId,
                postId: _posterPost.id,
                initialPost: _posterPost,
              ),
            );
            await pumpScreen(
              name: 'ClubPostDetail(activeAnnouncement)',
              size: size,
              themeName: themeName,
              theme: theme,
              extraOverrides: [
                clubsRepositoryProvider.overrideWithValue(populatedClubsRepo),
              ],
              child: ClubPostDetailScreen(
                clubId: _announcementPost.clubId,
                postId: _announcementPost.id,
                initialPost: _announcementPost,
              ),
            );
            await pumpScreen(
              name: 'ClubPostDetail(removed)',
              size: size,
              themeName: themeName,
              theme: theme,
              extraOverrides: [
                clubsRepositoryProvider.overrideWithValue(populatedClubsRepo),
              ],
              child: const ClubPostDetailScreen(
                clubId: 'austpic',
                postId: 'gone',
              ),
            );
            await pumpScreen(
              name: 'FollowClubsScreen',
              size: size,
              themeName: themeName,
              theme: theme,
              extraOverrides: [
                clubsRepositoryProvider.overrideWithValue(populatedClubsRepo),
              ],
              child: const FollowClubsScreen(),
            );
            await pumpScreen(
              name: 'NotificationsScreen(populated)',
              size: size,
              themeName: themeName,
              theme: theme,
              useRouter: true,
              extraOverrides: [
                clubsRepositoryProvider.overrideWithValue(populatedClubsRepo),
              ],
              child: const NotificationsScreen(),
            );
            await pumpScreen(
              name: 'NotificationsScreen(empty)',
              size: size,
              themeName: themeName,
              theme: theme,
              useRouter: true,
              extraOverrides: [
                clubsRepositoryProvider.overrideWithValue(emptyClubsRepo),
                noticesProvider.overrideWith((_) async => const <NoticeItem>[]),
                availableAppUpdateProvider.overrideWith((_) => null),
              ],
              child: const NotificationsScreen(),
              afterPump: () async {
                await prefs.setSeenWhatsNewVersion('3.2.0');
                await tester.pump();
              },
            );
            await pumpScreen(
              name: 'WhatsNewScreen(installed320)',
              size: size,
              themeName: themeName,
              theme: theme,
              useRouter: true,
              extraOverrides: [
                clubsRepositoryProvider.overrideWithValue(populatedClubsRepo),
                availableAppUpdateProvider.overrideWith((_) => null),
              ],
              child: const WhatsNewScreen(),
            );
            await pumpScreen(
              name: 'WhatsNewScreen(remoteUpdate)',
              size: size,
              themeName: themeName,
              theme: theme,
              useRouter: true,
              extraOverrides: [
                clubsRepositoryProvider.overrideWithValue(populatedClubsRepo),
                availableAppUpdateProvider.overrideWith((_) => _remoteUpdate),
              ],
              child: const WhatsNewScreen(),
            );
            await pumpScreen(
              name: 'JoinCoordinatorScreen(idle)',
              size: size,
              themeName: themeName,
              theme: theme,
              extraOverrides: [
                clubCoordinatorApiProvider.overrideWithValue(noCoordApi),
              ],
              child: const JoinCoordinatorScreen(),
            );
            await pumpScreen(
              name: 'JoinCoordinatorScreen(wrongCode)',
              size: size,
              themeName: themeName,
              theme: theme,
              extraOverrides: [
                clubCoordinatorApiProvider.overrideWithValue(wrongCodeApi),
              ],
              child: const JoinCoordinatorScreen(),
              afterPump: () async {
                await tester.enterText(find.byType(TextField), 'ABC123');
                await tester.pump();
                await tester.tap(find.text('Continue'));
                await tester.pump();
                await tester.pump(const Duration(milliseconds: 200));
              },
            );
            await pumpScreen(
              name: 'JoinCoordinatorScreen(rateLimit)',
              size: size,
              themeName: themeName,
              theme: theme,
              extraOverrides: [
                clubCoordinatorApiProvider.overrideWithValue(rateLimitApi),
              ],
              child: const JoinCoordinatorScreen(),
              afterPump: () async {
                await tester.enterText(find.byType(TextField), 'ABC123');
                await tester.pump();
                await tester.tap(find.text('Continue'));
                await tester.pump();
                await tester.pump(const Duration(milliseconds: 200));
              },
            );
            await pumpScreen(
              name: 'JoinCoordinatorScreen(confirmSheet)',
              size: size,
              themeName: themeName,
              theme: theme,
              extraOverrides: [
                clubCoordinatorApiProvider.overrideWithValue(noCoordApi),
              ],
              child: const JoinCoordinatorScreen(),
              afterPump: () async {
                await tester.enterText(find.byType(TextField), 'ABC123');
                await tester.pump();
                await tester.tap(find.text('Continue'));
                await tester.pump();
                await tester.pump(const Duration(milliseconds: 250));
              },
            );
            await pumpScreen(
              name: 'CoordinatorHubScreen(populated)',
              size: size,
              themeName: themeName,
              theme: theme,
              useRouter: true,
              extraOverrides: [
                clubsRepositoryProvider.overrideWithValue(populatedClubsRepo),
                clubCoordinatorApiProvider.overrideWithValue(twoClubsApi),
              ],
              child: const CoordinatorHubScreen(),
            );
            await pumpScreen(
              name: 'CoordinatorHubScreen(managePostSheet)',
              size: size,
              themeName: themeName,
              theme: theme,
              useRouter: true,
              extraOverrides: [
                clubsRepositoryProvider.overrideWithValue(populatedClubsRepo),
                clubCoordinatorApiProvider.overrideWithValue(twoClubsApi),
              ],
              child: const CoordinatorHubScreen(),
              afterPump: () async {
                await tester.tap(find.text('Software Engineering in the AI Era'));
                await tester.pump();
                await tester.pump(const Duration(milliseconds: 250));
              },
            );
            await pumpScreen(
              name: 'CoordinatorHubScreen(leaveClubSheet)',
              size: size,
              themeName: themeName,
              theme: theme,
              useRouter: true,
              extraOverrides: [
                clubsRepositoryProvider.overrideWithValue(populatedClubsRepo),
                clubCoordinatorApiProvider.overrideWithValue(twoClubsApi),
              ],
              child: const CoordinatorHubScreen(),
              afterPump: () async {
                await tester.tap(find.byTooltip('Options for AUSTRC'));
                await tester.pump();
                await tester.pump(const Duration(milliseconds: 250));
              },
            );
            await pumpScreen(
              name: 'PostComposerScreen(poster)',
              size: size,
              themeName: themeName,
              theme: theme,
              extraOverrides: [
                clubsRepositoryProvider.overrideWithValue(populatedClubsRepo),
                clubCoordinatorApiProvider.overrideWithValue(twoClubsApi),
              ],
              child: const PostComposerScreen(),
            );
            await pumpScreen(
              name: 'PostComposerScreen(announcement+confirmSheet)',
              size: size,
              themeName: themeName,
              theme: theme,
              extraOverrides: [
                clubsRepositoryProvider.overrideWithValue(populatedClubsRepo),
                clubCoordinatorApiProvider.overrideWithValue(twoClubsApi),
              ],
              child: const PostComposerScreen(),
              afterPump: () async {
                await tester.tap(find.text('Announcement'));
                await tester.pump();
                await tester.pump(const Duration(milliseconds: 150));
                await tester.enterText(
                  find.byKey(const Key('composer_title_field')),
                  'Annual Robotics Showcase',
                );
                await tester.pump();
                final review = find.text('Review and post');
                await tester.ensureVisible(review);
                await tester.tap(review);
                await tester.pump();
                await tester.pump(const Duration(milliseconds: 250));
              },
            );
            await pumpScreen(
              name: 'PostComposerScreen(editMode)',
              size: size,
              themeName: themeName,
              theme: theme,
              extraOverrides: [
                clubsRepositoryProvider.overrideWithValue(populatedClubsRepo),
                clubCoordinatorApiProvider.overrideWithValue(twoClubsApi),
              ],
              child: PostComposerScreen(editingPost: _announcementPost),
            );
          }
        }
      } finally {
        FlutterError.onError = prevOnError;
      }

      expect(errors, isEmpty, reason: errors.join('\n---\n'));
    },
  );
}
