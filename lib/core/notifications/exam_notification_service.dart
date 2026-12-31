import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../design/tokens/app_tokens.dart';
import '../../features/exams/domain/exam_models.dart';
import '../../features/notifications/domain/student_messages.dart';
import '../../features/shared/domain/models/payment_models.dart';
import 'notification_channels.dart';

/// Current OS notification permission state for prompting users cleanly.
enum NotificationPermissionState {
  enabled,
  canRequestSystemPrompt,
  needsSystemSettings,
  unsupported,
}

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

class _StudentAlert {
  const _StudentAlert(this.item, this.expiresAt, this.channel, this.priority);

  factory _StudentAlert.evergreen(StudentNotice notice) => _StudentAlert(
    PlannedExamNotification(
      id: notice.id,
      title: notice.message.title,
      body: notice.message.body,
      scheduledAt: notice.at,
      payload:
          'student:${notice.at.millisecondsSinceEpoch}'
          '${notice.action == null ? '' : ':${notice.action}'}',
    ),
    DateTime(notice.at.year, notice.at.month, notice.at.day + 1),
    NotificationChannels.studentMessages,
    switch (notice.style) {
      StudentMessageStyle.normal => Priority.low,
      StudentMessageStyle.important => Priority.high,
      StudentMessageStyle.celebration => Priority.defaultPriority,
    },
  );

  factory _StudentAlert.announcement(ResolvedScheduledMessage message) {
    final trigger = message.triggerAtUtc!;
    return _StudentAlert(
      PlannedExamNotification(
        id: message.notificationId,
        title: message.title,
        body: message.body,
        scheduledAt: trigger,
        payload: message.payload,
      ),
      trigger.add(const Duration(hours: 24)),
      NotificationChannels.studentAnnouncements,
      message.style == StudentMessageStyle.normal
          ? Priority.defaultPriority
          : Priority.high,
    );
  }

  static const receiptPrefix = 'student_alert_v1:';
  static const scheduleVersion = 2;
  final PlannedExamNotification item;
  final DateTime expiresAt;
  final AndroidNotificationChannel channel;
  final Priority priority;

  String get receiptKey =>
      '$receiptPrefix${expiresAt.millisecondsSinceEpoch}:${item.id}';

  static bool owns(PendingNotificationRequest request) =>
      request.payload?.startsWith('student:') == true ||
      request.payload?.startsWith('student_ann:') == true;

  NotificationDetails details(Duration remaining) => NotificationDetails(
    android: AndroidNotificationDetails(
      channel.id,
      channel.name,
      channelDescription: channel.description,
      importance: channel.importance,
      priority: priority,
      visibility: NotificationVisibility.public,
      playSound: channel.playSound,
      enableVibration: channel.enableVibration,
      channelShowBadge: channel.showBadge,
      color: AmraustPalette.fillLight,
      icon: ExamNotificationService.smallIconName,
      styleInformation: BigTextStyleInformation(item.body),
      onlyAlertOnce: true,
      timeoutAfter:
          channel.id == NotificationChannels.studentMessagesId &&
              remaining > const Duration(hours: 4)
          ? const Duration(hours: 4).inMilliseconds
          : remaining.inMilliseconds,
    ),
  );
}

