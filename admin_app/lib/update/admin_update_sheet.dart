import 'dart:async';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/admin_theme.dart';
import 'admin_update_models.dart';
import 'admin_update_service.dart';

BuildContext? _activeUpdateSheetHostContext;
int _activeUpdateSheetToken = 0;

/// Shows the Material 3 in-app update sheet for a verified IUMS Admin release.
Future<void> showAdminUpdateSheet({
  required BuildContext context,
  required AdminUpdateService service,
  required AppUpdateInfo update,
}) async {
  if (_activeUpdateSheetHostContext != null &&
      _activeUpdateSheetHostContext!.mounted) {
    return;
  }
  final token = ++_activeUpdateSheetToken;
  _activeUpdateSheetHostContext = context;
  try {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: context.colors.surfaceContainerLowest,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _AdminUpdateSheet(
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

class _AdminUpdateSheet extends StatefulWidget {
  const _AdminUpdateSheet({
    required this.service,
    required this.update,
  });

  final AdminUpdateService service;
  final AppUpdateInfo update;

  @override
  State<_AdminUpdateSheet> createState() => _AdminUpdateSheetState();
}

class _AdminUpdateSheetState extends State<_AdminUpdateSheet>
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
            'Could not open Android settings. Allow "Install unknown apps" for IUMS Admin in Settings.';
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

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final primary = context.colors.primary;
    final isDownloading = _phase == _UpdateSheetPhase.downloading;
    final isDanger = _phase == _UpdateSheetPhase.signatureMismatch ||
        _phase == _UpdateSheetPhase.error;
    final update = widget.update;
    final progressValue =
        (_totalBytes > 0) ? (_receivedBytes / _totalBytes).clamp(0.0, 1.0) : null;
    final percentText =
        progressValue != null ? '${(progressValue * 100).round()}%' : null;
    final receivedMb = (_receivedBytes / (1024 * 1024)).toStringAsFixed(1);
    final totalMb = _totalBytes > 0
        ? (_totalBytes / (1024 * 1024)).toStringAsFixed(1)
        : null;

    return PopScope(
      canPop: !isDownloading,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: isDanger
                        ? semantic.dangerContainer
                        : semantic.successContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    switch (_phase) {
                      _UpdateSheetPhase.needsPermission =>
                        Icons.security_rounded,
                      _UpdateSheetPhase.downloading =>
                        Icons.downloading_rounded,
                      _UpdateSheetPhase.installerOpened =>
                        Icons.check_circle_outline_rounded,
                      _UpdateSheetPhase.signatureMismatch =>
                        Icons.gpp_maybe_outlined,
                      _UpdateSheetPhase.error => Icons.error_outline_rounded,
                      _UpdateSheetPhase.ready => Icons.system_update_rounded,
                    },
                    size: 30,
                    color: isDanger ? semantic.danger : primary,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                switch (_phase) {
                  _UpdateSheetPhase.needsPermission => 'Allow App Updates',
                  _UpdateSheetPhase.downloading => 'Downloading Update',
                  _UpdateSheetPhase.installerOpened => 'Ready to Install',
                  _UpdateSheetPhase.signatureMismatch => 'Reinstall Required',
                  _UpdateSheetPhase.error => 'Update Failed',
                  _UpdateSheetPhase.ready => 'Update Available',
                },
                style: context.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${update.currentVersion.displayLabel} → ${update.version.displayLabel}',
                    style: AdminTheme.tabular(
                      context.textTheme.bodyMedium!.copyWith(
                        fontWeight: FontWeight.w700,
                        color: primary,
                      ),
                    ),
                  ),
                  Text(
                    '· ${update.asset.formattedSize}',
                    style: context.textTheme.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (_phase == _UpdateSheetPhase.ready) ...[
                Container(
                  constraints: const BoxConstraints(maxHeight: 200),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: semantic.subtleSurface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: semantic.cardBorder),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "What's New",
                          style: context.textTheme.titleSmall,
                        ),
                        const SizedBox(height: 8),
                        for (final item in update.highlights) ...[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Container(
                                  width: 5,
                                  height: 5,
                                  decoration: BoxDecoration(
                                    color: primary,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  item,
                                  style: context.textTheme.bodySmall?.copyWith(
                                    color: context.colors.onSurface,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _onUpdatePressed,
                  icon: const Icon(Icons.download_rounded),
                  label: const Text('Update Now'),
                ),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: _onLaterPressed,
                  child: const Text('Later'),
                ),
              ] else if (_phase == _UpdateSheetPhase.needsPermission) ...[
                Text(
                  'Allow IUMS Admin to install updates. Your admin session stays signed in.',
                  style: context.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _errorMessage!,
                    style: context.textTheme.bodySmall?.copyWith(
                      color: semantic.danger,
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _openPermissionSettings,
                  icon: const Icon(Icons.settings_outlined),
                  label: const Text('Allow & Continue'),
                ),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
              ] else if (_phase == _UpdateSheetPhase.downloading) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: progressValue,
                    minHeight: 8,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  totalMb != null
                      ? '${percentText ?? ''} · $receivedMb MB / $totalMb MB'
                      : '$receivedMb MB downloaded...',
                  style: AdminTheme.tabular(
                    context.textTheme.bodySmall!.copyWith(
                      fontWeight: FontWeight.w600,
                      color: context.colors.onSurface,
                    ),
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  'Verifying package integrity…',
                  style: context.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: _onCancelDownload,
                  child: const Text('Cancel'),
                ),
              ] else if (_phase == _UpdateSheetPhase.installerOpened) ...[
                Text(
                  'Tap Update to finish. Your admin session stays intact.',
                  style: context.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                if (_downloadedPath != null)
                  FilledButton.icon(
                    onPressed: () => _launchInstaller(_downloadedPath!),
                    icon: const Icon(Icons.install_mobile_rounded),
                    label: const Text('Install Again'),
                  ),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Done'),
                ),
              ] else if (_phase == _UpdateSheetPhase.signatureMismatch) ...[
                Text(
                  _errorMessage ??
                      'This update was signed with a different certificate. Uninstall the current app first to install this release.',
                  style: context.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('OK'),
                ),
              ] else ...[
                Text(
                  _errorMessage ?? 'Could not update right now. Please try again.',
                  style: context.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _onUpdatePressed,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Retry'),
                ),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Close'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
