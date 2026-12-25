import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/tokens/app_tokens.dart';

/// Public club metadata stored at `clubs/{clubId}`.
@immutable
class ClubInfo {
  const ClubInfo({
    required this.id,
    required this.name,
    required this.fullName,
    required this.colorHex,
    required this.iconName,
    this.active = true,
  });

  final String id;
  final String name;
  final String fullName;
  final String colorHex;
  final String iconName;
  final bool active;

  Color get brandColor {
    final hex = colorHex.trim().replaceFirst('#', '');
    if (hex.length == 6) {
      final parsed = int.tryParse('FF$hex', radix: 16);
      if (parsed != null) return Color(parsed);
    } else if (hex.length == 8) {
      final parsed = int.tryParse(hex, radix: 16);
      if (parsed != null) return Color(parsed);
    }
    return switch (id.toLowerCase()) {
      'austpic' => AmraustPalette.austpic,
      'austidc' => AmraustPalette.austidc,
      'austrc' => AmraustPalette.austrc,
      _ => AmraustPalette.fillLight,
    };
  }

  static const List<ClubInfo> defaults = <ClubInfo>[
    ClubInfo(
      id: 'austpic',
      name: 'AUSTPIC',
      fullName: 'AUST Programming and Informatics Club',
      colorHex: '#2456E6',
      iconName: 'austpic-code',
      active: true,
    ),
    ClubInfo(
      id: 'austidc',
      name: 'AUSTIDC',
      fullName: 'AUST Innovation and Design Club',
      colorHex: '#6B2149',
      iconName: 'austidc-bulb',
      active: true,
    ),
    ClubInfo(
      id: 'austrc',
      name: 'AUSTRC',
      fullName: 'AUST Robotics Club',
      colorHex: '#0B6B74',
      iconName: 'austrc-robot',
      active: true,
    ),
  ];

  static ClubInfo fallbackForId(String clubId) {
    final clean = clubId.trim().toLowerCase();
    for (final c in defaults) {
      if (c.id == clean) return c;
    }
    return ClubInfo(
      id: clean,
      name: clean.isEmpty ? 'Club' : clean.toUpperCase(),
      fullName: clean.isEmpty ? 'AUST Club' : clean.toUpperCase(),
      colorHex: '#0F7039',
      iconName: 'flag',
      active: true,
    );
  }

  factory ClubInfo.fromMap(String id, Map<String, dynamic> data) {
    final cleanId = id.trim().toLowerCase();
    final fallback = fallbackForId(cleanId);
    return ClubInfo(
      id: cleanId,
      name: (data['name'] ?? '').toString().trim().isNotEmpty
          ? (data['name'] as Object).toString().trim()
          : fallback.name,
      fullName: (data['fullName'] ?? '').toString().trim().isNotEmpty
          ? (data['fullName'] as Object).toString().trim()
          : fallback.fullName,
      colorHex: (data['color'] ?? '').toString().trim().isNotEmpty
          ? (data['color'] as Object).toString().trim()
          : fallback.colorHex,
      iconName: (data['icon'] ?? '').toString().trim().isNotEmpty
          ? (data['icon'] as Object).toString().trim()
          : fallback.iconName,
      active: data['active'] != false,
    );
  }

  factory ClubInfo.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    return ClubInfo.fromMap(doc.id, doc.data() ?? const <String, dynamic>{});
  }
}

enum ClubPostKind { poster, announcement }

enum ClubPostStatus { active, removed }

/// Public club post stored at `clubs/{clubId}/posts/{postId}`.
/// Never contains the author's UID.
@immutable
class ClubPost {
  const ClubPost({
    required this.id,
    required this.clubId,
    required this.kind,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    this.details = '',
    this.eventAt,
    this.hasTime = false,
    this.place = '',
    this.posterUrl,
    this.status = ClubPostStatus.active,
  });

  final String id;
  final String clubId;
  final ClubPostKind kind;
  final String title;
  final String details;
  final DateTime? eventAt;
  final bool hasTime;
  final String place;
  final String? posterUrl;
  final DateTime createdAt;
  final DateTime updatedAt;
  final ClubPostStatus status;

  bool get isRemoved => status == ClubPostStatus.removed;

  bool get hasPosterImage =>
      kind == ClubPostKind.poster &&
      posterUrl != null &&
      posterUrl!.trim().isNotEmpty;

