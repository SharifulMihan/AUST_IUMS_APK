// ignore_for_file: avoid_print

// Generates `releases/latest.json` from `pubspec.yaml` and the 3 built split
// release APKs in `build/app/outputs/flutter-apk/` so the in-app updater can
// check for updates via GitHub's Fastly CDN with zero REST API rate limits.
//
// Usage:
//   dart run tool/generate_release_manifest.dart [--repo name] [--notes "text"] [--notes-file path]
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

const String _repoOwner = 'SharifulMihan';
// Keep default as the legacy repo name for the Option A bridge release.
// After renaming the GitHub repo to `amraust`, pass `--repo amraust` (or update this default).
const String _defaultRepoName = 'AUST_IUMS_APK';

const List<String> _apkFiles = <String>[
  'app-arm64-v8a-release.apk',
  'app-armeabi-v7a-release.apk',
  'app-x86_64-release.apk',
];

String _readPubspecSemver(File pubspecFile) {
  final content = pubspecFile.readAsStringSync();
  final match = RegExp(
    r'^version:\s*(\d+\.\d+\.\d+)(?:\+\d+)?\s*$',
    multiLine: true,
  ).firstMatch(content);
  if (match == null) {
    throw StateError('Could not parse semantic version from ${pubspecFile.path}');
  }
  return match.group(1)!;
}

String _resolveNotes(List<String> args, String tag) {
  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--notes-file' && i + 1 < args.length) {
      final notesFile = File(args[i + 1]);
      if (!notesFile.existsSync()) {
        stderr.writeln('Error: Notes file not found: ${notesFile.path}');
        exit(1);
      }
      return notesFile.readAsStringSync().trim();
    }
    if (args[i] == '--notes' && i + 1 < args.length) {
      return args[i + 1].trim();
    }
  }
  return 'Bug fixes and performance improvements in $tag.';
}

String _resolveRepoName(List<String> args) {
  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--repo' && i + 1 < args.length) {
      final candidate = args[i + 1].trim();
      if (candidate.isNotEmpty) return candidate;
    }
  }
  return _defaultRepoName;
}

Future<void> main(List<String> args) async {
  final pubspecFile = File('pubspec.yaml');
  if (!pubspecFile.existsSync()) {
    stderr.writeln('Error: pubspec.yaml not found. Run from project root.');
    exit(1);
  }

  final semver = _readPubspecSemver(pubspecFile);
  final tag = 'v$semver';
  final repoName = _resolveRepoName(args);
  final notes = _resolveNotes(args, tag);

  final apkDir = Directory('build/app/outputs/flutter-apk');
  final assets = <Map<String, dynamic>>[];
  final checksumLines = <String>[];

  for (final name in _apkFiles) {
    final file = File('${apkDir.path}/$name');
    if (!file.existsSync()) {
      stderr.writeln('Error: Missing built APK: ${file.path}');
      exit(1);
    }
    final length = file.lengthSync();
    final digest = await sha256.bind(file.openRead()).first;
    final shaHex = digest.toString().toLowerCase();
    checksumLines.add('$shaHex  $name');

    assets.add(<String, dynamic>{
      'name': name,
      'browser_download_url':
          'https://github.com/$_repoOwner/$repoName/releases/download/$tag/$name',
      'size': length,
      'digest': 'sha256:$shaHex',
    });
  }

  final fullBody = '$notes\n\n### SHA-256 Checksums\n\n```\n${checksumLines.join('\n')}\n```';
  final manifest = <String, dynamic>{
    'tag_name': tag,
    'name': 'amraust $tag',
    'draft': false,
    'prerelease': false,
    'published_at': DateTime.now().toUtc().toIso8601String(),
    'html_url': 'https://github.com/$_repoOwner/$repoName/releases/tag/$tag',
    'body': fullBody,
    'assets': assets,
  };

  final outFile = File('releases/latest.json');
  outFile.parent.createSync(recursive: true);
  const encoder = JsonEncoder.withIndent('  ');
  outFile.writeAsStringSync('${encoder.convert(manifest)}\n');

  print('Wrote ${outFile.path} for $tag (${assets.length} assets):');
  for (final line in checksumLines) {
    print('  $line');
  }
}
