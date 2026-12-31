import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'app/startup.dart';
import 'core/push/push_service.dart';
import 'core/storage/app_preferences.dart';
import 'core/storage/secure_credential_store.dart';
import 'features/bus/data/bus_reminder_api.dart';
import 'features/bus/data/bus_reminders.dart';
import 'firebase_options.dart';

Future<void> _initializeFirebase() async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  StartupTrace.mark('firebase');
  try {
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: 10 * 1024 * 1024,
    );
  } catch (e) {
    debugPrint('Firestore cache settings skipped: $e');
  }
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  try {
    await FirebaseAppCheck.instance.activate(
      providerAndroid: kDebugMode
          ? const AndroidDebugProvider()
          : const AndroidPlayIntegrityProvider(),
    );
  } catch (e) {
    debugPrint('Firebase App Check activation skipped: $e');
  }
}

Future<AppPreferences?> _loadPreferences() async {
  try {
    return AppPreferences(await SharedPreferences.getInstance());
  } catch (_) {
    return null;
  }
}

Future<String?> _loadSavedToken() async {
  try {
    return await SecureCredentialStore().readAccessToken();
  } catch (_) {
    return null;
  }
}

Future<LocalSession> restoreSession() async {
  final (preferences, token) = await (
    _loadPreferences().whenComplete(() => StartupTrace.mark('preferences')),
    _loadSavedToken().whenComplete(() => StartupTrace.mark('secure-token')),
  ).wait;
  // Older installs restored a session without persisting the flag read by
  // headless notification handlers. Always honor an explicit sign-out.
  if (preferences != null &&
      !preferences.isSignedIn &&
      !preferences.isExplicitlySignedOut &&
      !preferences.isDemoMode &&
      (token?.trim().isNotEmpty == true ||
          preferences.appIdentity?.isValid == true)) {
    try {
      await preferences.setIsSignedIn(true);
    } catch (_) {
      // A failed migration must not prevent opening an existing session.
    }
  }
  return (preferences: preferences, token: token);
}

void main() {
  StartupTrace.start();
  final binding = WidgetsFlutterBinding.ensureInitialized();
  if (StartupTrace.enabled) {
    binding.waitUntilFirstFrameRasterized.then(
      (_) => StartupTrace.mark('first-frame'),
    );
  }
  runApp(
    ProviderScope(
      overrides: [
        firstFrameProvider.overrideWithValue(
          binding.waitUntilFirstFrameRasterized,
        ),
        postLaunchProvider.overrideWith((_) => false),
        localSessionProvider.overrideWith((_) => restoreSession()),
        busReminderApiProvider.overrideWith((_) => BusReminderApi()),
        firebaseStartupProvider.overrideWith((_) async {
          await _initializeFirebase();
          StartupTrace.mark('app-check');
          return true;
        }),
      ],
      child: const IumsApp(),
    ),
  );
}
