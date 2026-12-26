import 'dart:convert';
import 'dart:typed_data';

import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/features/clubs/data/club_coordinator_api.dart';
import 'package:aust_iums/features/clubs/data/clubs_repository.dart';
import 'package:aust_iums/features/clubs/data/poster_image_processor.dart';
import 'package:aust_iums/features/clubs/domain/club_models.dart';
import 'package:aust_iums/features/clubs/domain/coordinator_models.dart';
import 'package:aust_iums/features/clubs/presentation/club_post_detail_screen.dart';
import 'package:aust_iums/features/clubs/presentation/clubs_providers.dart';
import 'package:aust_iums/features/clubs/presentation/clubs_screen.dart';
import 'package:aust_iums/features/clubs/presentation/coordinator_hub_screen.dart';
import 'package:aust_iums/features/clubs/presentation/coordinator_providers.dart';
import 'package:aust_iums/features/clubs/presentation/join_coordinator_screen.dart';
import 'package:aust_iums/features/clubs/presentation/post_composer_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);
}

class _FakeClubsRepository implements ClubsRepository {
  @override
  Stream<List<ClubInfo>> watchClubs() =>
      Stream<List<ClubInfo>>.value(ClubInfo.defaults);

  @override
  Stream<List<ClubPost>> watchRecentPosts({int limit = 30}) =>
      Stream<List<ClubPost>>.value(<ClubPost>[_picPost]);

  @override
  Future<ClubPostFetchResult> fetchPost(String clubId, String postId) async {
    if (postId == _rcPost.id) {
      return ClubPostFetchResult(post: _rcPost, wasRemoved: false);
    }
    return ClubPostFetchResult(post: _picPost, wasRemoved: false);
  }
}

class _FakeCoordinatorApi implements ClubCoordinatorApi {
  _FakeCoordinatorApi({
    List<CoordinatedClub>? clubs,
  }) : _clubs = List<CoordinatedClub>.from(clubs ?? const <CoordinatedClub>[]);

  List<CoordinatedClub> _clubs;
  ClubCodeException? nextCodeError;
  Exception? nextCreateError;
  Exception? nextUploadError;
  final List<String> checkedCodes = <String>[];
  final List<String> joinedCodes = <String>[];
  final List<String> leftClubIds = <String>[];
  final List<String> removedPostIds = <String>[];
  final List<Map<String, dynamic>> createdPosts = <Map<String, dynamic>>[];
  final List<Map<String, dynamic>> updatedPosts = <Map<String, dynamic>>[];

  @override
  Future<ClubInfo> checkCode(String code) async {
    checkedCodes.add(code);
    if (nextCodeError != null) throw nextCodeError!;
    return ClubInfo.defaults.first; // AUSTPIC
  }

