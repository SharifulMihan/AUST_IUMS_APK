import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/core/storage/cgpa_pin_store.dart';
import 'package:aust_iums/design/components/amraust_components.dart';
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
      cgpaPinStoreProvider.overrideWithValue(CgpaPinStore(useMemoryFallbackForTest: true)),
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
      'ResultsScreen starts on overview without course details, opens SemesterDetailScreen on tap, and locks back to PIN view',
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
      find.text('Semesters'),
      200,
      scrollable: listScrollable,
    );
    await tester.pumpAndSettle();

    expect(find.text('3rd Year · 1st Semester (Spring 2026)'), findsOneWidget);
    expect(find.text('CSE3101'), findsNothing);
    expect(find.text('Database Management Systems'), findsNothing);
    expect(find.text('CSE2201'), findsNothing);

    await tester.tap(find.text('3rd Year · 1st Semester (Spring 2026)'));
    await tester.pumpAndSettle();

    expect(find.text('Grades'), findsOneWidget);
    expect(find.textContaining('CSE3101'), findsOneWidget);
    expect(find.text('Database Management Systems'), findsOneWidget);
    expect(find.text('CSE2201'), findsNothing);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.textContaining('CSE3101'), findsNothing);
    expect(find.text('Semesters'), findsOneWidget);

    // Lock Results and confirm PIN view appears
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ResultsScreen)),
    );
    await tester.ensureVisible(find.byTooltip('Lock Results'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Lock Results'));
    await tester.pumpAndSettle();
    expect(
      find.text('Choose a 4-digit PIN').evaluate().isNotEmpty ||
          find.text('Enter your PIN to see your results').evaluate().isNotEmpty,
      isTrue,
    );

    container.read(cgpaUnlockedProvider.notifier).state = true;
    await tester.pumpAndSettle();

    expect(find.text('Semesters'), findsOneWidget);
    expect(find.textContaining('CSE3101'), findsNothing);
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
    // DemoIumsRepository omits semesterSortKey, so "Spring 2026" sorts first
    // (expanded by default) and "Fall 2026" starts collapsed ("Show 2 payments").
    expect(find.text('Show 2 payments'), findsOneWidget);
    expect(find.text('Hide payments'), findsOneWidget);
    expect(
      find.text('3rd Year 1st Sem · Final Exam & Lab Fee'),
      findsOneWidget,
    );
    // The due item appears once in the top You owe hero card; Fall 2026's
    // ledger rows remain collapsed until expanded.
    expect(
      find.text('3rd Year 2nd Sem · Tuition (2nd Installment)'),
      findsOneWidget,
    );
    expect(
      find.text('3rd Year 2nd Sem · Registration & 1st Installment'),
      findsNothing,
    );

    // Expand Fall 2026.
    await tester.scrollUntilVisible(
      find.text('Show 2 payments'),
      200,
      scrollable: listScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show 2 payments'));
    await tester.pumpAndSettle();

    expect(
      find.text('3rd Year 2nd Sem · Tuition (2nd Installment)'),
      findsNWidgets(2),
    );
    expect(
      find.text('3rd Year 2nd Sem · Registration & 1st Installment'),
      findsOneWidget,
    );
    expect(find.text('Hide payments'), findsNWidgets(2));

    // Filter to Due only.
    final dueChip = find.widgetWithText(AmraustChip, 'Due');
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
      findsNWidgets(2),
    );
    expect(
      find.text('3rd Year 2nd Sem · Registration & 1st Installment'),
      findsNothing,
    );

    await tester.tap(find.widgetWithText(AmraustChip, 'All'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Hide payments').first,
      200,
      scrollable: listScrollable,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hide payments').first);
    await tester.pumpAndSettle();

    expect(
      find.text('3rd Year 1st Sem · Final Exam & Lab Fee'),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });
}
