import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../app/providers.dart';
import '../../../core/notifications/exam_notification_service.dart';
import '../../../core/notifications/notification_channels.dart';
import '../../../core/storage/app_preferences.dart';
import '../../shared/data/demo_iums_repository.dart';
import '../domain/bus_timetable.dart';
import 'bus_reminder_api.dart';

final busTimetableProvider = FutureProvider<BusTimetable>((ref) async {
  ref.watch(remoteDataRevisionProvider);
  try {
    return await ref.watch(dataManifestServiceProvider).loadBusTimetable();
  } on FormatException {
    if (ref.watch(appSessionProvider.select((s) => s.isDemo))) {
      return DemoIumsRepository.demoBusTimetable();
    }
    rethrow;
  }
});

final _busReminderAccountProvider = Provider<String?>((ref) {
  final session = ref.watch(appSessionProvider);
  if (!session.isAuthenticated || session.isDemo) return null;
  return BusReminderStore.accountId(session.identity?.studentId) ??
      BusReminderStore.accountId(session.studentId);
});

final Provider<BusReminderStore> busReminderStoreProvider = Provider((ref) {
  final account = ref.watch(_busReminderAccountProvider);
  final demo = ref.watch(appSessionProvider.select((s) => s.isDemo));
  final prefs = ref.watch(appPreferencesProvider);
  var disposed = false;
  ref.onDispose(() => disposed = true);
  return BusReminderStore(
    prefs?.rawPreferences,
    ref.watch(examNotificationServiceProvider),
    account: demo ? '@demo' : account,
    legacyOwner: () =>
        BusReminderStore.accountId(prefs?.firebaseUidOwnerStudentId) ??
        BusReminderStore.accountId(prefs?.noticeAccount),
    isActive: () =>
        !disposed &&
        prefs?.isSignedIn == true &&
        (demo
            ? prefs!.isDemoMode
            : !prefs!.isDemoMode &&
                  account != null &&
                  BusReminderStore.accountId(prefs.noticeAccount) == account),
    onEdit: () {
      if (!disposed && !demo) ref.invalidate(busReminderCloudSyncProvider);
    },
    onRestore: () {
      if (disposed) return;
      ref.invalidate(busRemindersProvider);
      ref.invalidate(busReminderAlarmReconcileProvider);
    },
  );
});

final busRemindersProvider = FutureProvider<List<BusReminder>>((ref) async {
  final store = ref.watch(busReminderStoreProvider);
  final timetable = await ref.watch(busTimetableProvider.future);
  return store.read(timetable, DateTime.now());
});

final busReminderApiProvider = Provider<BusReminderApi?>((ref) => null);

final FutureProvider<bool?> busReminderCloudSyncProvider = FutureProvider((
  ref,
) async {
  final account = ref.watch(_busReminderAccountProvider);
  if (account == null) return null;
  final store = ref.watch(busReminderStoreProvider);
  ref.watch(iumsSessionStateProvider);
  ref.watch(
    appSessionProvider.select(
      (s) => (s.hasLiveIumsSession, s.sessionRevision),
    ),
  );
  final client = ref.watch(iumsApiClientProvider);
  final api = ref.watch(busReminderApiProvider);
  Timer? retry;
  var disposed = false;
  ref.onDispose(() {
    disposed = true;
    retry?.cancel();
  });
  await store.prepareAccount();
  if (disposed || api == null) return null;
  var token = client.accessToken?.trim() ?? '';
  if (token.isEmpty) {
    if (await client.silentLogin()) {
      token = client.accessToken?.trim() ?? '';
    }
    if (disposed) return null;
  }
  if (token.isEmpty) {
    return store.hasUnsyncedChanges ? false : null;
  }
  final result = await store.syncCloud((legacy, changes) async {
    var activeToken = token;
    if (disposed || (client.accessToken?.trim() ?? '') != activeToken) {
      throw StateError('Bus reminder session changed');
    }
    try {
      return await api.exchange(account, activeToken, legacy, changes);
    } on DioException catch (e) {
      if (e.response?.statusCode == 401 &&
          !disposed &&
          await client.silentLogin()) {
        final refreshed = client.accessToken?.trim() ?? '';
        if (!disposed && refreshed.isNotEmpty && refreshed != activeToken) {
          activeToken = refreshed;
          return await api.exchange(account, activeToken, legacy, changes);
        }
      }
      rethrow;
    }
  });
  if (disposed) return null;
  if (result == null) {
    retry = Timer(const Duration(seconds: 45), ref.invalidateSelf);
    return false;
  }
  return true;
});

