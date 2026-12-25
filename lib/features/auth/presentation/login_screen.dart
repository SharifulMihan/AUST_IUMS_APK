import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/network/iums_api_client.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  static const Color _lightHeadingGreen = Color(0xFF136F1E);
  static const Color _darkHeadingGreen = Color(0xFF4ADE80);
  static const Color _lightActionGreen = Color(0xFF007B00);
  static const Color _darkActionGreen = Color(0xFF22A047);
  static const Color _lightLinkBlue = Color(0xFF2B7CB3);
  static const Color _darkLinkBlue = Color(0xFF60A5FA);

  late final TextEditingController _idController;
  late final TextEditingController _passwordController;
  final FocusNode _idFocusNode = FocusNode();
  final FocusNode _passwordFocusNode = FocusNode();

  bool _obscurePassword = true;
  bool _submitting = false;
  String? _errorMessage;
  bool _showWebPortalFallback = false;
  int _consecutiveFailures = 0;

  @override
  void initState() {
    super.initState();
    final savedId = ref.read(appPreferencesProvider)?.lastStudentId?.trim();
    final initialId =
        (savedId != null && savedId.isNotEmpty && savedId != 'N/A')
            ? savedId
            : '';
    _idController = TextEditingController(text: initialId);
    _passwordController = TextEditingController();
  }

  @override
  void dispose() {
    _idController.dispose();
    _passwordController.dispose();
    _idFocusNode.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    FocusScope.of(context).unfocus();

    final id = _idController.text.trim();
    final password = _passwordController.text;
    if (id.isEmpty || password.isEmpty) {
      setState(() {
        _errorMessage = 'Enter your User ID and password.';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    final result = await ref.read(iumsApiClientProvider).loginWithCredentials(
          studentId: id,
          password: password,
        );

    if (!mounted) return;

    if (result.isSuccess && result.accessToken != null) {
      var saved = false;
      try {
        await ref.read(secureCredentialStoreProvider).saveCredentials(
              studentId: id,
              password: password,
            );
        saved = true;
      } catch (_) {}

      if (saved && mounted) {
        await ref.read(autoSyncEnabledProvider.notifier).setEnabled(true);
      }

      if (!mounted) return;
      await ref.read(appSessionProvider.notifier).enterLiveSession(
            accessToken: result.accessToken!,
            rawTokenJson: result.rawTokenJson,
            studentId: id,
          );
      if (!mounted) return;
      setState(() => _submitting = false);
      context.go('/home');
      return;
    }

    _consecutiveFailures++;
    final shouldShowFallback = switch (result.status) {
      IumsLoginStatus.captchaOrLocked ||
      IumsLoginStatus.serverError ||
      IumsLoginStatus.unexpected =>
        true,
      _ => _consecutiveFailures >= 2,
    };

    final message = switch (result.status) {
      IumsLoginStatus.invalidCredentials => 'Invalid User ID or password.',
      IumsLoginStatus.captchaOrLocked =>
        'Additional verification is required. Please sign in via web portal.',
      IumsLoginStatus.networkError =>
        'Could not reach iums.aust.edu. Check your connection.',
      IumsLoginStatus.serverError =>
        'IUMS server is temporarily unavailable. You can try the web portal.',
      IumsLoginStatus.unexpected =>
        'Could not complete sign in. You can try the web portal.',
      IumsLoginStatus.success => 'Could not complete sign in.',
    };

    setState(() {
      _submitting = false;
      _errorMessage = message;
      if (shouldShowFallback) {
        _showWebPortalFallback = true;
      }
    });
  }

  InputDecoration _fieldDecoration({
    required BuildContext context,
    required String hintText,
    required Color borderColor,
    required Color focusedBorderColor,
    required Color fillColor,
    required Color hintColor,
    Widget? suffixIcon,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(4),
      borderSide: BorderSide(color: borderColor, width: 1),
    );
    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(color: hintColor, fontSize: 15),
      filled: true,
      fillColor: fillColor,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      enabledBorder: border,
      border: border,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: BorderSide(color: focusedBorderColor, width: 1.5),
      ),
      suffixIcon: suffixIcon,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;

    final scaffoldColor = isDark ? theme.scaffoldBackgroundColor : Colors.white;
    final headingGreen = isDark ? _darkHeadingGreen : _lightHeadingGreen;
    final actionGreen = isDark ? _darkActionGreen : _lightActionGreen;
    final linkBlue = isDark ? _darkLinkBlue : _lightLinkBlue;
    final titleInk = isDark ? colorScheme.onSurface : const Color(0xFF1F2937);
    final mutedInk =
        isDark ? colorScheme.onSurfaceVariant : const Color(0xFF6B7280);
    final dividerColor =
        isDark ? colorScheme.outlineVariant : const Color(0xFFE5E7EB);
    final fieldFill = isDark ? colorScheme.surfaceContainerLow : Colors.white;
    final fieldBorder =
        isDark ? colorScheme.outline : const Color(0xFFD1D5DB);
    final hintColor =
        isDark ? colorScheme.onSurfaceVariant : const Color(0xFF9CA3AF);

    return Scaffold(
      backgroundColor: scaffoldColor,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Integrated University\nManagement System',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                      color: headingGreen,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Image.asset(
                        'assets/app-icon/app-icon-1024.png',
                        width: 72,
                        height: 78,
                        fit: BoxFit.contain,
                        semanticLabel: 'Amraust Logo',
                      ),
                      const SizedBox(width: 14),
                      Container(
                        width: 4,
                        height: 82,
                        color: dividerColor,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: 'IUMS',
                                    style: TextStyle(
                                      fontSize: 30,
                                      fontWeight: FontWeight.w700,
                                      color: titleInk,
                                      letterSpacing: -0.3,
                                    ),
                                  ),
                                  TextSpan(
                                    text: ' for',
                                    style: TextStyle(
                                      fontSize: 28,
                                      fontStyle: FontStyle.italic,
                                      fontWeight: FontWeight.w400,
                                      color: mutedInk,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Ahsanullah University of\nScience and Technology\n(AUST)',
                              style: TextStyle(
                                fontSize: 13.5,
                                height: 1.35,
                                color: mutedInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 36),
                  Text(
                    'Sign in with your IUMS Id',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: titleInk,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    height: 3,
                    color: actionGreen,
                  ),
                  const SizedBox(height: 24),
                  AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'User ID',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: titleInk,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _idController,
                          focusNode: _idFocusNode,
                          enabled: !_submitting,
                          textInputAction: TextInputAction.next,
                          autocorrect: false,
                          enableSuggestions: false,
                          autofillHints: const <String>[AutofillHints.username],
                          style: TextStyle(color: titleInk, fontSize: 15),
                          onSubmitted: (_) => _passwordFocusNode.requestFocus(),
                          decoration: _fieldDecoration(
                            context: context,
                            hintText: 'Enter your User ID',
                            borderColor: fieldBorder,
                            focusedBorderColor: actionGreen,
                            fillColor: fieldFill,
                            hintColor: hintColor,
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'Password',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: titleInk,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _passwordController,
                          focusNode: _passwordFocusNode,
                          enabled: !_submitting,
                          obscureText: _obscurePassword,
                          textInputAction: TextInputAction.done,
                          autocorrect: false,
                          enableSuggestions: false,
                          autofillHints: const <String>[AutofillHints.password],
                          style: TextStyle(color: titleInk, fontSize: 15),
                          onSubmitted: (_) => _submit(),
                          decoration: _fieldDecoration(
                            context: context,
                            hintText: 'Enter your password',
                            borderColor: fieldBorder,
                            focusedBorderColor: actionGreen,
                            fillColor: fieldFill,
                            hintColor: hintColor,
                            suffixIcon: IconButton(
                              onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                              tooltip: _obscurePassword
                                  ? 'Show password'
                                  : 'Hide password',
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                color: mutedInk,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      _errorMessage!,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: colorScheme.error,
                      ),
                    ),
                  ],
                  if (_showWebPortalFallback) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed:
                            _submitting ? null : () => context.push('/signin'),
                        style: TextButton.styleFrom(
                          foregroundColor: linkBlue,
                          padding: EdgeInsets.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: const Icon(Icons.open_in_browser_rounded, size: 18),
                        label: const Text('Sign in via web portal'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 28),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      FilledButton(
                        onPressed: _submitting ? null : _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: actionGreen,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor:
                              actionGreen.withValues(alpha: 0.7),
                          minimumSize: const Size(148, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        child: _submitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text(
                                'Sign in',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                      TextButton(
                        onPressed:
                            _submitting ? null : () => context.push('/signin'),
                        style: TextButton.styleFrom(
                          foregroundColor: linkBlue,
                        ),
                        child: const Text(
                          'Forgot password?',
                          style: TextStyle(fontSize: 14.5),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 44),
                  Text(
                    '${DateTime.now().year} · Ahsanullah University of Science and Technology',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: mutedInk,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
