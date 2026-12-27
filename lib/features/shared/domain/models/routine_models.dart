import '../../../../core/utils/json_parse.dart';

/// Represents a single scheduled class slot.
///
/// [dayIndex] maps academic days: 0 = Sat, 1 = Sun, 2 = Mon, 3 = Tue, 4 = Wed, 5 = Thu, 6 = Fri.
class RoutineClass {
  const RoutineClass({
    required this.dayIndex,
    required this.startMinutes,
    required this.endMinutes,
    required this.courseCode,
    required this.courseTitle,
    required this.room,
    required this.instructor,
    required this.classType,
    required this.colorIndex,
    this.groupTag = '',
  });

  final int dayIndex;
  final int startMinutes;
  final int endMinutes;
  final String courseCode;
  final String courseTitle;
  final String room;
  final String instructor;
  final String classType;
  final int colorIndex;
  final String groupTag;

  String get subgroup {
    final tag = groupTag.trim().toUpperCase();
    return RegExp(r'^[A-Z][12]$').hasMatch(tag) ? tag : '';
  }

  String get track {
    final tag = groupTag.trim();
    if (tag.isEmpty ||
        tag.contains('/') ||
        RegExp(r'^[A-Za-z][12]?$').hasMatch(tag)) {
      return '';
    }
    return tag
        .replaceFirst(RegExp(r'_?Gr-\d+$', caseSensitive: false), '')
        .replaceFirst(RegExp(r'^DWM [AB]$'), 'DWM');
  }

  String get startTimeLabel => _formatMinutes(startMinutes);
  String get endTimeLabel => _formatMinutes(endMinutes);

  String get compactRoom {
    final stripped = room
        .replaceFirst(RegExp(r'^room\s+', caseSensitive: false), '')
        .trim();
    if (stripped.length > 8) {
      final parenMatch =
          RegExp(r'\(([A-Za-z0-9-]+)\)').firstMatch(stripped);
      if (parenMatch != null) {
        return parenMatch.group(1)!;
      }
    }
    return stripped;
  }

  String get timeRangeLabel {
    final startHour24 = (startMinutes ~/ 60) % 24;
    final endHour24 = (endMinutes ~/ 60) % 24;
    final startSuffix = startHour24 >= 12 ? 'PM' : 'AM';
    final endSuffix = endHour24 >= 12 ? 'PM' : 'AM';
    if (startSuffix == endSuffix) {
      final startNoMeridiem = startTimeLabel.replaceFirst(
        RegExp(r'\s*(AM|PM)$'),
        '',
      );
      return '$startNoMeridiem to $endTimeLabel';
    }
    return '$startTimeLabel to $endTimeLabel';
  }

  String get compactTimeRange =>
      '${_formatMinutesShort(startMinutes)}–${_formatMinutesShort(endMinutes)}';

  bool get isLab {
    final lower = classType.toLowerCase();
    return lower.contains('lab') || lower.contains('sessional');
  }

  static String _formatMinutesShort(int totalMinutes) {
    final hour24 = (totalMinutes ~/ 60) % 24;
    final minute = totalMinutes % 60;
    final hour12 = hour24 == 0
        ? 12
        : hour24 > 12
            ? hour24 - 12
            : hour24;
    final minStr = minute.toString().padLeft(2, '0');
    return '$hour12:$minStr';
  }

  static String _formatMinutes(int totalMinutes) {
    final hour24 = (totalMinutes ~/ 60) % 24;
    final minute = totalMinutes % 60;
    final suffix = hour24 >= 12 ? 'PM' : 'AM';
    final hour12 = hour24 == 0
        ? 12
        : hour24 > 12
            ? hour24 - 12
            : hour24;
    final minStr = minute.toString().padLeft(2, '0');
    return '$hour12:$minStr $suffix';
  }

