import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../design/tokens/app_tokens.dart';
import '../../features/exams/domain/exam_models.dart';
import '../../features/notifications/domain/student_messages.dart';
import '../../features/shared/domain/models/payment_models.dart';
import 'notification_channels.dart';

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

/// Pure reminder scheduler: computes advance push notifications for all
/// upcoming major AUST exams (Midterm & Final: 24h before) and every
/// student-scheduled quiz (3 days before + 24h before, with 1h/15m fallback).
abstract final class ExamNotificationPlanner {
  static int _stableQuizHash(String quizId) {
    var hash = 5381;
    for (final unit in quizId.codeUnits) {
      hash = ((hash << 5) + hash + unit) & 0x7FFFFFFF;
    }
    return hash;
  }

  static int _stableQuizNotificationId(String quizId) {
    // Stable positive 31-bit integer in [10000, 499999]
    return 10000 + (_stableQuizHash(quizId) % 490000);
  }

  static int _stableQuiz3DayNotificationId(String quizId) {
    // Stable positive 31-bit integer in [500000, 989999]
    return 500000 + (_stableQuizHash(quizId) % 490000);
  }

  static List<PlannedExamNotification> buildReminders({
    required DateTime now,
    required List<ScheduledQuiz> quizzes,
    List<AcademicExamEvent>? majorExams,
  }) {
    final reminders = <PlannedExamNotification>[];
    final timeFmt = DateFormat('EEE, d MMM · h:mm a');

    // 1. Official Major Exams (Midterm, Semester Final) -> 24 hours before start
    final exams = majorExams ?? const <AcademicExamEvent>[];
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

    // 2. Student-scheduled Quizzes -> 3 days before + 24 hours before
    //    (with 1 hour / 15 minute fallback when scheduled closer).
    for (final quiz in quizzes) {
      if (!quiz.isUpcomingAt(now)) continue;

      final topicSuffix =
          quiz.topic.trim().isNotEmpty ? ' · ${quiz.topic.trim()}' : '';
      final threeDaysBefore = quiz.dateTime.subtract(const Duration(days: 3));
      final twentyFourHoursBefore =
          quiz.dateTime.subtract(const Duration(hours: 24));
      final oneHourBefore = quiz.dateTime.subtract(const Duration(hours: 1));
      final fifteenMinutesBefore =
          quiz.dateTime.subtract(const Duration(minutes: 15));

      if (threeDaysBefore.isAfter(now)) {
        reminders.add(
          PlannedExamNotification(
            id: _stableQuiz3DayNotificationId(quiz.id),
            title: 'Quiz in 3 Days: ${quiz.subjectName}',
            body:
                'Scheduled on ${timeFmt.format(quiz.dateTime)}$topicSuffix',
            scheduledAt: threeDaysBefore,
            payload: 'quiz:${quiz.id}',
          ),
        );
      }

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
      } else if (fifteenMinutesBefore.isAfter(now)) {
        reminders.add(
          PlannedExamNotification(
            id: _stableQuizNotificationId(quiz.id),
            title: 'Quiz in 15 Minutes: ${quiz.subjectName}',
            body:
                'Scheduled at ${timeFmt.format(quiz.dateTime)}$topicSuffix',
            scheduledAt: fifteenMinutesBefore,
            payload: 'quiz:${quiz.id}',
          ),
        );
      }
    }

    reminders.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    return reminders;
  }

  /// Returns a concise label describing when the scheduled reminder will fire,
  /// or `null` if the quiz is too soon for an advance reminder.
  static String? reminderLeadLabel(DateTime quizDateTime, DateTime now) {
    if (quizDateTime.subtract(const Duration(days: 3)).isAfter(now)) {
      return '3d & 24h before';
    }
    if (quizDateTime.subtract(const Duration(hours: 24)).isAfter(now)) {
      return '24h before';
    }
    if (quizDateTime.subtract(const Duration(hours: 1)).isAfter(now)) {
      return '1h before';
    }
    if (quizDateTime.subtract(const Duration(minutes: 15)).isAfter(now)) {
      return '15m before';
    }
    return null;
  }
}

