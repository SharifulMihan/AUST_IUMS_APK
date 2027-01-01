import 'dart:async';

import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/app/router.dart';
import 'package:aust_iums/core/notifications/exam_notification_service.dart';
import 'package:aust_iums/core/push/push_service.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/core/storage/cgpa_pin_store.dart';
import 'package:aust_iums/design/components/amraust_components.dart';
import 'package:aust_iums/design/theme/app_semantic_colors.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/design/tokens/app_tokens.dart';
import 'package:aust_iums/features/clubs/data/clubs_repository.dart';
import 'package:aust_iums/features/clubs/domain/club_models.dart';
import 'package:aust_iums/features/clubs/presentation/club_post_detail_screen.dart';
import 'package:aust_iums/features/clubs/presentation/club_widgets.dart';
import 'package:aust_iums/features/clubs/presentation/clubs_providers.dart';
import 'package:aust_iums/features/clubs/presentation/clubs_screen.dart';
import 'package:aust_iums/features/clubs/presentation/follow_clubs_screen.dart';
import 'package:aust_iums/features/home/presentation/home_banner_carousel.dart';
import 'package:aust_iums/features/home/presentation/home_screen.dart';
import 'package:aust_iums/features/notifications/presentation/notifications_screen.dart';
import 'package:aust_iums/features/notifications/presentation/whats_new_screen.dart';
import 'package:aust_iums/features/shared/data/demo_iums_repository.dart';
import 'package:aust_iums/features/shared/domain/models/notice_models.dart';
import 'package:aust_iums/features/shared/domain/models/payment_models.dart';
import 'package:aust_iums/features/splash/presentation/amraust_intro_animation.dart';
import 'package:aust_iums/features/splash/presentation/splash_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeClubsRepository implements ClubsRepository {
  _FakeClubsRepository({
    this.posts = const <ClubPost>[],
    this.fetchResults = const <String, ClubPostFetchResult>{},
  });

  final List<ClubPost> posts;
  final Map<String, ClubPostFetchResult> fetchResults;

  @override
  Stream<List<ClubInfo>> watchClubs() =>
      Stream<List<ClubInfo>>.value(ClubInfo.defaults);

  @override
  Stream<List<ClubPost>> watchRecentPosts({int limit = 30}) =>
      Stream<List<ClubPost>>.value(posts);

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

class _FakeTopicTransport implements PushTopicTransport {
  final List<String> subscribed = <String>[];
  final List<String> unsubscribed = <String>[];

  @override
  Future<String?> getToken() async => 'fake-token';

  @override
  Future<void> subscribeToTopic(String topic) async => subscribed.add(topic);

  @override
  Future<void> unsubscribeFromTopic(String topic) async =>
      unsubscribed.add(topic);
}

class _RecordingNotificationService extends ExamNotificationService {
  final List<String> scheduledPostIds = <String>[];
  final List<String> cancelledPostIds = <String>[];

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<bool> scheduleClubEventReminder({
    required String clubId,
    required String clubName,
    required String postId,
    required String title,
    required DateTime eventAt,
    String place = '',
    DateTime? now,
  }) async {
    if (!eventAt.subtract(const Duration(hours: 1)).isAfter(now ?? DateTime.now())) {
      return false;
    }
    scheduledPostIds.add(postId);
    return true;
  }

  @override
  Future<void> cancelClubEventReminder(String postId) async {
    cancelledPostIds.add(postId);
  }
}

final _now = DateTime(2026, 12, 27, 12, 0);

final _posterPost = ClubPost(
  id: 'post_pic_1',
  clubId: 'austpic',
  kind: ClubPostKind.poster,
  title: 'Software Engineering in the AI Era',
  details: 'Attend and win something exciting.',
  eventAt: DateTime(2026, 12, 27, 16, 0),
  hasTime: true,
  place: 'AUST Auditorium',
  posterUrl: 'https://example.public.blob.vercel-storage.com/club-posters/austpic/p1.jpg',
  createdAt: DateTime(2026, 12, 27, 9, 0),
  updatedAt: DateTime(2026, 12, 27, 9, 0),
);

final _announcementNoTime = ClubPost(
  id: 'post_idc_1',
  clubId: 'austidc',
  kind: ClubPostKind.announcement,
  title: 'MindSparks 2027',
  details: 'Date coming soon.',
  eventAt: null,
  hasTime: false,
  place: '',
  createdAt: DateTime(2026, 12, 26, 15, 0),
  updatedAt: DateTime(2026, 12, 26, 15, 0),
);

