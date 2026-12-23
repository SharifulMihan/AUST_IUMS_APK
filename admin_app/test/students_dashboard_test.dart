import 'package:aust_iums_admin/models/admin_models.dart';
import 'package:aust_iums_admin/providers/admin_providers.dart';
import 'package:aust_iums_admin/screens/students_dashboard_screen.dart';
import 'package:aust_iums_admin/theme/admin_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('renders short single-line section row subtitle without term or legacy', (
    WidgetTester tester,
  ) async {
    final now = DateTime.now();
    final sampleDocs = <StudentDeviceDoc>[
      StudentDeviceDoc(
        uid: 'u1',
        sectionKey: 'spring2026_cse_2-1_b',
        isLoggedIn: true,
        lastSeenAt: now.subtract(const Duration(hours: 1)),
        appVersion: '2.1.4',
      ),
      StudentDeviceDoc(
        uid: 'u2',
        sectionKey: 'spring2026_cse_2-1_b',
        isLoggedIn: true,
        lastSeenAt: now.subtract(const Duration(hours: 2)),
        appVersion: '2.1.4',
      ),
      for (var i = 0; i < 6; i++)
        StudentDeviceDoc(
          uid: 'legacy_$i',
          sectionKey: 'spring2026_cse_2-1_b',
        ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          usersStreamProvider.overrideWith(
            (ref) => Stream<List<StudentDeviceDoc>>.value(sampleDocs),
          ),
          quizzesStreamProvider.overrideWith(
            (ref) => Stream<List<AdminQuizDoc>>.value(const <AdminQuizDoc>[]),
          ),
        ],
        child: MaterialApp(
          theme: AdminTheme.dark,
          home: const Scaffold(body: StudentsDashboardScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('CSE · 2-1 · B'), findsOneWidget);
    expect(find.text('8 total · 2 today'), findsOneWidget);
    expect(find.text('2 online'), findsOneWidget);
    expect(find.textContaining('Spring 2026'), findsNothing);
    expect(find.textContaining('active 24h'), findsNothing);
    // Header pill still displays the compact overall legacy count.
    expect(find.text('6 legacy'), findsOneWidget);
  });
}
