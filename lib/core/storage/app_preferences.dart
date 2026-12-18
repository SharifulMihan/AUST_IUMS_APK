import 'package:shared_preferences/shared_preferences.dart';

/// Lightweight local-only preferences for session flags, notification read state,
/// and per-student-account scheduled quiz countdowns.
///
/// Stored strictly in the app's private local storage (deleted automatically on
/// uninstall; never uploaded to any cloud service).
class AppPreferences {
  AppPreferences(this._prefs);

  static const String _keyIsDemoMode = 'is_demo_mode';
  static const String _keyIsSignedIn = 'is_signed_in';
  static const String _keySeenNoticeIds = 'seen_notice_ids_v1';
  static const String _quizKeyPrefix = 'quiz_schedules_v1_';

  final SharedPreferences _prefs;

  bool get isDemoMode => _prefs.getBool(_keyIsDemoMode) ?? false;

  Future<void> setIsDemoMode(bool value) async {
    await _prefs.setBool(_keyIsDemoMode, value);
  }

  bool get isSignedIn => _prefs.getBool(_keyIsSignedIn) ?? false;

  Future<void> setIsSignedIn(bool value) async {
    await _prefs.setBool(_keyIsSignedIn, value);
  }

  Future<void> clearSession() async {
    await _prefs.setBool(_keyIsSignedIn, false);
    await _prefs.setBool(_keyIsDemoMode, false);
  }

  // ── Notification Read State ───────────────────────────────────────────────

  Set<String> get seenNoticeIds {
    final list = _prefs.getStringList(_keySeenNoticeIds) ?? const <String>[];
    return list.toSet();
  }

  Future<Set<String>> markNoticesSeen(Iterable<String> ids) async {
    final existing =
        (_prefs.getStringList(_keySeenNoticeIds) ?? const <String>[]).toList();
    final set = existing.toSet();
    for (final id in ids) {
      final clean = id.trim();
      if (clean.isNotEmpty && set.add(clean)) {
        existing.add(clean);
      }
    }
    // Keep bounded to the most recent 250 notice IDs.
    final trimmed = existing.length > 250
        ? existing.sublist(existing.length - 250)
        : existing;
    await _prefs.setStringList(_keySeenNoticeIds, trimmed);
    return trimmed.toSet();
  }

  // ── Per-Account Local Quiz Countdowns ─────────────────────────────────────

  static String _quizKeyForAccount(String studentId) {
    final safe = studentId
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_-]'), '_');
    return '$_quizKeyPrefix${safe.isEmpty ? 'guest' : safe}';
  }

  String? getScheduledQuizzesJson(String studentId) {
    return _prefs.getString(_quizKeyForAccount(studentId));
  }

  Future<void> saveScheduledQuizzesJson(String studentId, String json) async {
    await _prefs.setString(_quizKeyForAccount(studentId), json);
  }
}
