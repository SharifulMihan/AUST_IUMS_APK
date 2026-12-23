import 'package:aust_iums_admin/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('AdminBootstrapApp', () {
    testWidgets('renders readyChild directly when initialError is null', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const AdminBootstrapApp(
          readyChild: Directionality(
            textDirection: TextDirection.ltr,
            child: Text('Ready Console'),
          ),
        ),
      );

      expect(find.text('Ready Console'), findsOneWidget);
      expect(find.text('Unable to start admin app'), findsNothing);
    });

    testWidgets(
      'displays startup error screen and transitions to readyChild after retry succeeds',
      (WidgetTester tester) async {
        var retried = false;

        await tester.pumpWidget(
          AdminBootstrapApp(
            initialError: StateError('Firebase init failed'),
            onRetry: () async {
              retried = true;
            },
            readyChild: const Directionality(
              textDirection: TextDirection.ltr,
              child: Text('Ready Console'),
            ),
          ),
        );

        expect(find.text('Unable to start admin app'), findsOneWidget);
        expect(find.textContaining('Firebase init failed'), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);

        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        expect(retried, isTrue);
        expect(find.text('Ready Console'), findsOneWidget);
        expect(find.text('Unable to start admin app'), findsNothing);
      },
    );
  });
}
