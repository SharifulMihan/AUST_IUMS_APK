import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/network/iums_api_client.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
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
    final prefs = ref.read(appPreferencesProvider);
    final savedId =
        prefs?.isExplicitlySignedOut == true ? null : prefs?.lastStudentId;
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

    final cleanup = ref.read(appSessionProvider.notifier).localSignOut;
    if (cleanup != null) await cleanup;
    if (!mounted) return;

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
      context.go(
        ref.read(needsCgpaPinSetupProvider) ? '/setup-pin' : '/home',
      );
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

  Future<void> _enterGuestMode() async {
    if (_submitting) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _errorMessage = null;
    });
    await ref.read(appSessionProvider.notifier).enterDemoMode();
    if (!mounted) return;
    setState(() => _submitting = false);
    context.go('/home');
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final isDark = context.isDarkMode;
    final isLargeTablet = context.isLargeTablet;

    final logoAsset = isDark
        ? 'assets/logo/logo-on-dark.png'
        : 'assets/logo/logo-on-light.png';

    final formColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Image.asset(
            logoAsset,
            height: 40,
            fit: BoxFit.contain,
            semanticLabel: 'amraust',
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Sign in with your IUMS ID',
          style: AmraustText.tabTitle(
            isTablet: isLargeTablet,
            color: semantic.ink,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Your routine, results, dues and notices load right after.',
          style: AmraustText.body(color: semantic.inkMuted),
        ),
        const SizedBox(height: 28),
        AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AmraustTextField(
                label: 'Student ID',
                hintText: 'Enter your student ID',
                controller: _idController,
                focusNode: _idFocusNode,
                enabled: !_submitting,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.next,
                autofillHints: const <String>[
                  AutofillHints.username,
                ],
                onSubmitted: (_) => _passwordFocusNode.requestFocus(),
              ),
              const SizedBox(height: 18),
              AmraustTextField(
                label: 'IUMS password',
                hintText: 'Enter your password',
                controller: _passwordController,
                focusNode: _passwordFocusNode,
                enabled: !_submitting,
                obscureText: _obscurePassword,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.done,
                autofillHints: const <String>[
                  AutofillHints.password,
                ],
                onSubmitted: (_) => _submit(),
                suffixIcon: IconButton(
                  onPressed: () => setState(
                    () => _obscurePassword = !_obscurePassword,
                  ),
                  tooltip:
                      _obscurePassword ? 'Show password' : 'Hide password',
                  icon: AmraustIcon(
                    _obscurePassword ? 'eye' : 'eye-off',
                    size: 22,
                    color: semantic.inkMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_errorMessage != null) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            decoration: BoxDecoration(
              color: semantic.dangerTint,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              _errorMessage!,
              style: AmraustText.style(
                size: 14.5,
                weight: FontWeight.w600,
                height: 1.35,
                color: semantic.danger,
              ),
            ),
          ),
        ],
        if (_showWebPortalFallback) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: AmraustButton(
              label: 'Sign in via web portal',
              iconName: 'open-link',
              variant: AmraustButtonVariant.text,
              expanded: false,
              onPressed: _submitting ? null : () => context.push('/signin'),
            ),
          ),
        ],
        const SizedBox(height: 24),
        AmraustButton(
          label: 'Sign in',
          variant: AmraustButtonVariant.primary,
          loading: _submitting,
          onPressed: _submit,
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          runSpacing: 4,
          children: [
            AmraustButton(
              label: 'Use the IUMS website',
              variant: AmraustButtonVariant.text,
              expanded: false,
              onPressed: _submitting ? null : () => context.push('/signin'),
            ),
            AmraustButton(
              label: 'Forgot password?',
              variant: AmraustButtonVariant.text,
              expanded: false,
              onPressed: _submitting ? null : () => context.push('/signin'),
            ),
          ],
        ),
      ],
    );

    final bottomGuestSection = Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Divider(height: 1, thickness: 1, color: semantic.hairline),
          const SizedBox(height: 14),
          Text(
            'Try a demo view before signing in',
            style: AmraustText.rowSubtitle(color: semantic.inkMuted),
          ),
          const SizedBox(height: 10),
          Material(
            key: const Key('login_guest_mode_button'),
            color: semantic.tint,
            shape: StadiumBorder(
              side: BorderSide(
                color: semantic.action.withValues(alpha: isDark ? 0.35 : 0.22),
                width: 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _submitting ? null : _enterGuestMode,
              customBorder: const StadiumBorder(),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: AmraustSizes.smallButtonHeight,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AmraustIcon('user', size: 18, color: semantic.action),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Guest mode',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AmraustText.chip(color: semantic.action),
                        ),
                      ),
                      const SizedBox(width: 6),
                      AmraustIcon(
                        'chevron-right',
                        size: 16,
                        color: semantic.action,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: semantic.canvas,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final minHeight =
                (constraints.maxHeight - 40).clamp(0.0, double.infinity);
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: AmraustSpacing.pageSide,
                vertical: 20,
              ),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 420,
                    minHeight: minHeight,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox.shrink(),
                      formColumn,
                      bottomGuestSection,
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
