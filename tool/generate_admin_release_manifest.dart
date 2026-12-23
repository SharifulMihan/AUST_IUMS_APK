// ignore_for_file: avoid_print

// Stages the 3 split release APKs from `admin_app/build/app/outputs/flutter-apk/`
// and generates `admin-latest.json` inside `admin_app/build/vercel_blob_upload/admin/`
// (gitignored) ready for private Vercel Blob upload via `tool/publish_admin_blob.mjs`.
//
// Never writes Admin APKs or manifests into `releases/` (public GitHub repo).
//
// Usage:
//   dart run tool/generate_admin_release_manifest.dart [--notes "text"] [--notes-file path]
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

const String _portalBaseUrl = 'https://aust-iums.vercel.app';

const List<({String src, String blobName, String routeArch})> _apkTargets =
    <({String src, String blobName, String routeArch})>[
  (
    src: 'app-arm64-v8a-release.apk',
    blobName: 'IUMS-Admin-arm64-v8a.apk',
    routeArch: 'arm64',
  ),
  (
    src: 'app-armeabi-v7a-release.apk',
    blobName: 'IUMS-Admin-armeabi-v7a.apk',
    routeArch: 'armeabi',
  ),
  (
    src: 'app-x86_64-release.apk',
    blobName: 'IUMS-Admin-x86_64.apk',
    routeArch: 'x86_64',
  ),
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
  return 'Bug fixes and improvements in $tag.';
}

Future<void> main(List<String> args) async {
  final pubspecFile = File('admin_app/pubspec.yaml');
  if (!pubspecFile.existsSync()) {
    stderr.writeln(
      'Error: admin_app/pubspec.yaml not found. Run from project root.',
    );
    exit(1);
  }

  final semver = _readPubspecSemver(pubspecFile);
  final tag = 'admin-v$semver';
  final notes = _resolveNotes(args, tag);

  final apkDir = Directory('admin_app/build/app/outputs/flutter-apk');
  final stageDir = Directory('admin_app/build/vercel_blob_upload/admin')
    ..createSync(recursive: true);

  final assets = <Map<String, dynamic>>[];
  final checksumLines = <String>[];

  for (final target in _apkTargets) {
    final srcFile = File('${apkDir.path}/${target.src}');
    if (!srcFile.existsSync()) {
      stderr.writeln('Error: Missing built APK: ${srcFile.path}');
      exit(1);
    }

    final destFile = File('${stageDir.path}/${target.blobName}');
    srcFile.copySync(destFile.path);

    final length = destFile.lengthSync();
    final sizeMb = (length / (1024 * 1024)).toStringAsFixed(1);
    final digest = await sha256.bind(destFile.openRead()).first;
    final shaHex = digest.toString().toLowerCase();
    checksumLines.add('$shaHex  ${target.blobName} ($length bytes / $sizeMb MB)');

    assets.add(<String, dynamic>{
      'name': target.blobName,
      'browser_download_url': '$_portalBaseUrl/download/admin/${target.routeArch}',
      'size': length,
      'digest': 'sha256:$shaHex',
    });
  }

  final fullBody =
      '$notes\n\n### SHA-256 Checksums\n\n```\n${checksumLines.map((l) => l.split(' (').first).join('\n')}\n```';
  final manifest = <String, dynamic>{
    'tag_name': tag,
    'name': 'IUMS Admin v$semver',
    'draft': false,
    'prerelease': false,
    'published_at': DateTime.now().toUtc().toIso8601String(),
    'html_url': '$_portalBaseUrl/admin',
    'body': fullBody,
    'assets': assets,
  };

  final outFile = File('${stageDir.path}/admin-latest.json');
  const encoder = JsonEncoder.withIndent('  ');
  outFile.writeAsStringSync('${encoder.convert(manifest)}\n');

  print('Staged private Vercel Blob bundle in ${stageDir.path}/ for $tag:');
  for (final line in checksumLines) {
    print('  $line');
  }
  print('  manifest: ${outFile.path}');
}
