import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/design/theme/app_theme.dart';
import 'package:aust_iums/features/payments/presentation/payments_screen.dart';
import 'package:aust_iums/features/results/presentation/results_screen.dart';
import 'package:aust_iums/features/shared/data/demo_iums_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<Widget> _buildTestApp({
  required Widget home,
  ThemeMode themeMode = ThemeMode.light,
  bool resultsUnlocked = false,
}) async {
  SharedPreferences.setMockInitialValues(const <String, Object>{});
  FlutterSecureStorage.setMockInitialValues(const <String, String>{});
  final prefs = AppPreferences(await SharedPreferences.getInstance());

  return ProviderScope(
    overrides: [
      appPreferencesProvider.overrideWithValue(prefs),
      iumsRepositoryProvider.overrideWithValue(const DemoIumsRepository()),
      if (resultsUnlocked) cgpaUnlockedProvider.overrideWith((_) => true),
    ],
    child: MaterialApp(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      home: home,
    ),
  );
}

void main() {
  testWidgets(
      'ResultsScreen starts collapsed, toggles course details per semester, and resets when locked',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final app = await _buildTestApp(
      home: const ResultsScreen(),
      resultsUnlocked: true,
    );
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();

    final listScrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Semester Breakdown'),
      200,
      scrollable: listScrollable,
    );
    await tester.pumpAndSettle();

    expect(find.text('3rd Year · 1st Semester (Spring 2026)'), findsOneWidget);
    expect(find.text('Show details'), findsWidgets);
    expect(find.text('Hide details'), findsNothing);
    expect(find.text('CSE3101'), findsNothing);
    expect(find.text('Database Management Systems'), findsNothing);
    expect(find.text('CSE2201'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Show details').first,
      120,
      scrollable: listScrollable,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Show details').first);
    await tester.pumpAndSettle();

    expect(find.text('CSE3101'), findsOneWidget);
    expect(find.text('Database Management Systems'), findsOneWidget);
    expect(find.text('Hide details'), findsOneWidget);
    expect(find.text('CSE2201'), findsNothing);

    await tester.tap(find.text('Hide details'));
    await tester.pumpAndSettle();

    expect(find.text('CSE3101'), findsNothing);
    expect(find.text('Hide details'), findsNothing);

    // Expand again, then lock and re-unlock to verify expanded state resets.
    await tester.tap(find.text('Show details').first);
    await tester.pumpAndSettle();
    expect(find.text('CSE3101'), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ResultsScreen)),
    );
    await tester.tap(find.byIcon(Icons.lock_outline_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Results Protected'), findsOneWidget);

    container.read(cgpaUnlockedProvider.notifier).state = true;
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Semester Breakdown'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('CSE3101'), findsNothing);
    expect(find.text('Hide details'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'PaymentsScreen starts collapsed, expands per semester, respects filters, and collapses cleanly on dark compact viewport',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final app = await _buildTestApp(
      home: const PaymentsScreen(),
      themeMode: ThemeMode.dark,
    );
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();

    final listScrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Spring 2026'),
      200,
      scrollable: listScrollable,
    );
    await tester.pumpAndSettle();

    expect(find.text('Fall 2026'), findsOneWidget);
    expect(find.text('Spring 2026'), findsOneWidget);
    expect(find.text('Show details'), findsNWidgets(2));
    expect(find.text('Hide details'), findsNothing);
    expect(
      find.text('3rd Year 2nd Sem · Tuition (2nd Installment)'),
      findsNothing,
    );
    expect(
      find.text('3rd Year 1st Sem · Final Exam & Lab Fee'),
      findsNothing,
    );

    // DemoIumsRepository records omit semesterSortKey, so "Spring 2026" sorts
    // before "Fall 2026". Tap "Fall 2026" directly to expand that semester.
    await tester.tap(find.text('Fall 2026'));
    await tester.pumpAndSettle();

    expect(
      find.text('3rd Year 2nd Sem · Tuition (2nd Installment)'),
      findsOneWidget,
    );
    expect(
      find.text('3rd Year 2nd Sem · Registration & 1st Installment'),
      findsOneWidget,
    );
    expect(find.text('Hide details'), findsOneWidget);
    expect(
      find.text('3rd Year 1st Sem · Final Exam & Lab Fee'),
      findsNothing,
    );

    // Filter to Due only while Fall 2026 is expanded.
    final dueChip = find.widgetWithText(ChoiceChip, 'Due');
    await tester.scrollUntilVisible(
      dueChip,
      -200,
      scrollable: listScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(dueChip);
    await tester.pumpAndSettle();

    expect(
      find.text('3rd Year 2nd Sem · Tuition (2nd Installment)'),
      findsOneWidget,
    );
    expect(
      find.text('3rd Year 2nd Sem · Registration & 1st Installment'),
      findsNothing,
    );

    await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Hide details'),
      200,
      scrollable: listScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hide details'));
    await tester.pumpAndSettle();

    expect(
      find.text('3rd Year 2nd Sem · Tuition (2nd Installment)'),
      findsNothing,
    );
    expect(find.text('Hide details'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
