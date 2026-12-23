import 'package:aust_iums_admin/update/admin_update_models.dart';
import 'package:aust_iums_admin/update/admin_update_platform.dart';
import 'package:aust_iums_admin/update/admin_update_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeUpdatePlatform implements AdminUpdatePlatform {
  @override
  bool get isSupported => true;

  @override
  Future<AppUpdateEnvironment> getEnvironment() async =>
      const AppUpdateEnvironment(
        versionName: '1.1.0',
        versionCode: 3,
        supportedAbis: <String>['arm64-v8a', 'armeabi-v7a'],
        updatesDir: '',
        canRequestPackageInstalls: true,
        sdkInt: 36,
      );

  @override
  Future<bool> canRequestPackageInstalls() async => true;

  @override
  Future<bool> openUnknownAppSourcesSettings() async => true;

  @override
  Future<ApkInstallResult> installApk(String filePath) async =>
      const ApkInstallResult(status: ApkInstallStatus.launched);

  @override
  Future<void> cleanupOldApks() async {}
}

void main() {
  group('AppVersion', () {
    test('parses admin-v, semver+build, and v-prefixed tags', () {
      expect(
        AppVersion.tryParse('admin-v1.1.0'),
        const AppVersion(major: 1, minor: 1, patch: 0),
      );
      expect(
        AppVersion.tryParse('1.0.1+2'),
        const AppVersion(major: 1, minor: 0, patch: 1, buildNumber: 2),
      );
      expect(
        AppVersion.tryParse('v1.2.0'),
        const AppVersion(major: 1, minor: 2, patch: 0),
      );
    });

    test('compares versions accurately without false tag upgrades', () {
      final current = AppVersion.tryParse('1.1.0+3')!;
      final sameTag = AppVersion.tryParse('admin-v1.1.0')!;
      final newerTag = AppVersion.tryParse('admin-v1.1.1')!;
      final newerBuild = AppVersion.tryParse('1.1.0+4')!;
      final olderTag = AppVersion.tryParse('admin-v1.0.1')!;

      expect(sameTag.isNewerThan(current), isFalse);
      expect(olderTag.isNewerThan(current), isFalse);
      expect(newerTag.isNewerThan(current), isTrue);
      expect(newerBuild.isNewerThan(current), isTrue);
    });
  });

  group('AdminUpdateService (private Vercel Blob portal)', () {
    test('parseLatestReleaseJson selects matching ABI and SHA-256 digest', () {
      const shaArm64 =
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
      const shaArmeabi =
          'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
      const shaX86 =
          'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc';

      final manifest = <String, dynamic>{
        'tag_name': 'admin-v1.2.0',
        'name': 'IUMS Admin v1.2.0',
        'draft': false,
        'prerelease': false,
        'html_url': 'https://aust-iums.vercel.app/admin',
        'body': '- Improved moderation queue\n- Faster refresh',
        'assets': <Map<String, dynamic>>[
          <String, dynamic>{
            'name': 'IUMS-Admin-arm64-v8a.apk',
            'browser_download_url':
                'https://aust-iums.vercel.app/download/admin/arm64',
            'size': 22500000,
            'digest': 'sha256:$shaArm64',
          },
          <String, dynamic>{
            'name': 'IUMS-Admin-armeabi-v7a.apk',
            'browser_download_url':
                'https://aust-iums.vercel.app/download/admin/armeabi',
            'size': 20300000,
            'digest': 'sha256:$shaArmeabi',
          },
          <String, dynamic>{
            'name': 'IUMS-Admin-x86_64.apk',
            'browser_download_url':
                'https://aust-iums.vercel.app/download/admin/x86_64',
            'size': 23800000,
            'digest': 'sha256:$shaX86',
          },
        ],
      };

      final arm64 = AdminUpdateService.parseLatestReleaseJson(
        manifest,
        currentVersion:
            const AppVersion(major: 1, minor: 1, patch: 0, buildNumber: 3),
        supportedAbis: const <String>['arm64-v8a', 'armeabi-v7a'],
      );
      expect(arm64, isNotNull);
      expect(arm64!.asset.name, 'IUMS-Admin-arm64-v8a.apk');
      expect(
        arm64.asset.downloadUrl,
        'https://aust-iums.vercel.app/download/admin/arm64',
      );
      expect(arm64.asset.sha256Hex, shaArm64);

      final armeabi = AdminUpdateService.parseLatestReleaseJson(
        manifest,
        currentVersion:
            const AppVersion(major: 1, minor: 1, patch: 0, buildNumber: 3),
        supportedAbis: const <String>['armeabi-v7a'],
      );
      expect(armeabi, isNotNull);
      expect(armeabi!.asset.name, 'IUMS-Admin-armeabi-v7a.apk');
      expect(armeabi.asset.sha256Hex, shaArmeabi);

      final x86 = AdminUpdateService.parseLatestReleaseJson(
        manifest,
        currentVersion:
            const AppVersion(major: 1, minor: 1, patch: 0, buildNumber: 3),
        supportedAbis: const <String>['x86_64'],
      );
      expect(x86, isNotNull);
      expect(x86!.asset.name, 'IUMS-Admin-x86_64.apk');
      expect(x86.asset.sha256Hex, shaX86);

      // Ignores student v* manifests even if semantically higher.
      final studentManifest = <String, dynamic>{
        ...manifest,
        'tag_name': 'v2.1.4',
      };
      expect(
        AdminUpdateService.parseLatestReleaseJson(
          studentManifest,
          currentVersion:
              const AppVersion(major: 1, minor: 1, patch: 0, buildNumber: 3),
          supportedAbis: const <String>['arm64-v8a'],
        ),
        isNull,
      );
    });

    test('isTrustedUpdateDownloadUri allows only HTTPS aust-iums.vercel.app', () {
      expect(
        AdminUpdateService.isTrustedUpdateDownloadUri(
          Uri.parse('https://aust-iums.vercel.app/download/admin/arm64'),
        ),
        isTrue,
      );
      expect(
        AdminUpdateService.isTrustedUpdateDownloadUri(
          Uri.parse('http://aust-iums.vercel.app/download/admin/arm64'),
        ),
        isFalse,
      );
      expect(
        AdminUpdateService.isTrustedUpdateDownloadUri(
          Uri.parse(
            'https://github.com/SharifulMihan/AUST_IUMS_APK/releases/download/admin-v1.1.0/app.apk',
          ),
        ),
        isFalse,
      );
      expect(
        AdminUpdateService.isTrustedUpdateDownloadUri(
          Uri.parse('https://evil.example.com/admin.apk'),
        ),
        isFalse,
      );
    });

    test('checkForUpdate handles missing auth token cleanly', () async {
      final service = AdminUpdateService(
        platform: _FakeUpdatePlatform(),
        idTokenProvider: ({bool forceRefresh = false}) async => null,
      );

      final autoResult = await service.checkForUpdate(force: false);
      expect(autoResult.status, AppUpdateCheckStatus.upToDate);

      final manualResult = await service.checkForUpdate(force: true);
      expect(manualResult.status, AppUpdateCheckStatus.error);
      expect(manualResult.errorMessage, contains('Sign in as an admin'));
    });
  });
}
