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
    this.isUnread = false,
    this.attachmentLabel,
    this.url,
  });

  final String id;
  final String title;
  final String summary;
  final String body;
  final String publishedAtLabel;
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
}
