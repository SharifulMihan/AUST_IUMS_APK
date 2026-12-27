import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'core/notifications/exam_notification_service.dart';
import 'core/push/push_service.dart';
import 'core/storage/app_preferences.dart';
import 'core/storage/secure_credential_store.dart';
import 'firebase_options.dart';

Future<void> _initializeFirebase() async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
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

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final firebase = _initializeFirebase();
  final preferences = _loadPreferences();
  final accessToken = _loadSavedToken();
  await firebase;
  final prefs = await preferences;
  final savedToken = await accessToken;

  final notificationService = ExamNotificationService();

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

  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(notificationService.initialize());
  });
}