final busReminderAlarmReconcileProvider = FutureProvider<void>((ref) async {
  if (ref.watch(_busReminderAccountProvider) == null) return;
  final store = ref.watch(busReminderStoreProvider);
  var disposed = false;
  ref.onDispose(() => disposed = true);
  try {
    final timetable = await ref.watch(busTimetableProvider.future);
    if (!disposed) await store.reconcile(timetable);
  } on FormatException {
    // The timetable will be loaded again when a schedule becomes available.
  }
});

enum BusReminderResult {
  saved,
  expired,
  unsupported,
  notificationsDenied,
  exactAlarmsDenied,
  failed,
}

class BusReminder {
  BusReminder({
    required this.bus,
    required this.minute,
    required this.day,
    required this.frequent,
    required Set<int> weekdays,
  }) : weekdays = Set.unmodifiable(weekdays);

  final BusService bus;
  final int minute;
  final DateTime day;
  final bool frequent;
  final Set<int> weekdays;
  String get key => '${bus.id}:$minute';
  String get tripId =>
      bus.trips.where((t) => t.departure == minute).firstOrNull?.id ??
      minute.toString();
  String get syncKey => '${bus.id}:$tripId';

  List<BusAlarm> alarms(DateTime now) {
    final leads = frequent ? const [60, 45, 30, 15] : const [15];
    final today = dhakaDay(now);
    final alarms = <BusAlarm>[];
    for (final weekday
        in weekdays.isEmpty ? [0] : (weekdays.toList()..sort())) {
      final departureDay = weekday == 0
          ? day
          : today.add(Duration(days: (weekday - today.weekday) % 7));
      for (final lead in leads) {
        var trigger = departureInstant(
          departureDay,
          minute,
        ).subtract(Duration(minutes: lead));
        if (!trigger.isAfter(now)) {
          if (weekday == 0) continue;
          trigger = trigger.add(const Duration(days: 7));
        }
        // Separate from payment, exam, and club IDs. Four leads per weekday
        // (0 means one-time) and 1,440 possible departures per service.
        final id =
            100000000 +
            bus.id * 46080 +
            minute * 32 +
            weekday * 4 +
            (lead ~/ 15 - 1);
        alarms.add(BusAlarm(id, lead, trigger, weekly: weekday != 0));
      }
    }
    return alarms..sort((a, b) => a.trigger.compareTo(b.trigger));
  }

  Map<String, Object> toJson() => {
    'bus': bus.id,
    'trip': tripId,
    'minute': minute,
    'day': day.millisecondsSinceEpoch,
    'frequent': frequent,
    'weekdays': weekdays.toList()..sort(),
  };
}

class BusAlarm {
  const BusAlarm(this.id, this.lead, this.trigger, {required this.weekly});
  final int id;
  final int lead;
  final DateTime trigger;
  final bool weekly;
}

class BusReminderStore {
  BusReminderStore(
    this._prefs,
    this._notifications, {
    this.account,
    this._legacyOwner,
    this._isActive,
    this._onEdit,
    this._onRestore,
  });

  final SharedPreferences? _prefs;
  final ExamNotificationService _notifications;
  final String? account;
  final String? Function()? _legacyOwner;
  final bool Function()? _isActive;
  final void Function()? _onEdit;
  final void Function()? _onRestore;
  Future<void> _queue = Future.value();
  Future<bool?> _cloudQueue = Future.value();

  static String? accountId(String? raw) =>
      normalizeStudentAccountId(raw)?.toLowerCase();