final _sampleNotices = <NoticeItem>[
  NoticeItem(
    id: 'n_1',
    title: 'University will remain closed',
    summary: 'Holiday notice',
    body: 'Holiday notice details',
    publishedAtLabel: '23 Dec 2026',
    publishedAt: DateTime(2026, 12, 23),
    category: NoticeCategory.holiday,
    isUnread: true,
  ),
];

Future<AppPreferences> _makePrefs({Map<String, Object>? initial}) async {
  SharedPreferences.setMockInitialValues(initial ?? const <String, Object>{});
  return AppPreferences(await SharedPreferences.getInstance());
}

void main() {
  group('Student Clubs & Following', () {
    testWidgets(
      'ClubsScreen filters posts, omits coordinator button, and follows all 3 clubs by default',
      (tester) async {
        final prefs = await _makePrefs();
        final repo = _FakeClubsRepository(
          posts: <ClubPost>[_posterPost, _announcementNoTime],
        );

        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appPreferencesProvider.overrideWithValue(prefs),
              clubsRepositoryProvider.overrideWithValue(repo),
              routineClockProvider.overrideWithValue(() => _now),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const ClubsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(prefs.followedClubIds, <String>{'austpic', 'austidc', 'austrc'});
        expect(find.byKey(const Key('clubs_follow_fab')), findsOneWidget);
        final fabMaterial = tester.widget<Material>(
          find.byKey(const Key('clubs_follow_fab')),
        );
        expect(fabMaterial.color, AppSemanticColors.light.highlight);
        final fabText = tester.widget<Text>(find.text('Follow clubs'));
        expect(fabText.style?.color, AmraustPalette.onHighlight);
        expect(find.text('Software Engineering in the AI Era'), findsWidgets);
        expect(find.text('MindSparks 2027'), findsWidgets);
        expect(find.text('Join as club coordinator'), findsOneWidget);
        final joinCardSize =
            tester.getSize(find.byKey(const Key('clubs_join_coordinator_card')));
        expect(joinCardSize.height, lessThan(90));

        await tester.tap(find.widgetWithText(AmraustChip, 'AUSTIDC'));
        await tester.pumpAndSettle();

        expect(find.text('Software Engineering in the AI Era'), findsNothing);
        expect(find.text('MindSparks 2027'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'FollowClubsScreen toggles club following and syncs FCM club topics',
      (tester) async {
        final prefs = await _makePrefs();
        final transport = _FakeTopicTransport();
        final notif = _RecordingNotificationService();
        final push = PushService(
          notificationService: notif,
          prefs: prefs,
          transport: transport,
        );

        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appPreferencesProvider.overrideWithValue(prefs),
              clubsRepositoryProvider.overrideWithValue(_FakeClubsRepository()),
              pushServiceProvider.overrideWithValue(push),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const FollowClubsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Follow your favourite club'), findsOneWidget);
        expect(find.text('Following'), findsNWidgets(3));
        await tester.tap(find.text('Following').first);
        await tester.pumpAndSettle();

        expect(prefs.followedClubIds.contains('austpic'), isFalse);
        expect(prefs.followedClubIds, <String>{'austidc', 'austrc'});
        expect(
          transport.subscribed,
          containsAll(<String>['club_austidc', 'club_austrc']),
        );
        expect(find.text('Follow'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Club post detail, reminders & removed state', () {
    testWidgets(
      'shows 1h reminder toggle only when hasTime is true and reconciles changed/removed posts',
      (tester) async {
        final prefs = await _makePrefs();
        final notif = _RecordingNotificationService();
        final repo = _FakeClubsRepository(
          posts: <ClubPost>[_posterPost, _announcementNoTime],
        );

        final container = ProviderContainer(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
            examNotificationServiceProvider.overrideWithValue(notif),
            clubsRepositoryProvider.overrideWithValue(repo),
            routineClockProvider.overrideWithValue(() => _now),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.light,
              home: ClubPostDetailScreen(
                clubId: _posterPost.clubId,
                postId: _posterPost.id,
                initialPost: _posterPost,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Remind me an hour before'), findsOneWidget);
        await tester.ensureVisible(find.text('Remind me an hour before'));
        await tester.tap(find.text('Remind me an hour before'));
        await tester.pumpAndSettle();

        expect(notif.scheduledPostIds, contains(_posterPost.id));
        expect(find.text('Reminder set · Cancel'), findsOneWidget);

        final reminders = container.read(clubRemindersProvider.notifier);
        await reminders.reconcileWithActivePosts(const <ClubPost>[]);
        expect(notif.cancelledPostIds, isEmpty);
        expect(reminders.isReminded(_posterPost.id), isTrue);

        // Changing eventAt cancels the old local reminder automatically.
        final shiftedPost = ClubPost(
          id: _posterPost.id,
          clubId: _posterPost.clubId,
          kind: _posterPost.kind,
          title: _posterPost.title,
          eventAt: DateTime(2026, 12, 27, 18, 0),
          hasTime: true,
          createdAt: _posterPost.createdAt,
          updatedAt: _posterPost.updatedAt,
        );
        await container
            .read(clubRemindersProvider.notifier)
            .reconcileWithActivePosts(<ClubPost>[shiftedPost]);
        expect(notif.cancelledPostIds, contains(_posterPost.id));
        expect(container.read(clubRemindersProvider), isEmpty);

        // Post without time hides the reminder CTA.
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              key: const ValueKey<String>('no_time'),
              theme: AppTheme.light,
              home: ClubPostDetailScreen(
                clubId: _announcementNoTime.clubId,
                postId: _announcementNoTime.id,
                initialPost: _announcementNoTime,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Remind me an hour before'), findsNothing);
        expect(find.text('Reminder set · Cancel'), findsNothing);
      },
    );

    testWidgets('removed post opens calmly as "This post was removed"', (tester) async {
      final prefs = await _makePrefs();
      final repo = _FakeClubsRepository(
        fetchResults: const <String, ClubPostFetchResult>{
          'austpic/gone_post': ClubPostFetchResult(post: null, wasRemoved: true),
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
            clubsRepositoryProvider.overrideWithValue(repo),
            routineClockProvider.overrideWithValue(() => _now),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: const ClubPostDetailScreen(
              clubId: 'austpic',
              postId: 'gone_post',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('This post was removed'), findsOneWidget);
      expect(find.text('Back to Clubs'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Notifications hub, What is new, Home banner & cold-start deep link', () {
    testWidgets(
      'NotificationsScreen displays 3 sections and Mark all read clears unread state',
      (tester) async {
        final prefs = await _makePrefs();
        final repo = _FakeClubsRepository(
          posts: <ClubPost>[_posterPost, _announcementNoTime],
        );

        final container = ProviderContainer(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
            clubsRepositoryProvider.overrideWithValue(repo),
            noticesProvider.overrideWith((_) async => _sampleNotices),
            routineClockProvider.overrideWithValue(() => _now),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.light,
              home: const NotificationsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('AUST notices'), findsOneWidget);
        expect(find.text('Clubs'), findsOneWidget);
        expect(find.text('App updates'), findsOneWidget);
        expect(find.text('University will remain closed'), findsOneWidget);
        expect(find.text('Software Engineering in the AI Era'), findsOneWidget);

        await tester.tap(find.text('Mark all read'));
        await tester.pumpAndSettle();

        expect(prefs.seenNoticeIds, contains('n_1'));
        expect(prefs.seenClubPostIds, contains('post_pic_1'));
        expect(prefs.seenWhatsNewVersion, isNotNull);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('WhatsNewScreen displays installed version highlights and marks seen', (tester) async {
      final prefs = await _makePrefs();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const WhatsNewScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('What is new'), findsOneWidget);
      expect(find.text('Club posts'), findsOneWidget);
      expect(find.text('Event reminders'), findsOneWidget);
      expect(prefs.seenWhatsNewVersion, isNotNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('HomeScreen banner shows followed club poster and puts urgent payment first', (tester) async {
      final prefs = await _makePrefs();
      final repo = _FakeClubsRepository(posts: <ClubPost>[_posterPost]);
      const urgentPayments = PaymentSummary(
        totalDueBdt: 46500,
        totalPaidThisYearBdt: 100000,
        nextDeadlineLabel: '30 Dec 2026',
        records: <PaymentRecord>[
          PaymentRecord(
            id: 'INV-1',
            title: 'Tuition (2nd Installment)',
            semester: 'Fall 2026',
            amountBdt: 46500,
            dueDateLabel: '30 Dec 2026',
            status: PaymentStatus.due,
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
            cgpaPinStoreProvider.overrideWithValue(
              CgpaPinStore(useMemoryFallbackForTest: true),
            ),
            iumsRepositoryProvider.overrideWithValue(const DemoIumsRepository()),
            clubsRepositoryProvider.overrideWithValue(repo),
            paymentsProvider.overrideWith((_) async => urgentPayments),
            routineClockProvider.overrideWithValue(() => _now),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const HomeScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final carousel = tester.widget<HomeBannerCarousel>(
        find.byType(HomeBannerCarousel),
      );
      expect(carousel.slides.length, 2);
      expect(carousel.slides.first.id, 'next_payment');
      expect(carousel.slides.last.id, 'club_poster_post_pic_1');

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets(
      'Home posters open the matching club feed and disappear when deleted',
      (tester) async {
        final prefs = await _makePrefs(
          initial: <String, Object>{'is_signed_in': true, 'is_demo_mode': true},
        );
        final postsController = StreamController<List<ClubPost>>.broadcast();
        addTearDown(postsController.close);

        final secondPoster = ClubPost(
          id: 'post_idc_2',
          clubId: 'austidc',
          kind: ClubPostKind.poster,
          title: 'Design Expo 2027',
          posterUrl:
              'https://example.public.blob.vercel-storage.com/club-posters/austidc/p2.jpg',
          createdAt: DateTime(2026, 12, 27, 10, 0),
          updatedAt: DateTime(2026, 12, 27, 10, 0),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appPreferencesProvider.overrideWithValue(prefs),
              skipSplashProvider.overrideWithValue(true),
              cgpaPinStoreProvider.overrideWithValue(
                CgpaPinStore(useMemoryFallbackForTest: true),
              ),
              iumsRepositoryProvider
                  .overrideWithValue(const DemoIumsRepository()),
              clubsRepositoryProvider.overrideWithValue(
                _FakeClubsRepository(),
              ),
              paymentsProvider.overrideWith(
                (_) async => const PaymentSummary(
                  totalDueBdt: 0,
                  totalPaidThisYearBdt: 0,
                  nextDeadlineLabel: '',
                  records: [],
                ),
              ),
              clubPostsProvider.overrideWith((_) => postsController.stream),
              routineClockProvider.overrideWithValue(() => _now),
            ],
            child: Consumer(
              builder: (_, ref, _) => MaterialApp.router(
                theme: AppTheme.light,
                routerConfig: ref.watch(routerProvider),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        postsController.add(<ClubPost>[_posterPost, secondPoster]);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        final carousel = tester.widget<HomeBannerCarousel>(
          find.byType(HomeBannerCarousel),
        );
        final initialPosterIds = carousel.slides
            .map((s) => s.id)
            .where((id) => id.startsWith('club_poster_'))
            .toList();
        expect(
          initialPosterIds,
          <String>['club_poster_post_pic_1', 'club_poster_post_idc_2'],
        );
        expect(carousel.autoAdvanceInterval, const Duration(seconds: 3));

        final clubScreen = find.byType(ClubsScreen);
        Iterable<String> displayedPostIds() => tester
            .widgetList<ClubPostCard>(
              find.descendant(
                of: clubScreen,
                matching: find.byType(ClubPostCard),
              ),
            )
            .map((card) => card.post.id);
        String selectedClub() => tester
            .widgetList<AmraustChip>(
              find.descendant(
                of: clubScreen,
                matching: find.byType(AmraustChip),
              ),
            )
            .singleWhere((chip) => chip.selected)
            .label;

        final posterSlide = find.byKey(const ValueKey('club_poster_post_pic_1'));
        await tester.ensureVisible(posterSlide);
        await tester.pumpAndSettle();
        await tester.tap(posterSlide);
        await tester.pumpAndSettle();
        expect(clubScreen, findsOneWidget);
        expect(find.byType(ClubPostDetailScreen), findsNothing);
        expect(selectedClub(), 'AUSTPIC');
        expect(displayedPostIds(), [_posterPost.id]);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();

        // Remove the first poster -> Home carousel drops it immediately.
        postsController.add(<ClubPost>[secondPoster]);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        final updatedCarousel = tester.widget<HomeBannerCarousel>(
          find.byType(HomeBannerCarousel),
        );
        final updatedPosterIds = updatedCarousel.slides
            .map((s) => s.id)
            .where((id) => id.startsWith('club_poster_'))
            .toList();
        expect(updatedPosterIds, <String>['club_poster_post_idc_2']);

        await tester.tap(find.byKey(const ValueKey('club_poster_post_idc_2')));
        await tester.pumpAndSettle();
        expect(clubScreen, findsOneWidget);
        expect(find.byType(ClubPostDetailScreen), findsNothing);
        expect(selectedClub(), 'AUSTIDC');
        expect(displayedPostIds(), [secondPoster.id]);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      },
    );

    testWidgets('Cold-start notification tap routes Splash -> Home -> ClubPostDetailScreen', (tester) async {
      final prefs = await _makePrefs(
        initial: <String, Object>{'is_signed_in': true, 'is_demo_mode': true},
      );
      final repo = _FakeClubsRepository(posts: <ClubPost>[_posterPost]);
      final router = GoRouter(
        initialLocation: '/splash',
        routes: <RouteBase>[
          GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
          GoRoute(
            path: '/home',
            builder: (_, _) => const Scaffold(body: Text('Home')),
          ),
          GoRoute(
            path: '/clubs/:clubId/posts/:postId',
            builder: (_, state) => ClubPostDetailScreen(
              clubId: state.pathParameters['clubId'] ?? '',
              postId: state.pathParameters['postId'] ?? '',
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appPreferencesProvider.overrideWithValue(prefs),
            clubsRepositoryProvider.overrideWithValue(repo),
            routineClockProvider.overrideWithValue(() => _now),
            pendingDeepLinkRouteProvider
                .overrideWith((_) => '/clubs/austpic/posts/post_pic_1'),
          ],
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );

      final animFinder = find.byType(AmraustIntroAnimation);
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (animFinder.evaluate().isNotEmpty &&
            tester.widget<AmraustIntroAnimation>(animFinder).progress.value >
                0.0) {
          break;
        }
      }
      await tester.pump(SplashScreen.introDuration);
      await tester.pumpAndSettle();

      expect(find.text('Announcement'), findsOneWidget);
      expect(find.text('Software Engineering in the AI Era'), findsWidgets);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  group('Phase 9 viewport & text-scale sweep', () {
    testWidgets(
      'zero overflow across 360/390/800/1024 light/dark at 1.3x text scale',
      (tester) async {
        final prefs = await _makePrefs();
        final repo = _FakeClubsRepository(
          posts: <ClubPost>[_posterPost, _announcementNoTime],
          fetchResults: <String, ClubPostFetchResult>{
            'austpic/gone': const ClubPostFetchResult(post: null, wasRemoved: true),
          },
        );
        final sizes = <Size>[
          const Size(360, 800),
          const Size(390, 844),
          const Size(800, 1024),
          const Size(1024, 768),
        ];

        final errors = <String>[];
        final prevOnError = FlutterError.onError;
        var label = 'init';
        FlutterError.onError = (details) {
          errors.add('[$label] ${details.exceptionAsString()}');
        };
        addTearDown(tester.view.reset);

        try {
          for (final size in sizes) {
            for (final (mode, theme) in <(String, ThemeData)>[
              ('light', AppTheme.light),
              ('dark', AppTheme.dark),
            ]) {
              final screens = <(String, Widget)>[
                ('ClubsScreen', const ClubsScreen()),
                (
                  'ClubPostDetail(active)',
                  ClubPostDetailScreen(
                    clubId: _posterPost.clubId,
                    postId: _posterPost.id,
                    initialPost: _posterPost,
                  ),
                ),
                (
                  'ClubPostDetail(removed)',
                  const ClubPostDetailScreen(
                    clubId: 'austpic',
                    postId: 'gone',
                  ),
                ),
                ('FollowClubsScreen', const FollowClubsScreen()),
                ('NotificationsScreen', const NotificationsScreen()),
                ('WhatsNewScreen', const WhatsNewScreen()),
              ];

              for (final (name, widget) in screens) {
                label = '$name @ ${size.width.toInt()}x${size.height.toInt()} $mode 1.3x';
                tester.view.physicalSize = size;
                tester.view.devicePixelRatio = 1.0;

                await tester.pumpWidget(
                  ProviderScope(
                    key: ValueKey<String>(label),
                    overrides: [
                      appPreferencesProvider.overrideWithValue(prefs),
                      clubsRepositoryProvider.overrideWithValue(repo),
                      noticesProvider.overrideWith((_) async => _sampleNotices),
                      routineClockProvider.overrideWithValue(() => _now),
                    ],
                    child: MaterialApp(
                      theme: theme,
                      home: widget,
                      builder: (context, w) => MediaQuery(
                        data: MediaQuery.of(context).copyWith(
                          textScaler: const TextScaler.linear(1.3),
                        ),
                        child: w!,
                      ),
                    ),
                  ),
                );
                await tester.pump();
                await tester.pump(const Duration(milliseconds: 200));
                final ex = tester.takeException();
                if (ex != null) errors.add('[$label] $ex');
              }
            }
          }
        } finally {
          FlutterError.onError = prevOnError;
        }

        expect(errors, isEmpty, reason: errors.join('\n---\n'));
      },
    );
  });
}
