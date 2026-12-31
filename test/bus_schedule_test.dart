import 'dart:convert';
import 'dart:io';

import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/network/iums_api_client.dart';
import 'package:aust_iums/core/notifications/exam_notification_service.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/features/bus/data/bus_reminder_api.dart';
import 'package:aust_iums/features/bus/data/bus_reminders.dart';
import 'package:aust_iums/features/bus/domain/bus_timetable.dart';
import 'package:aust_iums/features/bus/presentation/bus_screen.dart';
import 'package:dio/dio.dart';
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

    // An upgraded install starts with two existing, device-only reminders.
    final shuttle = table.byId[23]!;
    final second = BusReminder(
      bus: shuttle,
      minute: shuttle.trips.first.departure,
      day: date,
      frequent: false,
      weekdays: const {DateTime.thursday},
    );
    expect(await store.change(table, revised), BusReminderResult.saved);
    expect(await store.change(table, second), BusReminderResult.saved);
    final cloud = <String, Object?>{};
    Future<BusReminderEntries> exchange(
      BusReminderEntries legacy,
      BusReminderEntries changes,
    ) async {
      final merged = {...legacy, ...cloud, ...changes};
      cloud
        ..clear()
        ..addAll(merged);
      return {...cloud}..removeWhere((_, item) => item == null);
    }

    BusReminderStore accountStore(SharedPreferences storage, String account) =>
        BusReminderStore(
          storage,
          ExamNotificationService(),
          account: account,
          legacyOwner: () => 'student-a',
        );
    final upgraded = accountStore(prefs, 'student-a');
    await upgraded.prepareAccount();
    expect(upgraded.read(table, DateTime.now()), hasLength(2));
    expect(
      accountStore(prefs, 'student-b').read(table, DateTime.now()),
      isEmpty,
    );
    expect(await upgraded.syncCloud(exchange), isFalse);
    expect(cloud, hasLength(2));

    SharedPreferences.setMockInitialValues({});
    requests.clear();
    final cleanPrefs = await SharedPreferences.getInstance();
    final reinstalled = accountStore(cleanPrefs, 'student-a');
    expect(reinstalled.read(table, DateTime.now()), isEmpty);
    expect(await reinstalled.syncCloud(exchange), isTrue);
    expect(reinstalled.read(table, DateTime.now()), hasLength(2));
    await reinstalled.reconcile(table);
    expect(requests.values.map((item) => item['payload']).toSet(), {
      'bus:${revised.key}',
      'bus:${second.key}',
    });

    // A failed sync preserves a local deletion for a later attempt.
    expect(
      await reinstalled.change(table, revised, remove: true),
      BusReminderResult.saved,
    );
    expect(
      await reinstalled.syncCloud((_, _) async => throw StateError('offline')),
      isNull,
    );
    final reopened = accountStore(cleanPrefs, 'student-a');
    expect(reopened.read(table, DateTime.now()).single.key, second.key);
    expect(await reopened.syncCloud(exchange), isFalse);
    expect(cloud[revised.syncKey], isNull);
    expect(await upgraded.syncCloud(exchange), isTrue);
    expect(upgraded.read(table, DateTime.now()).single.key, second.key);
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

  test(
    'busReminderCloudSyncProvider recovers from missing token via silentLogin',
    () async {
      SharedPreferences.setMockInitialValues({});
      final sp = await SharedPreferences.getInstance();
      final prefs = AppPreferences(sp);
      await prefs.setIsSignedIn(true);
      await prefs.setIsDemoMode(false);
      await prefs.setLastStudentId('20230104088');
      final client = _FakeIumsApiClient(
        initialAccessToken: null,
        nextToken: 'fresh-token',
      );
      final api = _FakeBusReminderApi((account, token, legacy, changes) async {
        expect(account, '20230104088');
        expect(token, 'fresh-token');
        return {};
      });
      final container = ProviderContainer(
        overrides: [
          appPreferencesProvider.overrideWithValue(prefs),
          iumsApiClientProvider.overrideWithValue(client),
          busReminderApiProvider.overrideWithValue(api),
          appSessionProvider.overrideWith(
            () => _SignedInSessionNotifier('20230104088', live: false),
          ),
        ],
      );
      addTearDown(container.dispose);

      final synced = await container.read(busReminderCloudSyncProvider.future);
      expect(synced, isTrue);
      expect(client.silentLoginCalls, 1);
      expect(api.tokensUsed, ['fresh-token']);
    },
  );

  test(
    'busReminderCloudSyncProvider refreshes token on 401 and retries exchange',
    () async {
      SharedPreferences.setMockInitialValues({});
      final sp = await SharedPreferences.getInstance();
      final prefs = AppPreferences(sp);
      await prefs.setIsSignedIn(true);
      await prefs.setIsDemoMode(false);
      await prefs.setLastStudentId('20230104088');
      final client = _FakeIumsApiClient(
        initialAccessToken: 'expired-token',
        nextToken: 'refreshed-token',
      );
      final api = _FakeBusReminderApi((account, token, legacy, changes) async {
        if (token == 'expired-token') {
          final req = RequestOptions(path: '/bus-reminders');
          throw DioException(
            requestOptions: req,
            response: Response(requestOptions: req, statusCode: 401),
            type: DioExceptionType.badResponse,
          );
        }
        expect(token, 'refreshed-token');
        return {};
      });
      final container = ProviderContainer(
        overrides: [
          appPreferencesProvider.overrideWithValue(prefs),
          iumsApiClientProvider.overrideWithValue(client),
          busReminderApiProvider.overrideWithValue(api),
          appSessionProvider.overrideWith(
            () => _SignedInSessionNotifier('20230104088', live: true),
          ),
        ],
      );
      addTearDown(container.dispose);

      final synced = await container.read(busReminderCloudSyncProvider.future);
      expect(synced, isTrue);
      expect(client.silentLoginCalls, 1);
      expect(api.tokensUsed, ['expired-token', 'refreshed-token']);
    },
  );

  test(
    'legacy migration normalizes to 6-field Worker schema and skips corrupt items',
    () async {
      final nonMidnight =
          DateTime.utc(2026, 12, 31, 14, 30).millisecondsSinceEpoch;
      final expectedDay =
          DateTime.utc(2026, 12, 31).millisecondsSinceEpoch;
      SharedPreferences.setMockInitialValues({
        AppPreferences.busRemindersKey: [
          jsonEncode({
            'bus': 17,
            'trip': '810',
            'minute': 810,
            'day': nonMidnight,
            'frequent': true,
            'weekdays': [4, 1, 4, 9, 'bad'],
            'extraField': 'drop-me',
          }),
          jsonEncode({
            'bus': 17,
            'trip': 'bad trip!',
            'minute': 810,
            'day': expectedDay,
            'frequent': false,
            'weekdays': [1],
          }),
          jsonEncode({
            'bus': 100000,
            'minute': 810,
            'day': expectedDay,
            'frequent': false,
            'weekdays': [],
          }),
          '{not-json',
        ],
        '${AppPreferences.busRemindersKey}:corrupt-user': '{broken',
      });
      final sp = await SharedPreferences.getInstance();
      final store = BusReminderStore(
        sp,
        ExamNotificationService(),
        account: 'student-a',
        legacyOwner: () => 'student-a',
      );
      BusReminderEntries? sentLegacy;
      await store.syncCloud((legacy, changes) async {
        sentLegacy = legacy;
        return {};
      });
      expect(sentLegacy, {
        '17:810': {
          'bus': 17,
          'trip': '810',
          'minute': 810,
          'day': expectedDay,
          'frequent': true,
          'weekdays': [1, 4],
        },
      });
      final corruptStore = BusReminderStore(
        sp,
        ExamNotificationService(),
        account: 'corrupt-user',
      );
      expect(corruptStore.read(table, DateTime.utc(2026, 12, 31)), isEmpty);
    },
  );
}