  bool get _active => _isActive?.call() ?? true;
  String get _accountKey => '${AppPreferences.busRemindersKey}:$account';
  bool get hasUnsyncedChanges {
    if (!_active || account == null) return false;
    final state = _readAccount();
    return state.pending.isNotEmpty || state.legacy.isNotEmpty;
  }

  static final _tripPattern = RegExp(r'^[a-zA-Z0-9_-]{1,48}$');

  BusReminderEntries _readLegacy() {
    final reminders = <String, Object?>{};
    for (final raw
        in _prefs?.getStringList(AppPreferences.busRemindersKey) ?? []) {
      try {
        final item = jsonDecode(raw) as Map<String, dynamic>;
        final bus = item['bus'];
        final minute = item['minute'];
        final day = item['day'];
        final frequent = item['frequent'];
        final rawWeekdays = item['weekdays'];
        if (bus is! int ||
            bus < 0 ||
            bus > 99999 ||
            minute is! int ||
            minute < 0 ||
            minute >= 1440 ||
            day is! int ||
            day < 0 ||
            day > 4102444800000 ||
            frequent is! bool ||
            rawWeekdays is! List) {
          continue;
        }
        final trip = item['trip'] ?? minute.toString();
        if (trip is! String || !_tripPattern.hasMatch(trip)) continue;
        final normalizedDay = day - (day % Duration.millisecondsPerDay);
        final normalizedWeekdays = rawWeekdays
            .whereType<int>()
            .where((w) => w >= 1 && w <= 7)
            .toSet()
            .toList()
          ..sort();
        reminders['$bus:$trip'] = {
          'bus': bus,
          'trip': trip,
          'minute': minute,
          'day': normalizedDay,
          'frequent': frequent,
          'weekdays': normalizedWeekdays,
        };
      } on FormatException {
        continue;
      } on TypeError {
        continue;
      }
    }
    return reminders;
  }

  _BusReminderCache _readAccount() {
    final raw = _prefs?.getString(_accountKey);
    if (raw != null) {
      try {
        return _BusReminderCache.decode(raw);
      } on FormatException {
        return _BusReminderCache({}, {}, {});
      } on TypeError {
        return _BusReminderCache({}, {}, {});
      }
    }
    final legacy = _legacyOwner?.call() == account
        ? _readLegacy()
        : <String, Object?>{};
    return _BusReminderCache({...legacy}, {}, legacy);
  }

  Future<void> _writeAccount(_BusReminderCache cache) async {
    if (!await _prefs!.setString(_accountKey, cache.encode())) {
      await _prefs.reload();
      throw StateError('Could not persist bus reminders');
    }
  }

  Future<T> _serialize<T>(Future<T> Function() task) {
    final operation = _queue.then((_) => task());
    _queue = operation.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return operation;
  }

  Future<void> prepareAccount() => _serialize(() async {
    if (!_active ||
        account == null ||
        _prefs == null ||
        _prefs.containsKey(_accountKey)) {
      return;
    }
    final cache = _readAccount();
    if (cache.legacy.isNotEmpty) await _writeAccount(cache);
  });

  /// Returns null on an unavailable sync and true when the local list changed.
  Future<bool?> syncCloud(BusReminderExchange exchange) {
    return _cloudQueue = _cloudQueue.then((_) async {
      if (!_active || account == null || _prefs == null) return null;
      try {
        final sent = await _serialize(() async => _readAccount());
        if (!_active) return null;
        final remote = await exchange(sent.legacy, sent.pending);
        return await _serialize(() async {
          if (!_active) return null;
          final latest = _readAccount();
          final pending = {...latest.pending};
          for (final entry in sent.pending.entries) {
            // An edit made during the request belongs to the next exchange.
            if (jsonEncode(pending[entry.key]) == jsonEncode(entry.value)) {
              pending.remove(entry.key);
            }
          }
          final items = {...remote, ...pending}
            ..removeWhere((_, value) => value == null);
          final changed = !mapEquals(
            items.map((key, value) => MapEntry(key, jsonEncode(value))),
            latest.items.map((key, value) => MapEntry(key, jsonEncode(value))),
          );
          if (changed || sent.pending.isNotEmpty || sent.legacy.isNotEmpty) {
            await _writeAccount(_BusReminderCache(items, pending, {}));
          }
          if (changed && _active) _onRestore?.call();
          return changed;
        });
      } catch (_) {
        // Keep local preferences and unsent edits for the next login or retry.
        return null;
      }
    });
  }

