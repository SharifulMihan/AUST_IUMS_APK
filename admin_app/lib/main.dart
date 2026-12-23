import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'firebase_options.dart';
import 'providers/admin_providers.dart';
import 'screens/access_denied_screen.dart';
import 'screens/admin_shell.dart';
import 'screens/login_screen.dart';
import 'theme/admin_theme.dart';

Future<void> _initializeFirebase() async {
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } on FirebaseException catch (e) {
    if (e.code != 'duplicate-app') rethrow;
  }
  try {
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: 10 * 1024 * 1024,
    );
  } catch (_) {}
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Object? initialError;
  try {
    await _initializeFirebase();
  } catch (e) {
    initialError = e;
  }

  runApp(
    ProviderScope(
      child: AdminBootstrapApp(
        initialError: initialError,
        onRetry: _initializeFirebase,
      ),
    ),
  );
}

class AdminBootstrapApp extends StatefulWidget {
  const AdminBootstrapApp({
    super.key,
    this.initialError,
    this.onRetry,
    this.readyChild,
  });

  final Object? initialError;
  final Future<void> Function()? onRetry;
  final Widget? readyChild;

  @override
  State<AdminBootstrapApp> createState() => _AdminBootstrapAppState();
}

class _AdminBootstrapAppState extends State<AdminBootstrapApp> {
  Object? _error;
  bool _retrying = false;

  @override
  void initState() {
    super.initState();
    _error = widget.initialError;
  }

  Future<void> _retry() async {
    final retryCallback = widget.onRetry;
    if (retryCallback == null || _retrying) return;
    setState(() => _retrying = true);
    try {
      await retryCallback();
      if (mounted) {
        setState(() => _error = null);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e);
      }
    } finally {
      if (mounted) {
        setState(() => _retrying = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error == null) {
      return widget.readyChild ?? const AustIumsAdminApp();
    }

    return MaterialApp(
      title: 'AUST IUMS Admin',
      debugShowCheckedModeBanner: false,
      theme: AdminTheme.light,
      darkTheme: AdminTheme.dark,
      home: _StartupErrorScreen(
        error: _error!,
        retrying: _retrying,
        onRetry: widget.onRetry == null ? null : _retry,
      ),
    );
  }
}

class _StartupErrorScreen extends StatelessWidget {
  const _StartupErrorScreen({
    required this.error,
    required this.retrying,
    this.onRetry,
  });

  final Object error;
  final bool retrying;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: context.semantic.dangerContainer,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            Icons.error_outline_rounded,
                            color: context.semantic.danger,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Unable to start admin app',
                        style: context.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Initialization failed before the console could load. Please retry.',
                        style: context.textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: context.semantic.subtleSurface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: context.semantic.cardBorder),
                        ),
                        child: SelectableText(
                          '$error',
                          style: context.textTheme.bodySmall?.copyWith(
                            color: context.semantic.danger,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                      if (onRetry != null) ...[
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          onPressed: retrying ? null : onRetry,
                          icon: retrying
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.refresh_rounded),
                          label: const Text('Retry'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AustIumsAdminApp extends ConsumerWidget {
  const AustIumsAdminApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final authAsync = ref.watch(authStateProvider);
    final accessAsync = ref.watch(adminAccessProvider);

    Widget home;
    if (authAsync.isLoading) {
      home = const _SplashScaffold();
    } else if (authAsync.valueOrNull == null) {
      home = const LoginScreen();
    } else if (accessAsync.isLoading) {
      home = const _SplashScaffold(label: 'Verifying admin access...');
    } else if (accessAsync.hasError) {
      final user = authAsync.valueOrNull!;
      home = AccessDeniedScreen(
        user: user,
        message: 'Could not verify admin access: ${accessAsync.error}',
      );
    } else {
      final user = authAsync.valueOrNull!;
      final access = accessAsync.valueOrNull;
      if (access != null && access.isAuthorized) {
        home = const AdminShell();
      } else {
        home = AccessDeniedScreen(
          user: user,
          message: access?.message,
        );
      }
    }

    return MaterialApp(
      title: 'AUST IUMS Admin',
      debugShowCheckedModeBanner: false,
      theme: AdminTheme.light,
      darkTheme: AdminTheme.dark,
      themeMode: themeMode,
      home: home,
    );
  }
}

class _SplashScaffold extends StatelessWidget {
  const _SplashScaffold({this.label});

  final String? label;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            if (label != null) ...[
              const SizedBox(height: 14),
              Text(label!, style: context.textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}
