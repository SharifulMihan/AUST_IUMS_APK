import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'core/notifications/exam_notification_service.dart';
import 'core/storage/app_preferences.dart';
import 'core/storage/secure_credential_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  AppPreferences? prefs;
  String? savedToken;

  try {
    final sp = await SharedPreferences.getInstance();
    prefs = AppPreferences(sp);
  } catch (_) {}

  try {
    savedToken = await SecureCredentialStore().readAccessToken();
  } catch (_) {}

  final notificationService = ExamNotificationService();
  await notificationService.initialize();
  await notificationService.syncReminders(quizzes: const []);

  runApp(
    ProviderScope(
      overrides: [
        if (prefs != null) appPreferencesProvider.overrideWithValue(prefs),
        if (savedToken != null)
          initialAccessTokenProvider.overrideWithValue(savedToken),
        examNotificationServiceProvider.overrideWithValue(notificationService),
      ],
      child: const IumsApp(),
    ),
  );
}
