import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app_update_models.dart';

/// Platform abstraction for inspecting app metadata, requesting Android 8+
/// unknown-app-source permission, launching verified APK installs, and
/// cleaning up cached update files.
abstract class AppUpdatePlatform {
  bool get isSupported;

  Future<AppUpdateEnvironment> getEnvironment();

  Future<bool> canRequestPackageInstalls();

  Future<bool> openUnknownAppSourcesSettings();

  Future<ApkInstallResult> installApk(String filePath);

  Future<void> cleanupOldApks();
}

/// Native Android implementation backed by [MainActivity]'s MethodChannel.
class MethodChannelAppUpdatePlatform implements AppUpdatePlatform {
  const MethodChannelAppUpdatePlatform({
    this._channel = const MethodChannel(_channelName),
  });

  static const String _channelName = 'edu.aust.unofficial.aust_iums/app_updater';

  final MethodChannel _channel;

  @override
  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  // Multiple launch consumers query the same native metadata in one frame.
  // Share only the in-flight call so changed install permissions stay fresh.
  static final _pending = <MethodChannel, Future<AppUpdateEnvironment>>{};

  @override
  Future<AppUpdateEnvironment> getEnvironment() =>
      _pending[_channel] ??= _readEnvironment().whenComplete(() {
        // Returning remove's value would make this future await itself.
        _pending.remove(_channel);
      });

  Future<AppUpdateEnvironment> _readEnvironment() async {
    final map = await _channel.invokeMapMethod<String, dynamic>(
      'getAppUpdateEnvironment',
    );
    if (map == null) {
      throw const AppUpdateException('Could not read device app information.');
    }

    final abis = (map['supportedAbis'] as List<dynamic>? ?? const <dynamic>[])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);

    return AppUpdateEnvironment(
      versionName: (map['versionName'] as String?)?.trim().isNotEmpty == true
          ? (map['versionName'] as String).trim()
          : '1.0.0',
      versionCode: (map['versionCode'] as num?)?.toInt() ?? 0,
      supportedAbis: abis,
      updatesDir: (map['updatesDir'] as String?) ?? '',
      canRequestPackageInstalls:
          (map['canRequestPackageInstalls'] as bool?) ?? false,
      sdkInt: (map['sdkInt'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  Future<bool> canRequestPackageInstalls() async {
    if (!isSupported) return false;
    final allowed = await _channel.invokeMethod<bool>('canRequestPackageInstalls');
    return allowed ?? false;
  }

  @override
  Future<bool> openUnknownAppSourcesSettings() async {
    if (!isSupported) return false;
    final opened =
        await _channel.invokeMethod<bool>('openUnknownAppSourcesSettings');
    return opened ?? false;
  }

  @override
  Future<ApkInstallResult> installApk(String filePath) async {
    if (!isSupported) {
      return const ApkInstallResult(
        status: ApkInstallStatus.failed,
        message: 'In-app updates are only supported on Android.',
      );
    }
    try {
      await _channel.invokeMethod<String>(
        'installApk',
        <String, dynamic>{'filePath': filePath},
      );
      return const ApkInstallResult(status: ApkInstallStatus.launched);
    } on PlatformException catch (error) {
      return ApkInstallResult(
        status: _mapInstallErrorCode(error.code),
        message: error.message,
      );
    } catch (error) {
      return ApkInstallResult(
        status: ApkInstallStatus.failed,
        message: error.toString(),
      );
    }
  }

  @override
  Future<void> cleanupOldApks() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<bool>('cleanupOldApks');
    } catch (_) {}
  }

  static ApkInstallStatus _mapInstallErrorCode(String code) {
    return switch (code) {
      'permission_required' => ApkInstallStatus.permissionRequired,
      'signature_mismatch' => ApkInstallStatus.signatureMismatch,
      'package_mismatch' => ApkInstallStatus.packageMismatch,
      'downgrade_not_allowed' => ApkInstallStatus.downgradeNotAllowed,
      'invalid_apk' ||
      'signature_verification_failed' => ApkInstallStatus.invalidApk,
      'installer_unavailable' => ApkInstallStatus.installerUnavailable,
      _ => ApkInstallStatus.failed,
    };
  }
}