  @override
  Future<({ClubInfo club, bool alreadyJoined})> joinClub(
    String code, {
    String? displayName,
    String? studentId,
    String? department,
  }) async {
    joinedCodes.add(code);
    if (nextCodeError != null) throw nextCodeError!;
    final club = ClubInfo.defaults.first;
    _clubs = <CoordinatedClub>[
      CoordinatedClub(club: club, joinedAt: _now, posts: const []),
    ];
    return (club: club, alreadyJoined: false);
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
  Future<void> leaveClub(String clubId) async {
    leftClubIds.add(clubId);
    _clubs = _clubs.where((c) => c.club.id != clubId).toList();
  }

  @override
  Future<List<CoordinatedClub>> fetchMyClubs() async => _clubs;

  @override
  Future<PosterUploadResult> uploadPoster({
    required String clubId,
    required Uint8List bytes,
    String filename = 'poster.jpg',
    void Function(double progress)? onProgress,
  }) async {
    if (nextUploadError != null) throw nextUploadError!;
    onProgress?.call(0.5);
    onProgress?.call(1.0);
    return const PosterUploadResult(
      posterId: 'poster_abc123',
      posterUrl:
          'https://club.public.blob.vercel-storage.com/club-posters/austpic/poster_abc123.jpg',
    );
  }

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
  }) async {
    if (nextCreateError != null) throw nextCreateError!;
    createdPosts.add(<String, dynamic>{
      'clubId': clubId,
      'kind': kind,
      'title': title,
      'details': details,
      'place': place,
      'posterId': posterId,
      'notify': notify,
      'requestId': requestId,
    });
    return ClubPost(
      id: 'new_post_1',
      clubId: clubId,
      kind: kind,
      title: title,
      details: details,
      eventAt: eventAt,
      hasTime: hasTime,
      place: place,
      posterUrl: posterId != null
          ? 'https://club.public.blob.vercel-storage.com/club-posters/$clubId/$posterId.jpg'
          : null,
      createdAt: _now,
      updatedAt: _now,
    );
  }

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
  }) async {
    updatedPosts.add(<String, dynamic>{
      'clubId': clubId,
      'postId': postId,
      'title': title,
      'posterId': posterId,
      'removePoster': removePoster,
    });
    return ClubPost(
      id: postId,
      clubId: clubId,
      kind: _picPost.kind,
      title: title,
      details: details,
      eventAt: eventAt,
      hasTime: hasTime,
      place: place,
      posterUrl: removePoster
          ? null
          : (posterId != null
              ? 'https://worker.test/media/club-posters/$clubId/$posterId.jpg'
              : _picPost.posterUrl),
      createdAt: _now,
      updatedAt: _now,
    );
  }

  @override
  Future<void> removePost({
    required String clubId,
    required String postId,
  }) async {
    removedPostIds.add(postId);
  }
}

final _now = DateTime(2026, 12, 27, 12, 0);

final _picPost = ClubPost(
  id: 'p_pic_1',
  clubId: 'austpic',
  kind: ClubPostKind.poster,
  title: 'Software Engineering in the AI Era',
  eventAt: DateTime(2026, 12, 27, 16, 0),
  hasTime: true,
  place: 'AUST Auditorium',
  createdAt: DateTime(2026, 12, 27, 9, 0),
  updatedAt: DateTime(2026, 12, 27, 9, 0),
);

final _rcPost = ClubPost(
  id: 'p_rc_1',
  clubId: 'austrc',
  kind: ClubPostKind.announcement,
  title: 'General meeting on Tuesday',
  details: 'All members are welcome.',
  createdAt: DateTime(2026, 12, 26, 10, 0),
  updatedAt: DateTime(2026, 12, 26, 10, 0),
);

