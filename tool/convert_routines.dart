// ignore_for_file: avoid_print

// Converts `AUST_All_Routines.md` into the compact structured JSON database
// bundled at `assets/data/aust_routines.json`.
//
// Next semester usage:
//   dart run tool/convert_routines.dart path/to/AUST_All_Routines.md
import 'dart:convert';
import 'dart:io';

const Map<String, int> _dayMap = <String, int>{
  'SAT': 0,
  'SUN': 1,
  'MON': 2,
  'TUE': 3,
  'WED': 4,
  'THU': 5,
  'FRI': 6,
};

int _toMinutes(String hhmm) {
  final parts = hhmm.split(':');
  return int.parse(parts[0]) * 60 + int.parse(parts[1]);
}

void main(List<String> args) {
  final srcPath = args.isNotEmpty
      ? args[0]
      : r'C:\Users\user\Desktop\Routine\AUST_All_Routines.md';
  final outPath = args.length > 1
      ? args[1]
      : r'D:\AndroidProjects\Test\assets\data\aust_routines.json';

  final mdText = File(srcPath).readAsStringSync();

  final deptRe = RegExp(r'^#\s+([A-Z]+)\s+[—-]\s+(.+?)\s*\(([^)]+)\)\s*$');
  final semRe = RegExp(r'^##\s+Y(\d+)S(\d+)\s*$');
  final secRe = RegExp(r'^###\s+Sec\s+(.+?)\s*$');
  final courseRe =
      RegExp(r'^-\s+([^|]+?)\s*\|\s*(.+?)\s*\(([\d.]+)\)\s*(?:\|\s*(.*))?$');
  final dayRe = RegExp(r'^-\s+(SAT|SUN|MON|TUE|WED|THU|FRI):\s*(.+)$');
  final slotRe = RegExp(
    r'^(\d{2}:\d{2})-(\d{2}:\d{2})\s+(.+?)\s+@(.+?)\s*\(([^()]*)\)\s*$',
  );
  final groupRe = RegExp(r'^(.+?)\(([^()]+)\)$');

  final departments = <Map<String, dynamic>>[];
  Map<String, dynamic>? curDept;
  Map<String, dynamic>? curSem;
  String? curSection;
  String? mode;

  final unparsed = <String>[];

  for (final rawLine in const LineSplitter().convert(mdText)) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;

    final dm = deptRe.firstMatch(line);
    if (dm != null) {
      curDept = <String, dynamic>{
        'code': dm.group(1)!.trim(),
        'program': dm.group(2)!.trim(),
        'term': dm.group(3)!.trim(),
        'semesters': <Map<String, dynamic>>[],
      };
      departments.add(curDept);
      curSem = null;
      curSection = null;
      mode = null;
      continue;
    }

    final sm = semRe.firstMatch(line);
    if (sm != null && curDept != null) {
      final year = int.parse(sm.group(1)!);
      final semester = int.parse(sm.group(2)!);
      curSem = <String, dynamic>{
        'id': 'Y${year}S$semester',
        'year': year,
        'semester': semester,
        '_courses': <String, Map<String, dynamic>>{},
        'sections': <String, List<Map<String, dynamic>>>{},
      };
      (curDept['semesters'] as List<Map<String, dynamic>>).add(curSem);
      curSection = null;
      mode = null;
      continue;
    }

    if (line == '### Courses' && curSem != null) {
      mode = 'courses';
      curSection = null;
      continue;
    }

    final scm = secRe.firstMatch(line);
    if (scm != null && curSem != null) {
      curSection = scm.group(1)!.trim();
      (curSem['sections'] as Map<String, List<Map<String, dynamic>>>)[curSection] =
          <Map<String, dynamic>>[];
      mode = 'section';
      continue;
    }

    if (mode == 'courses' && curSem != null && line.startsWith('- ')) {
      final cm = courseRe.firstMatch(line);
      if (cm != null) {
        final code = cm.group(1)!.trim();
        final title = cm.group(2)!.trim();
        final credits = double.tryParse(cm.group(3)!.trim()) ?? 3.0;
        final teachersRaw = (cm.group(4) ?? '').trim();
        final teacherMap = <String, String>{};
        if (teachersRaw.isNotEmpty) {
          for (final part in teachersRaw.split(';')) {
            final idx = part.indexOf(':');
            if (idx > 0) {
              final secsPart = part.substring(0, idx);
              final teacherName = part.substring(idx + 1).trim();
              for (final sec in secsPart.split(',')) {
                final key = sec.trim().toUpperCase();
                if (key.isNotEmpty) teacherMap[key] = teacherName;
              }
            }
          }
        }
        (curSem['_courses'] as Map<String, Map<String, dynamic>>)[code] =
            <String, dynamic>{
          'title': title,
          'credits': credits,
          'teachers': teacherMap,
        };
      }
      continue;
    }

    if (mode == 'section' && curSem != null && curSection != null) {
      final dayMatch = dayRe.firstMatch(line);
      if (dayMatch == null) continue;
      final dayIdx = _dayMap[dayMatch.group(1)!]!;
      final entries = dayMatch
          .group(2)!
          .split('|')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty);

      final coursesMap =
          curSem['_courses'] as Map<String, Map<String, dynamic>>;
      final sectionSlots =
          (curSem['sections'] as Map<String, List<Map<String, dynamic>>>)[curSection]!;

      for (final entry in entries) {
        final em = slotRe.firstMatch(entry);
        if (em == null) {
          unparsed.add(entry);
          continue;
        }
        final startMin = _toMinutes(em.group(1)!);
        final endMin = _toMinutes(em.group(2)!);
        final rawCourse = em.group(3)!.trim();
        final room = em.group(4)!.trim();
        final shortTeacher = em.group(5)!.trim();

        final gm = groupRe.firstMatch(rawCourse);
        final baseCode = gm != null ? gm.group(1)!.trim() : rawCourse;
        final groupTag = gm != null ? gm.group(2)!.trim() : '';

        final courseMeta = coursesMap[baseCode];
        final title = (courseMeta?['title'] as String?) ?? baseCode;
        final credits = courseMeta?['credits'] as double?;
        final teacherMap =
            (courseMeta?['teachers'] as Map<String, String>?) ??
                const <String, String>{};

        var fullTeacher = shortTeacher.isEmpty ? 'TBA' : shortTeacher;
        if (groupTag.isNotEmpty) {
          final primaryGroup = groupTag.split('/').first.trim().toUpperCase();
          final cand =
              teacherMap[groupTag.toUpperCase()] ?? teacherMap[primaryGroup];
          if (cand != null && cand.isNotEmpty && cand.toUpperCase() != 'TBA') {
            fullTeacher = cand;
          }
        } else {
          final cand = teacherMap[curSection.toUpperCase()];
          if (cand != null && cand.isNotEmpty && cand.toUpperCase() != 'TBA') {
            fullTeacher = cand;
          }
        }

        final titleLower = title.toLowerCase();
        final duration = endMin - startMin;
        final isLab = titleLower.contains('lab') ||
            titleLower.contains('sessional') ||
            titleLower.contains('drawing') ||
            titleLower.contains('workshop') ||
            titleLower.contains('software development') ||
            (duration >= 140 && groupTag.isNotEmpty) ||
            (credits != null && (credits == 0.75 || credits == 1.5));

        final displayCode =
            groupTag.isNotEmpty ? '$baseCode ($groupTag)' : baseCode;

        sectionSlots.add(<String, dynamic>{
          'd': dayIdx,
          's': startMin,
          'e': endMin,
          'c': displayCode,
          'b': baseCode,
          'g': groupTag,
          't': title,
          'r': room,
          'i': fullTeacher,
          'l': isLab,
        });
      }
    }
  }

  var totalSections = 0;
  var totalSlots = 0;
  for (final dept in departments) {
    final sems = dept['semesters'] as List<Map<String, dynamic>>;
    for (final sem in sems) {
      sem.remove('_courses');
      final secs = sem['sections'] as Map<String, List<Map<String, dynamic>>>;
      totalSections += secs.length;
      for (final slots in secs.values) {
        totalSlots += slots.length;
      }
    }
  }

  final payload = <String, dynamic>{
    'schemaVersion': 1,
    'updatedAt': 'Spring 2026',
    'departments': departments,
  };

  final outFile = File(outPath);
  outFile.parent.createSync(recursive: true);
  outFile.writeAsStringSync(jsonEncode(payload));

  print(
    'Wrote $outPath (${outFile.lengthSync()} bytes): '
    '${departments.length} departments, '
    '$totalSections sections, $totalSlots slots, unparsed=${unparsed.length}',
  );
  if (unparsed.isNotEmpty) {
    print('Unparsed samples (${unparsed.length}): ${unparsed.take(10).toList()}');
  }
}