abstract final class PaymentReminderPlanner {
  // An alarm covers every fee due on the same Dhaka calendar day.
  static List<PlannedExamNotification> plan(
    PaymentSummary summary,
    DateTime now,
  ) {
    final alarms = <int, PlannedExamNotification>{};
    if (!summary.hasDues) return [];
    for (final payment in summary.records) {
      if (payment.status != PaymentStatus.due || payment.amountBdt <= 0) {
        continue;
      }
      final due = payment.dueDate;
      if (due == null) continue;
      final date = DateTime.utc(due.year, due.month, due.day);
      for (final days in [7, 3, 1]) {
        // Bangladesh standard time is UTC+6. Preserve calendar dates on travel.
        final when = date
            .subtract(Duration(days: days))
            .add(const Duration(hours: 3));
        if (!when.isAfter(now)) continue;
        final id =
            4000000 +
            date.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay * 10 +
            days;
        alarms[id] = PlannedExamNotification(
          id: id,
          title: days == 1
              ? 'Payment due tomorrow'
              : 'Payment due in $days days',
          body: 'Check Payments for your latest balance.',
          scheduledAt: when,
          payload: 'payment:due',
        );
      }
    }
    return alarms.values.toList()
      ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
  }
}

/// Manages local Android notifications and shared channel registration for
/// upcoming major exams and student-scheduled quizzes.
class ExamNotificationService {
  ExamNotificationService({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String smallIconName = 'ic_stat_notification';

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;
  Future<void>? _initializing;
  Future<void> _serialQueue = Future<void>.value();
  void Function(String? payload)? _onTapPayload;
  final Set<int> _scheduledExamAndQuizIds = <int>{};

  FlutterLocalNotificationsPlugin get plugin => _plugin;

  void setNotificationTapHandler(void Function(String? payload)? handler) {
    _onTapPayload = handler;
  }

  Future<void> _enqueue(Future<void> Function() task) {
    final next = _serialQueue.then((_) => task()).catchError((_) {});
    _serialQueue = next;
    return next;
  }

  Future<void> initialize() {
    if (_initialized || kIsWeb) return Future<void>.value();
    return _initializing ??= _initialize().whenComplete(() {
      _initializing = null;
    });
  }

  Future<void> _initialize() async {
    try {
      // Scheduled reminders use tz.UTC, which needs no time-zone database.
      // Avoid parsing the database during the intro and on each headless push.
      const androidInit = AndroidInitializationSettings(smallIconName);
      const initSettings = InitializationSettings(android: androidInit);
      await _plugin.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (response) {
          _onTapPayload?.call(response.payload);
        },
      );

      await NotificationChannels.registerAll(_plugin);
      _initialized = true;
    } catch (_) {
      // Gracefully ignore in test environments or unsupported desktop platforms.
    }
  }

  /// Displays an immediate local notification in the given [channelId].
  Future<bool> showImmediate({
    required int id,
    required String channelId,
    required String title,
    required String body,
    String? payload,
  }) async {
    var posted = false;
    await _enqueue(() async {
      if (kIsWeb) return;
      try {
        if (!_initialized) await initialize();
        if (!_initialized) return;

        final channel = NotificationChannels.byId(channelId);
        final priority = switch (channel.importance) {
          Importance.high || Importance.max => Priority.high,
          Importance.low || Importance.min => Priority.low,
          _ => Priority.defaultPriority,
        };

        final androidDetails = AndroidNotificationDetails(
          channel.id,
          channel.name,
          channelDescription: channel.description,
          importance: channel.importance,
          priority: priority,
          onlyAlertOnce: channel.id == NotificationChannels.noticesId,
          color: AmraustPalette.fillLight,
          icon: smallIconName,
        );
        await _plugin.show(
          id,
          title,
          body,
          NotificationDetails(android: androidDetails),
          payload: payload,
        );
        posted = true;
      } catch (_) {}
    });
    return posted;
  }

  /// Immediately posts a high-priority confirmation notification in the phone
  /// notification panel when a student adds or shares a quiz schedule.
  Future<void> showQuizScheduledNotification({
    required String quizId,
    required String subjectName,
    required DateTime dateTime,
    String topic = '',
    bool isShared = false,
    String? sectionLabel,
  }) async {
    final timeFmt = DateFormat('EEE, d MMM · h:mm a');
    final cleanTopic = topic.trim();
    final lead = ExamNotificationPlanner.reminderLeadLabel(
      dateTime,
      DateTime.now(),
    );
    final parts = <String>[
      timeFmt.format(dateTime),
      if (cleanTopic.isNotEmpty) cleanTopic,
      if (isShared && sectionLabel != null && sectionLabel.trim().isNotEmpty)
        'Shared with ${sectionLabel.trim()}',
      if (lead != null) 'Reminder $lead',
    ];
    final notifId =
        2000000 + (ExamNotificationPlanner._stableQuizNotificationId(quizId) % 900000);
    await showImmediate(
      id: notifId,
      channelId: isShared
          ? NotificationChannels.quizzesId
          : NotificationChannels.examsId,
      title: isShared
          ? 'Quiz Shared: $subjectName'
          : 'Quiz Scheduled: $subjectName',
      body: parts.join(' · '),
      payload: 'quiz:$quizId',
    );
  }

  /// Checks whether OS notifications are currently enabled on Android.
  /// Returns `null` on unsupported/headless test platforms.
  Future<bool?> areNotificationsEnabled() async {
    if (kIsWeb) return null;
    try {
      if (!_initialized) await initialize();
      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidImpl == null) return null;
      return await androidImpl.areNotificationsEnabled();
    } catch (_) {
      return null;
    }
  }

