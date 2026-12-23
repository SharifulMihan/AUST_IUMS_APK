import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/network/aust_notice_service.dart';
import 'package:aust_iums/core/network/iums_endpoints.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/features/notices/presentation/notices_screen.dart';
import 'package:aust_iums/features/shared/data/demo_iums_repository.dart';
import 'package:aust_iums/features/shared/domain/models/notice_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

NoticeItem _notice(String id, {DateTime? publishedAt}) => NoticeItem(
      id: id,
      title: 'Notice $id',
      summary: 'Summary $id',
      body: 'Body $id',
      publishedAtLabel: publishedAt?.toIso8601String() ?? 'Unknown',
      publishedAt: publishedAt,
      category: NoticeCategory.academic,
    );

void main() {
  group('AustNoticeService.parseNoticeDate', () {
    test('parses abbreviated and full month formats', () {
      expect(
        AustNoticeService.parseNoticeDate('17 Dec 2026'),
        DateTime(2026, 12, 17),
      );
      expect(
        AustNoticeService.parseNoticeDate('5 January 2026'),
        DateTime(2026, 1, 5),
      );
    });

    test('normalizes uppercase, trailing dots, and Sept', () {
      expect(
        AustNoticeService.parseNoticeDate('17 DEC 2026'),
        DateTime(2026, 12, 17),
      );
      expect(
        AustNoticeService.parseNoticeDate('09 Sept. 2026'),
        DateTime(2026, 9, 9),
      );
      expect(
        AustNoticeService.parseNoticeDate('3 Mar. 2026'),
        DateTime(2026, 3, 3),
      );
    });

    test('returns null for empty, relative, or invalid dates', () {
      expect(AustNoticeService.parseNoticeDate(''), isNull);
      expect(AustNoticeService.parseNoticeDate('Recent'), isNull);
      expect(AustNoticeService.parseNoticeDate('32 Dec 2026'), isNull);
      expect(AustNoticeService.parseNoticeDate('Not a date'), isNull);
    });
  });

  group('NoticeItem.fromJson publishedAt parsing', () {
    test('parses epoch milliseconds, ISO strings, and date labels', () {
      final epochMs = DateTime(2026, 12, 20, 10, 30).millisecondsSinceEpoch;
      expect(
        NoticeItem.fromJson(<String, dynamic>{
          'id': '1',
          'title': 'Epoch notice',
          'publishedAt': epochMs,
        }).publishedAt,
        DateTime.fromMillisecondsSinceEpoch(epochMs),
      );

      expect(
        NoticeItem.fromJson(<String, dynamic>{
          'id': '2',
          'title': 'ISO notice',
          'producedOn': '2026-12-18',
        }).publishedAt,
        DateTime(2026, 12, 18),
      );

      expect(
        NoticeItem.fromJson(<String, dynamic>{
          'id': '3',
          'title': 'Label notice',
          'publishedAtLabel': '17 Dec 2026',
        }).publishedAt,
        DateTime(2026, 12, 17),
      );

      expect(
        NoticeItem.fromJson(<String, dynamic>{
          'id': '4',
          'payload': 'Relative notice',
          'producedOnJs': '2 hours ago',
        }).publishedAt,
        isNull,
      );
    });
  });

  group('AustNoticeService.parseNoticeListHtml publishedAt', () {
    test('sets publishedAt for card notices and null for link-only fallback',
        () {
      const cardHtml = '''
      <div class="single_notice_wrapper">
        <a href="/notice/1001">
          <div class="notice_date">
            <span class="month">Dec</span>
            <span class="day">17</span>
            <span class="year">2026</span>
          </div>
          <h4 class="news_title_homepage">Abbreviated month notice</h4>
        </a>
      </div>
      <div class="single_notice_wrapper">
        <a href="/notice/1002">
          <div class="notice_date">
            <span class="month">December</span>
            <span class="day">5</span>
            <span class="year">2026</span>
          </div>
          <h4 class="news_title_homepage">Full month notice</h4>
        </a>
      </div>
      <div class="single_notice_wrapper">
        <a href="/notice/1003">
          <h4 class="news_title_homepage">Dateless card notice</h4>
        </a>
      </div>
      ''';

      final parsedCards = AustNoticeService.parseNoticeListHtml(cardHtml);
      expect(parsedCards.length, 3);
      expect(parsedCards[0].publishedAt, DateTime(2026, 12, 17));
      expect(parsedCards[1].publishedAt, DateTime(2026, 12, 5));
      expect(parsedCards[2].publishedAt, isNull);

      const fallbackHtml = '''
      <div>
        <a href="/notice/2001">Fallback official notice link</a>
      </div>
      ''';
      final parsedFallback = AustNoticeService.parseNoticeListHtml(fallbackHtml);
      expect(parsedFallback.length, 1);
      expect(parsedFallback[0].publishedAt, isNull);
    });
  });

  group('AustNoticeService.filterRecent', () {
    final now = DateTime(2026, 12, 23, 18, 30);

    test('enforces exact 14-day boundary', () {
      final notices = <NoticeItem>[
        _notice('future', publishedAt: DateTime(2026, 12, 24)),
        _notice('today', publishedAt: DateTime(2026, 12, 23)),
        _notice('day14', publishedAt: DateTime(2026, 12, 9)),
        _notice('day15_late', publishedAt: DateTime(2026, 12, 8, 23, 59, 59)),
        _notice('day15', publishedAt: DateTime(2026, 12, 8)),
      ];

      final filtered = AustNoticeService.filterRecent(notices, now);
      expect(filtered.map((n) => n.id).toList(), ['future', 'today', 'day14']);
    });

    test('drops unparsable items when at least one date parsed', () {
      final notices = <NoticeItem>[
        _notice('recent', publishedAt: DateTime(2026, 12, 20)),
        _notice('dateless', publishedAt: null),
        _notice('old', publishedAt: DateTime(2026, 12, 1)),
      ];

      final filtered = AustNoticeService.filterRecent(notices, now);
      expect(filtered.map((n) => n.id).toList(), ['recent']);
    });

    test('returns empty list when all parsed items are older than 14 days', () {
      final notices = <NoticeItem>[
        _notice('old1', publishedAt: DateTime(2026, 12, 1)),
        _notice('old2', publishedAt: DateTime(2026, 11, 20)),
        _notice('dateless', publishedAt: null),
      ];

      final filtered = AustNoticeService.filterRecent(notices, now);
      expect(filtered, isEmpty);
    });

    test('falls back to first 10 items when no dates can be parsed', () {
      final notices = List<NoticeItem>.generate(
        15,
        (i) => _notice('n$i', publishedAt: null),
      );

      final filtered = AustNoticeService.filterRecent(notices, now);
      expect(filtered.length, 10);
      expect(
        filtered.map((n) => n.id).toList(),
        List<String>.generate(10, (i) => 'n$i'),
      );
    });

    test('returns empty list for empty input', () {
      expect(AustNoticeService.filterRecent(const <NoticeItem>[], now), isEmpty);
    });

    test('supports custom window duration', () {
      final notices = <NoticeItem>[
        _notice('day7', publishedAt: DateTime(2026, 12, 16)),
        _notice('day8', publishedAt: DateTime(2026, 12, 15)),
      ];

      final filtered = AustNoticeService.filterRecent(
        notices,
        now,
        window: const Duration(days: 7),
      );
      expect(filtered.map((n) => n.id).toList(), ['day7']);
    });
  });

  group('DemoIumsRepository.fetchNotices', () {
    test('returns only notices within 14 days with non-null publishedAt',
        () async {
      const repo = DemoIumsRepository();
      final notices = await repo.fetchNotices();

      expect(notices.length, 4);
      expect(notices.every((n) => n.publishedAt != null), isTrue);
      expect(notices.map((n) => n.id), isNot(contains('N-2026-090')));
    });
  });

  group('NoticesScreen empty state', () {
    testWidgets(
      'shows 14-day empty message and opens aust.edu/notice in portal',
      (tester) async {
        SharedPreferences.setMockInitialValues(const <String, Object>{});
        final sp = await SharedPreferences.getInstance();
        final prefs = AppPreferences(sp);

        Uri? openedPortalUri;
        final router = GoRouter(
          initialLocation: '/notices',
          routes: [
            GoRoute(
              path: '/notices',
              builder: (_, _) => const NoticesScreen(),
            ),
            GoRoute(
              path: '/portal',
              builder: (_, state) {
                openedPortalUri = state.uri;
                return const Scaffold(body: Text('Portal Screen'));
              },
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appPreferencesProvider.overrideWithValue(prefs),
              noticesProvider.overrideWith(
                (ref) async => const <NoticeItem>[],
              ),
            ],
            child: MaterialApp.router(
              theme: AppTheme.light,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('No notices in the last 14 days'), findsOneWidget);
        expect(find.text('View all on aust.edu'), findsOneWidget);

        await tester.tap(find.text('View all on aust.edu'));
        await tester.pumpAndSettle();

        expect(find.text('Portal Screen'), findsOneWidget);
        expect(
          openedPortalUri?.queryParameters['url'],
          IumsEndpoints.officialNoticeUrl,
        );
      },
    );
  });
}
