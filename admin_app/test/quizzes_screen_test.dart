import 'package:aust_iums_admin/models/admin_models.dart';
import 'package:aust_iums_admin/providers/admin_providers.dart';
import 'package:aust_iums_admin/screens/quizzes_screen.dart';
import 'package:aust_iums_admin/theme/admin_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'QuizzesScreen filters hierarchically: All -> Department -> Semester -> Section',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final future = DateTime.now().add(const Duration(days: 5));
      final quizzes = <AdminQuizDoc>[
        AdminQuizDoc(
          id: 'q1',
          sectionKey: 'spring2026_cse_2-1_a',
          subjectName: 'CSE 2101',
          topic: 'Trees',
          dateTime: future,
          createdByUid: 'u1',
          status: 'active',
          reportCount: 0,
        ),
        AdminQuizDoc(
          id: 'q2',
          sectionKey: 'spring2026_cse_2-1_b',
          subjectName: 'CSE 2103',
          topic: 'Graphs',
          dateTime: future.add(const Duration(hours: 2)),
          createdByUid: 'u2',
          status: 'active',
          reportCount: 0,
        ),
        AdminQuizDoc(
          id: 'q3',
          sectionKey: 'spring2026_cse_3-2_a',
          subjectName: 'CSE 3201',
          topic: 'SE',
          dateTime: future.add(const Duration(hours: 4)),
          createdByUid: 'u3',
          status: 'active',
          reportCount: 0,
        ),
        AdminQuizDoc(
          id: 'q4',
          sectionKey: 'spring2026_eee_2-1_a',
          subjectName: 'EEE 2101',
          topic: 'Circuits',
          dateTime: future.add(const Duration(hours: 6)),
          createdByUid: 'u4',
          status: 'active',
          reportCount: 0,
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            quizzesStreamProvider.overrideWith(
              (_) => Stream<List<AdminQuizDoc>>.value(quizzes),
            ),
          ],
          child: MaterialApp(
            theme: AdminTheme.light,
            home: const QuizzesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially All quizzes are shown, Semester & Section rows are hidden.
      expect(find.text('CSE 2101'), findsOneWidget);
      expect(find.text('EEE 2101'), findsOneWidget);
      expect(find.text('Semester'), findsNothing);
      expect(find.text('Section'), findsNothing);

      // Select Department: CSE
      await tester.tap(find.byKey(const ValueKey<String>('quiz_dept_cse')));
      await tester.pumpAndSettle();
      expect(find.text('Semester'), findsOneWidget);
      expect(find.text('Section'), findsNothing);
      expect(find.text('CSE 2101'), findsOneWidget);
      expect(find.text('CSE 3201'), findsOneWidget);
      expect(find.text('EEE 2101'), findsNothing);

      // Select Semester: 2-1
      await tester.tap(find.byKey(const ValueKey<String>('quiz_sem_2-1')));
      await tester.pumpAndSettle();
      expect(find.text('Section'), findsOneWidget);
      expect(find.text('CSE 2101'), findsOneWidget);
      expect(find.text('CSE 2103'), findsOneWidget);
      expect(find.text('CSE 3201'), findsNothing);

      // Select Section: B
      await tester.tap(find.byKey(const ValueKey<String>('quiz_sec_b')));
      await tester.pumpAndSettle();
      expect(find.text('CSE 2103'), findsOneWidget);
      expect(find.text('CSE 2101'), findsNothing);

      // Back to All Departments -> resets semester and section.
      await tester.tap(find.byKey(const ValueKey<String>('quiz_dept_all')));
      await tester.pumpAndSettle();
      expect(find.text('Semester'), findsNothing);
      expect(find.text('Section'), findsNothing);
      expect(find.text('CSE 2101'), findsOneWidget);
      expect(find.text('EEE 2101'), findsOneWidget);
    },
  );
}
