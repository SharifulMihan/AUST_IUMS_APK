import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';

import '../../../core/storage/app_preferences.dart';
import '../domain/student_messages.dart';

const String messageFallbackAsset = 'assets/data/student_messages_fallback.json';

/// Loads the bundled JSON fallback catalog (zero Excel/XML dependencies).
Future<StudentMessages> loadBundledStudentMessages([AssetBundle? bundle]) async {
  final raw = await (bundle ?? rootBundle).loadString(messageFallbackAsset);
  final parsed = MessageFeed.parse(raw);
  if (parsed == null) {
    throw const FormatException('Invalid bundled student messages fallback.');
  }
  return parsed;
}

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
      'https://amraust-schedule-sync.mihanshariful.workers.dev/messages-v2.json';

  static const Set<String> mandatoryGroups = <String>{
    'After class',
    'Thursday',
    'Friday',
    'Saturday',
    'Other holiday',
  };

  static const Set<String> allowedActions = <String>{
    '/home',
    '/routine',
    '/all-routines',
    '/exams',
    '/quizzes',
    '/results',
    '/payments',
    '/notices',
    '/clubs',
    '/bus',
    '/holidays',
    '/notifications',
    '/settings',
    '/more',
  };

  static final RegExp _idRe = RegExp(r'^[a-z0-9_-]{2,64}$');
  static final RegExp _deptRe = RegExp(r'^[a-z0-9]{2,12}$');
  static final RegExp _isoDateRe = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
  static final RegExp _timeRe = RegExp(r'^(\d{2}):(\d{2})$');

  final AppPreferences prefs;
  final Dio _client;
  Future<bool>? _flight;
  DateTime? _lastCheck;

  static bool _isValidIsoDate(String value) {
    final match = _isoDateRe.firstMatch(value);
    if (match == null) return false;
    final y = int.parse(match.group(1)!);
    final m = int.parse(match.group(2)!);
    final d = int.parse(match.group(3)!);
    final dt = DateTime.utc(y, m, d);
    return dt.year == y && dt.month == m && dt.day == d;
  }

  static int? _parseTimeMinutes(Object? raw) {
    if (raw == null) return null;
    if (raw is! String) return -1;
    final match = _timeRe.firstMatch(raw.trim());
    if (match == null) return -1;
    final h = int.parse(match.group(1)!);
    final m = int.parse(match.group(2)!);
    if (h < 0 || h > 23 || m < 0 || m > 59) return -1;
    return h * 60 + m;
  }

  static ({
    Map<String, List<StudentMessage>> groups,
    List<({String group, int slot})> rowMap,
  })? _parseEvergreenRowsWithSlots(Object? rawRows) {
    if (rawRows is! List) return null;
    final groups = <String, List<StudentMessage>>{};
    final rowMap = <({String group, int slot})>[];
    for (final row in rawRows) {
      if (row is! List ||
          row.length != 3 ||
          row.any((v) => v is! String || v.trim().isEmpty)) {
        return null;
      }
      final key = (row[0] as String).trim();
      final title = (row[1] as String).trim();
      final body = (row[2] as String).trim();
      if (key.isEmpty ||
          title.isEmpty ||
          body.isEmpty ||
          key.length > 160 ||
          title.length > 100 ||
          body.length > 300) {
        return null;
      }
      final list = groups[key] ??= <StudentMessage>[];
      rowMap.add((group: key, slot: list.length));
      list.add((title: title, body: body));
    }
    if (!groups.keys.toSet().containsAll(mandatoryGroups)) {
      return null;
    }
    return (groups: groups, rowMap: rowMap);
  }

  static StudentMessageDelivery? _parseDelivery(Object? raw) => switch (raw) {
        'notification' => StudentMessageDelivery.notificationOnly,
        'home_card' => StudentMessageDelivery.homeCardOnly,
        'both' => StudentMessageDelivery.both,
        _ => null,
      };

  static StudentMessageStyle? _parseStyle(Object? raw) => switch (raw) {
        'normal' => StudentMessageStyle.normal,
        'important' => StudentMessageStyle.important,
        'celebration' => StudentMessageStyle.celebration,
        _ => null,
      };

  static Map<String, EvergreenCategoryRule>? _parseEvergreenRules(Object? raw) {
    if (raw == null) return const <String, EvergreenCategoryRule>{};
    if (raw is! Map) return null;
    final parsed = <String, EvergreenCategoryRule>{};
    for (final entry in raw.entries) {
      final key = entry.key;
      final value = entry.value;
      if (key is! String || value is! Map) return null;
      final active = value['active'];
      if (active is! bool) return null;
      final trigger = switch (value['trigger']) {
        'after_class' => EvergreenTrigger.afterClass,
        'weekly' => EvergreenTrigger.weekly,
        'exam_weekly' => EvergreenTrigger.examWeekly,
        'holiday' => EvergreenTrigger.holiday,
        _ => null,
      };
      if (trigger == null) return null;
      final delivery = _parseDelivery(value['delivery']);
      final style = _parseStyle(value['style'] ?? 'normal');
      if (delivery == null || style == null) return null;
      final timeMinutes = _parseTimeMinutes(value['time']);
      if (timeMinutes == -1) return null;

      String? action;
      final rawAction = value['action'];
      if (rawAction != null) {
        if (rawAction is! String) return null;
        final clean = rawAction.trim().toLowerCase();
        if (clean.isNotEmpty) {
          if (!allowedActions.contains(clean)) return null;
          action = clean;
        }
      }

      final days = <int>{};
      final rawDays = value['days'] ?? const <Object?>[];
      if (rawDays is! List) return null;
      for (final d in rawDays) {
        if (d is! int || d < 1 || d > 7) return null;
        days.add(d);
      }

      HolidayTriggerMode? holidayMode;
      final rawMode = value['holidayMode'];
      if (rawMode != null) {
        holidayMode = switch (rawMode) {
          'first_day' => HolidayTriggerMode.firstDay,
          'all_days' => HolidayTriggerMode.allDays,
          _ => null,
        };
        if (holidayMode == null) return null;
      }

      parsed[key] = EvergreenCategoryRule(
        active: active,
        trigger: trigger,
        days: days,
        timeMinutes: timeMinutes,
        delivery: delivery,
        style: style,
        action: action,
        holidayMode: holidayMode,
      );
    }
    return parsed;
  }

  static Map<String, Map<int, EvergreenMessageOverride>>?
  _parseEvergreenOverrides(
    Object? raw,
    List<({String group, int slot})> rowMap,
  ) {
    if (raw == null) return const <String, Map<int, EvergreenMessageOverride>>{};
    if (raw is! Map) return null;
    final parsed = <String, Map<int, EvergreenMessageOverride>>{};
    for (final entry in raw.entries) {
      final idxStr = entry.key;
      final value = entry.value;
      if (idxStr is! String || value is! Map) return null;
      final idx = int.tryParse(idxStr);
      if (idx == null || idx < 0 || idx >= rowMap.length) return null;

      final hasTime = value.containsKey('time');
      int? timeMinutes;
      if (hasTime) {
        timeMinutes = _parseTimeMinutes(value['time']);
        if (timeMinutes == -1) return null;
      }

      StudentMessageDelivery? delivery;
      if (value.containsKey('delivery')) {
        delivery = _parseDelivery(value['delivery']);
        if (delivery == null) return null;
      }

      StudentMessageStyle? style;
      if (value.containsKey('style')) {
        style = _parseStyle(value['style']);
        if (style == null) return null;
      }

      final hasAction = value.containsKey('action');
      String? action;
      if (hasAction) {
        final rawAction = value['action'];
        if (rawAction != null) {
          if (rawAction is! String) return null;
          final clean = rawAction.trim().toLowerCase();
          if (clean.isNotEmpty) {
            if (!allowedActions.contains(clean)) return null;
            action = clean;
          }
        }
      }

      final target = rowMap[idx];
      (parsed[target.group] ??= <int, EvergreenMessageOverride>{})[target.slot] =
          EvergreenMessageOverride(
        hasTime: hasTime,
        timeMinutes: timeMinutes,
        delivery: delivery,
        style: style,
        hasAction: hasAction,
        action: action,
      );
    }
    return parsed;
  }

  static ScheduledStudentMessage? _parseScheduledItem(
    Object? raw, {
    bool requireDepartments = false,
  }) {
    if (raw is! Map) return null;
    final id = raw['id'];
    if (id is! String || !_idRe.hasMatch(id.trim())) return null;

    final scheduleType = switch (raw['schedule']) {
      'date' => StudentScheduleType.date,
      'date_range' => StudentScheduleType.dateRange,
      'days' => StudentScheduleType.days,
      _ => null,
    };
    if (scheduleType == null) return null;

    final delivery = _parseDelivery(raw['delivery']);
    if (delivery == null) return null;

    final style = _parseStyle(raw['style'] ?? 'normal');
    if (style == null) return null;

    final rawTime = raw['time'];
    final timeMinutes = _parseTimeMinutes(rawTime);
    if (timeMinutes == -1) return null;

    final title = raw['title'];
    final message = raw['message'];
    if (title is! String ||
        message is! String ||
        title.trim().isEmpty ||
        message.trim().isEmpty ||
        title.trim().length > 100 ||
        message.trim().length > 300) {
      return null;
    }

    String? action;
    final rawAction = raw['action'];
    if (rawAction != null) {
      if (rawAction is! String) return null;
      final cleanAction = rawAction.trim().toLowerCase();
      if (cleanAction.isNotEmpty) {
        if (!allowedActions.contains(cleanAction)) return null;
        action = cleanAction;
      }
    }

    final dates = <String>{};
    String? startDate;
    String? endDate;
    final days = <int>{};

    switch (scheduleType) {
      case StudentScheduleType.date:
        final rawDates = raw['dates'];
        if (rawDates is! List || rawDates.isEmpty) return null;
        for (final entry in rawDates) {
          if (entry is! String || !_isValidIsoDate(entry)) return null;
          dates.add(entry);
        }
      case StudentScheduleType.dateRange:
        final s = raw['startDate'];
        final e = raw['endDate'];
        if (s is! String ||
            e is! String ||
            !_isValidIsoDate(s) ||
            !_isValidIsoDate(e) ||
            e.compareTo(s) < 0) {
          return null;
        }
        startDate = s;
        endDate = e;
      case StudentScheduleType.days:
        final rawDays = raw['days'];
        if (rawDays is! List || rawDays.isEmpty) return null;
        for (final entry in rawDays) {
          if (entry is! int || entry < 1 || entry > 7) return null;
          days.add(entry);
        }
    }

    final departments = <String>{};
    final rawDepartments = raw['departments'];
    if (rawDepartments == null) {
      if (requireDepartments) return null;
    } else {
      if (rawDepartments is! List) return null;
      for (final entry in rawDepartments) {
        if (entry is! String) return null;
        final code = entry.trim().toLowerCase();
        if (!_deptRe.hasMatch(code)) return null;
        departments.add(code);
      }
      if (requireDepartments && departments.isEmpty) return null;
    }

    return ScheduledStudentMessage(
      id: id.trim(),
      scheduleType: scheduleType,
      dates: dates,
      startDate: startDate,
      endDate: endDate,
      days: days,
      departments: departments,
      timeMinutes: timeMinutes,
      delivery: delivery,
      title: title.trim(),
      body: message.trim(),
      style: style,
      action: action,
    );
  }

  /// Parses either `schema: 2` (`evergreen` + `scheduled`) or legacy
  /// `schema: 1` (`rows` only) for seamless upgrades.
  static StudentMessages? parse(String? source) {
    if (source == null || source.length > 256000) return null;
    try {
      final data = jsonDecode(source);
      if (data is! Map) return null;
      final schema = data['schema'];
      if (schema == 1) {
        final parsedRows = _parseEvergreenRowsWithSlots(data['rows']);
        return parsedRows == null ? null : StudentMessages(parsedRows.groups);
      }
      if (schema == 2) {
        final evergreen = data['evergreen'];
        if (evergreen is! Map) return null;
        final parsedRows = _parseEvergreenRowsWithSlots(evergreen['rows']);
        if (parsedRows == null) return null;
        final rules = _parseEvergreenRules(evergreen['rules']);
        if (rules == null) return null;
        final overrides =
            _parseEvergreenOverrides(evergreen['overrides'], parsedRows.rowMap);
        if (overrides == null) return null;
        final rawScheduled = data['scheduled'] ?? const <Object?>[];
        if (rawScheduled is! List) return null;
        final rawTargeted = data['targetedScheduled'] ?? const <Object?>[];
        if (rawTargeted is! List) return null;
        final scheduled = <ScheduledStudentMessage>[];
        final seenIds = <String>{};
        for (final item in rawScheduled) {
          final parsed = _parseScheduledItem(item);
          if (parsed == null || !seenIds.add(parsed.id)) return null;
          scheduled.add(parsed);
        }
        for (final item in rawTargeted) {
          final parsed = _parseScheduledItem(item, requireDepartments: true);
          if (parsed == null || !seenIds.add(parsed.id)) return null;
          scheduled.add(parsed);
        }
        return StudentMessages(
          parsedRows.groups,
          scheduled: scheduled,
          rules: rules,
          overrides: overrides,
        );
      }
      return null;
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
      final cached = prefs.cachedMessageFeed;
      final cachedEtag = prefs.cachedMessageFeedEtag;
      final headers = <String, Object>{
        if (cached != null &&
            cached.isNotEmpty &&
            cachedEtag != null &&
            cachedEtag.isNotEmpty)
          'If-None-Match': cachedEtag,
      };
      final response = await _client.get<String>(
        url,
        options: Options(
          responseType: ResponseType.plain,
          followRedirects: false,
          headers: headers.isEmpty ? null : headers,
          validateStatus: (status) => status == 200 || status == 304,
        ),
      );
      if (response.statusCode == 304) return false;
      final raw = response.data;
      if (response.statusCode != 200 || raw == null || parse(raw) == null) {
        return false;
      }
      final etag = response.headers.value('etag')?.trim();
      if (raw == cached) {
        if (etag != null && etag.isNotEmpty && etag != cachedEtag) {
          await prefs.saveMessageFeed(raw, etag: etag);
        }
        return false;
      }
      return await prefs.saveMessageFeed(raw, etag: etag);
    } catch (_) {
      // Offline, unavailable or invalid feed. Keep the last known good copy.
      return false;
    }
  }
}
