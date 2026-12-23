import 'dart:async';
import 'dart:typed_data';

import '../../../core/cache/snapshot_cache.dart';
import '../../../core/errors/app_failure.dart';
import '../domain/models/attendance_models.dart';
import '../domain/models/notice_models.dart';
import '../domain/models/payment_models.dart';
import '../domain/models/result_models.dart';
import '../domain/models/routine_models.dart';
import '../domain/models/student_profile.dart';
import 'iums_repository.dart';
import 'routine_catalog_service.dart';

typedef AutoRefreshDecider = bool Function({
  required String scope,
  required DateTime syncedAt,
});

/// Stale-while-revalidate repository wrapper backed by encrypted [SnapshotCache].
///
/// - Returns cached snapshots immediately when present so Home, CGPA, Payments,
///   and Routine work even after the ~30 min IUMS token expires.
/// - Refreshes in the background when a live token is available and allowed by
///   [shouldAutoRefresh].
/// - On [SessionExpiredFailure] during refresh, notifies [onSessionExpired] and
///   preserves cached data without throwing to the UI.
/// - Throws only when there is no cache **and** no valid live session.
class CachedIumsRepository implements IumsRepository {
  CachedIumsRepository({
    required this._remote,
    required this._cache,
    required this._hasLiveToken,
    RoutineCatalogService? routineCatalog,
    this._shouldAutoRefresh,
    this._onSynced,
    this._onSessionExpired,
    this._onBackgroundRefreshed,
    DateTime Function()? clock,
    this._backgroundRefreshCooldown = const Duration(seconds: 60),
  })  : _routineCatalog = routineCatalog ?? RoutineCatalogService(),
        _clock = clock ?? DateTime.now;

  static const String scopeProfile = 'profile';
  static const String scopeResults = 'results';
  static const String scopePayments = 'payments';
  static const String scopeRoutine = 'routine';
  static const String scopeProfilePhoto = 'profile_photo';

  final IumsRepository _remote;
  final SnapshotCache _cache;
  final bool Function() _hasLiveToken;
  final RoutineCatalogService _routineCatalog;
  final AutoRefreshDecider? _shouldAutoRefresh;
  final void Function(DateTime syncedAt)? _onSynced;
  final void Function()? _onSessionExpired;
  final void Function(String scope)? _onBackgroundRefreshed;
  final DateTime Function() _clock;
  final Duration _backgroundRefreshCooldown;

  final Set<String> _inFlight = <String>{};
  final Set<String> _forceRefreshScopes = <String>{};
  final Map<String, DateTime> _lastBackgroundRefreshAt = <String, DateTime>{};

  @override
  bool get isDemo => _remote.isDemo;

  /// Marks all cached scopes to fetch live from IUMS on the next read
  /// (used by pull-to-refresh and the "Sync now" action).
  void requestForceRefresh([Iterable<String>? scopes]) {
    if (scopes == null) {
      _forceRefreshScopes.addAll(const <String>[
        scopeProfile,
        scopeResults,
        scopePayments,
        scopeRoutine,
        scopeProfilePhoto,
      ]);
    } else {
      _forceRefreshScopes.addAll(scopes);
    }
  }

  bool _consumeForceRefresh(String scope) => _forceRefreshScopes.remove(scope);

  bool _shouldRefreshInBackground(String scope, DateTime syncedAt) {
    if (!_hasLiveToken()) return false;
    final recent = _lastBackgroundRefreshAt[scope];
    if (recent != null &&
        _clock().toUtc().difference(recent) < _backgroundRefreshCooldown) {
      return false;
    }
    final decider = _shouldAutoRefresh;
    if (decider == null) return true;
    return decider(scope: scope, syncedAt: syncedAt);
  }

  Future<T> _fetchWithCache<T>({
    required String scope,
    required Future<CachedSnapshot<T>?> Function() readCache,
    required Future<T> Function() fetchRemote,
    required Future<void> Function(T data, DateTime syncedAt) writeCache,
  }) async {
    final force = _consumeForceRefresh(scope);
    final cached = await readCache();

    if (cached != null && !force) {
      _onSynced?.call(cached.syncedAt);
      if (_shouldRefreshInBackground(scope, cached.syncedAt)) {
        _scheduleBackgroundRefresh<T>(
          scope: scope,
          fetchRemote: fetchRemote,
          writeCache: writeCache,
        );
      }
      return cached.data;
    }

    if (!_hasLiveToken()) {
      _onSessionExpired?.call();
      if (cached != null) {
        _onSynced?.call(cached.syncedAt);
        return cached.data;
      }
      throw const SessionExpiredFailure(
        'Please sign in with your AUST IUMS account to sync live data.',
      );
    }

    try {
      final fresh = await fetchRemote();
      final now = _clock().toUtc();
      await writeCache(fresh, now);
      _onSynced?.call(now);
      return fresh;
    } on SessionExpiredFailure {
      _onSessionExpired?.call();
      if (cached != null) {
        _onSynced?.call(cached.syncedAt);
        return cached.data;
      }
      rethrow;
    } catch (_) {
      if (cached != null) {
        _onSynced?.call(cached.syncedAt);
        return cached.data;
      }
      rethrow;
    }
  }

