param([switch]$Community)
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')
$root = (Get-Location).Path
$env:SCREENSHOT_OUT_DIR = "$root/public/assets/current"
New-Item -ItemType Directory -Force .capture/.dart_tool, .capture/test, public/assets/current | Out-Null
Copy-Item ../lib,../assets,../pubspec.yaml,../pubspec.lock .capture -Recurse -Force
Copy-Item ../.dart_tool/package_config.json,../.dart_tool/package_graph.json .capture/.dart_tool -Force
Copy-Item ../assets/logo public/assets -Recurse -Force
Copy-Item ../assets/app-icon/app-icon.svg public/assets -Force
# flutter_tester has no Android system glyph fallback for U+22EE.
# Register Noto in the temporary test build only. No app files are edited.
if (!(Test-Path .capture/NotoSansMath.ttf)) {
  Invoke-WebRequest 'https://raw.githubusercontent.com/google/fonts/main/ofl/notosansmath/NotoSansMath-Regular.ttf' -OutFile .capture/NotoSansMath.ttf
}
$typography = '.capture/lib/design/theme/app_typography.dart'
(Get-Content $typography -Raw).Replace('fontFamily: fontFamily,', "fontFamily: fontFamily, fontFamilyFallback: const ['Noto Math'],") | Set-Content $typography -Encoding utf8
$original = Get-Content ../tool/capture_screenshots_test.dart -Raw
$source = "import 'package:aust_iums/app/router.dart';" + [Environment]::NewLine + $original.Substring(0,$original.IndexOf('// 3. Routine Tab'))
$source = $source.Replace("await _loadRealFlutterFonts();",@'
await _loadRealFlutterFonts();
final symbols = FontLoader('Noto Math')..addFont(Future.value(ByteData.sublistView(File('NotoSansMath.ttf').readAsBytesSync())));
await symbols.load();
final anek = FontLoader('Anek Bangla')..addFont(rootBundle.load('assets/fonts/AnekBangla-VariableFont_wdth,wght.ttf'));
await anek.load();
'@).Replace('assets/images/app_logo.png','assets/logo/logo-on-light.png').Replace('find.byType(Image).first','find.byType(IumsApp)').Replace('final pinStore = CgpaPinStore(useMemoryFallbackForTest: true);','final pinStore = _DemoPinStore();').Replace('2026, 12, 27, 14, 5','2026, 12, 27, 12, 25')
$source = $source.Replace("await tester.pump(const Duration(milliseconds: 450));", "await tester.pump(const Duration(milliseconds: 450)); await settle(tester);")
if ($Community) {
  # Offline fixtures for the new cut. Register local image bytes with the test cache.
  $cache = '.capture/lib/core/cache/media_disk_cache.dart'
  (Get-Content $cache -Raw).Replace('class MediaDiskCache {', 'class MediaDiskCache { void seedFixture(String url, Uint8List bytes) => _putMemory(_cacheKey(url),bytes);') | Set-Content $cache -Encoding utf8
  $originalSteps = Get-Content scripts/steps.dart.txt -Raw
  $source = $source.Insert($source.IndexOf('class _ScreenshotRepository'), (Get-Content scripts/fixtures.dart.txt -Raw) + [Environment]::NewLine)
  $source = $source.Replace('final sharedQuiz = SharedQuizDoc(', 'await prepareClubs(tester); final sharedQuiz = SharedQuizDoc(').Replace('iumsRepositoryProvider.overrideWithValue(repo),', 'iumsRepositoryProvider.overrideWithValue(repo), ...storyOverrides(),')
  $source = $source.Replace('CSE 2103 Data Structures Quiz 1','Data Structures Lab Quiz').Replace('Linked Lists & Stacks · Room 7A04','Stacks and queues · Room 7B06').Replace('DateTime.now().add(const Duration(days: 2, hours: 6))','labTime').Replace('<SharedQuizDoc>[sharedQuiz]','<SharedQuizDoc>[sharedQuiz, theoryQuiz]')
  $source = $source.Replace('01_login.png','story-login.png').Replace('02_home_dashboard.png','story-home.png')
  $source = $source -replace 'routineClockProvider.overrideWithValue\(\s*\(\) => DateTime\(2026, 12, 27, 12, 25\),\s*\),','routineClockProvider.overrideWith((ref){final lead=ref.watch(daysBeforeDue);return () => lead==0?DateTime(2026,12,27,12,25):DateTime(2026,12,29-lead,12,25);}),'
  $source += Get-Content scripts/community.dart.txt -Raw
  $source += [Environment]::NewLine + $originalSteps.Substring($originalSteps.IndexOf('class _DemoPinStore'))
} else {
  $source += Get-Content scripts/steps.dart.txt -Raw
}
Set-Content .capture/test/promo_test.dart $source -Encoding utf8
Set-Location .capture
flutter test --no-pub --reporter expanded test/promo_test.dart
exit $LASTEXITCODE
