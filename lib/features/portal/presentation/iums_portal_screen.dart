import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../app/providers.dart';
import '../../../core/network/iums_endpoints.dart';
import '../../../design/components/state_views.dart';
import '../../../design/theme/app_semantic_colors.dart';

/// Safe in-app WebView restricted to AUST HTTPS domains (`iums.aust.edu`, `aust.edu`).
class IumsPortalScreen extends ConsumerStatefulWidget {
  const IumsPortalScreen({
    super.key,
    this.captureSessionMode = false,
    this.initialUrl,
    this.customTitle,
  });

  final bool captureSessionMode;
  final String? initialUrl;
  final String? customTitle;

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

  bool _isAllowedAustUri(Uri uri) {
    if (uri.scheme != 'https') return false;
    final host = uri.host.toLowerCase();
    return IumsEndpoints.allowedHosts.contains(host) ||
        host.endsWith('.aust.edu');
  }

  @override
  void initState() {
    super.initState();
    final targetUrl = widget.captureSessionMode
        ? IumsEndpoints.loginPortalUrl
        : (widget.initialUrl != null && widget.initialUrl!.startsWith('https://')
            ? widget.initialUrl!
            : IumsEndpoints.portalUrl);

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
            if (url.contains('/ums-web/iums/')) {
              _inspectSessionToken();
            }
          },
          onPageFinished: (url) async {
            await _syncHistoryFlags();
            if (!widget.captureSessionMode && url.contains('/ums-web/iums/')) {
              await _syncStoredTokenIntoWebView();
            }
            if (url.contains('/ums-web/iums/')) {
              await _inspectSessionToken();
            }
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true && mounted) {
              setState(() => _errorDescription = error.description);
            }
          },
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            if (uri == null) return NavigationDecision.prevent;

            if (request.isMainFrame && !_isAllowedAustUri(uri)) {
              if (mounted) {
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
      )
      ..loadRequest(Uri.parse(targetUrl));

    if (widget.captureSessionMode) {
      _sessionPollTimer = Timer.periodic(
        const Duration(milliseconds: 1200),
        (_) => _inspectSessionToken(),
      );
    }
  }

  @override
  void dispose() {
    _sessionPollTimer?.cancel();
    super.dispose();
  }

  Future<void> _syncStoredTokenIntoWebView() async {
    try {
      final rawJson =
          await ref.read(secureCredentialStoreProvider).readRawTokenJson();
      if (rawJson == null || rawJson.isEmpty) return;
      final encoded = jsonEncode(rawJson);
      await _controller.runJavaScript(
        'try { if (!window.sessionStorage.getItem("${IumsEndpoints.sessionStorageTokenKey}")) { '
        'window.sessionStorage.setItem("${IumsEndpoints.sessionStorageTokenKey}", $encoded); '
        '} } catch (e) {}',
      );
    } catch (_) {}
  }

  Future<void> _inspectSessionToken() async {
    if (_handoffCompleted || !mounted) return;
    try {
      final rawResult = await _controller.runJavaScriptReturningResult(
        '(function(){ try { return window.sessionStorage.getItem("${IumsEndpoints.sessionStorageTokenKey}") || ""; } catch(e) { return ""; } })();',
      );
      final parsed = _parseSessionStorageResult(rawResult);
      if (parsed == null) return;

      if (widget.captureSessionMode) {
        _handoffCompleted = true;
        _sessionPollTimer?.cancel();
        await ref.read(appSessionProvider.notifier).enterLiveSession(
              accessToken: parsed.accessToken,
              rawTokenJson: parsed.rawJson,
            );
        if (!mounted) return;
        context.go('/home');
      } else {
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

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final barTitle = widget.captureSessionMode
        ? 'AUST IUMS Sign In'
        : (widget.customTitle ?? 'iums.aust.edu');

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Icon(Icons.lock_rounded, size: 16, color: semantic.success),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                barTitle,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          if (!widget.captureSessionMode) ...[
            IconButton(
              tooltip: 'Back',
              onPressed: _canGoBack ? () => _controller.goBack() : null,
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
            ),
            IconButton(
              tooltip: 'Forward',
              onPressed: _canGoForward ? () => _controller.goForward() : null,
              icon: const Icon(Icons.arrow_forward_ios_rounded, size: 18),
            ),
          ],
          IconButton(
            tooltip: 'Reload',
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
        bottom: _progress > 0 && _progress < 100
            ? PreferredSize(
                preferredSize: const Size.fromHeight(3),
                child: LinearProgressIndicator(value: _progress / 100),
              )
            : null,
      ),
      body: _errorDescription != null
          ? ErrorStateView(
              title: 'Unable to load page',
              message: _errorDescription!,
              onRetry: _reload,
            )
          : WebViewWidget(controller: _controller),
    );
  }
}
