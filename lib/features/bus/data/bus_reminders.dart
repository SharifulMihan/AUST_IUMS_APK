import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../app/providers.dart';
import '../../../core/notifications/exam_notification_service.dart';
import '../../../core/notifications/notification_channels.dart';
import '../../../core/storage/app_preferences.dart';
import '../domain/bus_timetable.dart';

final busTimetableProvider = FutureProvider<BusTimetable>((ref) async {
  ref.watch(remoteDataRevisionProvider);
  return ref.watch(dataManifestServiceProvider).loadBusTimetable();
});

final busReminderStoreProvider = Provider<BusReminderStore>((ref) {
  return BusReminderStore(
    ref.watch(appPreferencesProvider)?.rawPreferences,
    ref.watch(examNotificationServiceProvider),
  );
});

final busRemindersProvider = FutureProvider<List<BusReminder>>((ref) async {
  final timetable = await ref.watch(busTimetableProvider.future);
  return ref.watch(busReminderStoreProvider).read(timetable, DateTime.now());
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
    'minute': minute,
    'trip':
        bus.trips.where((t) => t.departure == minute).firstOrNull?.id ??
        minute.toString(),
    'day': day.millisecondsSinceEpoch,
    'frequent': frequent,
    'weekdays': weekdays.toList(),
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
  BusReminderStore(this._prefs, this._notifications);

  final SharedPreferences? _prefs;
  final ExamNotificationService _notifications;
  Future<void> _queue = Future.value();

  String _payload(BusReminder reminder) => 'bus:${reminder.key}';

  bool get _supported =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      _prefs != null;

  List<BusReminder> read(BusTimetable timetable, DateTime now) {
    final result = <BusReminder>[];
    for (final raw
        in _prefs?.getStringList(AppPreferences.busRemindersKey) ?? []) {
      try {
        final json = jsonDecode(raw) as Map<String, dynamic>;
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
    _queue = _queue
        .then((_) async {
          final prefs = _prefs!;
          await prefs.reload();
          if ((prefs.getStringList(AppPreferences.busRemindersKey) ?? [])
              .isEmpty) {
            return;
          }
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
          for (final reminder in saved) {
            for (final alarm in reminder.alarms(now)) {
              await _schedule(reminder, alarm);
            }
          }
          await prefs.setStringList(
            AppPreferences.busRemindersKey,
            saved.map((r) => jsonEncode(r.toJson())).toList(),
          );
        })
        .catchError((Object _) {
          // Keep preferences on permission failures and retry on the next launch.
        });
    return _queue;
  }

  Future<BusReminderResult> change(
    BusTimetable timetable,
    BusReminder reminder, {
    bool remove = false,
  }) {
    final operation = _queue.then((_) => _change(timetable, reminder, remove));
    _queue = operation.then<void>((_) {});
    return operation;
  }

  Future<BusReminderResult> _change(
    BusTimetable timetable,
    BusReminder reminder,
    bool remove,
  ) async {
    if (!_supported) return BusReminderResult.unsupported;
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
      final saved = read(timetable, now);
      previous = saved.where((item) => item.key == reminder.key).firstOrNull;
      final pending = (await plugin.pendingNotificationRequests())
          .where((item) => item.payload == _payload(reminder))
          .map((item) => item.id)
          .toSet();
      for (final alarm in alarms) {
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
      saved.removeWhere((item) => item.key == reminder.key);
      if (!remove) saved.add(reminder);
      if (!await _prefs!.setStringList(
        AppPreferences.busRemindersKey,
        saved.map((item) => jsonEncode(item.toJson())).toList(),
      )) {
        throw StateError('Could not persist bus reminders');
      }
      return BusReminderResult.saved;
    } catch (_) {
      // Restore the previous schedule if Android or storage rejects an edit.
      try {
        for (final id in added) {
          await plugin.cancel(id);
        }
        if (previous != null) {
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
