// ignore_for_file: avoid_print

// Parses `ME_Spring_2026_Routine.md` and merges/updates the `ME` department
// inside `assets/data/aust_routines.json` without modifying other departments.
//
// Usage:
//   dart run tool/update_me_routine.dart [path/to/ME_Spring_2026_Routine.md] [path/to/aust_routines.json]
import 'dart:convert';
import 'dart:io';

const Map<String, int> _dayMap = <String, int>{
  'SAT': 0,
  'SUN': 1,
  'MON': 2,
  'TUE': 3,
  'WED': 4,
  'THUR': 5,
  'THU': 5,
  'FRI': 6,
};

int _toAustMinutes(String hhmm) {
  final parts = hhmm.split(':');
  if (parts.length != 2) {
    throw FormatException('Invalid time token: "$hhmm"');
  }
  var hour = int.parse(parts[0]);
  final minute = int.parse(parts[1]);
  if (hour >= 1 && hour <= 6) {
    hour += 12;
  }
  return hour * 60 + minute;
}

String _mapNote(String? rawNote) {
  final note = (rawNote ?? '').trim();
  if (note.isEmpty) return 'TBA';
  if (note.toUpperCase() == 'BM') return 'Before Mid (BM)';
  if (note.toUpperCase() == 'AM') return 'After Mid (AM)';
  return note;
}

bool _isLabCourse(String baseCode, int durationMinutes) {
  final digitsMatch = RegExp(r'(\d+)$').firstMatch(baseCode.trim());
  final numVal = digitsMatch != null ? int.tryParse(digitsMatch.group(1)!) : null;
  final isEvenCode = numVal != null && numVal.isEven;
  return isEvenCode || durationMinutes >= 140;
}

Map<String, dynamic> _buildSlot({
  required int dayIndex,
  required int startMin,
  required int endMin,
  required String baseCode,
  required String groupTag,
  required String room,
  required String instructor,
}) {
  final cleanBase = baseCode.trim().replaceAll(RegExp(r'\s+'), ' ');
  final cleanGroup = groupTag.trim();
  final cleanRoom = room.trim();
  final displayCode =
      cleanGroup.isNotEmpty ? '$cleanBase ($cleanGroup)' : cleanBase;

  return <String, dynamic>{
    'd': dayIndex,
    's': startMin,
    'e': endMin,
    'c': displayCode,
    'b': cleanBase,
    'g': cleanGroup,
    't': cleanBase,
    'r': cleanRoom,
    'i': instructor,
    'l': _isLabCourse(cleanBase, endMin - startMin),
  };
}

