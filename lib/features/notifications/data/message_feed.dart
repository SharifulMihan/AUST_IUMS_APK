import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/storage/app_preferences.dart';
import '../domain/student_messages.dart';

/// Public text only. Never send IUMS credentials to the content host.
class MessageFeed {
  MessageFeed(this.prefs, {Dio? client})
    : _client =
          client ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 6),
              receiveTimeout: const Duration(seconds: 6),
            ),
          );

  static const url =
      'https://amraust-schedule-sync.mihanshariful.workers.dev/messages.json';
  final AppPreferences prefs;
  final Dio _client;
  Future<bool>? _flight;
  DateTime? _lastCheck;

  static StudentMessages? parse(String? source) {
    if (source == null || source.length > 256000) return null;
    try {
      final data = jsonDecode(source);
      if (data is! Map || data['schema'] != 1 || data['rows'] is! List) {
        return null;
      }
      final groups = <String, List<StudentMessage>>{};
      for (final row in data['rows'] as List) {
        if (row is! List ||
            row.length != 3 ||
            row.any((v) => v is! String || v.trim().isEmpty)) {
          return null;
        }
        final [String key, String title, String body] = row.cast<String>();
        if (key.length > 160 || title.length > 100 || body.length > 300) {
          return null;
        }
        (groups[key] ??= []).add((title: title, body: body));
      }
      if (!groups.keys.toSet().containsAll(const [
        'After class',
        'Thursday',
        'Friday',
        'Saturday',
        'Other holiday',
      ])) {
        return null;
      }
      return StudentMessages(groups);
    } on FormatException {
      return null;
    }
  }

  Future<bool> refresh({bool force = false}) {
    if (_flight != null) return _flight!;
    final now = DateTime.now();
    if (!force &&
        _lastCheck != null &&
        now.difference(_lastCheck!) < const Duration(minutes: 2)) {
      return Future.value(false);
    }
    _lastCheck = now;
    return _flight = _fetch().whenComplete(() => _flight = null);
  }

  Future<bool> _fetch() async {
    try {
      final response = await _client.get<String>(
        url,
        options: Options(
          responseType: ResponseType.plain,
          followRedirects: false,
        ),
      );
      final raw = response.data;
      if (response.statusCode != 200 ||
          raw == null ||
          raw == prefs.cachedMessageFeed ||
          parse(raw) == null) {
        return false;
      }
      return await prefs.saveMessageFeed(raw);
    } catch (_) {
      // Offline, unavailable or invalid feed. Keep the last known good copy.
      return false;
    }
  }
}
