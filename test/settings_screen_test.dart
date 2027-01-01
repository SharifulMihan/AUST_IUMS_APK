import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/core/storage/secure_credential_store.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/features/settings/presentation/settings_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _InMemoryCredentialStore extends SecureCredentialStore {
  _InMemoryCredentialStore() : super();

  StoredCredentials? savedCredentials;
  String? savedToken;
  String? savedRawTokenJson;

  @override
  Future<void> saveCredentials({
    required String studentId,
    required String password,
  }) async {
    savedCredentials = StoredCredentials(
      studentId: studentId,
      password: password,
    );
  }

  @override
  Future<StoredCredentials?> readCredentials() async => savedCredentials;

  @override
  Future<void> clearCredentials() async {
    savedCredentials = null;
  }

  @override
  Future<void> saveSessionToken({
    required String accessToken,
    String? rawTokenJson,
  }) async {
    savedToken = accessToken;
    savedRawTokenJson = rawTokenJson;
  }

  @override
  Future<String?> readAccessToken() async => savedToken;

  @override
  Future<String?> readRawTokenJson() async => savedRawTokenJson;

  @override
  Future<void> clearSessionToken() async {
    savedToken = null;
    savedRawTokenJson = null;
  }
}

Future<
    ({
      Widget widget,
      AppPreferences prefs,
      _InMemoryCredentialStore credentialStore,
    })> _buildSettingsHarness({
  ThemeMode themeMode = ThemeMode.light,
}) async {
  SharedPreferences.setMockInitialValues(const <String, Object>{
    'auto_sync_enabled_v1': true,
  });
  FlutterSecureStorage.setMockInitialValues(const <String, String>{});
  final sp = await SharedPreferences.getInstance();
  final prefs = AppPreferences(sp);
  final credentialStore = _InMemoryCredentialStore();
  await credentialStore.saveCredentials(
    studentId: '20230104088',
    password: 'secret-password',
  );

  final widget = ProviderScope(
    overrides: [
      appPreferencesProvider.overrideWithValue(prefs),
      secureCredentialStoreProvider.overrideWithValue(credentialStore),
    ],
    child: MaterialApp(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      home: const SettingsScreen(),
    ),
  );

  return (
    widget: widget,
    prefs: prefs,
    credentialStore: credentialStore,
  );
}

void main() {
  testWidgets('Auto-sync appears after both Settings columns on tablets',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final harness = await _buildSettingsHarness();
    await tester.pumpWidget(harness.widget);
    await tester.pumpAndSettle();

    final syncTop = tester.getTopLeft(find.text('Sync')).dy;
    expect(
      syncTop,
      greaterThan(tester.getBottomLeft(find.text('Results and data')).dy),
    );
    expect(
      syncTop,
      greaterThan(
        tester.getBottomLeft(find.textContaining('Reminders late?')).dy,
      ),
    );
  });

  testWidgets(
      'Disabling Auto-Sync shows confirmation dialog and Cancel keeps Auto-Sync enabled',
      (tester) async {
    final harness = await _buildSettingsHarness();
    await tester.pumpWidget(harness.widget);
    await tester.pumpAndSettle();

    expect(
      tester.widget<Switch>(find.byKey(const Key('settings_auto_sync_switch'))).value,
      isTrue,
    );

    final syncSwitch = find.byKey(const Key('settings_auto_sync_switch'));
    await tester.ensureVisible(syncSwitch);
    await tester.tap(syncSwitch);
    await tester.pumpAndSettle();

    expect(find.text('Disable Auto-Sync?'), findsOneWidget);
    expect(
      find.text('Are you sure to disable auto sync with your IUMS account?'),
      findsOneWidget,
    );
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Sure'), findsOneWidget);

    // State remains enabled while awaiting confirmation.
    expect(harness.prefs.autoSyncEnabled, isTrue);
    expect(await harness.credentialStore.readCredentials(), isNotNull);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Disable Auto-Sync?'), findsNothing);
    expect(
      tester.widget<Switch>(find.byKey(const Key('settings_auto_sync_switch'))).value,
      isTrue,
    );
    expect(harness.prefs.autoSyncEnabled, isTrue);
    expect(await harness.credentialStore.readCredentials(), isNotNull);
    expect(find.text('Auto-sync disabled.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Dismissing disable Auto-Sync dialog outside keeps Auto-Sync enabled',
      (tester) async {
    final harness = await _buildSettingsHarness();
    await tester.pumpWidget(harness.widget);
    await tester.pumpAndSettle();

    final syncSwitch = find.byKey(const Key('settings_auto_sync_switch'));
    await tester.ensureVisible(syncSwitch);
    await tester.tap(syncSwitch);
    await tester.pumpAndSettle();

    expect(find.text('Disable Auto-Sync?'), findsOneWidget);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(find.text('Disable Auto-Sync?'), findsNothing);
    expect(
      tester.widget<Switch>(find.byKey(const Key('settings_auto_sync_switch'))).value,
      isTrue,
    );
    expect(harness.prefs.autoSyncEnabled, isTrue);
    expect(await harness.credentialStore.readCredentials(), isNotNull);
    expect(find.text('Auto-sync disabled.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Confirming Sure disables Auto-Sync and clears saved credentials on compact dark screen',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final harness = await _buildSettingsHarness(themeMode: ThemeMode.dark);
    await tester.pumpWidget(harness.widget);
    await tester.pumpAndSettle();

    final syncSwitch = find.byKey(const Key('settings_auto_sync_switch'));
    await tester.ensureVisible(syncSwitch);
    await tester.tap(syncSwitch);
    await tester.pumpAndSettle();

    expect(
      find.text('Are you sure to disable auto sync with your IUMS account?'),
      findsOneWidget,
    );

    await tester.tap(find.text('Sure'));
    await tester.pumpAndSettle();

    expect(find.text('Disable Auto-Sync?'), findsNothing);
    expect(
      tester.widget<Switch>(find.byKey(const Key('settings_auto_sync_switch'))).value,
      isFalse,
    );
    expect(harness.prefs.autoSyncEnabled, isFalse);
    expect(await harness.credentialStore.readCredentials(), isNull);
    expect(find.text('Auto-sync disabled.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Weekend tips and Campus announcements switches persist independently',
      (tester) async {
    final harness = await _buildSettingsHarness();
    await tester.pumpWidget(harness.widget);
    await tester.pumpAndSettle();

    final tipsSwitch = find.byKey(
      const Key('settings_notif_student_messages_switch'),
    );
    final annSwitch = find.byKey(
      const Key('settings_notif_student_announcements_switch'),
    );
    await tester.scrollUntilVisible(annSwitch, 200);
    await tester.pumpAndSettle();

    expect(tester.widget<Switch>(tipsSwitch).value, isTrue);
    expect(tester.widget<Switch>(annSwitch).value, isTrue);

    await tester.tap(annSwitch);
    await tester.pumpAndSettle();

    expect(harness.prefs.notificationPreferences.studentMessagesEnabled, isTrue);
    expect(
      harness.prefs.notificationPreferences.studentAnnouncementsEnabled,
      isFalse,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Removed debug test notification and precise timing options are hidden',
      (tester) async {
    final harness = await _buildSettingsHarness();
    await tester.pumpWidget(harness.widget);
    await tester.pumpAndSettle();

    expect(find.text('Send test notification'), findsNothing);
    expect(find.text('Allow precise routine timing'), findsNothing);
    expect(find.text('Test student notification'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
