import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest_10y.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../features/exams/domain/exam_models.dart';

/// A planned local push notification (pure value object for deterministic testing).
class PlannedExamNotification {
  const PlannedExamNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.scheduledAt,
    required this.payload,
  });

  final int id;
  final String title;
  final String body;
  final DateTime scheduledAt;
  final String payload;
}

/// Pure reminder scheduler: computes 24-hour-before push notifications for all
/// upcoming major AUST exams (Midterm & Final) and every student-scheduled quiz.
abstract final class ExamNotificationPlanner {
  static int _stableQuizNotificationId(String quizId) {
    // Stable positive 31-bit integer in [10000, 999999]
    var hash = 5381;
    for (final unit in quizId.codeUnits) {
      hash = ((hash << 5) + hash + unit) & 0x7FFFFFFF;
    }
    return 10000 + (hash % 900000);
  }

  static List<PlannedExamNotification> buildReminders({
    required DateTime now,
    required List<ScheduledQuiz> quizzes,
    List<AcademicExamEvent>? majorExams,
  }) {
    final reminders = <PlannedExamNotification>[];
    final timeFmt = DateFormat('EEE, d MMM · h:mm a');

    // 1. Official Major Exams (Midterm, Semester Final) -> 24 hours before start
    final exams = majorExams ?? AustAcademicCalendar.spring2026MajorExams;
    for (var i = 0; i < exams.length; i++) {
      final exam = exams[i];
      final triggerAt = exam.startDate.subtract(const Duration(hours: 24));
      if (triggerAt.isAfter(now)) {
        reminders.add(
          PlannedExamNotification(
            id: 1000 + i,
            title: '${exam.title} Tomorrow',
            body:
                'Starts in 24 hours (${exam.dateRangeLabel}). Best of luck!',
            scheduledAt: triggerAt,
            payload: 'exam:${exam.id}',
          ),
        );
      }
    }

    // 2. Student-scheduled Quizzes -> 24 hours before (or 1 hour fallback if
    //    scheduled less than 24 hours ahead so the student is still reminded).
    for (final quiz in quizzes) {
      if (!quiz.isUpcomingAt(now)) continue;

      final topicSuffix =
          quiz.topic.trim().isNotEmpty ? ' · ${quiz.topic.trim()}' : '';
      final twentyFourHoursBefore =
          quiz.dateTime.subtract(const Duration(hours: 24));
      final oneHourBefore = quiz.dateTime.subtract(const Duration(hours: 1));

      if (twentyFourHoursBefore.isAfter(now)) {
        reminders.add(
          PlannedExamNotification(
            id: _stableQuizNotificationId(quiz.id),
            title: 'Quiz Tomorrow: ${quiz.subjectName}',
            body:
                'Starts in 24 hours (${timeFmt.format(quiz.dateTime)})$topicSuffix',
            scheduledAt: twentyFourHoursBefore,
            payload: 'quiz:${quiz.id}',
          ),
        );
      } else if (oneHourBefore.isAfter(now)) {
        reminders.add(
          PlannedExamNotification(
            id: _stableQuizNotificationId(quiz.id),
            title: 'Quiz in 1 Hour: ${quiz.subjectName}',
            body:
                'Scheduled at ${timeFmt.format(quiz.dateTime)}$topicSuffix',
            scheduledAt: oneHourBefore,
            payload: 'quiz:${quiz.id}',
          ),
        );
      }
    }

    reminders.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    return reminders;
  }
}

/// Manages local Android push notifications for upcoming major exams and
/// student-scheduled quizzes (24 hours before each event).
class ExamNotificationService {
  ExamNotificationService({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String _channelId = 'aust_exam_reminders_v1';
  static const String _channelName = 'Exam & Quiz Reminders';
  static const String _channelDescription =
      'Automatic reminders 24 hours before Midterm, Final exams, and scheduled quizzes.';

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;
  bool _tzInitialized = false;
  Future<void> _serialQueue = Future<void>.value();

  Future<void> _enqueue(Future<void> Function() task) {
    final next = _serialQueue.then((_) => task()).catchError((_) {});
    _serialQueue = next;
    return next;
  }

  Future<void> initialize() async {
    if (_initialized || kIsWeb) return;
    try {
      if (!_tzInitialized) {
        tz_data.initializeTimeZones();
        _tzInitialized = true;
      }

      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const initSettings = InitializationSettings(android: androidInit);
      await _plugin.initialize(initSettings);

      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidImpl?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: _channelDescription,
          importance: Importance.high,
        ),
      );

      _initialized = true;
    } catch (_) {
      // Gracefully ignore in test environments or unsupported desktop platforms.
    }
  }

  /// Requests Android 13+ notification permission if not yet granted.
  Future<void> requestPermission() async {
    if (kIsWeb) return;
    try {
      if (!_initialized) await initialize();
      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await androidImpl?.requestNotificationsPermission();
    } catch (_) {}
  }

  /// Resyncs all scheduled 24-hour exam and quiz notifications cleanly.
  /// Serialized so overlapping calls can never cancel each other's alarms.
  Future<void> syncReminders({
    required List<ScheduledQuiz> quizzes,
    List<AcademicExamEvent>? majorExams,
  }) =>
      _enqueue(() async {
        if (kIsWeb) return;
        try {
          if (!_initialized) await initialize();
          if (!_initialized) return;

          await _plugin.cancelAll();

          final reminders = ExamNotificationPlanner.buildReminders(
            now: DateTime.now(),
            quizzes: quizzes,
            majorExams: majorExams,
          );

          const androidDetails = AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: _channelDescription,
            importance: Importance.high,
            priority: Priority.high,
            color: Color(0xFF047857),
            icon: '@mipmap/ic_launcher',
          );
          const details = NotificationDetails(android: androidDetails);

          for (final item in reminders) {
            // Convert local wall-clock DateTime to UTC TZDateTime so it fires at
            // the exact intended instant regardless of device timezone name.
            final tzTime = tz.TZDateTime.from(item.scheduledAt.toUtc(), tz.UTC);
            await _plugin.zonedSchedule(
              item.id,
              item.title,
              item.body,
              tzTime,
              details,
              androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
              uiLocalNotificationDateInterpretation:
                  UILocalNotificationDateInterpretation.absoluteTime,
              payload: item.payload,
            );
          }
        } catch (_) {
          // Never crash app flows if OS notification scheduling is unavailable.
        }
      });

  Future<void> clearAll() => _enqueue(() async {
        if (kIsWeb) return;
        try {
          if (!_initialized) return;
          await _plugin.cancelAll();
        } catch (_) {}
      });
}