/// Manages local Android notifications and shared channel registration for
/// upcoming major exams and student-scheduled quizzes.
class ExamNotificationService {
  ExamNotificationService({
    FlutterLocalNotificationsPlugin? plugin,
    DateTime Function()? clock,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
       _clock = clock ?? DateTime.now;

  static const String smallIconName = 'ic_stat_notification';

  final FlutterLocalNotificationsPlugin _plugin;
  final DateTime Function() _clock;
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

  static const MethodChannel _platformChannel = MethodChannel(
    'edu.aust.unofficial.aust_iums/notifications',
  );

  /// Determines whether notifications are enabled, can be requested with the
  /// Android runtime prompt, or must be re-enabled in Android App Settings.
  Future<NotificationPermissionState> getPermissionState({
    required bool osPromptAttempted,
  }) async {
    if (kIsWeb) return NotificationPermissionState.unsupported;
    try {
      final status = await _platformChannel.invokeMapMethod<String, dynamic>(
        'getPermissionStatus',
      );
      if (status != null && status['enabled'] is bool) {
        if (status['enabled'] == true) {
          return NotificationPermissionState.enabled;
        }
        final sdkInt = (status['sdkInt'] as num?)?.toInt() ?? 33;
        final shouldShowRationale = status['shouldShowRationale'] == true;
        if (sdkInt < 33 || (osPromptAttempted && !shouldShowRationale)) {
          return NotificationPermissionState.needsSystemSettings;
        }
        return NotificationPermissionState.canRequestSystemPrompt;
      }
    } catch (_) {
      // Fall back to flutter_local_notifications on unsupported/test platforms.
    }

    final enabled = await areNotificationsEnabled();
    if (enabled == null) return NotificationPermissionState.unsupported;
    if (enabled) return NotificationPermissionState.enabled;
    return osPromptAttempted
        ? NotificationPermissionState.needsSystemSettings
        : NotificationPermissionState.canRequestSystemPrompt;
  }

  /// Opens Android's notification settings screen for Amraust.
  Future<bool> openNotificationSettings() async {
    if (kIsWeb) return false;
    try {
      return (await _platformChannel.invokeMethod<bool>(
            'openNotificationSettings',
          )) ==
          true;
    } catch (_) {
      return false;
    }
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

  /// Uses an Android alarm so the test can fire with the screen locked.
  Future<bool> scheduleStudentTestNotification() async {
    var scheduled = false;
    await _enqueue(() async {
      await initialize();
      if (!_initialized) return;
      final start = _clock().add(const Duration(seconds: 10));
      final alert = _StudentAlert(
        PlannedExamNotification(
          id: 5900000,
          title: 'Student notification test',
          body: 'Amraust student notifications are working.',
          scheduledAt: start,
          payload: 'student-test',
        ),
        start.add(const Duration(minutes: 5)),
        NotificationChannels.studentMessages,
        Priority.defaultPriority,
      );
      final item = alert.item;
      await _plugin.zonedSchedule(
        item.id,
        item.title,
        item.body,
        tz.TZDateTime.from(start, tz.UTC),
        alert.details(alert.expiresAt.difference(start)),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: item.payload,
      );
      scheduled = true;
    });
    return scheduled;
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

  /// Reconcile student alarms and deliver missed alerts within their window.
  Future<void> syncStudentMessages(
    StudentSchedule? schedule, {
    bool evergreenEnabled = true,
    bool announcementsEnabled = true,
  }) => _enqueue(() async {
    await initialize();
    if (!_initialized) return;
    final wantEvergreen = schedule != null && evergreenEnabled;
    final wantAnnouncements = schedule != null && announcementsEnabled;
    if ((wantEvergreen || wantAnnouncements) &&
        await areNotificationsEnabled() != true) {
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final pending = await _plugin.pendingNotificationRequests();
    final now = _clock();
    final today = wantEvergreen ? schedule.noticeOn(now) : null;
    final alerts = <_StudentAlert>[
      if (today != null && today.showsNotification && !today.at.isAfter(now))
        _StudentAlert.evergreen(today),
      if (wantAnnouncements)
        for (final item in schedule.activeScheduledNotificationsAt(now))
          _StudentAlert.announcement(item),
      if (wantEvergreen)
        for (final notice in schedule.upcoming(now))
          _StudentAlert.evergreen(notice),
      if (wantAnnouncements)
        for (final item in schedule.upcomingScheduledNotifications(now))
          _StudentAlert.announcement(item),
    ];
    final wanted = {for (final alert in alerts) alert.item.id: alert};
    final receipts = await _studentReceipts(prefs);
    final retained = <int>{};

    for (final request in pending.where(_StudentAlert.owns)) {
      final alert = wanted[request.id];
      if (alert != null &&
          alert.item.scheduledAt.isAfter(now) &&
          prefs.get(alert.receiptKey) == _StudentAlert.scheduleVersion &&
          request.payload == alert.item.payload &&
          request.title == alert.item.title &&
          request.body == alert.item.body) {
        retained.add(request.id);
      } else {
        // A due alarm can still be pending because Android schedules it
        // inexactly. Remove the pending copy before delivering it immediately.
        await _plugin.cancel(request.id);
        for (final key in receipts[request.id] ?? const <String>[]) {
          await prefs.remove(key);
        }
      }
    }

    Set<int?>? visible;
    for (final alert in wanted.values) {
      final item = alert.item;
      if (retained.contains(item.id)) continue;
      final isDue = !item.scheduledAt.isAfter(_clock());
      if (isDue && prefs.containsKey(alert.receiptKey)) continue;
      try {
        if (isDue) {
          visible ??= await _visibleNotificationIds();
          if (!visible.contains(item.id)) {
            final remaining = alert.expiresAt.difference(_clock());
            if (remaining.inMilliseconds <= 0) continue;
            await _plugin.show(
              item.id,
              item.title,
              item.body,
              alert.details(remaining),
              payload: item.payload,
            );
          }
        } else {
          await _plugin.zonedSchedule(
            item.id,
            item.title,
            item.body,
            tz.TZDateTime.from(item.scheduledAt, tz.UTC),
            alert.details(alert.expiresAt.difference(item.scheduledAt)),
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
            payload: item.payload,
          );
        }
        // Remember successful schedules and deliveries across app restarts.
        await prefs.setInt(alert.receiptKey, _StudentAlert.scheduleVersion);
      } catch (_) {
        // Failed deliveries can be retried on the next sync.
      }
    }
  });

  Future<Set<int?>> _visibleNotificationIds() async {
    try {
      return (await _plugin.getActiveNotifications())
          .map((item) => item.id)
          .toSet();
    } catch (_) {
      return {};
    }
  }

  Future<Map<int, List<String>>> _studentReceipts(
    SharedPreferences prefs,
  ) async {
    final receipts = <int, List<String>>{};
    final now = _clock().millisecondsSinceEpoch;
    for (final key in prefs.getKeys()) {
      if (!key.startsWith(_StudentAlert.receiptPrefix)) continue;
      final parts = key.split(':');
      final expiry = int.tryParse(parts[1]);
      final id = int.tryParse(parts.last);
      if (expiry == null || id == null || expiry <= now) {
        await prefs.remove(key);
      } else {
        (receipts[id] ??= []).add(key);
      }
    }
    return receipts;
  }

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
      var pending = const <PendingNotificationRequest>[];
      try {
        pending = await _plugin.pendingNotificationRequests();
      } catch (_) {
        // Cancel all even if Android could not list the pending alarms.
      }
      await _plugin.cancelAll();
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final receipts = await _studentReceipts(prefs);
      for (final request in pending.where(_StudentAlert.owns)) {
        for (final key in receipts[request.id] ?? const <String>[]) {
          await prefs.remove(key);
        }
      }
    } catch (_) {}
  });
}
