import 'package:shared_preferences/shared_preferences.dart';

/// Persists update-check cooldown, snoozed tag, and cached manifest JSON
/// for IUMS Admin.
class AdminUpdatePrefs {
  AdminUpdatePrefs(this._prefs);

  final SharedPreferences _prefs;

  static const String _keyLastCheckMs = 'admin_update_last_check_ms';
  static const String _keySnoozedTag = 'admin_update_snoozed_tag';
  static const String _keySnoozedAtMs = 'admin_update_snoozed_at_ms';
  static const String _keyCachedJson = 'admin_update_cached_json';

  DateTime? get lastUpdateCheckAt {
    final ms = _prefs.getInt(_keyLastCheckMs);
    if (ms == null || ms <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> setLastUpdateCheckAt(DateTime time) async {
    await _prefs.setInt(_keyLastCheckMs, time.millisecondsSinceEpoch);
  }

  String? get snoozedUpdateTag => _prefs.getString(_keySnoozedTag);

  DateTime? get snoozedUpdateAt {
    final ms = _prefs.getInt(_keySnoozedAtMs);
    if (ms == null || ms <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> snoozeUpdateTag(String tagName, DateTime time) async {
    await _prefs.setString(_keySnoozedTag, tagName);
    await _prefs.setInt(_keySnoozedAtMs, time.millisecondsSinceEpoch);
  }

  String? get cachedUpdateJson => _prefs.getString(_keyCachedJson);

  Future<void> setCachedUpdateJson(String rawJson) async {
    await _prefs.setString(_keyCachedJson, rawJson);
  }

  Future<void> clearCachedUpdateJson() async {
    await _prefs.remove(_keyCachedJson);
  }
}
