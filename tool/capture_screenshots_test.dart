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
import 'package:aust_iums/features/more/presentation/more_screen.dart';
import 'package:aust_iums/features/quizzes/domain/shared_quiz.dart';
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
  const _ScreenshotRepository(this.routineCatalog, {this.profilePhotoBytes});

  final RoutineCatalog routineCatalog;
  final Uint8List? profilePhotoBytes;

  @override
  Future<Uint8List?> fetchProfilePhoto(String studentId) async =>
      profilePhotoBytes;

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
    final dept = routineCatalog.findDepartment('CSE');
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

String? _resolveMaterialFontsDir() {
  final candidates = <String>[];
  final flutterHome = Platform.environment['FLUTTER_HOME']?.trim();
  if (flutterHome != null && flutterHome.isNotEmpty) {
    candidates.add('$flutterHome/bin/cache/artifacts/material_fonts');
  }
  candidates.add('/opt/flutter/bin/cache/artifacts/material_fonts');

  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 8; i++) {
    candidates.add('${dir.path}/bin/cache/artifacts/material_fonts');
    candidates.add('${dir.path}/cache/artifacts/material_fonts');
    candidates.add('${dir.path}/artifacts/material_fonts');
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }

  candidates.add(r'C:\tools\flutter\bin\cache\artifacts\material_fonts');

  for (final path in candidates) {
    if (Directory(path).existsSync()) {
      return path;
    }
  }
  return null;
}