  String _payload(BusReminder reminder) => 'bus:${reminder.key}';

  bool get _supported =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      _prefs != null;

  List<BusReminder> read(BusTimetable timetable, DateTime now) {
    if (!_active) return [];
    final items = account == null ? _readLegacy() : _readAccount().items;
    final result = <BusReminder>[];
    for (final item in items.values) {
      try {
        final json = item as Map<String, dynamic>;
        final bus = timetable.byId[json['bus']];
        if (bus == null) continue;
        final oldMinute = json['minute'] as int;
        // Seed trip IDs match the original minutes, including legacy alarms.
        final id = json['trip'] ?? oldMinute.toString();
        final trip = bus.trips
            .where(
              (t) => t.id == id || (t.id == null && t.departure == oldMinute),
            )
            .firstOrNull;
        if (trip == null) continue;
        final minute = trip.departure;
        final day = DateTime.fromMillisecondsSinceEpoch(
          json['day'] as int,
          isUtc: true,
        );
        final weekdays = (json['weekdays'] as List)
            .whereType<int>()
            .where((day) => day >= 1 && day <= 7)
            .toSet();
        if (weekdays.isEmpty && !departureInstant(day, minute).isAfter(now)) {
          continue;
        }
        result.add(
          BusReminder(
            bus: bus,
            minute: minute,
            day: day,
            frequent: json['frequent'] as bool,
            weekdays: weekdays,
          ),
        );
      } on FormatException {
        continue;
      } on TypeError {
        continue;
      }
    }
    return result;
  }

  Future<void> reconcile(BusTimetable timetable) {
    if (!_supported) return Future.value();
    return _serialize(() async {
      final prefs = _prefs!;
      await prefs.reload();
      if (!_active) return;
      final now = DateTime.now();
      final saved = read(timetable, now);
      await _notifications.initialize();
      final plugin = _notifications.plugin;
      final pending = (await plugin.pendingNotificationRequests()).where(
        (n) => n.payload?.startsWith('bus:') == true,
      );
      final desired = <int>{};
      for (final reminder in saved) {
        for (final alarm in reminder.alarms(now)) {
          desired.add(alarm.id);
        }
      }
      for (final old in pending) {
        if (!desired.contains(old.id)) await plugin.cancel(old.id);
      }
      if (desired.isEmpty ||
          await _notifications.areNotificationsEnabled() == false) {
        return;
      }
      for (final reminder in saved) {
        for (final alarm in reminder.alarms(now)) {
          if (!_active) return;
          await _schedule(reminder, alarm);
          if (!_active) await plugin.cancel(alarm.id);
        }
      }
    }).catchError((Object _) {
      // Keep preferences on permission failures and retry on the next launch.
    });
  }

  Future<BusReminderResult> change(
    BusTimetable timetable,
    BusReminder reminder, {
    bool remove = false,
  }) {
    return _serialize(() => _change(timetable, reminder, remove));
  }

