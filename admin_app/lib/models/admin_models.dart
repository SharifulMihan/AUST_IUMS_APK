import 'package:flutter/foundation.dart';

/// Helper for validating, building, and formatting canonical AUST section keys
/// such as `spring2026_cse_3-2_a`.
abstract final class SectionKeyHelper {
  static final RegExp validPattern = RegExp(r'^[a-z0-9_-]{5,40}$');

  static const List<String> departments = <String>[
    'cse',
    'eee',
    'ce',
    'me',
    'ipe',
    'te',
    'arch',
    'bba',
  ];

  static const List<String> yearSemesters = <String>[
    '1-1',
    '1-2',
    '2-1',
    '2-2',
    '3-1',
    '3-2',
    '4-1',
    '4-2',
    '5-1',
    '5-2',
  ];

  static const List<String> sections = <String>['a', 'b', 'c', 'd', 'all'];

  static bool isValid(String raw) => validPattern.hasMatch(raw.trim().toLowerCase());

  static String build({
    required String term,
    required String dept,
    required String yearSem,
    required String section,
  }) {
    final cleanTerm = term.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final cleanDept = dept.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final cleanYearSem = yearSem.trim().toLowerCase().replaceAll(RegExp(r'[^0-9a-z-]'), '');
    final cleanSec = section.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

    final raw = '${cleanTerm}_${cleanDept}_${cleanYearSem}_$cleanSec'
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return raw.length > 40 ? raw.substring(0, 40) : raw;
  }

  /// Parses `spring2026_cse_3-2_a` into `{term, dept, yearSem, section}`, or `null`.
  static ({String term, String dept, String yearSem, String section})? parseParts(
    String sectionKey,
  ) {
    final parts = sectionKey.trim().toLowerCase().split('_');
    if (parts.length < 4) return null;
    return (
      term: parts[0],
      dept: parts[1],
      yearSem: parts[2],
      section: parts.sublist(3).join('_'),
    );
  }

  /// Splits `spring2026_cse_3-2_a` into `label: "CSE · 3-2 · A"` and `term: "Spring 2026"`.
  static ({String label, String term}) formatDisplay(String sectionKey) {
    final parts = sectionKey.trim().toLowerCase().split('_');
    if (parts.length < 4) {
      return (label: sectionKey.toUpperCase(), term: '');
    }
    final termRaw = parts[0];
    final termMatch = RegExp(r'^(spring|summer|fall)(20\d{2})$').firstMatch(termRaw);
    final termLabel = termMatch != null
        ? '${_capitalize(termMatch.group(1)!)} ${termMatch.group(2)!}'
        : _capitalize(termRaw);

    final dept = parts[1].toUpperCase();
    final yearSem = parts[2];
    final sec = parts.sublist(3).join('_').toUpperCase();
    return (label: '$dept · $yearSem · $sec', term: termLabel);
  }

  static String _capitalize(String s) {
    if (s.isEmpty) return s;
    return s[0].toUpperCase() + s.substring(1);
  }
}

/// Privacy-preserving device record from `users/{uid}`.
@immutable
class StudentDeviceDoc {
  const StudentDeviceDoc({
    required this.uid,
    required this.sectionKey,
    this.isLoggedIn,
    this.lastSeenAt,
    this.appVersion,
    this.platform,
    this.quizCreatesToday = 0,
  });

  final String uid;
  final String sectionKey;
  final bool? isLoggedIn; // null for older APKs before presence tracking
  final DateTime? lastSeenAt;
  final String? appVersion;
  final String? platform;
  final int quizCreatesToday;
}

@immutable
class SectionStudentSummary {
  const SectionStudentSummary({
    required this.sectionKey,
    required this.total,
    required this.loggedIn,
    required this.signedOut,
    required this.legacy,
    required this.active24h,
  });

  final String sectionKey;
  final int total;
  final int loggedIn;
  final int signedOut;
  final int legacy;
  final int active24h;
}

@immutable
class StudentStatsSummary {
  const StudentStatsSummary({
    required this.totalDevices,
    required this.loggedInCount,
    required this.signedOutCount,
    required this.legacyCount,
    required this.active24hCount,
    required this.active7dCount,
    required this.sectionSummaries,
    required this.versionCounts,
  });

  final int totalDevices;
  final int loggedInCount;
  final int signedOutCount;
  final int legacyCount;
  final int active24hCount;
  final int active7dCount;
  final List<SectionStudentSummary> sectionSummaries;
  final List<MapEntry<String, int>> versionCounts;

