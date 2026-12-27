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
import 'features/exams/domain/exam_models.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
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

  // Restore saved quiz & major exam reminders after first frame without
  // wiping existing quiz alarms or blocking app startup.
  final savedIdentity = prefs?.appIdentity;
  final hasAppSession = (savedToken != null && savedToken.trim().isNotEmpty) ||
      (savedIdentity != null && savedIdentity.isValid);
  if (hasAppSession) {
    final savedStudentId = savedIdentity?.studentId ?? prefs?.lastStudentId;
    if (savedStudentId != null) {
      final rawQuizzes = prefs?.getScheduledQuizzesJson(savedStudentId);
      final savedQuizzes = ScheduledQuiz.decodeList(rawQuizzes);
      final rawPinned = prefs?.getPinnedQuizzesJson(savedStudentId);
      final pinnedQuizzes = ScheduledQuiz.decodeList(rawPinned);
      final merged = <String, ScheduledQuiz>{
        for (final q in pinnedQuizzes) q.id: q,
        for (final q in savedQuizzes) q.id: q,
      }.values.toList(growable: false);
      unawaited(
        Future<void>.delayed(
          const Duration(seconds: 3),
          () => notificationService.syncReminders(quizzes: merged),
        ),
      );
    }
  }
}
