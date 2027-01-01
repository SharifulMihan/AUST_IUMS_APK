import 'dart:async';
import 'dart:typed_data';

import '../../../core/cache/snapshot_cache.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/identity/app_identity.dart';
import '../../../core/network/aust_notice_service.dart';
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
    this._readIdentity,
    this._readActiveStudentId,
    this._readSessionRevision,
    this._shouldAutoRefresh,
    this._onSynced,
    this._onSessionExpired,
    this._onBackgroundRefreshed,
    this._readCachedNotices,
    this._readNoticesSyncedAt,
    this._writeCachedNotices,
    DateTime Function()? clock,
    this._backgroundRefreshCooldown = const Duration(seconds: 60),
  })  : _routineCatalog = routineCatalog ?? RoutineCatalogService(),
        _clock = clock ?? DateTime.now;

  static const String scopeProfile = 'profile';
  static const String scopeResults = 'results';
  static const String scopePayments = 'payments';
  static const String scopeRoutine = 'routine';
  static const String scopeProfilePhoto = 'profile_photo';
  static const String scopeNotices = 'notices';

  final IumsRepository _remote;
  final SnapshotCache _cache;
  final bool Function() _hasLiveToken;
  final RoutineCatalogService _routineCatalog;
  final AppIdentity? Function()? _readIdentity;
  final String? Function()? _readActiveStudentId;
  final int Function()? _readSessionRevision;
  final AutoRefreshDecider? _shouldAutoRefresh;
  final void Function(DateTime syncedAt)? _onSynced;
  final void Function()? _onSessionExpired;
  final void Function(String scope)? _onBackgroundRefreshed;
  final List<NoticeItem> Function()? _readCachedNotices;
  final DateTime? Function()? _readNoticesSyncedAt;
  final Future<void> Function(List<NoticeItem> notices, DateTime syncedAt)?
  _writeCachedNotices;
  static const _noticeRefreshCooldown = Duration(minutes: 15);
  Future<List<NoticeItem>>? _noticeRefresh;
  final DateTime Function() _clock;
  final Duration _backgroundRefreshCooldown;

  String? _activeStudentId() {
    final raw =
        _readActiveStudentId?.call() ?? _readIdentity?.call()?.studentId;
    final clean = raw?.trim() ?? '';
    final lower = clean.toLowerCase();
    if (clean.isEmpty ||
        lower == 'n/a' ||
        lower == 'na' ||
        lower == 'null' ||
        lower == 'unknown') {
      return null;
    }
    return clean;
  }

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
        scopeNotices,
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
    bool Function(T data, T previous)? shouldReplace,
  }) async {
    final force = _consumeForceRefresh(scope);
    final revision = _readSessionRevision?.call();
    final cached = await readCache();
    if (_readSessionRevision?.call() != revision) {
      throw const SessionExpiredFailure();
    }

    if (cached != null && !force) {
      _onSynced?.call(cached.syncedAt);
      if (_shouldRefreshInBackground(scope, cached.syncedAt)) {
        _scheduleBackgroundRefresh<T>(
          scope: scope,
          fetchRemote: fetchRemote,
          writeCache: writeCache,
          shouldCache: (fresh) =>
              shouldReplace?.call(fresh, cached.data) ?? true,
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
      if (_readSessionRevision?.call() != revision) {
        throw const SessionExpiredFailure();
      }
      final now = _clock().toUtc();
      if (cached != null && shouldReplace?.call(fresh, cached.data) == false) {
        _onSynced?.call(cached.syncedAt);
        return cached.data;
      }
      await writeCache(fresh, now);
      _onSynced?.call(now);
      return fresh;
    } on SessionExpiredFailure {
      if (_readSessionRevision?.call() != revision) rethrow;
      _onSessionExpired?.call();
      if (cached != null) {
        _onSynced?.call(cached.syncedAt);
        return cached.data;
      }
      rethrow;
    } catch (_) {
      if (_readSessionRevision?.call() != revision) rethrow;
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
    bool Function(T data)? shouldCache,
  }) {
    if (!_inFlight.add(scope)) return;
    final startRevision = _readSessionRevision?.call();
    unawaited(() async {
      try {
        final fresh = await fetchRemote();
        if (_readSessionRevision != null &&
            _readSessionRevision() != startRevision) {
          return;
        }
        final now = _clock().toUtc();
        if (shouldCache == null || shouldCache(fresh)) {
          await writeCache(fresh, now);
          if (_readSessionRevision != null &&
              _readSessionRevision() != startRevision) {
            return;
          }
          _lastBackgroundRefreshAt[scope] = now;
          _onSynced?.call(now);
          _onBackgroundRefreshed?.call(scope);
        }
      } on SessionExpiredFailure {
        if (_readSessionRevision == null ||
            _readSessionRevision() == startRevision) {
          _onSessionExpired?.call();
        }
      } catch (_) {
        // Keep cached data silently on transient offline/network errors.
      } finally {
        _inFlight.remove(scope);
      }
    }());
  }

  Future<List<RoutineClass>?> _resolveCatalogRoutine({
    bool forceReload = false,
  }) async {
    try {
      final catalog = await _routineCatalog.loadCatalog(
        forceReload: forceReload,
      );
      if (catalog.departments.isEmpty) return null;
      // A saved section avoids a second secure-storage read during startup.
      final identity = _readIdentity?.call();
      if (identity != null && identity.isValid &&
          identity.studentId.trim() == _activeStudentId()) {
        final byIdentity = catalog.findRoutineForIdentity(
          identity,
          allGroups: true,
        );
        if (byIdentity != null && byIdentity.isNotEmpty) {
          return byIdentity;
        }
      }

      final cachedProfile = await _cache.readProfile(
        studentId: _activeStudentId(),
      );
      if (cachedProfile != null) {
        final byProfile = catalog.findRoutineForProfile(
          cachedProfile.data,
          allGroups: true,
        );
        if (byProfile != null && byProfile.isNotEmpty) {
          return byProfile;
        }
      }
    } catch (_) {}
    return null;
  }

  @override
  Future<StudentProfile> fetchProfile() => _fetchWithCache<StudentProfile>(
        scope: scopeProfile,
        readCache: () => _cache.readProfile(studentId: _activeStudentId()),
        fetchRemote: _remote.fetchProfile,
        writeCache: (data, syncedAt) => _cache.writeProfile(
          data,
          syncedAt: syncedAt,
          studentId: data.id.trim().isNotEmpty && data.id.trim() != 'N/A'
              ? data.id
              : _activeStudentId(),
        ),
      );

  @override
  Future<AcademicResults> fetchResults() => _fetchWithCache<AcademicResults>(
    scope: scopeResults,
    readCache: () => _cache.readResults(studentId: _activeStudentId()),
    fetchRemote: _remote.fetchResults,
    shouldReplace: (fresh, previous) =>
        fresh.semesters.isNotEmpty ||
        fresh.completedCredits > 0 ||
        fresh.cgpa > 0 ||
        (previous.semesters.isEmpty &&
            previous.completedCredits == 0 &&
            previous.cgpa == 0),
    writeCache: (data, syncedAt) => _cache.writeResults(
      data,
      syncedAt: syncedAt,
      studentId: _activeStudentId(),
    ),
  );

  @override
  Future<PaymentSummary> fetchPayments() => _fetchWithCache<PaymentSummary>(
    scope: scopePayments,
    readCache: () => _cache.readPayments(studentId: _activeStudentId()),
    fetchRemote: _remote.fetchPayments,
    shouldReplace: (fresh, previous) =>
        fresh.records.isNotEmpty ||
        fresh.totalDueBdt != 0 ||
        fresh.totalPaidThisYearBdt != 0 ||
        (previous.records.isEmpty &&
            previous.totalDueBdt == 0 &&
            previous.totalPaidThisYearBdt == 0),
    writeCache: (data, syncedAt) => _cache.writePayments(
      data,
      syncedAt: syncedAt,
      studentId: _activeStudentId(),
    ),
  );

  @override
  Future<List<RoutineClass>> fetchRoutine() async {
    final force = _consumeForceRefresh(scopeRoutine);
    // The published section takes precedence over older student snapshots.
    final published = await _resolveCatalogRoutine(forceReload: force);
    if (published != null) return published;
    final studentId = _activeStudentId();
    final cached = await _cache.readRoutine(studentId: studentId);
    final validCached =
        (cached != null && cached.data.isNotEmpty) ? cached : null;

    if (validCached != null && !force) {
      _onSynced?.call(validCached.syncedAt);
      if (_shouldRefreshInBackground(scopeRoutine, validCached.syncedAt)) {
        _scheduleBackgroundRefresh<List<RoutineClass>>(
          scope: scopeRoutine,
          fetchRemote: _remote.fetchRoutine,
          writeCache: (data, syncedAt) => _cache.writeRoutine(
            data,
            syncedAt: syncedAt,
            studentId: studentId,
          ),
          shouldCache: (slots) => slots.isNotEmpty,
        );
      }
      return validCached.data;
    }

    if (!_hasLiveToken()) {
      if (validCached != null) {
        _onSynced?.call(validCached.syncedAt);
        return validCached.data;
      }
      _onSessionExpired?.call();
      throw const SessionExpiredFailure(
        'Please sign in with your AUST IUMS account to sync live data.',
      );
    }

    try {
      final fresh = await _remote.fetchRoutine();
      if (fresh.isNotEmpty) {
        final now = _clock().toUtc();
        await _cache.writeRoutine(
          fresh,
          syncedAt: now,
          studentId: _activeStudentId() ?? studentId,
        );
        _onSynced?.call(now);
        return fresh;
      }

      final catalogSlots = await _resolveCatalogRoutine(forceReload: force);
      if (catalogSlots != null && catalogSlots.isNotEmpty) {
        return catalogSlots;
      }
      if (validCached != null) {
        _onSynced?.call(validCached.syncedAt);
        return validCached.data;
      }
      return fresh;
    } on SessionExpiredFailure {
      _onSessionExpired?.call();
      final catalogSlots = await _resolveCatalogRoutine(forceReload: force);
      if (catalogSlots != null && catalogSlots.isNotEmpty) {
        return catalogSlots;
      }
      if (validCached != null) {
        _onSynced?.call(validCached.syncedAt);
        return validCached.data;
      }
      rethrow;
    } catch (_) {
      final catalogSlots = await _resolveCatalogRoutine(forceReload: force);
      if (catalogSlots != null && catalogSlots.isNotEmpty) {
        return catalogSlots;
      }
      if (validCached != null) {
        _onSynced?.call(validCached.syncedAt);
        return validCached.data;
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
          shouldCache: (bytes) => bytes != null && bytes.isNotEmpty,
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
  Future<List<NoticeItem>> fetchNotices() async {
    final force = _consumeForceRefresh(scopeNotices);
    final rawCached = _readCachedNotices?.call() ?? const <NoticeItem>[];
    final cached = AustNoticeService.filterRecent(rawCached, _clock());
    if (cached.isNotEmpty && !force) {
      final now = _clock().toUtc();
      final lastAttempt = _lastBackgroundRefreshAt[scopeNotices];
      final lastSync = _readNoticesSyncedAt?.call();
      if ((lastAttempt == null ||
              now.difference(lastAttempt) >= _noticeRefreshCooldown) &&
          (lastSync == null ||
              now.difference(lastSync) >= _noticeRefreshCooldown)) {
        unawaited(_refreshNotices(cached, background: true));
      }
      return cached;
    }
    return _refreshNotices(cached, background: false);
  }

  Future<List<NoticeItem>> _refreshNotices(
    List<NoticeItem> cached, {
    required bool background,
  }) {
    return _noticeRefresh ??= _fetchAndCacheNotices(
      cached,
      background,
    ).whenComplete(() => _noticeRefresh = null);
  }

  Future<List<NoticeItem>> _fetchAndCacheNotices(
    List<NoticeItem> cached,
    bool background,
  ) async {
    final revision = _readSessionRevision?.call();
    _lastBackgroundRefreshAt[scopeNotices] = _clock().toUtc();
    try {
      final fresh = await _remote.fetchNotices();
      if (_readSessionRevision?.call() != revision) return const [];
      if (fresh.isEmpty && cached.isNotEmpty) return cached;
      if (fresh.isNotEmpty) {
        await _writeCachedNotices?.call(fresh, _clock().toUtc());
        if (background && _readSessionRevision?.call() == revision) {
          _onBackgroundRefreshed?.call(scopeNotices);
        }
      }
      return fresh;
    } catch (_) {
      if (cached.isNotEmpty) return cached;
      rethrow;
    }
  }
}
