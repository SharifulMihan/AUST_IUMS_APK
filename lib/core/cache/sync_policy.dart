import 'package:flutter/foundation.dart';

import '../utils/json_parse.dart';

/// A scheduled date range from the remote data manifest (e.g. result
/// publication or semester start) during which foreground syncs refresh eagerly.
@immutable
class SyncWindow {
  const SyncWindow({
    required this.from,
    required this.to,
    required this.reason,
  });

  final DateTime from;
  final DateTime to;
  final String reason;

  /// Returns `true` when [now] falls on or between [from] (00:00) and
  /// [to] (inclusive through the end of that calendar day).
  bool contains(DateTime now) {
    final start = DateTime.utc(from.year, from.month, from.day);
    final endExclusive = DateTime.utc(to.year, to.month, to.day + 1);
    final current = DateTime.utc(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
      now.second,
      now.millisecond,
    );
    return !current.isBefore(start) && current.isBefore(endExclusive);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'from': _formatIsoDate(from),
        'to': _formatIsoDate(to),
        'reason': reason,
      };

  static String _formatIsoDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static SyncWindow? tryFromJson(Map<String, dynamic> json) {
    final from = DateTime.tryParse(JsonParse.asString(json['from']));
    final to = DateTime.tryParse(JsonParse.asString(json['to']));
    if (from == null || to == null) return null;
    if (to.isBefore(from)) return null;
    return SyncWindow(
      from: DateTime.utc(from.year, from.month, from.day),
      to: DateTime.utc(to.year, to.month, to.day),
      reason: JsonParse.asString(json['reason'], fallback: 'sync'),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is SyncWindow &&
            other.from == from &&
            other.to == to &&
            other.reason == reason);
  }

  @override
  int get hashCode => Object.hash(from, to, reason);
}

/// Smart foreground sync policy for IUMS student data (CGPA, payments, routine).
///
/// Auto-refreshes in the foreground only when:
/// - No cached snapshot exists yet (`syncedAt == null`), OR
/// - The cached snapshot is older than [autoRefreshInterval] (default 24h), OR
/// - [now] falls inside an active [SyncWindow] from the remote data manifest.
///
/// Explicit pull-to-refresh / "Sync now" bypasses this policy via
/// `CachedIumsRepository.requestForceRefresh()`.
abstract final class SyncPolicy {
  static const Duration autoRefreshInterval = Duration(hours: 24);

  static SyncWindow? activeWindow(
    DateTime now,
    List<SyncWindow> syncWindows,
  ) {
    for (final window in syncWindows) {
      if (window.contains(now)) return window;
    }
    return null;
  }

  static bool isInSyncWindow(
    DateTime now,
    List<SyncWindow> syncWindows,
  ) =>
      activeWindow(now, syncWindows) != null;

  static bool shouldAutoRefresh({
    required DateTime? syncedAt,
    required DateTime now,
    List<SyncWindow> syncWindows = const <SyncWindow>[],
    Duration interval = autoRefreshInterval,
  }) {
    if (syncedAt == null) return true;
    if (isInSyncWindow(now, syncWindows)) return true;

    final elapsed = now.toUtc().difference(syncedAt.toUtc());
    return elapsed >= interval;
  }
}