  factory StudentStatsSummary.fromDocs(
    List<StudentDeviceDoc> docs, {
    DateTime? now,
  }) {
    final refNow = now ?? DateTime.now();
    final cutoff24h = refNow.subtract(const Duration(hours: 24));
    final cutoff7d = refNow.subtract(const Duration(days: 7));

    var loggedIn = 0;
    var signedOut = 0;
    var legacy = 0;
    var active24h = 0;
    var active7d = 0;

    final bySection = <String, _SectionAccumulator>{};
    final versions = <String, int>{};

    for (final doc in docs) {
      final key = doc.sectionKey.trim().toLowerCase().isEmpty
          ? 'unknown'
          : doc.sectionKey.trim().toLowerCase();
      final acc = bySection.putIfAbsent(key, _SectionAccumulator.new);
      acc.total++;

      if (doc.isLoggedIn == true) {
        loggedIn++;
        acc.loggedIn++;
      } else if (doc.isLoggedIn == false) {
        signedOut++;
        acc.signedOut++;
      } else {
        legacy++;
        acc.legacy++;
      }

      final seen = doc.lastSeenAt;
      if (seen != null) {
        if (!seen.isBefore(cutoff24h)) {
          active24h++;
          acc.active24h++;
        }
        if (!seen.isBefore(cutoff7d)) {
          active7d++;
        }
      }

      final ver = (doc.appVersion ?? '').trim();
      final verKey = ver.isEmpty ? 'Legacy / unknown' : 'v$ver';
      versions[verKey] = (versions[verKey] ?? 0) + 1;
    }

    final sections = bySection.entries
        .map(
          (e) => SectionStudentSummary(
            sectionKey: e.key,
            total: e.value.total,
            loggedIn: e.value.loggedIn,
            signedOut: e.value.signedOut,
            legacy: e.value.legacy,
            active24h: e.value.active24h,
          ),
        )
        .toList()
      ..sort((a, b) {
        final byLogged = b.loggedIn.compareTo(a.loggedIn);
        if (byLogged != 0) return byLogged;
        final byTotal = b.total.compareTo(a.total);
        if (byTotal != 0) return byTotal;
        return a.sectionKey.compareTo(b.sectionKey);
      });

    final versionList = versions.entries.toList()
      ..sort((a, b) {
        final av = _parseSemver(a.key);
        final bv = _parseSemver(b.key);
        if (av != null && bv != null) {
          final maj = bv.major.compareTo(av.major);
          if (maj != 0) return maj;
          final min = bv.minor.compareTo(av.minor);
          if (min != 0) return min;
          final pat = bv.patch.compareTo(av.patch);
          if (pat != 0) return pat;
          final bld = bv.build.compareTo(av.build);
          if (bld != 0) return bld;
        } else if (av != null) {
          return -1;
        } else if (bv != null) {
          return 1;
        }
        final byCount = b.value.compareTo(a.value);
        if (byCount != 0) return byCount;
        return a.key.compareTo(b.key);
      });

    return StudentStatsSummary(
      totalDevices: docs.length,
      loggedInCount: loggedIn,
      signedOutCount: signedOut,
      legacyCount: legacy,
      active24hCount: active24h,
      active7dCount: active7d,
      sectionSummaries: sections,
      versionCounts: versionList,
    );
  }
}

class _SectionAccumulator {
  int total = 0;
  int loggedIn = 0;
  int signedOut = 0;
  int legacy = 0;
  int active24h = 0;
}

({int major, int minor, int patch, int build})? _parseSemver(String raw) {
  final match = RegExp(
    r'^v?(\d+)\.(\d+)\.(\d+)(?:\+(\d+))?$',
    caseSensitive: false,
  ).firstMatch(raw.trim());
  if (match == null) return null;
  return (
    major: int.parse(match.group(1)!),
    minor: int.parse(match.group(2)!),
    patch: int.parse(match.group(3)!),
    build: match.group(4) == null ? 0 : int.parse(match.group(4)!),
  );
}

/// Quiz document across all sections from `collectionGroup('quizzes')`.
@immutable
class AdminQuizDoc {
  const AdminQuizDoc({
    required this.id,
    required this.sectionKey,
    required this.subjectName,
    required this.topic,
    required this.dateTime,
    required this.createdByUid,
    required this.status,
    required this.reportCount,
    this.createdAt,
    this.withdrawnAt,
  });

  final String id;
  final String sectionKey;
  final String subjectName;
  final String topic;
  final DateTime dateTime;
  final String createdByUid;
  final String status; // 'active' | 'withdrawn'
  final int reportCount;
  final DateTime? createdAt;
  final DateTime? withdrawnAt;

  bool get isActive => status == 'active';
  bool get isWithdrawn => status == 'withdrawn';
  bool get isAutoHidden => reportCount >= 3;

  bool isUpcomingAt(DateTime now) => dateTime.isAfter(now.subtract(const Duration(minutes: 5)));
}

@immutable
class QuizReportDoc {
  const QuizReportDoc({
    required this.uid,
    required this.reason,
    this.createdAt,
  });

  final String uid;
  final String reason;
  final DateTime? createdAt;

  String get reasonLabel => switch (reason) {
        'wrong_date' => 'Wrong date or time',
        'duplicate' => 'Duplicate quiz',
        'fake' => 'Fake or spam',
        'other' => 'Other issue',
        _ => reason,
      };
}