Future<void> _loadRealFlutterFonts() async {
  final fontsDir = _resolveMaterialFontsDir();
  expect(
    fontsDir,
    isNotNull,
    reason: 'Could not locate Flutter material_fonts directory',
  );

  final filesByLowerName = <String, File>{};
  for (final entity in Directory(fontsDir!).listSync()) {
    if (entity is File) {
      final name = entity.uri.pathSegments.last.toLowerCase();
      filesByLowerName[name] = entity;
    }
  }

  Future<bool> loadFont(String family, List<String> fileNames) async {
    final loader = FontLoader(family);
    var loadedCount = 0;
    for (final fileName in fileNames) {
      final f = filesByLowerName[fileName.toLowerCase()];
      if (f != null && f.existsSync()) {
        final bytes = f.readAsBytesSync();
        loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
        loadedCount++;
      }
    }
    if (loadedCount == 0) return false;
    await loader.load();
    return true;
  }

  final loadedRoboto = await loadFont('Roboto', <String>[
    'Roboto-Regular.ttf',
    'Roboto-Medium.ttf',
    'Roboto-Bold.ttf',
    'Roboto-Light.ttf',
    'Roboto-Black.ttf',
    'Roboto-Italic.ttf',
    'Roboto-MediumItalic.ttf',
    'Roboto-BoldItalic.ttf',
  ]);
  final loadedIcons = await loadFont('MaterialIcons', <String>[
    'MaterialIcons-Regular.otf',
  ]);
  expect(
    loadedRoboto,
    isTrue,
    reason: 'Failed to load Roboto font files from $fontsDir',
  );
  expect(
    loadedIcons,
    isTrue,
    reason: 'Failed to load MaterialIcons font file from $fontsDir',
  );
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

    final rawOutDir = Platform.environment['SCREENSHOT_OUT_DIR']?.trim();
    final outDir = (rawOutDir != null && rawOutDir.isNotEmpty)
        ? rawOutDir.replaceAll(RegExp(r'[/\\]+$'), '')
        : 'docs/screenshots';

    final rawAvatarPath = Platform.environment['DEMO_AVATAR_PATH']?.trim();
    Uint8List? avatarBytes;
    if (rawAvatarPath != null && rawAvatarPath.isNotEmpty) {
      final avatarFile = File(rawAvatarPath);
      expect(
        avatarFile.existsSync(),
        isTrue,
        reason: 'DEMO_AVATAR_PATH does not exist: $rawAvatarPath',
      );
      avatarBytes = avatarFile.readAsBytesSync();
    }

    tester.view.physicalSize = const Size(390 * 2.5, 844 * 2.5);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final rawCatalog =
        File('aust-iums-data/routines/spring2026.json').readAsStringSync();
    final catalog = RoutineCatalog.fromJsonString(rawCatalog);
    final repo = _ScreenshotRepository(catalog, profilePhotoBytes: avatarBytes);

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
    await _saveScreenshot(tester, boundaryLogin, '$outDir/01_login.png');

    // Unmount first ProviderScope cleanly before mounting authenticated app
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    // 2. Authenticated Screens (Home locked + Shared Quiz, Routine, Results Unlocked, More, Holidays)
    final sharedQuiz = SharedQuizDoc(
      id: 'demo_shared_quiz_1',
      sectionKey: 'spring2026_cse_2_1_b',
      subjectName: 'CSE 2103 Data Structures Quiz 1',
      topic: 'Linked Lists & Stacks · Room 7A04',
      dateTime: DateTime.now().add(const Duration(days: 2, hours: 6)),
      createdByUid: 'classmate_uid',
      status: 'active',
      reportCount: 0,
    );
    SharedPreferences.setMockInitialValues(<String, Object>{
      'is_signed_in': true,
      'is_demo_mode': true,
      'notification_prompt_shown_v1': true,
      'visited_more_sections_v1': MoreExplorationSections.all.toList(),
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
          iumsRepositoryProvider.overrideWithValue(repo),
          sectionSharedQuizzesProvider.overrideWith(
            (_) => Stream<List<SharedQuizDoc>>.value(
              <SharedQuizDoc>[sharedQuiz],
            ),
          ),
          routineCatalogProvider.overrideWith((_) async => catalog),
          // Sunday 2:05 PM so CSE 2103 Data Structures (1:50 PM - 2:40 PM) is LIVE,
          // morning classes show DONE, and the next class shows upcoming.
          routineClockProvider.overrideWithValue(
            () => DateTime(2026, 12, 27, 14, 5),
          ),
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
    if (avatarBytes != null) {
      final photoBytes = avatarBytes;
      await tester.runAsync(() async {
        final ctx = tester.element(find.byType(IumsApp));
        await precacheImage(MemoryImage(photoBytes), ctx);
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(
        find.byWidgetPredicate(
          (w) => w is Image && w.image is MemoryImage,
        ),
        findsWidgets,
      );
    }
    await _saveScreenshot(
      tester,
      boundaryMain,
      '$outDir/02_home_dashboard.png',
    );

    // 3. Routine Tab (Sunday CSE 2.1 Section B — LIVE class in progress)
    await tester.tap(find.text('Routine'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Sunday (Today)'), findsOneWidget);
    expect(find.text('LIVE'), findsOneWidget);
    await _saveScreenshot(
      tester,
      boundaryMain,
      '$outDir/03_spring26_routine.png',
    );

    // 4. Results Tab (Locked gate -> Unlock via Fingerprint -> Unlocked Results + Expanded First Semester)
    await tester.tap(find.text('Results'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Unlock Results'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byTooltip('Unlock with Fingerprint'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    await tester.tap(find.text('Show details').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    await _saveScreenshot(
      tester,
      boundaryMain,
      '$outDir/04_results_analytics.png',
    );

    // 5. More Tab + Upcoming Holidays
    await tester.tap(find.text('More'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(MoreScreen), findsOneWidget);
    if (avatarBytes != null) {
      expect(
        find.byWidgetPredicate(
          (w) => w is Image && w.image is MemoryImage,
        ),
        findsWidgets,
      );
    }
    await _saveScreenshot(
      tester,
      boundaryMain,
      '$outDir/05_more_services.png',
    );

    await tester.tap(find.text('Upcoming Holidays'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await _saveScreenshot(
      tester,
      boundaryMain,
      '$outDir/06_holidays_2027.png',
    );

    // Unmount cleanly so periodic countdown timers dispose before test exit
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  });
}