  Future<BusReminderResult> _change(
    BusTimetable timetable,
    BusReminder reminder,
    bool remove,
  ) async {
    if (!_supported) return BusReminderResult.unsupported;
    if (!_active) return BusReminderResult.failed;
    final plugin = _notifications.plugin;
    final added = <int>[];
    final removed = <int>{};
    BusReminder? previous;
    try {
      await _notifications.initialize();
      if (!remove) {
        if (reminder.alarms(DateTime.now()).isEmpty) {
          return BusReminderResult.expired;
        }
        if (!await _notifications.requestPermission()) {
          return BusReminderResult.notificationsDenied;
        }
        final android = plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        if (android == null) return BusReminderResult.unsupported;
        if (await android.canScheduleExactNotifications() != true) {
          await android.requestExactAlarmsPermission();
          if (await android.canScheduleExactNotifications() != true) {
            return BusReminderResult.exactAlarmsDenied;
          }
        }
      }
      final now = DateTime.now();
      final alarms = remove ? <BusAlarm>[] : reminder.alarms(now);
      if (!remove && alarms.isEmpty) return BusReminderResult.expired;
      if (!_active) return BusReminderResult.failed;
      final saved = read(timetable, now);
      previous = saved.where((item) => item.key == reminder.key).firstOrNull;
      final pending = (await plugin.pendingNotificationRequests())
          .where((item) => item.payload == _payload(reminder))
          .map((item) => item.id)
          .toSet();
      for (final alarm in alarms) {
        if (!_active) throw StateError('Bus reminder account changed');
        if (pending.contains(alarm.id) && previous?.day == reminder.day) {
          continue;
        }
        await _schedule(reminder, alarm);
        added.add(alarm.id);
      }
      final desired = alarms.map((alarm) => alarm.id).toSet();
      for (final id in pending.difference(desired)) {
        await plugin.cancel(id);
        removed.add(id);
      }
      if (!_active) throw StateError('Bus reminder account changed');
      final key = reminder.syncKey;
      final item = remove ? null : reminder.toJson();
      if (account == null) {
        final items = _readLegacy()..[key] = item;
        if (!await _prefs!.setStringList(
          AppPreferences.busRemindersKey,
          items.values.whereType<Map>().map(jsonEncode).toList(),
        )) {
          throw StateError('Could not persist bus reminders');
        }
      } else {
        final cache = _readAccount();
        if (account != '@demo') cache.pending[key] = item;
        if (item == null) {
          cache.items.remove(key);
        } else {
          cache.items[key] = item;
        }
        await _writeAccount(cache);
        _onEdit?.call();
      }
      return BusReminderResult.saved;
    } catch (_) {
      // Restore the previous schedule if Android or storage rejects an edit.
      try {
        for (final id in added) {
          await plugin.cancel(id);
        }
        if (previous != null && _active) {
          for (final alarm in previous.alarms(DateTime.now())) {
            if (added.contains(alarm.id) || removed.contains(alarm.id)) {
              await _schedule(previous, alarm);
            }
          }
        }
      } catch (_) {
        // The OS may have revoked scheduling access during the operation.
      }
      return BusReminderResult.failed;
    }
  }

  Future<void> _schedule(BusReminder reminder, BusAlarm alarm) {
    const channel = NotificationChannels.buses;
    return _notifications.plugin.zonedSchedule(
      alarm.id,
      '${reminder.bus.name} departs in ${alarm.lead} min',
      'From ${reminder.bus.origin} at ${busTime(reminder.minute)} Dhaka time',
      tz.TZDateTime.from(alarm.trigger, tz.UTC),
      NotificationDetails(
        android: AndroidNotificationDetails(
          NotificationChannels.busesId,
          channel.name,
          channelDescription: channel.description,
          importance: Importance.high,
          priority: Priority.high,
          icon: ExamNotificationService.smallIconName,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: alarm.weekly
          ? DateTimeComponents.dayOfWeekAndTime
          : null,
      payload: _payload(reminder),
    );
  }
}

class _BusReminderCache {
  _BusReminderCache(this.items, this.pending, this.legacy);

  factory _BusReminderCache.decode(String raw) {
    final data = jsonDecode(raw) as Map<String, dynamic>;
    return _BusReminderCache(
      data['items'] as Map<String, dynamic>,
      data['pending'] as Map<String, dynamic>,
      data['legacy'] as Map<String, dynamic>,
    );
  }

  final BusReminderEntries items;
  final BusReminderEntries pending;
  final BusReminderEntries legacy;

  String encode() =>
      jsonEncode({'items': items, 'pending': pending, 'legacy': legacy});
}
