import 'package:flutter/foundation.dart';

/// Semantic version parsed from a `pubspec.yaml` version string or GitHub tag
/// (for example `1.1.0+3`, `admin-v1.1.0`, `v1.2.0`, `release-1.2.0+5`).
@immutable
class AppVersion implements Comparable<AppVersion> {
  const AppVersion({
    required this.major,
    required this.minor,
    required this.patch,
    this.buildNumber,
  });

  final int major;
  final int minor;
  final int patch;
  final int? buildNumber;

  static final RegExp _versionPattern = RegExp(
    r'^(\d+)\.(\d+)(?:\.(\d+))?(?:-[0-9A-Za-z.-]+)?(?:\+(\d+))?$',
  );

  static AppVersion? tryParse(String raw) {
    var cleaned = raw.trim();
    if (cleaned.isEmpty) return null;
    cleaned = cleaned.replaceFirst(
      RegExp(r'^(?:admin[-_/]?v?|release[-_/]|v)', caseSensitive: false),
      '',
    );
    final match = _versionPattern.firstMatch(cleaned);
    if (match == null) return null;

    final major = int.tryParse(match.group(1)!);
    final minor = int.tryParse(match.group(2)!);
    final patch = match.group(3) != null ? int.tryParse(match.group(3)!) : 0;
    final buildNumber =
        match.group(4) != null ? int.tryParse(match.group(4)!) : null;
    if (major == null || minor == null || patch == null) return null;

    return AppVersion(
      major: major,
      minor: minor,
      patch: patch,
      buildNumber: buildNumber,
    );
  }

  String get displayLabel => 'v$major.$minor.$patch';

  bool isNewerThan(AppVersion other) => compareTo(other) > 0;

  @override
  int compareTo(AppVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    if (patch != other.patch) return patch.compareTo(other.patch);
    // Only compare build numbers when both sides specify one so a GitHub tag
    // like `admin-v1.1.0` is never falsely treated as newer than `1.1.0+3`.
    if (buildNumber != null && other.buildNumber != null) {
      return buildNumber!.compareTo(other.buildNumber!);
    }
    return 0;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppVersion &&
        other.major == major &&
        other.minor == minor &&
        other.patch == patch &&
        other.buildNumber == buildNumber;
  }

  @override
  int get hashCode => Object.hash(major, minor, patch, buildNumber);

  @override
  String toString() =>
      buildNumber != null ? '$major.$minor.$patch+$buildNumber' : '$major.$minor.$patch';
}

/// Downloadable APK asset attached to a GitHub Release.
@immutable
class ReleaseAsset {
  const ReleaseAsset({
    required this.name,
    required this.downloadUrl,
    required this.sizeBytes,
    this.sha256Hex,
    this.matchedAbi,
  });

  final String name;
  final String downloadUrl;
  final int sizeBytes;
  final String? sha256Hex;
  final String? matchedAbi;

  String get formattedSize {
    if (sizeBytes <= 0) return 'Unknown size';
    final mb = sizeBytes / (1024 * 1024);
    if (mb >= 1.0) return '${mb.toStringAsFixed(1)} MB';
    final kb = sizeBytes / 1024;
    return '${kb.toStringAsFixed(0)} KB';
  }
}

