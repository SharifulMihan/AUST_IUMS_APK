import 'package:aust_iums_admin/screens/admin_splash_screen.dart';
import 'package:aust_iums_admin/theme/admin_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'AdminSplashScreen displays animated intro and fires onFinished after 2 seconds',
    (tester) async {
      var finished = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AdminTheme.dark,
          home: AdminSplashScreen(
            onFinished: () => finished = true,
          ),
        ),
      );

      expect(find.text('AUST IUMS'), findsOneWidget);
      expect(find.text('ADMIN CONSOLE'), findsOneWidget);
      expect(finished, isFalse);

      await tester.pump(const Duration(milliseconds: 1500));
      expect(finished, isFalse);

      await tester.pump(const Duration(milliseconds: 600));
      expect(finished, isTrue);
    },
  );
}