void main(List<String> args) {
  final mdPath = args.isNotEmpty
      ? args[0]
      : r'C:\Users\user\Desktop\ME_Spring_2026_Routine.md';
  final jsonPath = args.length > 1
      ? args[1]
      : r'D:\AndroidProjects\Test\assets\data\aust_routines.json';

  final mdFile = File(mdPath);
  if (!mdFile.existsSync()) {
    stderr.writeln('Error: Routine markdown file not found: $mdPath');
    exit(1);
  }
  final jsonFile = File(jsonPath);
  if (!jsonFile.existsSync()) {
    stderr.writeln('Error: Routine JSON catalog not found: $jsonPath');
    exit(1);
  }

  final sectionRe = RegExp(r'^##\s+ME\s+(\d+)/(\d+)\s+([A-Z]+)\s*$');
  final dayRe = RegExp(r'^-\s+(SAT|SUN|MON|TUE|WED|THUR|THU|FRI):\s*(.+)$');
  final rangeRe = RegExp(r'^(\d{1,2}:\d{2})-(\d{1,2}:\d{2})\s+(.+)$');
  final splitRoomRe = RegExp(
    r'^([A-Z]{2,5}\s+\d{4})\s+([A-Z]\d)\(([^()]+)\)/([A-Z]\d)\(([^()]+)\)$',
  );
  final altGroupParenRoomRe = RegExp(
    r'^([A-Z]{2,5}\s+\d{4})\s+([A-Z]\d/[A-Z]\d)\(([^()]+)\)$',
  );
  final standardRe = RegExp(
    r'^([A-Z]{2,5}\s+\d{4})(?:\s+([A-Z]\d(?:/[A-Z]\d)?))?\s+(\S+)(?:\s*\(([^()]+)\))?$',
  );

  final semById = <String, Map<String, dynamic>>{};
  Map<String, dynamic>? curSem;
  String? curSection;
  final unparsed = <String>[];

  for (final rawLine in const LineSplitter().convert(mdFile.readAsStringSync())) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;

    final sm = sectionRe.firstMatch(line);
    if (sm != null) {
      final year = int.parse(sm.group(1)!);
      final semester = int.parse(sm.group(2)!);
      final sec = sm.group(3)!.trim().toUpperCase();
      final id = 'Y${year}S$semester';
      curSem = semById.putIfAbsent(
        id,
        () => <String, dynamic>{
          'id': id,
          'year': year,
          'semester': semester,
          'sections': <String, List<Map<String, dynamic>>>{},
        },
      );
      final sections =
          curSem['sections'] as Map<String, List<Map<String, dynamic>>>;
      sections.putIfAbsent(sec, () => <Map<String, dynamic>>[]);
      curSection = sec;
      continue;
    }

    if (curSem == null || curSection == null) continue;
    final dm = dayRe.firstMatch(line);
    if (dm == null) {
      if (line.startsWith('- ')) {
        unparsed.add('DAY_LINE: $line');
      }
      continue;
    }

    final dayIndex = _dayMap[dm.group(1)!]!;
    final sectionSlots =
        (curSem['sections'] as Map<String, List<Map<String, dynamic>>>)[curSection]!;

    final segments = dm
        .group(2)!
        .split('|')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty);

    for (final segment in segments) {
      final rm = rangeRe.firstMatch(segment);
      if (rm == null) {
        unparsed.add('RANGE: $segment');
        continue;
      }

      final startMin = _toAustMinutes(rm.group(1)!);
      final endMin = _toAustMinutes(rm.group(2)!);
      final duration = endMin - startMin;
      if (duration <= 0 || duration % 50 != 0) {
        throw FormatException(
          'Invalid 50-min period range ($startMin-$endMin, dur=$duration) in: $segment',
        );
      }

      final body = rm.group(3)!.trim();
      final semiParts =
          body.split(';').map((e) => e.trim()).where((e) => e.isNotEmpty);

      for (final semiPart in semiParts) {
        final atoms = semiPart
            .split(' / ')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty);

        for (final atom in atoms) {
          final splitMatch = splitRoomRe.firstMatch(atom);
          if (splitMatch != null) {
            final baseCode = splitMatch.group(1)!;
            sectionSlots.add(
              _buildSlot(
                dayIndex: dayIndex,
                startMin: startMin,
                endMin: endMin,
                baseCode: baseCode,
                groupTag: splitMatch.group(2)!,
                room: splitMatch.group(3)!,
                instructor: 'TBA',
              ),
            );
            sectionSlots.add(
              _buildSlot(
                dayIndex: dayIndex,
                startMin: startMin,
                endMin: endMin,
                baseCode: baseCode,
                groupTag: splitMatch.group(4)!,
                room: splitMatch.group(5)!,
                instructor: 'TBA',
              ),
            );
            continue;
          }

          final altMatch = altGroupParenRoomRe.firstMatch(atom);
          if (altMatch != null) {
            sectionSlots.add(
              _buildSlot(
                dayIndex: dayIndex,
                startMin: startMin,
                endMin: endMin,
                baseCode: altMatch.group(1)!,
                groupTag: altMatch.group(2)!,
                room: altMatch.group(3)!,
                instructor: 'TBA',
              ),
            );
            continue;
          }

          final stdMatch = standardRe.firstMatch(atom);
          if (stdMatch != null) {
            sectionSlots.add(
              _buildSlot(
                dayIndex: dayIndex,
                startMin: startMin,
                endMin: endMin,
                baseCode: stdMatch.group(1)!,
                groupTag: stdMatch.group(2) ?? '',
                room: stdMatch.group(3)!,
                instructor: _mapNote(stdMatch.group(4)),
              ),
            );
            continue;
          }

          unparsed.add('ATOM: $atom (from "$segment")');
        }
      }
    }
  }

  if (unparsed.isNotEmpty) {
    stderr.writeln('Error: ${unparsed.length} unparsed entries found:');
    for (final item in unparsed) {
      stderr.writeln('  - $item');
    }
    exit(1);
  }

  final semesters = semById.values.toList()
    ..sort((a, b) {
      final y = (a['year'] as int).compareTo(b['year'] as int);
      return y != 0
          ? y
          : (a['semester'] as int).compareTo(b['semester'] as int);
    });

  if (semesters.length != 8) {
    stderr.writeln('Error: Expected 8 ME semesters, found ${semesters.length}');
    exit(1);
  }

  var meSectionCount = 0;
  var meSlotCount = 0;
  for (final sem in semesters) {
    final sections =
        sem['sections'] as Map<String, List<Map<String, dynamic>>>;
    final sortedSectionKeys = sections.keys.toList()..sort();
    final sortedSections = <String, List<Map<String, dynamic>>>{};
    for (final secKey in sortedSectionKeys) {
      final slots = sections[secKey]!
        ..sort((a, b) {
          final dCmp = (a['d'] as int).compareTo(b['d'] as int);
          if (dCmp != 0) return dCmp;
          final sCmp = (a['s'] as int).compareTo(b['s'] as int);
          if (sCmp != 0) return sCmp;
          return (a['c'] as String).compareTo(b['c'] as String);
        });
      sortedSections[secKey] = slots;
      meSectionCount++;
      meSlotCount += slots.length;
    }
    sem['sections'] = sortedSections;
  }

  final meDepartment = <String, dynamic>{
    'code': 'ME',
    'program': 'Bachelor of Science in Mechanical Engineering',
    'term': 'Spring 2026',
    'semesters': semesters,
  };

  final catalog = jsonDecode(jsonFile.readAsStringSync()) as Map<String, dynamic>;
  final departments = (catalog['departments'] as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .where((d) => (d['code'] as String).toUpperCase() != 'ME')
      .toList()
    ..add(meDepartment)
    ..sort(
      (a, b) => (a['code'] as String)
          .toUpperCase()
          .compareTo((b['code'] as String).toUpperCase()),
    );

  catalog['departments'] = departments;
  catalog['updatedAt'] = 'Spring 2026';

  jsonFile.writeAsStringSync(jsonEncode(catalog));

  final deptCodes = departments.map((d) => d['code']).join(', ');
  print(
    'Updated $jsonPath (${jsonFile.lengthSync()} bytes): '
    '${departments.length} departments [$deptCodes], '
    'ME semesters=${semesters.length}, ME sections=$meSectionCount, '
    'ME slots=$meSlotCount, unparsed=0',
  );
}
