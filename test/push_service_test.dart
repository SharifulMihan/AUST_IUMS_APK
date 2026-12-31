import 'package:aust_iums/core/background/background_tasks.dart';
import 'package:aust_iums/core/identity/app_identity.dart';
import 'package:aust_iums/core/notifications/exam_notification_service.dart';
import 'package:aust_iums/core/notifications/notification_channels.dart';
import 'package:aust_iums/core/push/push_service.dart';
import 'package:aust_iums/core/push/topic_names.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/features/shared/domain/models/notice_models.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeTopicTransport implements PushTopicTransport {
  final List<String> subscribed = <String>[];
  final List<String> unsubscribed = <String>[];
  String? token = 'fcm-test-token';
  final failedUnsubscribes = <String>{};

  @override
  Future<String?> getToken() async => token;

  @override
  Future<void> subscribeToTopic(String topic) async {
    subscribed.add(topic);
  }

  @override
  Future<void> unsubscribeFromTopic(String topic) async {
    unsubscribed.add(topic);
    if (failedUnsubscribes.contains(topic)) throw StateError('offline');
  }
}

void main() {
  group('TopicNames & PushDeepLink', () {
    test('builds valid section topic names and rejects invalid keys', () {
      expect(TopicNames.allUsers, 'all_users');
      expect(
        TopicNames.forSection('spring2026_cse_3-2_a'),
        'sec_spring2026_cse_3-2_a',
      );
      expect(TopicNames.forSection('bad space!'), isNull);
      expect(TopicNames.forSection(''), isNull);
    });

    test('resolves FCM data and local payloads to expected GoRouter routes', () {
      expect(
        PushDeepLink.resolveFromData(const <String, dynamic>{'type': 'notice'}),
        '/notices',
      );
      expect(
        PushDeepLink.resolveFromData(
          const <String, dynamic>{'type': 'quiz_new', 'quizId': 'q_42'},
        ),
        '/home?quiz=q_42',
      );
      expect(
        PushDeepLink.resolveFromData(
          const <String, dynamic>{'type': 'payment_due'},
        ),
        '/payments',
      );
      expect(
        PushDeepLink.resolveFromData(
          const <String, dynamic>{
            'type': 'club_post',
            'clubId': 'austpic',
            'postId': 'post_1234',
          },
        ),
        '/clubs/austpic/posts/post_1234',
      );
      expect(
        PushDeepLink.resolveFromData(
          const <String, dynamic>{'type': 'club_post', 'clubId': 'bad!'},
        ),
        '/clubs',
      );
      expect(
        PushDeepLink.resolveFromData(
          const <String, dynamic>{'type': 'app_update'},
        ),
        '/whats-new',
      );
      expect(
        PushDeepLink.resolveFromLocalPayload('club_post:austrc:robo2026'),
        '/clubs/austrc/posts/robo2026',
      );
      expect(
        PushDeepLink.channelForType(PushMessageTypes.clubPost),
        NotificationChannels.clubsId,
      );
      expect(
        TopicNames.forClub('austpic'),
        'club_austpic',
      );
      expect(TopicNames.forClub('BAD ID!'), isNull);
      expect(
        PushDeepLink.resolveFromData(
          const <String, dynamic>{'type': 'data_updated'},
        ),
        isNull,
      );
      expect(
        PushDeepLink.resolveFromLocalPayload('quiz:abc'),
        '/home?quiz=abc',
      );
      expect(
        PushDeepLink.resolveFromLocalPayload('exam:spring26_midterm'),
        '/exams',
      );
      expect(
        PushDeepLink.resolveFromLocalPayload('route:/notices'),
        '/notices',
      );
      expect(
        PushDeepLink.resolveFromData(
          const <String, dynamic>{'route': '/holidays'},
        ),
        '/holidays',
      );
      expect(
        PushDeepLink.resolveFromData(
          const <String, dynamic>{'route': '/portal?url=https://evil.example'},
        ),
        isNull,
      );
      expect(
        PushDeepLink.resolveFromData(
          const <String, dynamic>{'route': '/signin'},
        ),
        isNull,
      );
      expect(
        PushDeepLink.resolveFromData(
          const <String, dynamic>{'route': '//evil.example/path'},
        ),
        isNull,
      );
    });
  });

  group('PushService.evaluateForegroundMessage', () {
    const allEnabled = NotificationPreferences.defaults();

    test('suppresses quiz_new notification sent by the current user', () {
      final decision = PushService.evaluateForegroundMessage(
        data: const <String, dynamic>{
          'type': 'quiz_new',
          'quizId': 'q1',
          'createdByUid': 'uid_alice',
          'title': 'New quiz added',
          'body': 'CSE 3201 tomorrow',
        },
        prefs: allEnabled,
        currentUid: 'uid_alice',
      );

      expect(decision.shouldDisplay, isFalse);
      expect(decision.channelId, NotificationChannels.quizzesId);
    });

    test('displays quiz_new for classmates and routes to quizzes channel', () {
      final decision = PushService.evaluateForegroundMessage(
        data: const <String, dynamic>{
          'type': 'quiz_new',
          'quizId': 'q1',
          'createdByUid': 'uid_alice',
          'title': 'New quiz added',
          'body': 'CSE 3201 tomorrow',
        },
        prefs: allEnabled,
        currentUid: 'uid_bob',
      );

      expect(decision.shouldDisplay, isTrue);
      expect(decision.channelId, NotificationChannels.quizzesId);
      expect(decision.deepLinkRoute, '/home?quiz=q1');
    });

    test('triggers silent data refresh on data_updated without notification', () {
      final decision = PushService.evaluateForegroundMessage(
        data: const <String, dynamic>{'type': 'data_updated'},
        prefs: allEnabled,
      );

      expect(decision.shouldDisplay, isFalse);
      expect(decision.shouldRefreshData, isTrue);
    });

    test('respects muted category preferences', () {
      const mutedNotices = NotificationPreferences(
        noticesEnabled: false,
        quizzesEnabled: true,
        paymentsEnabled: true,
        syncUpdatesEnabled: true,
      );

      final decision = PushService.evaluateForegroundMessage(
        data: const <String, dynamic>{
          'type': 'notice',
          'title': 'AUST Notice',
          'body': 'Midterm schedule',
        },
        prefs: mutedNotices,
      );
      expect(decision.shouldDisplay, isFalse);
    });
  });

  group('PushService topic lifecycle', () {
    test('a failed club unsubscription is retried after sign-out', () async {
      SharedPreferences.setMockInitialValues(const {});
      final prefs = AppPreferences(await SharedPreferences.getInstance());
      final transport = _FakeTopicTransport();
      final service = PushService(
        notificationService: ExamNotificationService(),
        prefs: prefs,
        transport: transport,
        canSubscribe: () => prefs.isSignedIn,
      );
      await prefs.setIsSignedIn(true);
      await service.syncTopics(
        prefs: const NotificationPreferences.defaults(),
        followedClubIds: const {'austpic'},
      );
      expect(prefs.subscribedClubTopics, {'club_austpic'});
      await prefs.setIsSignedIn(false);
      transport.failedUnsubscribes.add('club_austpic');
      await service.unsubscribeSectionTopic();
      expect(prefs.subscribedClubTopics, {'club_austpic'});
      transport.failedUnsubscribes.clear();
      await service.syncTopics(prefs: const NotificationPreferences.defaults());
      expect(prefs.subscribedClubTopics, isEmpty);
      expect(transport.unsubscribed, ['club_austpic', 'club_austpic']);
    });

    test('subscribes all_users even logged out, swaps section topic, and unsubscribes on sign-out', () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final prefs = AppPreferences(await SharedPreferences.getInstance());
      final transport = _FakeTopicTransport();
      final service = PushService(
        notificationService: ExamNotificationService(),
        prefs: prefs,
        transport: transport,
      );

      // Logged out: subscribes all_users only.
      await service.syncTopics(
        prefs: const NotificationPreferences.defaults(),
        sectionKey: null,
      );
      expect(transport.subscribed, ['all_users']);
      expect(prefs.subscribedSectionTopic, isNull);

      // Identity known: subscribes sec_spring2026_cse_3-2_a.
      await service.syncTopics(
        prefs: const NotificationPreferences.defaults(),
        sectionKey: 'spring2026_cse_3-2_a',
      );
      expect(
        transport.subscribed,
        contains('sec_spring2026_cse_3-2_a'),
      );
      expect(prefs.subscribedSectionTopic, 'sec_spring2026_cse_3-2_a');

      // Term changes -> unsubscribes old section topic and subscribes new one.
      await service.syncTopics(
        prefs: const NotificationPreferences.defaults(),
        sectionKey: 'fall2026_cse_4-1_a',
      );
      expect(transport.unsubscribed, ['sec_spring2026_cse_3-2_a']);
      expect(transport.subscribed, contains('sec_fall2026_cse_4-1_a'));
      expect(prefs.subscribedSectionTopic, 'sec_fall2026_cse_4-1_a');

      // Sign-out -> unsubscribes current section topic.
      await service.unsubscribeSectionTopic();
      expect(
        transport.unsubscribed,
        ['sec_spring2026_cse_3-2_a', 'sec_fall2026_cse_4-1_a'],
      );
      expect(prefs.subscribedSectionTopic, isNull);
    });

    test('syncTopics forceResubscribe re-subscribes matching section topic', () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final prefs = AppPreferences(await SharedPreferences.getInstance());
      final transport = _FakeTopicTransport();
      final service = PushService(
        notificationService: ExamNotificationService(),
        prefs: prefs,
        transport: transport,
      );

      await service.syncTopics(
        prefs: const NotificationPreferences.defaults(),
        sectionKey: 'spring2026_cse_2-1_b',
      );
      final countBefore = transport.subscribed
          .where((t) => t == 'sec_spring2026_cse_2-1_b')
          .length;
      expect(countBefore, 1);

      await service.syncTopics(
        prefs: const NotificationPreferences.defaults(),
        sectionKey: 'spring2026_cse_2-1_b',
        forceResubscribe: true,
      );
      final countAfter = transport.subscribed
          .where((t) => t == 'sec_spring2026_cse_2-1_b')
          .length;
      expect(countAfter, 2);
    });

    test('clears cached section key on sign-out and null syncTopics so token refresh never re-subscribes',
        () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final prefs = AppPreferences(await SharedPreferences.getInstance());
      final transport = _FakeTopicTransport();
      final service = PushService(
        notificationService: ExamNotificationService(),
        prefs: prefs,
        transport: transport,
      );

      await service.syncTopics(
        prefs: const NotificationPreferences.defaults(),
        sectionKey: 'spring2026_cse_3-2_a',
      );
      expect(service.debugLastSectionKey, 'spring2026_cse_3-2_a');

      // Explicit sign-out clears the in-memory section key.
      await service.unsubscribeSectionTopic();
      expect(service.debugLastSectionKey, isNull);

      // Re-subscribe then pass null sectionKey -> also clears in-memory key.
      await service.syncTopics(
        prefs: const NotificationPreferences.defaults(),
        sectionKey: 'spring2026_cse_3-2_a',
      );
      expect(service.debugLastSectionKey, 'spring2026_cse_3-2_a');

      await service.syncTopics(
        prefs: const NotificationPreferences.defaults(),
        sectionKey: null,
      );
      expect(service.debugLastSectionKey, isNull);
    });

    test('syncs club_<clubId> topics on follow/unfollow and mutes them when clubsEnabled is false',
        () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final prefs = AppPreferences(await SharedPreferences.getInstance());
      final transport = _FakeTopicTransport();
      final service = PushService(
        notificationService: ExamNotificationService(),
        prefs: prefs,
        transport: transport,
      );

      // Subscribe all 3 default followed clubs.
      await service.syncTopics(
        prefs: const NotificationPreferences.defaults(),
        followedClubIds: const <String>{'austpic', 'austidc', 'austrc'},
      );
      expect(
        transport.subscribed,
        containsAll(<String>['club_austpic', 'club_austidc', 'club_austrc']),
      );

      // Unfollow austidc -> unsubscribes club_austidc only.
      transport.subscribed.clear();
      transport.unsubscribed.clear();
      await service.syncTopics(
        prefs: const NotificationPreferences.defaults(),
        followedClubIds: const <String>{'austpic', 'austrc'},
      );
      expect(transport.unsubscribed, <String>['club_austidc']);
      expect(prefs.subscribedClubTopics, <String>{'club_austpic', 'club_austrc'});

      // Mute club announcements -> unsubscribes all remaining club topics.
      transport.unsubscribed.clear();
      await service.syncTopics(
        prefs: const NotificationPreferences.defaults().copyWith(
          clubsEnabled: false,
        ),
      );
      expect(
        transport.unsubscribed,
        containsAll(<String>['club_austpic', 'club_austrc']),
      );
      expect(prefs.subscribedClubTopics, isEmpty);
    });
  });

  group('BackgroundTasks fallback notice diffing', () {
    test('returns only unseen recent notices', () {
      final notices = <NoticeItem>[
        const NoticeItem(
          id: '101',
          title: 'Seen notice',
          summary: 's',
          body: 'b',
          publishedAtLabel: '22 Dec 2026',
          category: NoticeCategory.academic,
        ),
        const NoticeItem(
          id: '102',
          title: 'Fresh notice',
          summary: 's',
          body: 'b',
          publishedAtLabel: '23 Dec 2026',
          category: NoticeCategory.exam,
        ),
      ];

      final unseen = BackgroundTasks.findUnseenRecentNotices(
        recentNotices: notices,
        seenIds: const <String>{'101'},
      );
      expect(unseen.map((n) => n.id).toList(), ['102']);
    });

    test('resolves active student account ID for scoped seen-notice keys',
        () async {
      SharedPreferences.setMockInitialValues(const <String, Object>{});
      final prefs = AppPreferences(await SharedPreferences.getInstance());

      expect(BackgroundTasks.resolveAccountId(prefs), isNull);

      await prefs.setLastStudentId('20230104099');
      expect(BackgroundTasks.resolveAccountId(prefs), '20230104099');

      await prefs.saveAppIdentity(
        const AppIdentity(
          studentId: '20230104088',
          name: 'Test Student',
          department: 'Computer Science and Engineering',
          departmentCode: 'CSE',
          yearSemester: '3rd Year · 2nd Semester',
          section: 'A',
        ),
      );
      expect(BackgroundTasks.resolveAccountId(prefs), '20230104088');

      // Writing seen IDs under the resolved account does not leak into legacy key.
      await prefs.markNoticesSeenFor(
        BackgroundTasks.resolveAccountId(prefs),
        const <String>['5001'],
      );
      expect(prefs.seenNoticeIdsFor('20230104088'), contains('5001'));
      expect(prefs.seenNoticeIds, isEmpty);
    });
  });

  group('Scheduled announcement push & deep links', () {
    test('messages_updated triggers silent refresh without displaying notification',
        () async {
      final decision = PushService.evaluateForegroundMessage(
        data: const {'type': PushMessageTypes.messagesUpdated, 'hash': 'abc'},
        prefs: const NotificationPreferences.defaults(),
      );
      expect(decision.shouldRefreshMessages, isTrue);
      expect(decision.shouldRefreshData, isFalse);
      expect(decision.shouldDisplay, isFalse);
      expect(PushDeepLink.resolveFromData(const {
        'type': PushMessageTypes.messagesUpdated,
      }), isNull);

      var refreshed = 0;
      final push = PushService(
        notificationService: ExamNotificationService(),
        onMessagesUpdated: () async {
          refreshed++;
          return true;
        },
      );
      await push.receive(
        const RemoteMessage(
          data: {'type': PushMessageTypes.messagesUpdated, 'hash': 'abc'},
        ),
      );
      expect(refreshed, 1);
      await push.dispose();
    });

    test('student_ann local payloads resolve direct allowlisted routes safely', () {
      expect(
        PushDeepLink.resolveFromLocalPayload('student_ann:reg1:2027-01-15'),
        '/notifications',
      );
      expect(
        PushDeepLink.resolveFromLocalPayload(
          'student_ann:reg1:2027-01-15:/payments',
        ),
        '/payments?direct=1',
      );
      expect(
        PushDeepLink.resolveFromLocalPayload(
          'student_ann:reg1:2027-01-15:https://evil.example',
        ),
        '/notifications',
      );
    });
  });
}
