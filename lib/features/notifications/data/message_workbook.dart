import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:xml/xml.dart';

import '../domain/student_messages.dart';

const messageAsset = 'assets/data/student_messages.xlsx';

Future<StudentMessages> loadStudentMessages() async {
  final data = await rootBundle.load(messageAsset);
  return compute(readMessageWorkbook, Uint8List.sublistView(data));
}

/// The single-sheet catalog uses plain text in columns A, B and C. Excel
/// usually moves strings into sharedStrings.xml when the file is edited.
StudentMessages readMessageWorkbook(Uint8List bytes) {
  final zip = ZipDecoder().decodeBytes(bytes);
  XmlDocument read(ArchiveFile file) =>
      XmlDocument.parse(utf8.decode(file.content));
  final strings = zip.findFile('xl/sharedStrings.xml');
  final shared = strings == null
      ? const <String>[]
      : read(strings)
            .findAllElements('si', namespaceUri: '*')
            .map((item) => item.innerText)
            .toList();
  final sheet = read(zip.findFile('xl/worksheets/sheet1.xml')!);
  final groups = <String, List<StudentMessage>>{};
  final columnPattern = RegExp(r'^([ABC])\d+$');
  for (final row in sheet.findAllElements('row', namespaceUri: '*').skip(1)) {
    final cells = <String, String>{};
    for (final cell in row.childElements) {
      final column = columnPattern.firstMatch(cell.getAttribute('r') ?? '')?[1];
      if (column == null) continue;
      final text = cell.innerText.trim();
      if (cell.getAttribute('t') == 's') {
        final index = int.tryParse(text);
        if (index == null || index < 0 || index >= shared.length) continue;
        cells[column] = shared[index].trim();
      } else {
        cells[column] = text;
      }
    }
    final occasion = cells['A'] ?? '';
    final title = cells['B'] ?? '';
    final body = cells['C'] ?? '';
    if (occasion.isEmpty || title.isEmpty || body.isEmpty) continue;
    (groups[occasion] ??= []).add((title: title, body: body));
  }
  return StudentMessages(groups);
}
