// ignore_for_file: invalid_use_of_visible_for_testing_member
// Generates crisp README screenshots directly from the real Flutter app widgets
// using Flutter's bundled Roboto and MaterialIcons fonts.
// Run with: flutter test tool/capture_screenshots_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:aust_iums/app/app.dart';
import 'package:aust_iums/app/providers.dart';
import 'package:aust_iums/core/security/biometric_auth_service.dart';
import 'package:aust_iums/core/storage/app_preferences.dart';
import 'package:aust_iums/core/storage/cgpa_pin_store.dart';
import 'package:aust_iums/features/exams/domain/exam_models.dart';
import 'package:aust_iums/features/more/presentation/more_screen.dart';
import 'package:aust_iums/features/shared/data/demo_iums_repository.dart';
import 'package:aust_iums/features/shared/data/routine_catalog_service.dart';
import 'package:aust_iums/features/shared/domain/models/payment_models.dart';
import 'package:aust_iums/features/shared/domain/models/routine_models.dart';
import 'package:aust_iums/features/shared/domain/models/student_profile.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ScreenshotRepository extends DemoIumsRepository {
  const _ScreenshotRepository(this.catalog);

  final RoutineCatalog catalog;

  @override
  Future<StudentProfile> fetchProfile() async {
    final base = await super.fetchProfile();
    return base.copyWith(
      year: 2,
      academicSemester: 1,
      yearSemester: '2nd Year · 1st Semester',
      batch: 'Spring, 2026',
      theorySection: 'B',
    );
  }

  @override
  Future<List<RoutineClass>> fetchRoutine() async {
    final dept = catalog.findDepartment('CSE');
    final sem = dept?.findSemester(2, 1);
    final realSlots = sem?.slotsForSection('B', labGroup: 'B1');
    if (realSlots != null && realSlots.isNotEmpty) {
      return realSlots;
    }
    return super.fetchRoutine();
  }

  @override
  Future<PaymentSummary> fetchPayments() async {
    final base = await super.fetchPayments();
    return PaymentSummary(
      totalDueBdt: 0,
      totalPaidThisYearBdt: base.totalPaidThisYearBdt,
      nextDeadlineLabel: null,
      records: base.records,
    );
  }
}

Future<void> _loadRealFlutterFonts() async {
  const fontsDir = r'C:\tools\flutter\bin\cache\artifacts\material_fonts';

  Future<void> loadFont(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final fileName in files) {
      final f = File('$fontsDir\\$fileName');
      if (f.existsSync()) {
        final bytes = f.readAsBytesSync();
        loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
      }
    }
    await loader.load();
  }

  await loadFont('Roboto', <String>[
    'roboto-regular.ttf',
    'roboto-medium.ttf',
    'roboto-bold.ttf',
    'roboto-light.ttf',
    'roboto-black.ttf',
  ]);
  await loadFont('MaterialIcons', <String>['materialicons-regular.otf']);
}

Future<void> _saveScreenshot(
  WidgetTester tester,
  GlobalKey boundaryKey,
  String outPath,
) async {
  await tester.runAsync(() async {
    final boundary =
        boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2.5);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final outFile = File(outPath);
    outFile.parent.createSync(recursive: true);
    outFile.writeAsBytesSync(byteData!.buffer.asUint8List());
  });
}

void main() {
  testWidgets('Capture real AUST IUMS screenshots for README', (tester) async {
    await _loadRealFlutterFonts();

    tester.view.physicalSize = const Size(390 * 2.5, 844 * 2.5);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final rawCatalog =
        File('assets/data/aust_routines.json').readAsStringSync();
    final catalog = RoutineCatalog.fromJsonString(rawCatalog);
    final repo = _ScreenshotRepository(catalog);

    // 1. Login Screen
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    var sp = await SharedPreferences.getInstance();
    final boundaryLogin = GlobalKey();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appPreferencesProvider.overrideWithValue(AppPreferences(sp)),
          skipSplashProvider.overrideWithValue(true),
          cgpaPinStoreProvider.overrideWithValue(
            CgpaPinStore(useMemoryFallbackForTest: true),
          ),
        ],
        child: RepaintBoundary(key: boundaryLogin, child: const IumsApp()),
      ),
    );
    await tester.pump();
    await tester.runAsync(() async {
      final ctx = tester.element(find.byType(Image).first);
      await precacheImage(const AssetImage('assets/images/app_logo.png'), ctx);
    });
    await tester.pump(const Duration(milliseconds: 200));
    await _saveScreenshot(tester, boundaryLogin, 'docs/screenshots/01_login.png');

    // Unmount first ProviderScope cleanly before mounting authenticated app
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    // 2. Authenticated Screens (Home locked + Quiz Banner, Routine, Results Unlocked, More, Holidays)
    final sampleQuiz = ScheduledQuiz(
      id: 'demo_quiz_1',
      subjectName: 'CSE 2103 Data Structures Quiz 1',
      topic: 'Linked Lists & Stacks · Room 7A04',
      dateTime: DateTime.now().add(const Duration(days: 2, hours: 6)),
    );
    SharedPreferences.setMockInitialValues(<String, Object>{
      'quiz_schedules_v1_20230104088': ScheduledQuiz.encodeList([sampleQuiz]),
    });
    sp = await SharedPreferences.getInstance();

    final pinStore = CgpaPinStore(useMemoryFallbackForTest: true);
    await pinStore.savePin('20230104088', '1234');
    await pinStore.setBiometricEnabled('20230104088', true);

    final boundaryMain = GlobalKey();
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey<String>('auth_scope'),
        overrides: [
          appPreferencesProvider.overrideWithValue(AppPreferences(sp)),
          skipSplashProvider.overrideWithValue(true),
          initialAccessTokenProvider.overrideWithValue('screenshot_token'),
          iumsRepositoryProvider.overrideWithValue(repo),
          routineCatalogProvider.overrideWith((_) async => catalog),
          cgpaPinStoreProvider.overrideWithValue(pinStore),
          biometricAuthServiceProvider.overrideWithValue(
            BiometricAuthService(
              overrideBiometricAvailable: true,
              overrideAuthResult: true,
            ),
          ),
        ],
        child: RepaintBoundary(key: boundaryMain, child: const IumsApp()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    await _saveScreenshot(
      tester,
      boundaryMain,
      'docs/screenshots/02_home_dashboard.png',
    );

    // 3. Routine Tab (Sunday CSE 2.1 Section B)
    await tester.tap(find.text('Routine'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final sunChip = find.ancestor(
      of: find.text('Sun'),
      matching: find.byType(ChoiceChip),
    );
    await tester.tap(sunChip);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await _saveScreenshot(
      tester,
      boundaryMain,
      'docs/screenshots/03_spring26_routine.png',
    );

    // 4. Results Tab (Locked gate -> Unlock via Fingerprint -> Unlocked Results)
    await tester.tap(find.text('Results'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Unlock Results'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byTooltip('Unlock with Fingerprint'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    await _saveScreenshot(
      tester,
      boundaryMain,
      'docs/screenshots/04_results_analytics.png',
    );

    // 5. More Tab + Upcoming Holidays
    await tester.tap(find.text('More'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(MoreScreen), findsOneWidget);
    await _saveScreenshot(
      tester,
      boundaryMain,
      'docs/screenshots/05_more_services.png',
    );

    await tester.tap(find.text('Upcoming Holidays'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await _saveScreenshot(
      tester,
      boundaryMain,
      'docs/screenshots/06_holidays_2027.png',
    );
  });
}
