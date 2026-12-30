import 'schedule_fixtures.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/features/exams/domain/exam_models.dart';
import 'package:aust_iums/features/exams/presentation/exam_countdown_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final futureTime = DateTime.now().add(const Duration(days: 3));

  Widget wrap(Widget child) => MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: child)),
      );

  testWidgets('classmate shared card shows hint and Pin/Hide/Report menu (no Remove)',
      (tester) async {
    var pinned = false;
    var hidden = false;
    var reported = false;

    final quiz = ScheduledQuiz(
      id: 'shared_1',
      subjectName: 'CSE 3201 Quiz 2',
      topic: 'Normalization',
      dateTime: futureTime,
      source: QuizSource.shared,
      remoteId: 'q_1',
      sectionKey: 'spring2026_cse_3-2_a',
      isMine: false,
    );

    await tester.pumpWidget(
      wrap(
        QuizCountdownCard(
          quiz: quiz,
          onTogglePin: () => pinned = true,
          onHide: () => hidden = true,
          onReport: () => reported = true,
          onWithdraw: () {},
        ),
      ),
    );

    expect(find.textContaining('Added by a classmate'), findsOneWidget);
    expect(find.text('Added by a classmate from your section'), findsNothing);

    await tester.tap(find.byTooltip('Quiz options'));
    await tester.pumpAndSettle();

    expect(find.text('Pin'), findsOneWidget);
    expect(find.text('Hide from my Home'), findsOneWidget);
    expect(find.text('Report as wrong'), findsOneWidget);
    expect(find.text('Remove for everyone'), findsNothing);

    await tester.tap(find.text('Pin'));
    await tester.pumpAndSettle();
    expect(pinned, isTrue);

    await tester.tap(find.byTooltip('Quiz options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hide from my Home'));
    await tester.pumpAndSettle();
    expect(hidden, isTrue);

    await tester.tap(find.byTooltip('Quiz options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Report as wrong'));
    await tester.pumpAndSettle();
    expect(reported, isTrue);
  });

  testWidgets('creator card shows Added by you, report warning, Pending upload, and Remove',
      (tester) async {
    var withdrawn = false;

    final quiz = ScheduledQuiz(
      id: 'shared_2',
      subjectName: 'CSE 3203 Quiz 1',
      dateTime: futureTime,
      source: QuizSource.shared,
      remoteId: 'q_2',
      sectionKey: 'spring2026_cse_3-2_a',
      isMine: true,
      reportCount: 3,
      isPendingUpload: true,
    );

    await tester.pumpWidget(
      wrap(
        QuizCountdownCard(
          quiz: quiz,
          onTogglePin: () {},
          onHide: () {},
          onReport: () {},
          onWithdraw: () => withdrawn = true,
        ),
      ),
    );

    expect(find.textContaining('Added by you'), findsOneWidget);
    expect(find.textContaining('Pending upload'), findsOneWidget);
    expect(
      find.textContaining('Reported by classmates, please verify'),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Quiz options'));
    await tester.pumpAndSettle();
    expect(find.text('Remove for everyone'), findsOneWidget);
    expect(find.text('Report as wrong'), findsNothing);

    await tester.tap(find.text('Remove for everyone'));
    await tester.pumpAndSettle();
    expect(withdrawn, isTrue);
  });

  testWidgets('pinned copy of withdrawn quiz shows removed-by-poster label',
      (tester) async {
    final quiz = ScheduledQuiz(
      id: 'shared_3',
      subjectName: 'EEE 2141 Quiz 1',
      dateTime: futureTime,
      source: QuizSource.pinned,
      remoteId: 'q_3',
      sectionKey: 'spring2026_cse_3-2_a',
      isMine: false,
      isPinned: true,
      wasRemovedByPoster: true,
    );

    await tester.pumpWidget(
      wrap(
        QuizCountdownCard(
          quiz: quiz,
          onTogglePin: () {},
          onHide: () {},
        ),
      ),
    );

    expect(
      find.textContaining(
        'Removed by the original poster · kept because you pinned it',
      ),
      findsOneWidget,
    );
  });

  testWidgets('exam countdown SPRING 2026 badge renders without green dot',
      (tester) async {
    await tester.pumpWidget(
      wrap(
        MajorExamCountdownCard(
          exam: testCalendar.majorExams.first,
          termLabel: testCalendar.termLabel,
        ),
      ),
    );
    await tester.pump();

    final badgeText = find.text('SPRING 2026');
    expect(badgeText, findsOneWidget);

    final badgeContainer = find.ancestor(
      of: badgeText,
      matching: find.byType(Container),
    ).first;
    final badgeWidget = tester.widget<Container>(badgeContainer);
    expect(badgeWidget.child, isA<Text>());

    final dotFinder = find.byWidgetPredicate((widget) {
      if (widget is! Container || widget.decoration is! BoxDecoration) {
        return false;
      }
      final dec = widget.decoration! as BoxDecoration;
      return dec.shape == BoxShape.circle &&
          widget.constraints?.maxWidth == 7 &&
          widget.constraints?.maxHeight == 7;
    });
    expect(dotFinder, findsNothing);
    expect(tester.takeException(), isNull);
  });
}
