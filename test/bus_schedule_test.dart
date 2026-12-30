import 'dart:convert';
import 'dart:io';

import 'package:aust_iums/core/notifications/exam_notification_service.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/features/bus/data/bus_reminders.dart';
import 'package:aust_iums/features/bus/domain/bus_timetable.dart';
import 'package:aust_iums/features/bus/presentation/bus_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final table = BusTimetable.decode(
    File('aust-iums-data/bus/timetable.json').readAsStringSync(),
  );

  test('matches stop aliases and excludes unknown outbound stops', () {
    expect(table.byId.length, 27);
    final banani = table.stop(BusDirection.fromCampus, 'Banani')!;
    expect(banani.services.map((bus) => bus.name), ['Korotoa', 'Tista']);
    expect(
      table.stop(BusDirection.fromCampus, 'Mirpur 10')!.services.single.name,
      'Modhumoti',
    );
    expect(
      table.search(BusDirection.toCampus, 'Kamlapur').single.stop,
      'Kamolapur',
    );
    expect(table.search(BusDirection.fromCampus, 'Uttara'), isEmpty);
    expect(table.byId[23]!.trips.map((trip) => trip.departure), [
      440,
      525,
      645,
      740,
      800,
      1095,
    ]);
  });

  test('uses Dhaka dates and skips past reminders', () {
    final now = DateTime.utc(2026, 12, 29, 7, 8);
    final bus = table.byId[17]!;
    expect(bus.countdown(bus.nextTrip(now)!, now), 'In 22 min');
    expect(bus.nextTrip(DateTime.utc(2026, 12, 29, 7, 30)), isNull);
    expect(
      dhakaDay(DateTime.utc(2026, 12, 29, 18)),
      DateTime.utc(2026, 12, 30),
    );

    final today = BusReminder(
      bus: bus,
      minute: 810,
      day: dhakaDay(now),
      frequent: true,
      weekdays: {},
    );
    expect(today.alarms(now).single.trigger, DateTime.utc(2026, 12, 29, 7, 15));

    final recurring = BusReminder(
      bus: bus,
      minute: 810,
      day: dhakaDay(now),
      frequent: true,
      weekdays: {DateTime.tuesday, DateTime.thursday},
    );
    final alarms = recurring.alarms(now);
    expect(alarms.length, 8);
    expect(alarms.map((alarm) => alarm.id).toSet().length, 8);
    expect(
      alarms.every((alarm) => alarm.trigger.isAfter(now) && alarm.weekly),
      isTrue,
    );
    expect(alarms[1].trigger, DateTime.utc(2026, 12, 31, 6, 30));
  });

  test('handles permission denial, schedules exact weekly alarms and removes only that reminder', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    const channel = MethodChannel('dexterous.com/flutter/local_notifications');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final requests = <int, Map<String, Object?>>{};
    var permission = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'initialize':
          return true;
        case 'requestNotificationsPermission':
          return permission;
        case 'canScheduleExactNotifications':
          return true;
        case 'pendingNotificationRequests':
          return requests.values.toList();
        case 'zonedSchedule':
          final args = Map<String, Object?>.from(call.arguments as Map);
          requests[args['id'] as int] = args;
        case 'cancel':
          requests.remove((call.arguments as Map)['id']);
      }
      return null;
    });
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(channel, null);
    });
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = BusReminderStore(prefs, ExamNotificationService());
    final bus = table.byId[17]!;
    final date = dhakaDay(DateTime.now());
    BusReminder reminder(int weekday) => BusReminder(
      bus: bus,
      minute: 810,
      day: date,
      frequent: true,
      weekdays: {weekday},
    );

    expect(
      await store.change(table, reminder(DateTime.monday)),
      BusReminderResult.notificationsDenied,
    );
    expect(requests, isEmpty);
    permission = true;
    expect(
      await store.change(table, reminder(DateTime.monday)),
      BusReminderResult.saved,
    );
    expect(requests.length, 4);
    expect(
      requests.values.every((item) => item['payload'] == 'bus:17:810'),
      isTrue,
    );
    final data = jsonDecode(
      File('aust-iums-data/bus/timetable.json').readAsStringSync(),
    ) as List;
    data[17]['times'][0][0] = 815;
    final retimed = BusTimetable.decode(jsonEncode(data));
    await store.reconcile(retimed);
    expect(store.read(retimed, DateTime.now()).single.minute, 815);
    expect(
      requests.values.every((item) => item['payload'] == 'bus:17:815'),
      isTrue,
    );
    await store.reconcile(table);
    expect(store.read(table, DateTime.now()).single.minute, 810);
    final original = requests.keys.toSet();
    final revised = reminder(DateTime.tuesday);
    expect(await store.change(table, revised), BusReminderResult.saved);
    expect(requests.keys.toSet().intersection(original), isEmpty);
    expect(store.read(table, DateTime.now()).single.weekdays, {
      DateTime.tuesday,
    });
    expect(
      await store.change(table, revised, remove: true),
      BusReminderResult.saved,
    );
    expect(requests, isEmpty);
    expect(store.read(table, DateTime.now()), isEmpty);
  });

  testWidgets(
    'searches downloaded destinations, opens route, edits departure reminder',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [busTimetableProvider.overrideWith((ref) => table)],
          child: MaterialApp(theme: AppTheme.light, home: const BusScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('From campus'), findsOneWidget);
      expect(find.text('Next departures'), findsNothing);
      expect(find.text('Scheduled'), findsNothing);
      await tester.tap(find.text('Kothay Jaben?'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Uttara');
      await tester.pumpAndSettle();
      expect(find.text('No listed stop found'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Ban');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Banani'));
      await tester.pumpAndSettle();
      expect(find.text('2 buses to Banani'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Find a destination'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Ban',
      );
      await tester.tap(find.widgetWithText(ListTile, 'Banani'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Find a destination'), findsOneWidget);

      await tester.tap(find.widgetWithText(ListTile, 'Banani'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Clear stop'));
      await tester.pumpAndSettle();
      expect(find.text('From campus'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);

      await tester.tap(find.text('Kothay Jaben?'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Banani');
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('2 buses to Banani'), findsOneWidget);
      await tester.tap(find.text('Korotoa'));
      await tester.pumpAndSettle();
      expect(find.text('Your stop'), findsOneWidget);
      await tester.tap(find.text('Remind me for 1:30 PM'));
      await tester.pumpAndSettle();
      expect(find.text('Departure reminder'), findsOneWidget);
      await tester.tap(find.text('Every 15 minutes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tu'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Weekly on Tu.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
