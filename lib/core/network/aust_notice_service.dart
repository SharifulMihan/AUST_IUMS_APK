import 'package:dio/dio.dart';
import 'package:html/parser.dart' as html_parser;

import '../../features/shared/domain/models/notice_models.dart';
import '../errors/app_failure.dart';
import 'iums_endpoints.dart';

/// Fetches and parses official public notices from https://aust.edu/notice,
/// falling back to the Cloudflare Worker edge proxy (`GET /notices`) when
/// direct access fails due to carrier/TLS/WAF issues on a mobile network.
class AustNoticeService {
  AustNoticeService({
    Dio? dio,
    String? workerBaseUrl,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 15),
                followRedirects: true,
                maxRedirects: 5,
                headers: const <String, String>{
                  'Accept':
                      'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
                  'Accept-Language': 'en-US,en;q=0.9',
                  'User-Agent': _browserUserAgent,
                },
              ),
            ),
        _workerBaseUrl = (workerBaseUrl ?? defaultWorkerBaseUrl).trim();

  static const String defaultWorkerBaseUrl = String.fromEnvironment(
    'AUST_WORKER_URL',
    defaultValue: 'https://aust-iums-worker.mihanshariful.workers.dev',
  );

  static const String _browserUserAgent =
      'Mozilla/5.0 (Linux; Android 15; Mobile) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

  static const List<String> _shortMonths = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  final Dio _dio;
  final String _workerBaseUrl;

  Future<List<NoticeItem>> fetchOfficialNotices() async {
    Object? directError;
    try {
      final response = await _dio.get<String>(
        IumsEndpoints.officialNoticeUrl,
        options: Options(responseType: ResponseType.plain),
      );
      final html = response.data;
      if (response.statusCode == 200 && html != null && html.isNotEmpty) {
        final parsed = parseNoticeListHtml(html);
        if (parsed.isNotEmpty) {
          return parsed;
        }
      }
    } catch (err) {
      directError = err;
    }

    if (_workerBaseUrl.startsWith('https://')) {
      final endpoint =
          '${_workerBaseUrl.replaceAll(RegExp(r'/+$'), '')}/notices';
      try {
        final workerRes = await _dio.get<dynamic>(
          endpoint,
          options: Options(
            responseType: ResponseType.json,
            headers: const <String, String>{
              'Accept': 'application/json',
            },
          ),
        );
        if (workerRes.statusCode == 200) {
          final fallbackNotices = parseWorkerNoticesJson(workerRes.data);
          if (fallbackNotices.isNotEmpty) {
            return fallbackNotices;
          }
        }
      } catch (_) {
        // Fall through to throw a clean NetworkFailure below.
      }
    }

    if (directError != null) {
      throw const NetworkFailure(
        'Could not load AUST notices. Please check your connection and try again.',
      );
    }
    throw const NetworkFailure(
      'Could not load AUST notices. Please check your connection and try again.',
    );
  }

  /// Parses JSON returned by the Cloudflare Worker `GET /notices` fallback.
  static List<NoticeItem> parseWorkerNoticesJson(dynamic payload) {
    if (payload is! Map) return const <NoticeItem>[];
    final rawList = payload['notices'];
    if (rawList is! List) return const <NoticeItem>[];

    final results = <NoticeItem>[];
    final seenUrls = <String>{};

    for (final entry in rawList) {
      if (entry is! Map) continue;
      final title = (entry['title'] ?? '')
          .toString()
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (title.isEmpty) continue;

      final fullUrl = _normalizeNoticeUrl((entry['url'] ?? '').toString());
      if (fullUrl != null && !seenUrls.add(fullUrl)) continue;

      final rawSummary = (entry['summary'] ?? '')
          .toString()
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      final summary = rawSummary.isNotEmpty ? rawSummary : title;

      final rawId = (entry['id'] ?? '').toString().trim();
      final id = rawId.isNotEmpty ? rawId : '${results.length + 1}';

      DateTime? publishedAt;
      var dateLabel = 'AUST Notice';
      final rawMs = entry['publishedAtMs'];
      final ms = rawMs is num
          ? rawMs.toInt()
          : (rawMs is String ? int.tryParse(rawMs) : null);
      if (ms != null && ms > 0) {
        final utc = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
        publishedAt = DateTime(utc.year, utc.month, utc.day);
        dateLabel = '${utc.day} ${_shortMonths[utc.month - 1]} ${utc.year}';
      }

      results.add(
        NoticeItem(
          id: id,
          title: title,
          summary: summary,
          body: summary,
          publishedAtLabel: dateLabel,
          publishedAt: publishedAt,
          category: NoticeItem.inferCategory('', '$title $summary'),
          isUnread: results.length < 10,
          url: fullUrl,
        ),
      );
    }

    return results;
  }

  static String? _normalizeNoticeUrl(String href) {
    final trimmed = href.trim();
    if (trimmed.isEmpty) return null;
    final base = Uri.parse('https://aust.edu');
    final Uri parsed;
    try {
      parsed = base.resolve(trimmed);
    } catch (_) {
      return null;
    }

    final host = parsed.host.toLowerCase();
    final isAustHost =
        host == 'aust.edu' || host == 'www.aust.edu' || host.endsWith('.aust.edu');

    if (parsed.scheme == 'http' && isAustHost) {
      return parsed.replace(scheme: 'https').toString();
    }
    if (parsed.scheme == 'https' && host.isNotEmpty) {
      return parsed.toString();
    }
    return null;
  }

  /// Parses an AUST notice date string into a [DateTime], or `null` when
  /// the value cannot be parsed cleanly.
  static DateTime? parseNoticeDate(String rawDate) =>
      NoticeItem.parsePublishedDate(rawDate);

  /// Keeps notices dated within [window] ending at [now].
  ///
  /// Drops unparsable dates when at least one notice has a parsed date.
  /// If *none* of the notices have a parsed date (e.g. a site layout change),
  /// keeps the first 10 items so the notice board is never completely empty.
  static List<NoticeItem> filterRecent(
    List<NoticeItem> notices,
    DateTime now, {
    Duration window = const Duration(days: 14),
  }) {
    if (notices.isEmpty) return const <NoticeItem>[];

    final hasAnyParsed = notices.any((n) => n.publishedAt != null);
    if (!hasAnyParsed) {
      return notices.take(10).toList(growable: false);
    }

    final DateTime cutoff;
    if (window.inSeconds % Duration.secondsPerDay == 0) {
      cutoff = now.isUtc
          ? DateTime.utc(now.year, now.month, now.day - window.inDays)
          : DateTime(now.year, now.month, now.day - window.inDays);
    } else {
      final startOfDay = now.isUtc
          ? DateTime.utc(now.year, now.month, now.day)
          : DateTime(now.year, now.month, now.day);
      cutoff = startOfDay.subtract(window);
    }

    return notices
        .where((n) => n.publishedAt != null && !n.publishedAt!.isBefore(cutoff))
        .toList(growable: false);
  }

  /// Pure HTML parser for `https://aust.edu/notice` cards.
  static List<NoticeItem> parseNoticeListHtml(String htmlContent) {
    final document = html_parser.parse(htmlContent);
    final wrappers = document.querySelectorAll('.single_notice_wrapper');
    final results = <NoticeItem>[];
    final seenUrls = <String>{};

    for (final card in wrappers) {
      final anchor = card.querySelector('.notice_text a[href]') ??
          card.querySelector('a[href*="/notice/"]');
      if (anchor == null) continue;

      final fullUrl = _normalizeNoticeUrl(anchor.attributes['href'] ?? '');
      if (fullUrl == null || !seenUrls.add(fullUrl)) continue;

      final titleEl = card.querySelector('.news_title_homepage') ?? anchor;
      final title = titleEl.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (title.isEmpty) continue;

      final month =
          card.querySelector('.notice_date .month')?.text.trim() ?? '';
      final day = card.querySelector('.notice_date .day')?.text.trim() ?? '';
      final year = card.querySelector('.notice_date .year')?.text.trim() ?? '';
      final dateLabel = [
        if (day.isNotEmpty) day,
        if (month.isNotEmpty) month,
        if (year.isNotEmpty) year,
      ].join(' ');
      final publishedAt = parseNoticeDate(dateLabel);

      final excerptEl = card.querySelector('.news_excerpt');
      var summary = excerptEl?.text.replaceAll(RegExp(r'\s+'), ' ').trim() ?? '';
      summary = summary
          .replaceAll(RegExp(r'\s*Read\s+More\s*$', caseSensitive: false), '')
          .trim();
      if (summary.isEmpty) {
        summary = title;
      }

      final idMatch = RegExp(r'/notice/(\d+)').firstMatch(fullUrl);
      final id = idMatch?.group(1) ?? '${results.length + 1}';

      results.add(
        NoticeItem(
          id: id,
          title: title,
          summary: summary,
          body: summary,
          publishedAtLabel: dateLabel.isNotEmpty ? dateLabel : 'AUST Notice',
          publishedAt: publishedAt,
          category: NoticeItem.inferCategory('', '$title $summary'),
          isUnread: results.length < 10,
          url: fullUrl,
        ),
      );
    }

    // Fallback if site layout changes: parse `/notice/<id>` links cleanly.
    if (results.isEmpty) {
      final links = document.querySelectorAll('a[href*="/notice/"]');
      for (final a in links) {
        final rawHref = (a.attributes['href'] ?? '').trim();
        if (!RegExp(r'/notice/\d+').hasMatch(rawHref)) continue;
        final fullUrl = _normalizeNoticeUrl(rawHref);
        if (fullUrl == null || !seenUrls.add(fullUrl)) continue;
        final title = a.text.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (title.length < 6 || title.toLowerCase() == 'read more') continue;

        final id =
            RegExp(r'/notice/(\d+)').firstMatch(fullUrl)?.group(1) ??
                '${results.length + 1}';
        results.add(
          NoticeItem(
            id: id,
            title: title,
            summary: title,
            body: title,
            publishedAtLabel: 'Official AUST Notice',
            category: NoticeItem.inferCategory('', title),
            isUnread: results.length < 10,
            url: fullUrl,
          ),
        );
      }
    }

    return results;
  }
}