  Future<bool> canScheduleExactly({bool request = false}) async {
    if (kIsWeb) return false;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android == null) return false;
      return (request
              ? await android.requestExactAlarmsPermission()
              : await android.canScheduleExactNotifications()) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// Requests Android 13+ notification permission if not yet granted and
  /// returns `true` when notifications are allowed (or not gated by OS prompt).
  Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    try {
      if (!_initialized) await initialize();
      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidImpl == null) return true;
      final granted = await androidImpl.requestNotificationsPermission();
      if (granted != null) return granted;
      return (await androidImpl.areNotificationsEnabled()) ?? true;
    } catch (_) {
      return false;
    }
  }

  /// Resyncs all scheduled exam and quiz notifications cleanly.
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

          final idsToCancel = <int>{..._scheduledExamAndQuizIds};
          try {
            final pending = await _plugin.pendingNotificationRequests();
            for (final req in pending) {
              if (req.id >= 1000 && req.id < 1000000) {
                idsToCancel.add(req.id);
              }
            }
          } catch (_) {}

          for (final oldId in idsToCancel) {
            await _plugin.cancel(oldId);
          }
          _scheduledExamAndQuizIds.clear();

          final reminders = ExamNotificationPlanner.buildReminders(
            now: DateTime.now(),
            quizzes: quizzes,
            majorExams: majorExams,
          );

          final androidDetails = AndroidNotificationDetails(
            NotificationChannels.exams.id,
            NotificationChannels.exams.name,
            channelDescription: NotificationChannels.exams.description,
            importance: Importance.high,
            priority: Priority.high,
            color: AmraustPalette.fillLight,
            icon: smallIconName,
          );
          final details = NotificationDetails(android: androidDetails);

          for (final item in reminders) {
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
            _scheduledExamAndQuizIds.add(item.id);
          }
        } catch (_) {
          // Never crash app flows if OS notification scheduling is unavailable.
        }
      });

  /// Only reconcile our own alarms (`student:` and `student_ann:`). A null
  /// schedule means the student signed out or disabled both toggles.
  Future<void> syncStudentMessages(
    StudentSchedule? schedule, {
    bool evergreenEnabled = true,
    bool announcementsEnabled = true,
  }) =>
      _enqueue(() async {
        await initialize();
        if (!_initialized) return;
        final wantEvergreen = schedule != null && evergreenEnabled;
        final wantAnnouncements = schedule != null && announcementsEnabled;
        if ((wantEvergreen || wantAnnouncements) &&
            await areNotificationsEnabled() != true) {
          return;
        }
        final pending = await _plugin.pendingNotificationRequests();
        final now = DateTime.now();
        final nowUtc = now.toUtc();

        // 1. Reconcile evergreen `student:` alarms.
        final desired = {
          if (wantEvergreen)
            for (final notice in schedule.upcoming(now)) notice.id: notice,
        };
        String payload(StudentNotice notice) =>
            'student:${notice.at.millisecondsSinceEpoch}';
        final today = wantEvergreen ? schedule.noticeOn(now) : null;
        for (final request in pending) {
          if (request.payload?.startsWith('student:') != true) continue;
          // Android can deliver an inexact alarm a little after its target.
          final notice = desired[request.id] ??
              (today?.id == request.id ? today : null);
          if (notice != null &&
              request.payload == payload(notice) &&
              request.title == notice.message.title &&
              request.body == notice.message.body) {
            desired.remove(request.id);
          } else {
            await _plugin.cancel(request.id);
          }
        }

        const channel = NotificationChannels.studentMessages;
        for (final notice in desired.values) {
          if (!notice.at.isAfter(DateTime.now())) continue;
          try {
            await _plugin.zonedSchedule(
              notice.id,
              notice.message.title,
              notice.message.body,
              tz.TZDateTime.from(notice.at, tz.UTC),
              NotificationDetails(
                android: AndroidNotificationDetails(
                  channel.id,
                  channel.name,
                  channelDescription: channel.description,
                  importance: channel.importance,
                  priority: Priority.low,
                  playSound: false,
                  enableVibration: false,
                  channelShowBadge: false,
                  icon: smallIconName,
                  styleInformation: BigTextStyleInformation(notice.message.body),
                  timeoutAfter: const Duration(hours: 4).inMilliseconds,
                ),
              ),
              androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
              uiLocalNotificationDateInterpretation:
                  UILocalNotificationDateInterpretation.absoluteTime,
              payload: payload(notice),
            );
          } catch (_) {
            // A failed alarm can be retried on resume.
          }
        }

        // 2. Reconcile scheduled `student_ann:` alarms.
        final desiredAnnouncements = {
          if (wantAnnouncements)
            for (final item in schedule.upcomingScheduledNotifications(now))
              item.notificationId: item,
        };
        final recentActive = {
          if (wantAnnouncements)
            for (final item in schedule.activeScheduledNotificationsAt(now))
              if (item.triggerAtUtc != null &&
                  nowUtc.difference(item.triggerAtUtc!) <=
                      const Duration(minutes: 15))
                item.notificationId: item,
        };
        for (final request in pending) {
          if (request.payload?.startsWith('student_ann:') != true) continue;
          final item =
              desiredAnnouncements[request.id] ?? recentActive[request.id];
          if (item != null &&
              request.payload == item.payload &&
              request.title == item.title &&
              request.body == item.body) {
            desiredAnnouncements.remove(request.id);
          } else {
            await _plugin.cancel(request.id);
          }
        }

        const annChannel = NotificationChannels.studentAnnouncements;
        for (final item in desiredAnnouncements.values) {
          final triggerUtc = item.triggerAtUtc;
          if (triggerUtc == null || !triggerUtc.isAfter(DateTime.now().toUtc())) {
            continue;
          }
          final priority = item.style == StudentMessageStyle.normal
              ? Priority.defaultPriority
              : Priority.high;
          try {
            await _plugin.zonedSchedule(
              item.notificationId,
              item.title,
              item.body,
              tz.TZDateTime.from(triggerUtc, tz.UTC),
              NotificationDetails(
                android: AndroidNotificationDetails(
                  annChannel.id,
                  annChannel.name,
                  channelDescription: annChannel.description,
                  importance: annChannel.importance,
                  priority: priority,
                  color: AmraustPalette.fillLight,
                  icon: smallIconName,
                  styleInformation: BigTextStyleInformation(item.body),
                ),
              ),
              androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
              uiLocalNotificationDateInterpretation:
                  UILocalNotificationDateInterpretation.absoluteTime,
              payload: item.payload,
            );
          } catch (_) {
            // A failed alarm can be retried on resume.
          }
        }
      });

  Future<void> syncPayments({
    required bool enabled,
    required Future<PaymentSummary?> Function() readFresh,
    required bool Function() stillCurrent,
  }) => _enqueue(() async {
    await initialize();
    if (!_initialized || !stillCurrent()) return;
    final permission = enabled ? await areNotificationsEnabled() : false;
    if (permission == null) return;
    final allowed = permission;
    final summary = allowed ? await readFresh() : null;
    // A missing or stale snapshot cannot establish that a bill was paid.
    if (allowed && summary == null) return;
    final plan = summary == null
        ? <PlannedExamNotification>[]
        : PaymentReminderPlanner.plan(summary, DateTime.now());
    final pending = await _plugin.pendingNotificationRequests();
    if (!stillCurrent()) return;
    final desired = plan.map((item) => item.id).toSet();
    final scheduled = <int>{};
    for (final request in pending) {
      if (request.payload != 'payment:due') continue;
      if (desired.contains(request.id)) {
        scheduled.add(request.id);
      } else {
        try {
          await _plugin.cancel(request.id);
        } catch (_) {}
      }
    }
    const channel = NotificationChannels.payments;
    for (final item in plan) {
      if (!stillCurrent()) return;
      if (scheduled.contains(item.id)) continue;
      try {
        await _plugin.zonedSchedule(
          item.id,
          item.title,
          item.body,
          tz.TZDateTime.from(item.scheduledAt, tz.UTC),
          NotificationDetails(
            android: AndroidNotificationDetails(
              channel.id,
              channel.name,
              channelDescription: channel.description,
              importance: channel.importance,
              icon: smallIconName,
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          payload: item.payload,
        );
      } catch (_) {
        /* Retry missing alarms on the next reconciliation. */
      }
    }
  });

  Future<void> cancelQuiz(String id) => _enqueue(() async {
    await initialize();
    if (!_initialized) return;
    for (final alarm in await _plugin.pendingNotificationRequests()) {
      if (alarm.payload == 'quiz:$id') await _plugin.cancel(alarm.id);
    }
  });

  static int clubReminderNotificationId(String postId) {
    // Disjoint from exam/quiz IDs [1000..999999] and immediate quiz confirmations [2000000..2899999].
    return 3000000 + (ExamNotificationPlanner._stableQuizHash(postId) % 900000);
  }

  /// Schedules a local 1-hour-before reminder for a club event post that has a
  /// concrete start time. Returns `false` if the reminder time already passed.
  Future<bool> scheduleClubEventReminder({
    required String clubId,
    required String clubName,
    required String postId,
    required String title,
    required DateTime eventAt,
    String place = '',
    DateTime? now,
  }) async {
    final triggerAt = eventAt.subtract(const Duration(hours: 1));
    final current = now ?? DateTime.now();
    if (!triggerAt.isAfter(current)) return false;

    final timeFmt = DateFormat('EEE, d MMM · h:mm a');
    final cleanPlace = place.trim();
    final body = cleanPlace.isNotEmpty
        ? '${timeFmt.format(eventAt)} · $cleanPlace'
        : timeFmt.format(eventAt);

    await _enqueue(() async {
      if (kIsWeb) return;
      try {
        if (!_initialized) await initialize();
        if (!_initialized) return;

        final androidDetails = AndroidNotificationDetails(
          NotificationChannels.clubs.id,
          NotificationChannels.clubs.name,
          channelDescription: NotificationChannels.clubs.description,
          importance: Importance.high,
          priority: Priority.high,
          color: AmraustPalette.fillLight,
          icon: smallIconName,
        );
        final tzTime = tz.TZDateTime.from(triggerAt.toUtc(), tz.UTC);
        await _plugin.zonedSchedule(
          clubReminderNotificationId(postId),
          '$clubName in 1 hour: $title',
          body,
          tzTime,
          NotificationDetails(android: androidDetails),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          payload: 'club_post:$clubId:$postId',
        );
      } catch (_) {}
    });
    return true;
  }

  /// Cancels any local 1-hour-before reminder scheduled for a club post.
  Future<void> cancelClubEventReminder(String postId) => _enqueue(() async {
        if (kIsWeb) return;
        try {
          if (!_initialized) await initialize();
          if (!_initialized) return;
          await _plugin.cancel(clubReminderNotificationId(postId));
        } catch (_) {}
      });

  Future<void> clearAll() => _enqueue(() async {
    if (kIsWeb) return;
    try {
      await initialize();
      if (!_initialized) return;
      _scheduledExamAndQuizIds.clear();
      await _plugin.cancelAll();
    } catch (_) {}
  });
}