  void _scheduleBackgroundRefresh<T>({
    required String scope,
    required Future<T> Function() fetchRemote,
    required Future<void> Function(T data, DateTime syncedAt) writeCache,
  }) {
    if (!_inFlight.add(scope)) return;
    unawaited(() async {
      try {
        final fresh = await fetchRemote();
        final now = _clock().toUtc();
        await writeCache(fresh, now);
        _lastBackgroundRefreshAt[scope] = now;
        _onSynced?.call(now);
        _onBackgroundRefreshed?.call(scope);
      } on SessionExpiredFailure {
        _onSessionExpired?.call();
      } catch (_) {
        // Keep cached data silently on transient offline/network errors.
      } finally {
        _inFlight.remove(scope);
      }
    }());
  }

  @override
  Future<StudentProfile> fetchProfile() => _fetchWithCache<StudentProfile>(
        scope: scopeProfile,
        readCache: _cache.readProfile,
        fetchRemote: _remote.fetchProfile,
        writeCache: (data, syncedAt) =>
            _cache.writeProfile(data, syncedAt: syncedAt),
      );

  @override
  Future<AcademicResults> fetchResults() => _fetchWithCache<AcademicResults>(
        scope: scopeResults,
        readCache: _cache.readResults,
        fetchRemote: _remote.fetchResults,
        writeCache: (data, syncedAt) =>
            _cache.writeResults(data, syncedAt: syncedAt),
      );

  @override
  Future<PaymentSummary> fetchPayments() => _fetchWithCache<PaymentSummary>(
        scope: scopePayments,
        readCache: _cache.readPayments,
        fetchRemote: _remote.fetchPayments,
        writeCache: (data, syncedAt) =>
            _cache.writePayments(data, syncedAt: syncedAt),
      );

  @override
  Future<List<RoutineClass>> fetchRoutine() async {
    try {
      return await _fetchWithCache<List<RoutineClass>>(
        scope: scopeRoutine,
        readCache: _cache.readRoutine,
        fetchRemote: _remote.fetchRoutine,
        writeCache: (data, syncedAt) =>
            _cache.writeRoutine(data, syncedAt: syncedAt),
      );
    } on SessionExpiredFailure {
      // Offline fallback: resolve routine locally from the bundled catalog
      // using the cached StudentProfile when no routine snapshot exists yet.
      final cachedProfile = await _cache.readProfile();
      if (cachedProfile != null) {
        try {
          final catalog = await _routineCatalog.loadCatalog();
          final local = catalog.findRoutineForProfile(cachedProfile.data);
          if (local != null && local.isNotEmpty) {
            return local;
          }
        } catch (_) {}
      }
      rethrow;
    }
  }

  @override
  Future<Uint8List?> fetchProfilePhoto(String studentId) async {
    final force = _consumeForceRefresh(scopeProfilePhoto);
    final cached = await _cache.readProfilePhoto(studentId);
    if (cached != null && !force) {
      if (_shouldRefreshInBackground(scopeProfilePhoto, cached.syncedAt)) {
        _scheduleBackgroundRefresh<Uint8List?>(
          scope: scopeProfilePhoto,
          fetchRemote: () => _remote.fetchProfilePhoto(studentId),
          writeCache: (bytes, syncedAt) async {
            if (bytes != null && bytes.isNotEmpty) {
              await _cache.writeProfilePhoto(
                studentId,
                bytes,
                syncedAt: syncedAt,
              );
            }
          },
        );
      }
      return cached.data;
    }

    if (!_hasLiveToken()) {
      return cached?.data;
    }

    try {
      final bytes = await _remote.fetchProfilePhoto(studentId);
      if (bytes != null && bytes.isNotEmpty) {
        await _cache.writeProfilePhoto(
          studentId,
          bytes,
          syncedAt: _clock().toUtc(),
        );
        return bytes;
      }
      return cached?.data;
    } on SessionExpiredFailure {
      _onSessionExpired?.call();
      return cached?.data;
    } catch (_) {
      return cached?.data;
    }
  }

  @override
  Future<List<CourseAttendance>> fetchAttendance() async {
    if (!_hasLiveToken()) {
      return const <CourseAttendance>[];
    }
    try {
      return await _remote.fetchAttendance();
    } on SessionExpiredFailure {
      _onSessionExpired?.call();
      return const <CourseAttendance>[];
    }
  }

  @override
  Future<List<NoticeItem>> fetchNotices() => _remote.fetchNotices();
}
