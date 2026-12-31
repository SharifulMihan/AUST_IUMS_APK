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
  static const String clubsId = 'clubs';
  static const String busesId = 'bus_departures';
  // Android keeps the original importance of an existing channel.
  static const String studentMessagesId = 'student_messages_v2';
  static const String studentAnnouncementsId = 'student_announcements';

  static const AndroidNotificationChannel studentMessages = AndroidNotificationChannel(
    studentMessagesId,
    'Student messages',
    description: 'Thursday adda, weekend ideas and holiday greetings.',
    importance: Importance.defaultImportance,
    playSound: false,
    enableVibration: false,
    showBadge: false,
  );

  static const AndroidNotificationChannel studentAnnouncements =
      AndroidNotificationChannel(
    studentAnnouncementsId,
    'Campus announcements',
    description: 'Scheduled updates, reminders, and special messages from Amraust.',
    importance: Importance.high,
  );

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

  static const AndroidNotificationChannel clubs = AndroidNotificationChannel(
    clubsId,
    'Club announcements',
    description: 'Posters, events, and updates from AUST clubs you follow.',
    importance: Importance.high,
  );

  static const AndroidNotificationChannel buses = AndroidNotificationChannel(
    busesId,
    'Bus departures',
    description: 'Scheduled reminders for selected AUST bus departures.',
    importance: Importance.high,
  );

  static const List<AndroidNotificationChannel> all =
      <AndroidNotificationChannel>[
    notices,
    quizzes,
    payments,
    exams,
    sync,
    clubs,
    buses,
    studentMessages,
    studentAnnouncements,
  ];

  static AndroidNotificationChannel byId(String id) {
    for (final channel in all) {
      if (channel.id == id) return channel;
    }
    return notices;
  }

  /// Creates Android notification channels at app startup.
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

/// Shows an explanation dialog before triggering the Android 13+
/// `POST_NOTIFICATIONS` system prompt, or directing the user to Android's
/// App Notification Settings when permission is permanently denied.
Future<bool> showNotificationPermissionDialog(
  BuildContext context, {
  bool openSettings = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      icon: Icon(
        openSettings
            ? Icons.notifications_off_outlined
            : Icons.notifications_active_outlined,
        size: 32,
      ),
      title: const Text('Enable Notifications'),
      content: Text(
        openSettings
            ? 'Notifications are currently turned off in Android Settings. '
                'Turn them on to see your class routine on the lock screen '
                'and get alerts for notices, exams, fees, weekend tips and '
                'holidays.'
            : 'See your class routine on the lock screen and get alerts for '
                'notices, exams, fees, weekend tips and holidays. '
                'You can change this anytime in Settings.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Not Now'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(openSettings ? 'Open Settings' : 'Allow'),
        ),
      ],
    ),
  );
  return result == true;
}
