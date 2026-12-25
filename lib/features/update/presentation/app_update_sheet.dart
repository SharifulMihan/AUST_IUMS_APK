import 'dart:async';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/update/app_update_models.dart';
import '../../../core/update/app_update_service.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';

BuildContext? _activeUpdateSheetHostContext;
int _activeUpdateSheetToken = 0;

/// Shows the flat Amraust in-app update sheet (phone) or centered 520dp dialog
/// (tablet) for a verified GitHub Release (`48-update`, `49-update-progress`).
Future<void> showAppUpdateSheet({
  required BuildContext context,
  required AppUpdateService service,
  required AppUpdateInfo update,
}) async {
  if (_activeUpdateSheetHostContext != null &&
      _activeUpdateSheetHostContext!.mounted) {
    return;
  }
  final token = ++_activeUpdateSheetToken;
  _activeUpdateSheetHostContext = context;
  try {
    await showAmraustSheetOrDialog<void>(
      context: context,
      builder: (_) => _AppUpdateSheet(
        service: service,
        update: update,
      ),
    );
  } finally {
    if (_activeUpdateSheetToken == token) {
      _activeUpdateSheetHostContext = null;
    }
  }
}

enum _UpdateSheetPhase {
  ready,
  needsPermission,
  downloading,
  installerOpened,
  error,
  signatureMismatch,
}

class _AppUpdateSheet extends StatefulWidget {
  const _AppUpdateSheet({
    required this.service,
    required this.update,
  });

  final AppUpdateService service;
  final AppUpdateInfo update;

  @override
  State<_AppUpdateSheet> createState() => _AppUpdateSheetState();
}

