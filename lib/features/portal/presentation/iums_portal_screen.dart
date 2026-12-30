import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../app/providers.dart';
import '../../../core/network/iums_endpoints.dart';
import '../../../core/network/notice_links.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/components/state_views.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';

/// Opens [IumsPortalScreen] inside a modal bottom sheet so a student with a
/// cached session can refresh their IUMS token without leaving the current tab.
Future<bool> showReauthModalSheet(
  BuildContext context, {
  String? studentId,
}) async {
  final semantic = context.semantic;
  final isDark = context.isDarkMode;
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    enableDrag: false,
    backgroundColor: semantic.surface,
    barrierColor: semantic.scrim.withValues(alpha: isDark ? 0.72 : 0.65),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AmraustRadii.sheetTop),
      ),
    ),
    clipBehavior: Clip.antiAlias,
    builder: (ctx) => FractionallySizedBox(
      heightFactor: 0.92,
      child: IumsPortalScreen(
        captureSessionMode: true,
        returnToCaller: true,
        prefillStudentId: studentId,
      ),
    ),
  );
  return result == true;
}

/// Safe in-app WebView restricted to AUST HTTPS domains (`iums.aust.edu`,
/// `aust.edu`), styled to match `43-portal`.
class IumsPortalScreen extends ConsumerStatefulWidget {
  const IumsPortalScreen({
    super.key,
    this.captureSessionMode = false,
    this.returnToCaller = false,
    this.prefillStudentId,
    this.initialUrl,
    this.customTitle,
  });

  final bool captureSessionMode;
  final bool returnToCaller;
  final String? prefillStudentId;
  final String? initialUrl;
  final String? customTitle;

  static bool isAllowedAustUri(Uri uri) {
    if (uri.scheme != 'https') return false;
    final host = uri.host.toLowerCase();
    return IumsEndpoints.allowedHosts.contains(host) ||
        host.endsWith('.aust.edu');
  }

  static bool isTrustedIumsPortalUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) return false;
    return uri.scheme == 'https' &&
        uri.host.toLowerCase() == 'iums.aust.edu' &&
        uri.path.startsWith('/ums-web/iums/');
  }

  static Uri resolveInitialUri({
    required bool captureSessionMode,
    String? initialUrl,
  }) {
    if (captureSessionMode) {
      return Uri.parse(IumsEndpoints.loginPortalUrl);
    }
    if (initialUrl != null) {
      final parsed = Uri.tryParse(initialUrl.trim());
      if (parsed != null && isAllowedAustUri(parsed)) {
        return parsed;
      }
    }
    return Uri.parse(IumsEndpoints.portalUrl);
  }

  @override
  ConsumerState<IumsPortalScreen> createState() => _IumsPortalScreenState();
}

class _IumsPortalScreenState extends ConsumerState<IumsPortalScreen> {
  late final WebViewController _controller;

  Timer? _sessionPollTimer;
  int _progress = 0;
  String? _errorDescription;
  bool _canGoBack = false;
  bool _canGoForward = false;
  bool _handoffCompleted = false;

