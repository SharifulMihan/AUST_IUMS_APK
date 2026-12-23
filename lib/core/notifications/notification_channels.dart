import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:material_ui/material_ui.dart';

/// Canonical Android notification channels for AUST IUMS Companion v2.0.
abstract final class NotificationChannels {
  static const String noticesId = 'notices';
  static const String quizzesId = 'quizzes';
  static const String paymentsId = 'payments';
  static const String examsId = 'exams';
  static const String syncId = 'sync';

  static const AndroidNotificationChannel notices = AndroidNotificationChannel(
    noticesId,
    'AUST Notices',
    description: 'Official announcements and notices published on aust.edu.',
    importance: Importance.defaultImportance,
  );

  static const AndroidNotificationChannel quizzes = AndroidNotificationChannel(
    quizzesId,
    'Section Quizzes',
    description: 'Quizzes shared by classmates in your AUST section.',
    importance: Importance.high,
  );

  static const AndroidNotificationChannel payments = AndroidNotificationChannel(
    paymentsId,
    'Payment Due Alerts',
    description: 'New semester or transport fee dues and deadline reminders.',
    importance: Importance.high,
  );

  static const AndroidNotificationChannel exams = AndroidNotificationChannel(
    examsId,
    'Exams & Quiz Reminders',
    description:
        'Automatic reminders before Midterm, Semester Final, and scheduled quizzes.',
    importance: Importance.high,
  );

  static const AndroidNotificationChannel sync = AndroidNotificationChannel(
    syncId,
    'Sync & Data Updates',
    description: 'Routine/calendar refresh notices and CGPA sync nudges.',
    importance: Importance.low,
  );

  static const List<AndroidNotificationChannel> all =
      <AndroidNotificationChannel>[
    notices,
    quizzes,
    payments,
    exams,
    sync,
  ];

  static AndroidNotificationChannel byId(String id) {
    for (final channel in all) {
      if (channel.id == id) return channel;
    }
    return notices;
  }

  /// Creates all 5 Android notification channels at app startup.
  static Future<void> registerAll(
    FlutterLocalNotificationsPlugin plugin,
  ) async {
    if (kIsWeb) return;
    final androidImpl = plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl == null) return;
    for (final channel in all) {
      await androidImpl.createNotificationChannel(channel);
    }
  }
}

/// Shows a short one-time explanation dialog after first login before triggering
/// the Android 13+ `POST_NOTIFICATIONS` system prompt.
Future<bool> showNotificationPermissionDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.notifications_active_outlined, size: 32),
      title: const Text('Stay Updated Automatically'),
      content: const Text(
        'Allow notifications so AUST IUMS can alert you about:\n\n'
        '• Official AUST notices\n'
        '• Quizzes shared by classmates in your section\n'
        '• Upcoming exam & quiz countdown reminders\n'
        '• Tuition & transport fee due deadlines\n\n'
        'You can customize or mute any category anytime in More → Settings → Notifications.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Not Now'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Allow Notifications'),
        ),
      ],
    ),
  );
  return result == true;
}
