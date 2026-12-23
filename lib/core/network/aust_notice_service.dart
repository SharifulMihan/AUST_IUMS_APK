import 'package:dio/dio.dart';
import 'package:html/parser.dart' as html_parser;

import '../../features/shared/domain/models/notice_models.dart';
import 'iums_endpoints.dart';

/// Fetches and parses official public notices from https://aust.edu/notice.
class AustNoticeService {
  AustNoticeService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 15),
                headers: const <String, String>{
                  'Accept': 'text/html,application/xhtml+xml,*/*',
                  'User-Agent': 'AUST-IUMS-Android/1.0',
                },
              ),
            );

  final Dio _dio;

  Future<List<NoticeItem>> fetchOfficialNotices() async {
    final response = await _dio.get<String>(IumsEndpoints.officialNoticeUrl);
    final html = response.data;
    if (response.statusCode != 200 || html == null || html.isEmpty) {
      return const <NoticeItem>[];
    }
    return parseNoticeListHtml(html);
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
