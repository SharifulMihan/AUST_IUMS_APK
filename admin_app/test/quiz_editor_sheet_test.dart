import 'package:aust_iums_admin/providers/admin_providers.dart';
import 'package:aust_iums_admin/screens/quiz_editor_sheet.dart';
import 'package:aust_iums_admin/theme/admin_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'tapping an Active Sections ChoiceChip updates visible Term, Dept, Year-Sem, and Section controls',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            knownSectionsProvider.overrideWithValue(const <String>[
              'fall2026_eee_2-1_c',
              'spring2026_cse_3-2_a',
            ]),
          ],
          child: MaterialApp(
            theme: AdminTheme.light,
            home: const Scaffold(
              body: QuizEditorSheet(),
            ),
          ),
        ),
      );

      // Defaults: spring2026 / cse / 3-2 / a
      expect(find.text('Key: spring2026_cse_3-2_a'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('dept_cse')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('ys_3-2')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('sec_a')), findsOneWidget);

      // Tap the EEE 2-1 C active section chip.
      await tester.tap(find.widgetWithText(ChoiceChip, 'EEE · 2-1 · C'));
      await tester.pumpAndSettle();

      // Key preview and every visible picker widget reflect the tapped section.
      expect(find.text('Key: fall2026_eee_2-1_c'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('dept_eee')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('ys_2-1')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('sec_c')), findsOneWidget);

      final termField = tester.widget<TextFormField>(
        find.widgetWithText(TextFormField, 'Term ID'),
      );
      expect(termField.controller?.text, 'fall2026');
    },
  );
}