class _SignedInSessionNotifier extends AppSessionNotifier {
  _SignedInSessionNotifier(this._studentId, {required this._live});
  final String _studentId;
  final bool _live;

  @override
  AppSessionState build() => AppSessionState(
    authMode: _live ? AuthMode.livePortalSession : AuthMode.cachedSession,
    studentId: _studentId,
    sessionRevision: 1,
  );
}

class _FakeIumsApiClient extends IumsApiClient {
  _FakeIumsApiClient({
    required super.initialAccessToken,
    required this.nextToken,
  });

  final String nextToken;
  int silentLoginCalls = 0;

  @override
  Future<bool> silentLogin({
    String? studentId,
    String? password,
    bool ignorePaused = false,
  }) async {
    silentLoginCalls++;
    setAccessToken(nextToken);
    return true;
  }
}

class _FakeBusReminderApi extends BusReminderApi {
  _FakeBusReminderApi(this._handler);

  final Future<BusReminderEntries> Function(
    String account,
    String token,
    BusReminderEntries legacy,
    BusReminderEntries changes,
  ) _handler;
  final tokensUsed = <String>[];

  @override
  Future<BusReminderEntries> exchange(
    String account,
    String token,
    BusReminderEntries legacy,
    BusReminderEntries changes,
  ) {
    tokensUsed.add(token);
    return _handler(account, token, legacy, changes);
  }
}