/// Verified metadata describing a newer GitHub Release available to install.
@immutable
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.tagName,
    required this.version,
    required this.currentVersion,
    required this.title,
    required this.releaseNotes,
    required this.releasePageUrl,
    required this.asset,
    this.publishedAt,
  });

  final String tagName;
  final AppVersion version;
  final AppVersion currentVersion;
  final String title;
  final String releaseNotes;
  final DateTime? publishedAt;
  final String releasePageUrl;
  final ReleaseAsset asset;

  List<String> get highlights => extractHighlights(releaseNotes);

  /// Extracts concise user-facing bullet points from raw GitHub release notes,
  /// stripping headings, checksum blocks, and verbose inline markdown.
  static List<String> extractHighlights(
    String rawNotes, {
    int maxItems = 5,
  }) {
    const fallback = <String>['Bug fixes and performance improvements.'];
    if (rawNotes.trim().isEmpty || maxItems <= 0) return fallback;

    var cleaned = rawNotes.replaceAll('\r\n', '\n');

    final checksumHeading = RegExp(
      r'^#{1,6}\s*(?:sha[- ]?256|checksums?)\b.*$',
      caseSensitive: false,
      multiLine: true,
    ).firstMatch(cleaned);
    if (checksumHeading != null) {
      cleaned = cleaned.substring(0, checksumHeading.start);
    }

    cleaned = cleaned.replaceAll(RegExp(r'```[\s\S]*?```'), '');

    final headingRe = RegExp(r'^#{1,6}\s+');
    final ruleRe = RegExp(r'^[-*_]{3,}$');
    final hexHashRe = RegExp(r'^[0-9a-fA-F]{64}\b');
    final listMarkerRe = RegExp(r'^(?:[-*•+]\s+|\d+[.)]\s+)');
    final featureLeadRe = RegExp(r'^\*\*([^*]+?):?\*\*\s*[:—–-]?\s*(.*)$');
    final linkRe = RegExp(r'\[([^\]]+)\]\([^)]+\)');
    final whitespaceRe = RegExp(r'\s+');

    String stripInlineMarkdown(String text) {
      return text
          .replaceAllMapped(linkRe, (m) => m.group(1)!)
          .replaceAll('**', '')
          .replaceAll('`', '')
          .replaceAll('*', '')
          .replaceAll(whitespaceRe, ' ')
          .trim();
    }

    String truncateLine(String text, {int limit = 85}) {
      if (text.length <= limit) return text;
      final cut = text.lastIndexOf(' ', limit - 1);
      final end = cut > limit ~/ 2 ? cut : limit - 1;
      return '${text.substring(0, end).trimRight()}…';
    }

    final result = <String>[];
    final seen = <String>{};

    for (final rawLine in cleaned.split('\n')) {
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty) continue;
      if (headingRe.hasMatch(trimmed)) continue;
      if (ruleRe.hasMatch(trimmed)) continue;
      if (hexHashRe.hasMatch(trimmed)) continue;

      final withoutBullet = trimmed.replaceFirst(listMarkerRe, '').trim();
      if (withoutBullet.isEmpty) continue;

      String candidate;
      final leadMatch = featureLeadRe.firstMatch(withoutBullet);
      if (leadMatch != null) {
        final fullClean = stripInlineMarkdown(withoutBullet);
        if (fullClean.length > 65) {
          candidate = stripInlineMarkdown(leadMatch.group(1)!)
              .replaceFirst(RegExp(r':+$'), '')
              .trim();
        } else {
          candidate = fullClean;
        }
      } else {
        candidate = stripInlineMarkdown(withoutBullet);
      }

      if (candidate.isEmpty) continue;
      candidate = truncateLine(candidate);

      final dedupKey = candidate.toLowerCase();
      if (seen.add(dedupKey)) {
        result.add(candidate);
        if (result.length >= maxItems) break;
      }
    }

    return result.isEmpty ? fallback : result;
  }
}

/// Runtime details returned by the native Android updater channel.
@immutable
class AppUpdateEnvironment {
  const AppUpdateEnvironment({
    required this.versionName,
    required this.versionCode,
    required this.supportedAbis,
    required this.updatesDir,
    required this.canRequestPackageInstalls,
    required this.sdkInt,
  });

  final String versionName;
  final int versionCode;
  final List<String> supportedAbis;
  final String updatesDir;
  final bool canRequestPackageInstalls;
  final int sdkInt;

  AppVersion get appVersion {
    final parsed = AppVersion.tryParse(versionName);
    if (parsed != null) {
      return AppVersion(
        major: parsed.major,
        minor: parsed.minor,
        patch: parsed.patch,
        buildNumber: versionCode > 0 ? versionCode : parsed.buildNumber,
      );
    }
    return AppVersion(
      major: 1,
      minor: 0,
      patch: 0,
      buildNumber: versionCode > 0 ? versionCode : null,
    );
  }
}

enum AppUpdateCheckStatus {
  updateAvailable,
  upToDate,
  unsupportedPlatform,
  error,
}

@immutable
class AppUpdateCheckResult {
  const AppUpdateCheckResult({
    required this.status,
    this.update,
    this.currentVersion,
    this.errorMessage,
    this.isSnoozed = false,
  });

  const AppUpdateCheckResult.unsupportedPlatform()
      : status = AppUpdateCheckStatus.unsupportedPlatform,
        update = null,
        currentVersion = null,
        errorMessage = null,
        isSnoozed = false;

  const AppUpdateCheckResult.upToDate({this.currentVersion})
      : status = AppUpdateCheckStatus.upToDate,
        update = null,
        errorMessage = null,
        isSnoozed = false;

  const AppUpdateCheckResult.updateAvailable({
    required AppUpdateInfo this.update,
    required AppVersion this.currentVersion,
    this.isSnoozed = false,
  })  : status = AppUpdateCheckStatus.updateAvailable,
        errorMessage = null;

  const AppUpdateCheckResult.error(String message, {this.currentVersion})
      : status = AppUpdateCheckStatus.error,
        update = null,
        errorMessage = message,
        isSnoozed = false;

  final AppUpdateCheckStatus status;
  final AppUpdateInfo? update;
  final AppVersion? currentVersion;
  final String? errorMessage;
  final bool isSnoozed;
}

enum ApkInstallStatus {
  launched,
  permissionRequired,
  signatureMismatch,
  packageMismatch,
  downgradeNotAllowed,
  invalidApk,
  installerUnavailable,
  failed,
}

@immutable
class ApkInstallResult {
  const ApkInstallResult({
    required this.status,
    this.message,
  });

  final ApkInstallStatus status;
  final String? message;

  bool get isLaunched => status == ApkInstallStatus.launched;
}

/// Domain exception raised when downloading or verifying an update APK fails.
class AppUpdateException implements Exception {
  const AppUpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}