  bool canRemindAt(DateTime now) {
    if (isRemoved || !hasTime || eventAt == null) return false;
    return eventAt!.subtract(const Duration(hours: 1)).isAfter(now);
  }

  static DateTime? _parseDate(Object? value) {
    if (value == null) return null;
    if (value is Timestamp) return value.toDate().toLocal();
    if (value is DateTime) return value.toLocal();
    if (value is String) {
      final parsed = DateTime.tryParse(value.trim());
      return parsed?.toLocal();
    }
    return null;
  }

  factory ClubPost.fromMap(
    String id,
    String fallbackClubId,
    Map<String, dynamic> data,
  ) {
    final rawKind = (data['kind'] ?? '').toString().trim().toLowerCase();
    final rawStatus = (data['status'] ?? '').toString().trim().toLowerCase();
    final rawClubId = (data['clubId'] ?? '').toString().trim().toLowerCase();
    final rawPoster = (data['posterUrl'] ?? '').toString().trim();
    final parsedEvent = _parseDate(data['eventAt']);
    final created = _parseDate(data['createdAt']) ?? DateTime.now();
    final updated = _parseDate(data['updatedAt']) ?? created;

    return ClubPost(
      id: id.trim(),
      clubId: rawClubId.isNotEmpty
          ? rawClubId
          : fallbackClubId.trim().toLowerCase(),
      kind: rawKind == 'poster'
          ? ClubPostKind.poster
          : ClubPostKind.announcement,
      title: (data['title'] ?? '').toString().trim(),
      details: (data['details'] ?? '').toString().trim(),
      eventAt: parsedEvent,
      hasTime: parsedEvent != null && data['hasTime'] == true,
      place: (data['place'] ?? '').toString().trim(),
      posterUrl: rawPoster.isNotEmpty ? rawPoster : null,
      createdAt: created,
      updatedAt: updated,
      status: rawStatus == 'removed'
          ? ClubPostStatus.removed
          : ClubPostStatus.active,
    );
  }

  factory ClubPost.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final parentClub = doc.reference.parent.parent?.id ?? '';
    return ClubPost.fromMap(
      doc.id,
      parentClub,
      doc.data() ?? const <String, dynamic>{},
    );
  }
}

@immutable
class ClubPostFetchResult {
  const ClubPostFetchResult({
    this.post,
    this.wasRemoved = false,
  });

  final ClubPost? post;
  final bool wasRemoved;
}

/// Persisted record of a local 1-hour-before reminder for a club event post so
/// Amraust can cancel it when the post is removed or its start time changes.
@immutable
class ClubReminderRecord {
  const ClubReminderRecord({
    required this.clubId,
    required this.postId,
    required this.title,
    required this.eventAt,
  });

  final String clubId;
  final String postId;
  final String title;
  final DateTime eventAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'clubId': clubId,
        'postId': postId,
        'title': title,
        'eventAt': eventAt.toUtc().toIso8601String(),
      };

  static ClubReminderRecord? fromJson(Map<String, dynamic> json) {
    final clubId = (json['clubId'] ?? '').toString().trim().toLowerCase();
    final postId = (json['postId'] ?? '').toString().trim();
    final title = (json['title'] ?? '').toString().trim();
    final eventAt = DateTime.tryParse((json['eventAt'] ?? '').toString().trim());
    if (clubId.isEmpty || postId.isEmpty || eventAt == null) return null;
    return ClubReminderRecord(
      clubId: clubId,
      postId: postId,
      title: title,
      eventAt: eventAt.toLocal(),
    );
  }

  static String encodeMap(Map<String, ClubReminderRecord> items) {
    final map = <String, dynamic>{
      for (final entry in items.entries) entry.key: entry.value.toJson(),
    };
    return jsonEncode(map);
  }

  static Map<String, ClubReminderRecord> decodeMap(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return <String, ClubReminderRecord>{};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return <String, ClubReminderRecord>{};
      }
      final result = <String, ClubReminderRecord>{};
      for (final entry in decoded.entries) {
        if (entry.value is Map<String, dynamic>) {
          final parsed =
              ClubReminderRecord.fromJson(entry.value as Map<String, dynamic>);
          if (parsed != null) {
            result[entry.key] = parsed;
          }
        }
      }
      return result;
    } catch (_) {
      return <String, ClubReminderRecord>{};
    }
  }
}