  @override
  void initState() {
    super.initState();
    final targetUri = IumsPortalScreen.resolveInitialUri(
      captureSessionMode: widget.captureSessionMode,
      initialUrl: widget.initialUrl,
    );

    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (mounted) setState(() => _progress = progress);
          },
          onPageStarted: (_) {
            if (mounted) setState(() => _errorDescription = null);
          },
          onUrlChange: (change) {
            final url = change.url ?? '';
            if (IumsPortalScreen.isTrustedIumsPortalUrl(url)) {
              _inspectSessionToken();
            }
          },
          onPageFinished: (url) async {
            await _syncHistoryFlags();
            if (widget.captureSessionMode &&
                url.toLowerCase().contains('/ums-web/login')) {
              await _prefillStudentIdIfAvailable();
            }
            if (!widget.captureSessionMode &&
                IumsPortalScreen.isTrustedIumsPortalUrl(url)) {
              await _syncStoredTokenIntoWebView();
            }
            if (IumsPortalScreen.isTrustedIumsPortalUrl(url)) {
              await _inspectSessionToken();
            }
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true && mounted) {
              setState(() => _errorDescription = error.description);
            }
          },
          onNavigationRequest: (request) async {
            final uri = Uri.tryParse(request.url);
            if (uri == null) return NavigationDecision.prevent;

            if (!request.isMainFrame &&
                uri.scheme == 'about' &&
                uri.path == 'blank') {
              return NavigationDecision.navigate;
            }

            if (request.isMainFrame &&
                !widget.captureSessionMode &&
                (widget.customTitle == 'AUST Notice' ||
                    widget.customTitle == 'AUST Notices') &&
                (NoticeLinks.isPdf(uri) ||
                    !IumsPortalScreen.isAllowedAustUri(uri))) {
              final target = NoticeLinks.parse(request.url);
              if (target == null || !await NoticeLinks.open(target)) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Could not open this attachment. Check your browser and retry.',
                      ),
                    ),
                  );
                }
              }
              return NavigationDecision.prevent;
            }
            if (!IumsPortalScreen.isAllowedAustUri(uri)) {
              if (request.isMainFrame && mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Blocked navigation outside aust.edu (${uri.host}).',
                    ),
                  ),
                );
              }
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      );

    if (widget.captureSessionMode) {
      unawaited(_clearSessionAndLoad(targetUri));
    } else {
      _controller.loadRequest(targetUri);
    }

    if (widget.captureSessionMode) {
      _sessionPollTimer = Timer.periodic(
        const Duration(milliseconds: 1200),
        (_) => _inspectSessionToken(),
      );
    }
  }

  Future<void> _clearSessionAndLoad(Uri targetUri) async {
    final cleanup = ref.read(appSessionProvider.notifier).localSignOut;
    if (cleanup != null) await cleanup;
    if (!mounted) return;

    try {
      await WebViewCookieManager().clearCookies();
    } catch (_) {}
    try {
      await _controller.clearLocalStorage();
    } catch (_) {}
    try {
      await _controller.runJavaScript(
        'try { window.sessionStorage.removeItem("${IumsEndpoints.sessionStorageTokenKey}"); } catch (e) {}',
      );
    } catch (_) {}
    if (!mounted) return;
    await _controller.loadRequest(targetUri);
  }

  @override
  void dispose() {
    _sessionPollTimer?.cancel();
    super.dispose();
  }

  Future<void> _syncStoredTokenIntoWebView() async {
    try {
      final currentUrl = await _controller.currentUrl();
      if (currentUrl == null ||
          !IumsPortalScreen.isTrustedIumsPortalUrl(currentUrl)) {
        return;
      }
      final rawJson =
          await ref.read(secureCredentialStoreProvider).readRawTokenJson();
      if (rawJson == null || rawJson.isEmpty) return;
      final encoded = jsonEncode(rawJson);
      final result = await _controller.runJavaScriptReturningResult(
        '(function() { try { '
        'if (!window.sessionStorage.getItem("${IumsEndpoints.sessionStorageTokenKey}")) { '
        'window.sessionStorage.setItem("${IumsEndpoints.sessionStorageTokenKey}", $encoded); '
        'return "injected"; '
        '} return "present"; } catch (e) { return "error"; } })()',
      );
      if (result.toString().contains('injected') && mounted) {
        await _controller.reload();
      }
    } catch (_) {}
  }

  Future<void> _prefillStudentIdIfAvailable() async {
    final id = widget.prefillStudentId?.trim();
    if (id == null || id.isEmpty || id == 'N/A') return;
    try {
      final encoded = jsonEncode(id);
      await _controller.runJavaScript(
        'try { var el = document.getElementById("userName"); '
        'if (el && !el.value) { el.value = $encoded; } } catch (e) {}',
      );
    } catch (_) {}
  }

  Future<void> _inspectSessionToken() async {
    if (_handoffCompleted || !mounted) return;
    try {
      final currentUrl = await _controller.currentUrl();
      if (currentUrl == null ||
          !IumsPortalScreen.isTrustedIumsPortalUrl(currentUrl)) {
        return;
      }
      final rawResult = await _controller.runJavaScriptReturningResult(
        '(function(){ try { return window.sessionStorage.getItem("${IumsEndpoints.sessionStorageTokenKey}") || ""; } catch(e) { return ""; } })();',
      );
      final parsed = _parseSessionStorageResult(rawResult);
      if (parsed == null || !mounted) return;

      if (widget.captureSessionMode) {
        _handoffCompleted = true;
        _sessionPollTimer?.cancel();
        final tokenStudentId = _extractStudentIdFromTokenJson(parsed.rawJson);
        await ref.read(appSessionProvider.notifier).enterLiveSession(
              accessToken: parsed.accessToken,
              rawTokenJson: parsed.rawJson,
              studentId: tokenStudentId,
              clearCachedDataIfIdentityUnknown: tokenStudentId == null,
              isReauth: widget.returnToCaller,
            );
        if (!mounted) return;
        if (widget.returnToCaller) {
          Navigator.of(context).pop(true);
        } else {
          context.go(
            ref.read(needsCgpaPinSetupProvider) ? '/setup-pin' : '/home',
          );
        }
      } else {
        if (!ref.read(appSessionProvider).isAuthenticated) return;
        ref.read(iumsApiClientProvider).setAccessToken(parsed.accessToken);
        try {
          await ref.read(secureCredentialStoreProvider).saveSessionToken(
                accessToken: parsed.accessToken,
                rawTokenJson: parsed.rawJson,
              );
        } catch (_) {}
      }
    } catch (_) {}
  }

  static ({String accessToken, String rawJson})? _parseSessionStorageResult(
    Object? rawResult,
  ) {
    if (rawResult == null) return null;
    final text = rawResult.toString().trim();
    if (text.isEmpty || text == 'null' || text == '""') return null;

    try {
      final firstDecode = jsonDecode(text);
      if (firstDecode is Map) {
        final token = firstDecode['access_token']?.toString().trim();
        if (token != null && token.isNotEmpty) {
          return (accessToken: token, rawJson: jsonEncode(firstDecode));
        }
      } else if (firstDecode is String && firstDecode.trim().startsWith('{')) {
        final secondDecode = jsonDecode(firstDecode);
        if (secondDecode is Map) {
          final token = secondDecode['access_token']?.toString().trim();
          if (token != null && token.isNotEmpty) {
            return (accessToken: token, rawJson: firstDecode.trim());
          }
        }
      }
    } catch (_) {}

    return null;
  }

  static String? _extractStudentIdFromTokenJson(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is Map) {
        for (final key in const <String>['userId', 'studentId', 'username']) {
          final value = decoded[key]?.toString().trim() ?? '';
          if (value.isNotEmpty && value.toLowerCase() != 'n/a') {
            return value;
          }
        }
      }
    } catch (_) {}
    return null;
  }

  Future<void> _syncHistoryFlags() async {
    final back = await _controller.canGoBack();
    final forward = await _controller.canGoForward();
    if (!mounted) return;
    setState(() {
      _canGoBack = back;
      _canGoForward = forward;
    });
  }

  void _reload() {
    setState(() => _errorDescription = null);
    _controller.reload();
  }

  void _close() {
    if (widget.returnToCaller) {
      Navigator.of(context).maybePop(false);
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final isDark = context.isDarkMode;
    final initialUri = IumsPortalScreen.resolveInitialUri(
      captureSessionMode: widget.captureSessionMode,
      initialUrl: widget.initialUrl,
    );
    final barLabel = widget.captureSessionMode
        ? 'iums.aust.edu'
        : (widget.customTitle ?? initialUri.host);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // Top bar with close, rounded lock/URL pill, and reload
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
              child: Row(
                children: [
                  Semantics(
                    button: true,
                    label: 'Close',
                    child: Tooltip(
                      message: 'Close',
                      child: InkWell(
                        onTap: _close,
                        customBorder: const CircleBorder(),
                        child: SizedBox(
                          width: AmraustSizes.touchMin,
                          height: AmraustSizes.touchMin,
                          child: Center(
                            child: AmraustIcon(
                              'close',
                              size: 22,
                              color: semantic.ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: isDark ? semantic.card : semantic.tint,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AmraustIcon(
                            'lock',
                            size: 16,
                            color: semantic.action,
                          ),
                          const SizedBox(width: 7),
                          Flexible(
                            child: Text(
                              barLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AmraustText.style(
                                size: 15.5,
                                weight: FontWeight.w600,
                                height: 1.2,
                                color: semantic.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Semantics(
                    button: true,
                    label: 'Reload',
                    child: Tooltip(
                      message: 'Reload',
                      child: InkWell(
                        onTap: _reload,
                        customBorder: const CircleBorder(),
                        child: SizedBox(
                          width: AmraustSizes.touchMin,
                          height: AmraustSizes.touchMin,
                          child: Center(
                            child: AmraustIcon(
                              'sync',
                              size: 21,
                              color: semantic.ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_progress > 0 && _progress < 100)
              SizedBox(
                height: 3,
                child: LinearProgressIndicator(
                  value: _progress / 100,
                  backgroundColor: semantic.progressTrack,
                  valueColor: AlwaysStoppedAnimation<Color>(semantic.fill),
                ),
              ),
            Expanded(
              child: _errorDescription != null
                  ? ErrorStateView(
                      title: 'Unable to load page',
                      message: _errorDescription!,
                      onRetry: _reload,
                    )
                  : WebViewWidget(controller: _controller),
            ),
            if (!widget.captureSessionMode)
              Container(
                decoration: BoxDecoration(
                  color: semantic.surface,
                  border: Border(
                    top: BorderSide(color: semantic.hairline, width: 1),
                  ),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    Semantics(
                      button: true,
                      enabled: _canGoBack,
                      label: 'Back',
                      child: Tooltip(
                        message: 'Back',
                        child: InkWell(
                          onTap: _canGoBack
                              ? () => _controller.goBack()
                              : null,
                          customBorder: const CircleBorder(),
                          child: SizedBox(
                            width: AmraustSizes.touchMin,
                            height: AmraustSizes.touchMin,
                            child: Center(
                              child: AmraustIcon(
                                'back',
                                size: 22,
                                color: _canGoBack
                                    ? semantic.ink
                                    : semantic.inkMuted.withValues(alpha: 0.45),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Semantics(
                      button: true,
                      enabled: _canGoForward,
                      label: 'Forward',
                      child: Tooltip(
                        message: 'Forward',
                        child: InkWell(
                          onTap: _canGoForward
                              ? () => _controller.goForward()
                              : null,
                          customBorder: const CircleBorder(),
                          child: SizedBox(
                            width: AmraustSizes.touchMin,
                            height: AmraustSizes.touchMin,
                            child: Center(
                              child: AmraustIcon(
                                'forward',
                                size: 22,
                                color: _canGoForward
                                    ? semantic.ink
                                    : semantic.inkMuted.withValues(alpha: 0.45),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    AmraustButton(
                      label: 'Back to amraust',
                      variant: AmraustButtonVariant.text,
                      compact: true,
                      expanded: false,
                      onPressed: _close,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
