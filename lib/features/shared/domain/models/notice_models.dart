import 'dart:convert';

import 'package:intl/intl.dart';

import '../../../../core/utils/json_parse.dart';

enum NoticeCategory { exam, academic, admin, holiday }

class NoticeItem {
  const NoticeItem({
    required this.id,
    required this.title,
    required this.summary,
    required this.body,
    required this.publishedAtLabel,
    required this.category,
    this.publishedAt,
    this.isUnread = false,
    this.attachmentLabel,
    this.url,
  });

  final String id;
  final String title;
  final String summary;
  final String body;
  final String publishedAtLabel;
  final DateTime? publishedAt;
  final NoticeCategory category;
  final bool isUnread;
  final String? attachmentLabel;
  final String? url;

  String get categoryLabel => switch (category) {
        NoticeCategory.exam => 'Exam',
        NoticeCategory.academic => 'Academic',
        NoticeCategory.admin => 'Admin',
        NoticeCategory.holiday => 'Holiday',
      };

  static NoticeCategory inferCategory(String rawCategory, String text) {
    final c = rawCategory.toLowerCase();
    if (c == 'exam') return NoticeCategory.exam;
    if (c == 'admin') return NoticeCategory.admin;
    if (c == 'holiday') return NoticeCategory.holiday;
    if (c == 'academic') return NoticeCategory.academic;

    final lower = text.toLowerCase();
    if (lower.contains('exam') ||
        lower.contains('grade') ||
        lower.contains('result') ||
        lower.contains('admit') ||
        lower.contains('seat plan') ||
        lower.contains('convocation') ||
        lower.contains('graduate')) {
      return NoticeCategory.exam;
    }
    if (lower.contains('fee') ||
        lower.contains('due') ||
        lower.contains('payment') ||
        lower.contains('tuition') ||
        lower.contains('office order') ||
        lower.contains('certificate')) {
      return NoticeCategory.admin;
    }
    if (lower.contains('holiday') ||
        lower.contains('vacation') ||
        lower.contains('closed') ||
        lower.contains('suspension')) {
      return NoticeCategory.holiday;
    }
    return NoticeCategory.academic;
  }

  /// Parses a raw date value (epoch ms [int], ISO-8601 [String], or
  /// `d MMM yyyy` / `d MMMM yyyy` [String]) into a [DateTime], or `null` when
  /// the value cannot be parsed cleanly.
  static DateTime? parsePublishedDate(Object? raw) {
    if (raw is DateTime) return raw;
    if (raw is int) {
      return raw > 0 ? DateTime.fromMillisecondsSinceEpoch(raw) : null;
    }
    if (raw is! String) return null;

    final trimmed = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (trimmed.isEmpty) return null;

    final iso = DateTime.tryParse(trimmed);
    if (iso != null) return iso.toLocal();

    final dmyMatch =
        RegExp(r'^(\d{1,2})[-/](\d{1,2})[-/](\d{4})(?:\b|$)').firstMatch(trimmed);
    if (dmyMatch != null) {
      final day = int.tryParse(dmyMatch.group(1)!);
      final month = int.tryParse(dmyMatch.group(2)!);
      final year = int.tryParse(dmyMatch.group(3)!);
      if (day != null &&
          month != null &&
          year != null &&
          year >= 2000 &&
          year <= 2100 &&
          month >= 1 &&
          month <= 12 &&
          day >= 1 &&
          day <= 31) {
        final candidate = DateTime(year, month, day);
        if (candidate.year == year &&
            candidate.month == month &&
            candidate.day == day) {
          return candidate;
        }
      }
      return null;
    }

    final normalized = trimmed.split(' ').map((token) {
      var clean = token.replaceAll(RegExp(r'\.+$'), '');
      if (clean.toLowerCase() == 'sept') {
        clean = 'Sep';
      } else if (RegExp(r'^[A-Za-z]+$').hasMatch(clean)) {
        clean = clean[0].toUpperCase() + clean.substring(1).toLowerCase();
      }
      return clean;
    }).join(' ');

    for (final pattern in const <String>['d MMM yyyy', 'd MMMM yyyy']) {
      try {
        final parsed = DateFormat(pattern, 'en_US').parseStrict(normalized);
        return DateTime(parsed.year, parsed.month, parsed.day);
      } catch (_) {
        // Try the next format.
      }
    }
    return null;
  }

  factory NoticeItem.fromJson(Map<String, dynamic> json) {
    final payload = JsonParse.asString(json['payload']);
    final title = JsonParse.asString(
      json['title'],
      fallback: payload.isNotEmpty ? payload : 'AUST Notice',
    );
    final body = JsonParse.asString(
      json['body'],
      fallback: payload.isNotEmpty ? payload : title,
    );
    final summary = JsonParse.asString(
      json['summary'],
      fallback: body,
    );
    final published = JsonParse.asString(
      json['publishedAtLabel'] ?? json['producedOnJs'] ?? json['producedOn'],
      fallback: 'Recent',
    );
    DateTime? publishedAt;
    for (final candidate in <Object?>[
      json['publishedAt'],
      json['producedOn'],
      json['publishedAtLabel'],
    ]) {
      publishedAt = parsePublishedDate(candidate);
      if (publishedAt != null) break;
    }

    final hasUnreadFlag = json.containsKey('isUnread');
    final consumedOn = JsonParse.asString(json['consumedOn']);
    final isUnread = hasUnreadFlag
        ? JsonParse.asBool(json['isUnread'])
        : consumedOn.isEmpty;

    final rawUrl = JsonParse.asString(json['url']);

    return NoticeItem(
      id: JsonParse.asString(json['id'], fallback: '0'),
      title: title,
      summary: summary,
      body: body,
      publishedAtLabel: published,
      publishedAt: publishedAt,
      category: inferCategory(
        JsonParse.asString(json['category']),
        '$title $body',
      ),
      isUnread: isUnread,
      attachmentLabel: json['attachmentLabel'] == null
          ? null
          : JsonParse.asString(json['attachmentLabel']),
      url: rawUrl.isNotEmpty ? rawUrl : null,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'title': title,
        'summary': summary,
        'body': body,
        'publishedAtLabel': publishedAtLabel,
        'publishedAt': publishedAt?.toUtc().toIso8601String(),
        'category': category.name,
        'isUnread': isUnread,
        'attachmentLabel': attachmentLabel,
        'url': url,
      };

  static String encodeList(List<NoticeItem> items) =>
      jsonEncode(items.map((e) => e.toJson()).toList(growable: false));

  static List<NoticeItem> decodeList(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const <NoticeItem>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const <NoticeItem>[];
      final out = <NoticeItem>[];
      for (final item in decoded) {
        if (item is Map) {
          out.add(NoticeItem.fromJson(Map<String, dynamic>.from(item)));
        }
      }
      return out;
    } catch (_) {
      return const <NoticeItem>[];
    }
  }
}
