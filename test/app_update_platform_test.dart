import 'package:aust_iums/core/update/app_update_models.dart';
import 'package:aust_iums/core/update/app_update_platform.dart';
import 'package:aust_iums/core/update/app_update_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('edu.aust.unofficial.aust_iums/app_updater');
  const platform = MethodChannelAppUpdatePlatform();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const deadline = Duration(seconds: 2);

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('manual check reaches the release server and detects a newer APK', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => {
        'versionName': '3.2.3',
        'versionCode': 2018,
        'supportedAbis': ['arm64-v8a'],
      },
    );
    var tag = 'v3.2.3';
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          handler.resolve(
            Response(
              requestOptions: request,
              statusCode: 200,
              data: {
                'tag_name': tag,
                'assets': [
                  {
                    'name': 'app-arm64-v8a-release.apk',
                    'browser_download_url':
                        'https://github.com/SharifulMihan/AUST_IUMS_APK/releases/download/$tag/app-arm64-v8a-release.apk',
                  },
                ],
              },
            ),
          );
        },
      ),
    );
    final service = AppUpdateService(dio: dio);
    final current = await service.checkForUpdate(force: true).timeout(deadline);
    expect(current.status, AppUpdateCheckStatus.upToDate);
    expect(current.currentVersion?.displayLabel, 'v3.2.3');

    tag = 'v3.2.4';
    final newer = await service.checkForUpdate(force: true).timeout(deadline);
    expect(newer.status, AppUpdateCheckStatus.updateAvailable);
    expect(newer.update?.tagName, tag);
  });

  test('concurrent version reads complete together and later reads refresh permissions', () async {
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'getAppUpdateEnvironment');
      calls++;
      return {
        'versionName': '3.2.3',
        'versionCode': 18,
        'supportedAbis': ['arm64-v8a'],
        'canRequestPackageInstalls': calls > 1,
      };
    });

    final reads = await Future.wait([
      platform.getEnvironment(),
      platform.getEnvironment(),
    ]).timeout(deadline);
    expect(calls, 1);
    expect(reads.first.appVersion.displayLabel, 'v3.2.3');
    expect(reads.last.canRequestPackageInstalls, isFalse);

    final refreshed = await platform.getEnvironment().timeout(deadline);
    expect(refreshed.canRequestPackageInstalls, isTrue);
    expect(calls, 2);
  });

  test('a failed Android version read propagates and can be retried', () async {
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (++calls == 1) throw PlatformException(code: 'environment_error');
      return {'versionName': '3.2.3'};
    });

    await expectLater(
      platform.getEnvironment().timeout(deadline),
      throwsA(isA<PlatformException>()),
    );
    final retried = await platform.getEnvironment().timeout(deadline);
    expect(retried.versionName, '3.2.3');
    expect(calls, 2);
  });
}