  /// Parses time strings like `"08:30 AM"`, `"02:00 PM"`, `"14:30"`, or `"08:00:00"`.
  static int parseTimeToMinutes(dynamic raw, {int fallback = 480}) {
    if (raw is int) return raw;
    final text = JsonParse.asString(raw).toUpperCase();
    if (text.isEmpty) return fallback;

    final match = RegExp(
      r'^(\d{1,2}):(\d{2})(?::\d{2})?\s*(AM|PM)?$',
    ).firstMatch(text);
    if (match == null) return fallback;

    var hour = int.tryParse(match.group(1) ?? '') ?? 8;
    final minute = int.tryParse(match.group(2) ?? '') ?? 0;
    final meridiem = match.group(3);

    if (meridiem == 'PM' && hour < 12) {
      hour += 12;
    } else if (meridiem == 'AM' && hour == 12) {
      hour = 0;
    }
    return hour * 60 + minute;
  }

  /// Parses AUST's 1-based `day` (1=Saturday..7=Friday) or day name string.
  static int parseAustDayIndex(dynamic rawDay, {int fallback = 0}) {
    if (rawDay == null) return fallback;
    if (rawDay is num) {
      final n = rawDay.toInt();
      if (n >= 1 && n <= 7) return n - 1;
      return n.clamp(0, 6);
    }
    final str = rawDay.toString().trim();
    final asInt = int.tryParse(str);
    if (asInt != null) {
      if (asInt >= 1 && asInt <= 7) return asInt - 1;
      return asInt.clamp(0, 6);
    }
    final lower = str.toLowerCase();
    if (lower.startsWith('sat')) return 0;
    if (lower.startsWith('sun')) return 1;
    if (lower.startsWith('mon')) return 2;
    if (lower.startsWith('tue')) return 3;
    if (lower.startsWith('wed')) return 4;
    if (lower.startsWith('thu')) return 5;
    if (lower.startsWith('fri')) return 6;
    return fallback;
  }

  /// Converts Dart [DateTime.weekday] (Mon=1..Sun=7) to AUST academic day index (Sat=0..Fri=6).
  static int dayIndexFromDateTime(DateTime dt) {
    return switch (dt.weekday) {
      DateTime.saturday => 0,
      DateTime.sunday => 1,
      DateTime.monday => 2,
      DateTime.tuesday => 3,
      DateTime.wednesday => 4,
      DateTime.thursday => 5,
      DateTime.friday => 6,
      _ => 0,
    };
  }

  static const List<String> dayShortNames = <String>[
    'Sat',
    'Sun',
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
  ];

  static const List<String> dayFullNames = <String>[
    'Saturday',
    'Sunday',
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
  ];

  factory RoutineClass.fromJson(Map<String, dynamic> json) {
    final courseMap = JsonParse.asMap(json['course']);
    final roomMap = JsonParse.asMap(json['room']);

    final courseCode = JsonParse.asString(
      courseMap['no'] ?? json['courseNo'] ?? json['courseCode'],
      fallback: 'COURSE',
    );
    final courseTitle = JsonParse.asString(
      courseMap['title'] ?? json['courseTitle'] ?? json['courseName'],
      fallback: courseCode,
    );

    final rawRoom = JsonParse.asString(
      roomMap['roomNo'] ?? json['roomNo'] ?? json['room'],
      fallback: 'TBA',
    );
    final roomLabel = rawRoom == 'TBA' || rawRoom.toLowerCase().contains('room') || rawRoom.toLowerCase().contains('lab')
        ? rawRoom
        : 'Room $rawRoom';

    final section = JsonParse.asString(json['section']);
    final instructor = JsonParse.asString(
      json['teacherName'] ?? json['instructor'],
      fallback: section.isNotEmpty ? 'Section $section' : '',
    );

    final rawType = JsonParse.asString(
      courseMap['courseTypeName'] ?? json['classType'] ?? courseMap['courseType'],
    );
    final classType = switch (rawType) {
      '2' || 'Sessional' || 'Lab' => 'Lab',
      '3' => 'Project',
      '4' => 'Viva',
      _ => rawType.isNotEmpty && rawType != '1' ? rawType : 'Theory',
    };

    final dayIndex = json.containsKey('dayIndex')
        ? JsonParse.asInt(json['dayIndex']).clamp(0, 6)
        : parseAustDayIndex(json['day']);

    final startMinutes = json.containsKey('startMinutes')
        ? JsonParse.asInt(json['startMinutes'], fallback: 480)
        : parseTimeToMinutes(json['startTime'], fallback: 480);

    final endMinutes = json.containsKey('endMinutes')
        ? JsonParse.asInt(json['endMinutes'], fallback: startMinutes + 50)
        : parseTimeToMinutes(json['endTime'], fallback: startMinutes + 50);

    return RoutineClass(
      dayIndex: dayIndex,
      startMinutes: startMinutes,
      endMinutes: endMinutes,
      courseCode: courseCode,
      groupTag: JsonParse.asString(
        json['groupTag'] ??
            json['labGroup'] ??
            json['subgroup'] ??
            json['major'] ??
            json['g'] ??
            (RegExp(r'^[A-Za-z][12]$').hasMatch(section.trim()) ? section : null),
      ),
      courseTitle: courseTitle,
      room: roomLabel,
      instructor: instructor,
      classType: classType,
      colorIndex: json.containsKey('colorIndex')
          ? JsonParse.asInt(json['colorIndex'])
          : courseCode.hashCode.abs() % 6,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'dayIndex': dayIndex,
    'startMinutes': startMinutes,
    'endMinutes': endMinutes,
    'courseCode': courseCode,
    'courseTitle': courseTitle,
    'room': room,
    'instructor': instructor,
    'classType': classType,
    'colorIndex': colorIndex,
    'groupTag': groupTag,
  };
}

/// Picks the active or next upcoming class for today's schedule.
RoutineClass? findHighlightClass(
  List<RoutineClass> todayClasses, {
  required int currentMinutes,
}) {
  if (todayClasses.isEmpty) return null;
  final sorted = List<RoutineClass>.from(todayClasses)
    ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));

  for (final slot in sorted) {
    if (currentMinutes >= slot.startMinutes && currentMinutes < slot.endMinutes) {
      return slot;
    }
    if (slot.startMinutes > currentMinutes) {
      return slot;
    }
  }
  return null;
}