class _AppUpdateSheetState extends State<_AppUpdateSheet>
    with WidgetsBindingObserver {
  _UpdateSheetPhase _phase = _UpdateSheetPhase.ready;
  CancelToken? _cancelToken;
  int _receivedBytes = 0;
  int _totalBytes = -1;
  String? _downloadedPath;
  String? _errorMessage;
  bool _awaitingInstallPermission = false;
  DateTime? _lastProgressUiUpdate;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _totalBytes = widget.update.asset.sizeBytes;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelToken?.cancel('Sheet closed');
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _awaitingInstallPermission) {
      _awaitingInstallPermission = false;
      unawaited(_resumeAfterPermissionPrompt());
    }
  }

  Future<void> _resumeAfterPermissionPrompt() async {
    final allowed = await widget.service.canRequestPackageInstalls();
    if (!mounted) return;
    if (allowed) {
      await _startDownloadAndInstall();
    } else {
      setState(() {
        _phase = _UpdateSheetPhase.needsPermission;
        _errorMessage =
            'Please turn on "Allow from this source" to install the update.';
      });
    }
  }

  Future<void> _onUpdatePressed() async {
    final allowed = await widget.service.canRequestPackageInstalls();
    if (!mounted) return;
    if (!allowed) {
      setState(() {
        _phase = _UpdateSheetPhase.needsPermission;
        _errorMessage = null;
      });
      return;
    }
    await _startDownloadAndInstall();
  }

  Future<void> _openPermissionSettings() async {
    _awaitingInstallPermission = true;
    final opened = await widget.service.openUnknownAppSourcesSettings();
    if (!opened && mounted) {
      _awaitingInstallPermission = false;
      setState(() {
        _errorMessage =
            'Could not open Android settings. Allow "Install unknown apps" for Amraust in Settings.';
      });
    }
  }

  Future<void> _startDownloadAndInstall() async {
    if (_phase == _UpdateSheetPhase.downloading) return;

    final cancelToken = CancelToken();
    _cancelToken = cancelToken;
    _lastProgressUiUpdate = null;
    setState(() {
      _phase = _UpdateSheetPhase.downloading;
      _receivedBytes = 0;
      _totalBytes = widget.update.asset.sizeBytes;
      _errorMessage = null;
    });

    try {
      final path = await widget.service.downloadAndVerifyUpdate(
        widget.update,
        cancelToken: cancelToken,
        onProgress: (received, total) {
          if (!mounted) return;
          final now = DateTime.now();
          final isComplete = total > 0 && received >= total;
          if (!isComplete &&
              _lastProgressUiUpdate != null &&
              now.difference(_lastProgressUiUpdate!) <
                  const Duration(milliseconds: 100)) {
            return;
          }
          _lastProgressUiUpdate = now;
          setState(() {
            _receivedBytes = received;
            if (total > 0) _totalBytes = total;
          });
        },
      );
      if (!mounted) return;
      _downloadedPath = path;
      await _launchInstaller(path);
    } on DioException catch (error) {
      if (!mounted) return;
      if (CancelToken.isCancel(error)) {
        setState(() {
          _phase = _UpdateSheetPhase.ready;
          _receivedBytes = 0;
          _errorMessage = null;
        });
      } else {
        setState(() {
          _phase = _UpdateSheetPhase.error;
          _errorMessage = 'Download failed. Check your connection and try again.';
        });
      }
    } on AppUpdateException catch (error) {
      if (!mounted) return;
      setState(() {
        _phase = _UpdateSheetPhase.error;
        _errorMessage = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _phase = _UpdateSheetPhase.error;
        _errorMessage = 'Could not download the update. Please try again.';
      });
    } finally {
      if (identical(_cancelToken, cancelToken)) {
        _cancelToken = null;
      }
    }
  }

  Future<void> _launchInstaller(String path) async {
    final installResult = await widget.service.installDownloadedApk(path);
    if (!mounted) return;

    switch (installResult.status) {
      case ApkInstallStatus.launched:
        setState(() {
          _phase = _UpdateSheetPhase.installerOpened;
          _errorMessage = null;
        });
      case ApkInstallStatus.permissionRequired:
        setState(() {
          _phase = _UpdateSheetPhase.needsPermission;
          _errorMessage =
              'Please turn on "Allow from this source" to install the update.';
        });
      case ApkInstallStatus.signatureMismatch:
        setState(() {
          _phase = _UpdateSheetPhase.signatureMismatch;
          _errorMessage = installResult.message ??
              'This update was signed with a different certificate. Uninstall the current app first to install this release.';
        });
      case ApkInstallStatus.packageMismatch:
      case ApkInstallStatus.downgradeNotAllowed:
      case ApkInstallStatus.invalidApk:
      case ApkInstallStatus.installerUnavailable:
      case ApkInstallStatus.failed:
        setState(() {
          _phase = _UpdateSheetPhase.error;
          _errorMessage = installResult.message ??
              'Could not start the Android installer. Please try again.';
        });
    }
  }

  Future<void> _onLaterPressed() async {
    await widget.service.snoozeUpdate(widget.update.tagName);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  void _onCancelDownload() {
    _cancelToken?.cancel('User cancelled update download');
  }

  String _cleanVersion(AppVersion v) => '${v.major}.${v.minor}.${v.patch}';

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final isDark = context.isDarkMode;
    final isDownloading = _phase == _UpdateSheetPhase.downloading;
    final update = widget.update;
    final newVersion = _cleanVersion(update.version);
    final oldVersion = _cleanVersion(update.currentVersion);
    final progressValue =
        (_totalBytes > 0) ? (_receivedBytes / _totalBytes).clamp(0.0, 1.0) : null;
    final percentText =
        progressValue != null ? '${(progressValue * 100).round()}%' : '...';
    final receivedMb = (_receivedBytes / (1024 * 1024)).toStringAsFixed(1);
    final totalMb = _totalBytes > 0
        ? (_totalBytes / (1024 * 1024)).toStringAsFixed(1)
        : null;

    final title = switch (_phase) {
      _UpdateSheetPhase.ready => 'Version $newVersion is ready',
      _UpdateSheetPhase.downloading => 'Downloading version $newVersion',
      _UpdateSheetPhase.needsPermission => 'Allow app updates',
      _UpdateSheetPhase.installerOpened => 'Ready to install',
      _UpdateSheetPhase.signatureMismatch => 'Reinstall required',
      _UpdateSheetPhase.error => 'Update failed',
    };

    return PopScope(
      canPop: !isDownloading,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: AmraustText.sheetTitle(color: semantic.ink),
          ),
          if (_phase == _UpdateSheetPhase.ready) ...[
            const SizedBox(height: 6),
            Text(
              'You have $oldVersion · ${update.asset.formattedSize}',
              style: AmraustText.style(
                size: 16,
                weight: FontWeight.w400,
                height: 1.3,
                color: semantic.inkMuted,
              ),
            ),
            const SizedBox(height: 18),
            for (var i = 0; i < update.highlights.length; i++) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: AmraustIcon(
                      'check',
                      size: 21,
                      color: semantic.action,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      update.highlights[i],
                      style: AmraustText.body(color: semantic.ink),
                    ),
                  ),
                ],
              ),
              if (i < update.highlights.length - 1) const SizedBox(height: 10),
            ],
            const SizedBox(height: 18),
            Text(
              'Your sign-in, PIN and saved data stay as they are.',
              style: AmraustText.style(
                size: 16,
                weight: FontWeight.w400,
                height: 1.4,
                color: semantic.inkMuted,
              ),
            ),
            const SizedBox(height: 20),
            AmraustButton(
              label: 'Update now',
              iconName: 'download',
              onPressed: _onUpdatePressed,
            ),
            const SizedBox(height: 6),
            AmraustButton(
              label: 'Later',
              variant: AmraustButtonVariant.text,
              onPressed: _onLaterPressed,
            ),
          ] else if (_phase == _UpdateSheetPhase.downloading) ...[
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      percentText,
                      style: AmraustText.style(
                        size: 40,
                        weight: FontWeight.w800,
                        width: 84,
                        height: 1.0,
                        color: semantic.action,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      totalMb != null
                          ? '$receivedMb of $totalMb MB'
                          : '$receivedMb MB',
                      textAlign: TextAlign.end,
                      maxLines: 2,
                      style: AmraustText.style(
                        size: 16,
                        weight: FontWeight.w400,
                        height: 1.3,
                        color: semantic.inkMuted,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: progressValue,
                minHeight: 6,
                backgroundColor: semantic.progressTrack,
                valueColor: AlwaysStoppedAnimation<Color>(semantic.fill),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Android asks you to confirm the install when this finishes.',
              style: AmraustText.style(
                size: 16,
                weight: FontWeight.w400,
                height: 1.4,
                color: semantic.inkMuted,
              ),
            ),
            const SizedBox(height: 20),
            AmraustButton(
              label: 'Cancel download',
              variant: AmraustButtonVariant.secondary,
              onDarkSurface: isDark,
              onPressed: _onCancelDownload,
            ),
          ] else if (_phase == _UpdateSheetPhase.needsPermission) ...[
            const SizedBox(height: 10),
            Text(
              'Allow Amraust to install updates. Your saved sign-in and PIN stay safe.',
              style: AmraustText.body(color: semantic.inkMuted),
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                style: AmraustText.rowSubtitle(color: semantic.danger),
              ),
            ],
            const SizedBox(height: 22),
            AmraustButton(
              label: 'Allow & continue',
              iconName: 'settings',
              onPressed: _openPermissionSettings,
            ),
            const SizedBox(height: 6),
            AmraustButton(
              label: 'Cancel',
              variant: AmraustButtonVariant.text,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ] else if (_phase == _UpdateSheetPhase.installerOpened) ...[
            const SizedBox(height: 10),
            Text(
              'Tap Update to finish. Your sign-in and PIN stay intact.',
              style: AmraustText.body(color: semantic.inkMuted),
            ),
            const SizedBox(height: 22),
            if (_downloadedPath != null)
              AmraustButton(
                label: 'Install again',
                onPressed: () => _launchInstaller(_downloadedPath!),
              ),
            const SizedBox(height: 6),
            AmraustButton(
              label: 'Done',
              variant: AmraustButtonVariant.text,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ] else if (_phase == _UpdateSheetPhase.signatureMismatch) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: semantic.dangerTint,
                borderRadius: BorderRadius.circular(AmraustRadii.field),
              ),
              child: Text(
                _errorMessage ??
                    'This update was signed with a different certificate. Uninstall the current app first to install this release.',
                style: AmraustText.body(color: semantic.danger),
              ),
            ),
            const SizedBox(height: 22),
            AmraustButton(
              label: 'OK',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ] else ...[
            const SizedBox(height: 10),
            Text(
              _errorMessage ?? 'Could not update right now. Please try again.',
              style: AmraustText.body(color: semantic.danger),
            ),
            const SizedBox(height: 22),
            AmraustButton(
              label: 'Retry',
              onPressed: _onUpdatePressed,
            ),
            const SizedBox(height: 6),
            AmraustButton(
              label: 'Close',
              variant: AmraustButtonVariant.text,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ],
      ),
    );
  }
}