List<CoordinatedClub> _twoClubs() => <CoordinatedClub>[
      CoordinatedClub(
        club: ClubInfo(
          id: ClubInfo.defaults[0].id,
          name: ClubInfo.defaults[0].name,
          fullName: ClubInfo.defaults[0].fullName,
          colorHex: ClubInfo.defaults[0].colorHex,
          iconName: ClubInfo.defaults[0].iconName,
          followerCount: 42,
        ),
        joinedAt: _now,
        posts: <CoordinatorPost>[
          CoordinatorPost(post: _picPost, mine: true),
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

Uint8List _makePng(int width, int height) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(36, 86, 230));
  return Uint8List.fromList(img.encodePng(image));
}

Future<AppPreferences> _makePrefs() async {
  SharedPreferences.setMockInitialValues(const <String, Object>{});
  return AppPreferences(await SharedPreferences.getInstance());
}

void main() {
  group('PosterImageProcessor', () {
    test('crops portrait and square inputs into 1200x600 compressed JPEG under target', () {
      for (final (w, h) in const <(int, int)>[(400, 600), (500, 500)]) {
        final raw = _makePng(w, h);
        final res = PosterImageProcessor.cropAndResizeTo2By1WithStats(raw);
        expect(res.bytes[0], 0xFF);
        expect(res.bytes[1], 0xD8);
        expect(res.bytes[2], 0xFF);
        expect(res.bytes.length, lessThanOrEqualTo(PosterImageProcessor.targetCompressedBytes));
        final decoded = img.decodeJpg(res.bytes)!;
        expect(decoded.width, 1200);
        expect(decoded.height, 600);
      }

      // High-entropy noisy image must still compress <= 280 KB.
      final noisy = img.Image(width: 1400, height: 900);
      for (var y = 0; y < noisy.height; y++) {
        for (var x = 0; x < noisy.width; x++) {
          noisy.setPixelRgb(
            x,
            y,
            (x * 73 + y * 37) % 256,
            (x * 29 + y * 101) % 256,
            (x * 53 + y * 17) % 256,
          );
        }
      }
      final noisyRes = PosterImageProcessor.cropAndResizeTo2By1WithStats(
        Uint8List.fromList(img.encodePng(noisy)),
      );
      expect(
        noisyRes.bytes.length,
        lessThanOrEqualTo(PosterImageProcessor.targetCompressedBytes),
      );
    });
  });

  group('ClubInfo logoUrl', () {
    test('parses logoUrl and exposes hasLogo', () {
      final club = ClubInfo.fromMap('austpic', <String, dynamic>{
        'name': 'AUSTPIC',
        'fullName': 'Programming Club',
        'color': '#2456E6',
        'icon': 'austpic-code',
        'logoUrl': 'https://worker.test/media/club-logos/austpic/abc123.png',
        'active': true,
      });
      expect(club.hasLogo, isTrue);
      expect(club.logoUrl, 'https://worker.test/media/club-logos/austpic/abc123.png');

      final noLogo = ClubInfo.fromMap('austpic', <String, dynamic>{
        'name': 'AUSTPIC',
        'active': true,
      });
      expect(noLogo.hasLogo, isFalse);
      expect(noLogo.logoUrl, isNull);
    });
  });

  group('WorkerClubCoordinatorApi', () {
    test('handles check-code errors, mine flags, upload progress, create, and 403 revocation', () async {
      var statusCode = 200;
      Map<String, dynamic> body = <String, dynamic>{};
      RequestOptions? lastReq;

      final dio = Dio(BaseOptions(validateStatus: (s) => s != null && s < 600))
        ..httpClientAdapter = _StubAdapter((options) async {
          lastReq = options;
          return ResponseBody.fromString(
            jsonEncode(body),
            statusCode,
            headers: <String, List<String>>{
              Headers.contentTypeHeader: <String>['application/json'],
            },
          );
        });

      final api = WorkerClubCoordinatorApi(
        dio: dio,
        workerBaseUrl: 'https://worker.test',
        idTokenProvider: () async => 'test-token',
      );

      // 400 wrong code with triesLeft
      statusCode = 400;
      body = <String, dynamic>{
        'error': 'Wrong code',
        'code': 'wrong_code',
        'triesLeft': 4,
      };
      await expectLater(
        api.checkCode('abcdef'),
        throwsA(
          isA<ClubCodeException>()
              .having((e) => e.kind, 'kind', ClubCodeErrorKind.wrongCode)
              .having((e) => e.triesLeft, 'triesLeft', 4),
        ),
      );
      expect(lastReq!.headers['Authorization'], 'Bearer test-token');

      // 429 rate limit
      statusCode = 429;
      body = <String, dynamic>{
        'error': 'Too many wrong codes.',
        'code': 'rate_limited',
        'triesLeft': 0,
        'resetAt': '2026-12-27T16:20:00.000Z',
      };
      await expectLater(
        api.checkCode('abcdef'),
        throwsA(
          isA<ClubCodeException>()
              .having((e) => e.kind, 'kind', ClubCodeErrorKind.rateLimited)
              .having((e) => e.resetAt, 'resetAt', isNotNull),
        ),
      );

      // GET /club/mine parses mine: true / false
      statusCode = 200;
      body = <String, dynamic>{
        'ok': true,
        'clubs': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'austpic',
            'name': 'AUSTPIC',
            'fullName': 'AUST Programming and Informatics Club',
            'color': '#2456E6',
            'icon': 'austpic-code',
            'joinedAt': '2026-12-27T08:00:00.000Z',
            'posts': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'p1',
                'clubId': 'austpic',
                'kind': 'announcement',
                'title': 'Mine',
                'mine': true,
              },
              <String, dynamic>{
                'id': 'p2',
                'clubId': 'austpic',
                'kind': 'announcement',
                'title': 'Other',
                'mine': false,
              },
            ],
          },
        ],
      };
      final mine = await api.fetchMyClubs();
      expect(mine.single.posts[0].mine, isTrue);
      expect(mine.single.posts[1].mine, isFalse);

      // 403 on createPost throws CoordinatorAccessRevokedException
      statusCode = 403;
      body = <String, dynamic>{'error': 'Not a coordinator'};
      await expectLater(
        api.createPost(
          clubId: 'austpic',
          kind: ClubPostKind.announcement,
          title: 'Hello',
          details: '',
          hasTime: false,
          place: '',
          notify: true,
          requestId: 'req_12345678',
        ),
        throwsA(isA<CoordinatorAccessRevokedException>()),
      );
    });

    test('join verifies the student with a refreshed IUMS session', () async {
      var iumsToken = 'expired';
      final seen = <String>[];
      final dio = Dio(BaseOptions(validateStatus: (_) => true))
        ..httpClientAdapter = _StubAdapter((options) async {
          expect(options.path, endsWith('/club/join'));
          expect(options.data, isNot(contains('studentId')));
          seen.add(options.headers['X-IUMS-Token'] as String);
          final expired = iumsToken == 'expired';
          return ResponseBody.fromString(
            jsonEncode(expired
                ? {'code': 'iums_token_invalid'}
                : {'club': {'id': 'austpic', 'name': 'AUST PIC'}}),
            expired ? 401 : 200,
            headers: {'content-type': ['application/json']},
          );
        });
      final api = WorkerClubCoordinatorApi(
        dio: dio,
        workerBaseUrl: 'https://worker.test',
        idTokenProvider: () async => 'firebase',
        iumsTokenReader: () => iumsToken,
        silentLogin: () async {
          iumsToken = 'fresh';
          return true;
        },
      );
      final result = await api.joinClub('ABC123', studentId: 'client-supplied');
      expect(result.club.id, 'austpic');
      expect(seen, ['expired', 'fresh']);
    });

    test('recoverCoordinatorAccess sends X-IUMS-Token and retries once after silentLogin on 401 iums_token_invalid', () async {
      final seenIumsTokens = <String>[];
      var currentToken = 'old_iums_tok';
      var silentCalls = 0;

      final dio = Dio(BaseOptions(validateStatus: (s) => s != null && s < 600))
        ..httpClientAdapter = _StubAdapter((options) async {
          expect(options.path, endsWith('/club/recover'));
          seenIumsTokens.add(
            (options.headers['X-IUMS-Token'] ?? '').toString(),
          );
          if (seenIumsTokens.length == 1) {
            return ResponseBody.fromString(
              jsonEncode(<String, dynamic>{
                'error': 'IUMS session expired',
                'code': 'iums_token_invalid',
              }),
              401,
              headers: <String, List<String>>{
                'content-type': <String>['application/json'],
              },
            );
          }
          return ResponseBody.fromString(
            jsonEncode(<String, dynamic>{
              'ok': true,
              'recoveredClubIds': <String>['austpic', 'austidc'],
              'activeClubIds': <String>['austpic', 'austidc'],
            }),
            200,
            headers: <String, List<String>>{
              'content-type': <String>['application/json'],
            },
          );
        });

      final api = WorkerClubCoordinatorApi(
        dio: dio,
        workerBaseUrl: 'https://worker.test',
        idTokenProvider: () async => 'fb_token_1',
        iumsTokenReader: () => currentToken,
        silentLogin: () async {
          silentCalls++;
          currentToken = 'fresh_iums_tok';
          return true;
        },
      );

      final recovered = await api.recoverCoordinatorAccess(
        displayName: 'Rafiq',
        department: 'CSE 2.1',
      );
      expect(silentCalls, 1);
      expect(seenIumsTokens, <String>['old_iums_tok', 'fresh_iums_tok']);
      expect(recovered, <String>['austpic', 'austidc']);
    });
  });

  group('Coordinator UI flows', () {
    testWidgets(
      'JoinCoordinatorScreen uppercases paste, handles wrong/rate-limited states, and confirms join',
      (tester) async {
        final prefs = await _makePrefs();
        final api = _FakeCoordinatorApi();
        final router = GoRouter(
          initialLocation: '/clubs/join',
          routes: <RouteBase>[
            GoRoute(
              path: '/clubs/join',
              builder: (_, _) => const JoinCoordinatorScreen(),
            ),
            GoRoute(
              path: '/clubs/coordinator',
              builder: (_, _) => const Scaffold(body: Text('Hub Reached')),
            ),
          ],
        );

        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appPreferencesProvider.overrideWithValue(prefs),
              clubCoordinatorApiProvider.overrideWithValue(api),
            ],
            child: MaterialApp.router(
              theme: AppTheme.light,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Lowercase paste auto-uppercases into 6 boxes.
        await tester.enterText(
          find.byKey(const Key('coordinator_code_field')),
          'k7m2xp',
        );
        await tester.pump();
        expect(find.text('K'), findsOneWidget);
        expect(find.text('P'), findsOneWidget);

        // Wrong code -> red message with tries left.
        api.nextCodeError = const ClubCodeException(
          message: 'Wrong code',
          kind: ClubCodeErrorKind.wrongCode,
          triesLeft: 4,
        );
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        expect(
          find.text('This code did not work. 4 tries left.'),
          findsOneWidget,
        );

        // Clear and test rate limit.
        await tester.tap(find.text('Clear'));
        await tester.pump();
        await tester.enterText(
          find.byKey(const Key('coordinator_code_field')),
          'k7m2xq',
        );
        await tester.pump();
        api.nextCodeError = ClubCodeException(
          message: 'Too many wrong codes.',
          kind: ClubCodeErrorKind.rateLimited,
          triesLeft: 0,
          resetAt: DateTime(2026, 12, 27, 16, 20),
        );
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        expect(find.textContaining('No tries left. Try again at'), findsOneWidget);

        // Valid code -> confirm sheet -> join.
        await tester.tap(find.text('Clear'));
        await tester.pump();
        await tester.enterText(
          find.byKey(const Key('coordinator_code_field')),
          'k7m2xr',
        );
        await tester.pump();
        api.nextCodeError = null;
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();

        expect(find.text('Coordinate AUSTPIC?'), findsOneWidget);
        await tester.tap(find.text('Join as coordinator').last);
        await tester.pumpAndSettle();

        expect(api.joinedCodes, <String>['K7M2XR']);
        expect(find.text('Hub Reached'), findsOneWidget);
      },
    );

    testWidgets(
      'ClubsScreen coordinator banner and CoordinatorHub manage sheet ("posted by you" only when mine)',
      (tester) async {
        final prefs = await _makePrefs();
        final api = _FakeCoordinatorApi(clubs: _twoClubs());
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        // ClubsScreen shows coordinator banner + "+ Post".
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appPreferencesProvider.overrideWithValue(prefs),
              clubsRepositoryProvider.overrideWithValue(_FakeClubsRepository()),
              clubCoordinatorApiProvider.overrideWithValue(api),
              routineClockProvider.overrideWithValue(() => _now),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const ClubsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('You coordinate 2 clubs'), findsOneWidget);
        expect(find.text('+ Post'), findsOneWidget);
        expect(find.byKey(const Key('clubs_follow_fab')), findsOneWidget);
        expect(find.text('Follow clubs'), findsOneWidget);
        expect(find.text('Follow'), findsNothing);
        expect(find.text('Join as club coordinator'), findsNothing);

        // CoordinatorHubScreen manage sheet shows "posted by you" only on mine: true.
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey<String>('hub'),
            overrides: [
              appPreferencesProvider.overrideWithValue(prefs),
              clubsRepositoryProvider.overrideWithValue(_FakeClubsRepository()),
              clubCoordinatorApiProvider.overrideWithValue(api),
              routineClockProvider.overrideWithValue(() => _now),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const CoordinatorHubScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap mine: true post (AUSTPIC poster)
        expect(find.text('42 followers · 1 post up'), findsOneWidget);
        expect(find.text('0 followers · 1 post up'), findsOneWidget);
        await tester.tap(find.text('Software Engineering in the AI Era'));
        await tester.pumpAndSettle();
        expect(find.textContaining('posted by you'), findsOneWidget);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        // Tap mine: false post (AUSTRC announcement)
        await tester.tap(find.text('General meeting on Tuesday'));
        await tester.pumpAndSettle();
        expect(find.textContaining('posted by you'), findsNothing);

        // Remove post
        await tester.tap(find.text('Remove for everyone'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Remove for everyone').last);
        await tester.pumpAndSettle();
        expect(api.removedPostIds, <String>['p_rc_1']);

        // Stop coordinating AUSTRC
        await tester.tap(find.byTooltip('Options for AUSTRC'));
        await tester.pumpAndSettle();
        expect(find.text('Stop coordinating AUSTRC?'), findsOneWidget);
        await tester.tap(find.text('Stop coordinating'));
        await tester.pumpAndSettle();
        expect(api.leftClubIds, <String>['austrc']);
      },
    );

    testWidgets(
      'ClubPostDetailScreen lets any coordinator of that club remove another coordinator post',
      (tester) async {
        final prefs = await _makePrefs();
        final api = _FakeCoordinatorApi(clubs: _twoClubs());
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appPreferencesProvider.overrideWithValue(prefs),
              clubsRepositoryProvider.overrideWithValue(_FakeClubsRepository()),
              clubCoordinatorApiProvider.overrideWithValue(api),
              routineClockProvider.overrideWithValue(() => _now),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: ClubPostDetailScreen(
                clubId: _rcPost.clubId,
                postId: _rcPost.id,
                initialPost: _rcPost,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byTooltip('Manage post'), findsOneWidget);
        expect(find.text('Edit post'), findsOneWidget);
        expect(find.text('Remove for everyone'), findsOneWidget);

        await tester.tap(find.byTooltip('Manage post'));
        await tester.pumpAndSettle();
        expect(find.text('Coordinator options for AUSTRC'), findsOneWidget);
        await tester.tap(find.text('Remove for everyone').last);
        await tester.pumpAndSettle();
        expect(find.text('Remove post?'), findsOneWidget);
        await tester.tap(find.text('Remove for everyone').last);
        await tester.pumpAndSettle();

        expect(api.removedPostIds, <String>[_rcPost.id]);
        expect(find.text('This post was removed'), findsOneWidget);
      },
    );

    testWidgets(
      'PostComposerScreen updates live preview, keeps typed text on error, and posts Announcement via confirm sheet',
      (tester) async {
        final prefs = await _makePrefs();
        final api = _FakeCoordinatorApi(clubs: _twoClubs());
        final samplePng = _makePng(400, 400);

        tester.view.physicalSize = const Size(390, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appPreferencesProvider.overrideWithValue(prefs),
              clubsRepositoryProvider.overrideWithValue(_FakeClubsRepository()),
              clubCoordinatorApiProvider.overrideWithValue(api),
              posterImagePickerProvider.overrideWithValue(() async => samplePng),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const PostComposerScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Switch to Announcement
        await tester.tap(find.text('Announcement'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('composer_title_field')),
          'Meeting Tomorrow',
        );
        await tester.pump();
        // Live preview shows typed title immediately.
        expect(find.text('Meeting Tomorrow'), findsWidgets);

        // Simulate failure -> typed title is preserved.
        api.nextCreateError = const CoordinatorAccessRevokedException(
          clubId: 'austpic',
        );
        await tester.ensureVisible(find.text('Review and post'));
        await tester.tap(find.text('Review and post'));
        await tester.pumpAndSettle();
        expect(find.text('Post this for everyone?'), findsOneWidget);
        await tester.tap(find.text('Post now'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('coordinator access for this club is no longer active'),
          findsOneWidget,
        );
        final titleField = tester.widget<TextField>(
          find.descendant(
            of: find.byKey(const Key('composer_title_field')),
            matching: find.byType(TextField),
          ),
        );
        expect(titleField.controller!.text, 'Meeting Tomorrow');
      },
    );

    testWidgets(
      'PostComposerScreen allows optional poster on Announcement, Retry upload, and Remove poster on edit',
      (tester) async {
        final prefs = await _makePrefs();
        final api = _FakeCoordinatorApi(clubs: _twoClubs());
        final samplePng = _makePng(400, 200);

        tester.view.physicalSize = const Size(390, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appPreferencesProvider.overrideWithValue(prefs),
              clubsRepositoryProvider.overrideWithValue(_FakeClubsRepository()),
              clubCoordinatorApiProvider.overrideWithValue(api),
              posterImagePickerProvider.overrideWithValue(() async => samplePng),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const PostComposerScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Switch to Announcement -> optional poster button visible.
        await tester.tap(find.text('Announcement'));
        await tester.pumpAndSettle();
        expect(find.text('Add poster (optional)'), findsOneWidget);

        // Simulate upload failure first -> Retry upload appears.
        api.nextUploadError = const ClubApiException(
          message: 'Temporary failure',
          statusCode: 500,
        );
        await tester.tap(find.text('Add poster (optional)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Use this crop'));
        await tester.pump();
        for (var i = 0;
            i < 60 && find.text('Retry upload').evaluate().isEmpty;
            i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();
        expect(find.text('Retry upload'), findsOneWidget);
        expect(find.textContaining('Compressed to '), findsOneWidget);

        // Retry upload succeeds.
        api.nextUploadError = null;
        await tester.tap(find.text('Retry upload'));
        await tester.pumpAndSettle();
        expect(find.text('Retry upload'), findsNothing);
        expect(find.text('Remove poster'), findsOneWidget);

        // Publish announcement with posterId attached.
        await tester.enterText(
          find.byKey(const Key('composer_title_field')),
          'Orientation Day',
        );
        await tester.pump();
        await tester.ensureVisible(find.text('Review and post'));
        await tester.tap(find.text('Review and post'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Post now'));
        await tester.pumpAndSettle();
        expect(api.createdPosts.single['kind'], ClubPostKind.announcement);
        expect(api.createdPosts.single['posterId'], 'poster_abc123');

        // Editing an announcement with poster -> Remove poster passes removePoster: true.
        final editing = ClubPost(
          id: 'ann_edit_1',
          clubId: 'austpic',
          kind: ClubPostKind.announcement,
          title: 'Has Poster',
          posterUrl: 'https://worker.test/media/club-posters/austpic/abc.jpg',
          createdAt: _now,
          updatedAt: _now,
        );
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey<String>('edit_ann'),
            overrides: [
              appPreferencesProvider.overrideWithValue(prefs),
              clubsRepositoryProvider.overrideWithValue(_FakeClubsRepository()),
              clubCoordinatorApiProvider.overrideWithValue(api),
              posterImagePickerProvider.overrideWithValue(() async => samplePng),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: PostComposerScreen(editingPost: editing),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Remove poster'), findsOneWidget);
        await tester.tap(find.text('Remove poster'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Save changes'));
        await tester.tap(find.text('Save changes'));
        await tester.pumpAndSettle();
        expect(api.updatedPosts.single['postId'], 'ann_edit_1');
        expect(api.updatedPosts.single['removePoster'], isTrue);
      },
    );
  });

  group('Phase 11 viewport & text-scale sweep', () {
    testWidgets(
      'zero overflow across 360/390/800/1024 light/dark at 1.3x text scale',
      (tester) async {
        final prefs = await _makePrefs();
        final api = _FakeCoordinatorApi(clubs: _twoClubs());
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
              for (final (name, widget) in <(String, Widget)>[
                ('ClubsScreen(coord)', const ClubsScreen()),
                ('JoinCoordinatorScreen', const JoinCoordinatorScreen()),
                ('CoordinatorHubScreen', const CoordinatorHubScreen()),
                ('PostComposerScreen', const PostComposerScreen()),
              ]) {
                label = '$name @ ${size.width.toInt()}x${size.height.toInt()} $mode 1.3x';
                tester.view.physicalSize = size;
                tester.view.devicePixelRatio = 1.0;

                await tester.pumpWidget(
                  ProviderScope(
                    key: ValueKey<String>(label),
                    overrides: [
                      appPreferencesProvider.overrideWithValue(prefs),
                      clubsRepositoryProvider
                          .overrideWithValue(_FakeClubsRepository()),
                      clubCoordinatorApiProvider.overrideWithValue(api),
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