class RoutineSelection {
  const RoutineSelection({this.lab, this.tracks = const {}});
  final String? lab; // null uses the profile, empty string includes all.
  final Set<String> tracks;

  List<RoutineClass> apply(List<RoutineClass> slots, {String? automaticLab}) {
    final group = lab ?? automaticLab;
    final filterLab =
        group != null &&
        group.isNotEmpty &&
        slots.any((s) => s.subgroup == group);
    final filterTracks =
        tracks.isNotEmpty && slots.any((s) => tracks.contains(s.track));
    final seen = <Object>{};
    return slots.where((s) {
      if (s.dayIndex < 0 ||
          s.dayIndex > 6 ||
          s.startMinutes < 0 ||
          s.endMinutes > 1440 ||
          s.startMinutes >= s.endMinutes) {
        return false;
      }
      if (filterLab && s.subgroup.isNotEmpty && s.subgroup != group) {
        return false;
      }
      if (filterTracks && s.track.isNotEmpty && !tracks.contains(s.track)) {
        return false;
      }
      return seen.add((
        s.dayIndex,
        s.startMinutes,
        s.endMinutes,
        s.courseCode,
        s.courseTitle,
        s.instructor,
        s.room,
        s.groupTag,
        s.classType,
      ));
    }).toList();
  }
}

/// Assign half-open intervals to reusable columns within each overlap cluster.
Map<Object, ({int column, int count})> splitRoutineOverlaps(
  List<({Object id, int start, int end})> input,
) {
  final items = input.where((v) => v.start >= 0 && v.end > v.start).toList()
    ..sort(
      (a, b) => a.start != b.start
          ? a.start.compareTo(b.start)
          : b.end.compareTo(a.end),
    );
  final result = <Object, ({int column, int count})>{};
  final cluster = <Object, int>{};
  final ends = <int>[];
  void flush() {
    for (final entry in cluster.entries) {
      result[entry.key] = (column: entry.value, count: ends.length);
    }
    cluster.clear();
    ends.clear();
  }

  for (final item in items) {
    if (ends.every((end) => end <= item.start)) flush();
    var column = ends.indexWhere((end) => end <= item.start);
    if (column == -1) {
      column = ends.length;
      ends.add(item.end);
    } else {
      ends[column] = item.end;
    }
    cluster[item.id] = column;
  }
  flush();
  return result;
}
