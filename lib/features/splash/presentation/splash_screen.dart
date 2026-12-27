import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/storage/cgpa_pin_store.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/tokens/app_tokens.dart';
import 'amraust_intro_animation.dart';

/// Animated Amraust splash screen (`01-splash`).
///
/// Green in light mode, true black in dark mode. Waits for the splash page and
/// logo assets to finish decoding/painting before starting the 2-second
/// intro motion so low-end phones still see the full animation.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  /// Total duration of the intro motion graphics once playback starts.
  static const Duration introDuration = Duration(seconds: 2);

  /// Brief settle delay after first painted frame before starting motion so
  /// cold-start launch window handoff and shader compilation finish cleanly.
  static const Duration settleDelay = Duration(milliseconds: 180);

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _startTimer;
  Timer? _navTimer;
  bool _introStarted = false;
  bool _hasNavigated = false;
  bool _reducedMotion = false;
  int? _pinSessionRevision;
  String? _pinStudentId;
  bool _needsSetup = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: SplashScreen.introDuration,
    )..addStatusListener(_onAnimationStatus);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final initial = ref.read(appSessionProvider);
      if (initial.isAuthenticated && !initial.isDemo) {
        final studentId = _pinAccountId(initial);
        _pinSessionRevision = initial.sessionRevision;
        _pinStudentId = studentId;
        unawaited(
          shouldSetUpCgpaPin(
            ref.read(cgpaPinStoreProvider),
            studentId,
          ).then((value) => _needsSetup = value),
        );
      }
      if (initial.isAuthenticated) {
        // Home reads this same provider, so it can reuse the result or the
        // in-flight request when the intro finishes.
        ref.read(profileProvider.future).ignore();
      }
      unawaited(_beginWhenSplashReady());
    });
  }

  String _pinAccountId(AppSessionState session) =>
      normalizeStudentAccountId(session.studentId) ??
      normalizeStudentAccountId(session.identity?.studentId) ??
      normalizeStudentAccountId(ref.read(appPreferencesProvider)?.lastStudentId) ??
      CgpaPinStore.defaultAccountKey;

  Future<void> _beginWhenSplashReady() async {
    await AmraustIntroAnimation.precacheAssets(context);
    if (!mounted || _introStarted) return;
    WidgetsBinding.instance.scheduleFrame();
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || _introStarted) return;
    _startTimer = Timer(SplashScreen.settleDelay, _startIntro);
  }

  void _startIntro() {
    if (!mounted || _introStarted) return;
    _introStarted = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _reducedMotion = true;
      _controller.value = 1.0;
      _navTimer ??= Timer(SplashScreen.introDuration, _navigateNext);
      return;
    }
    _controller.forward(from: 0.0);
  }

  void _onAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && !_reducedMotion) {
      _navigateNext();
    }
  }

  void _navigateNext() {
    if (!mounted || _hasNavigated) return;
    _hasNavigated = true;
    final session = ref.read(appSessionProvider);
    if (!session.isAuthenticated) {
      context.go('/login');
      return;
    }
    // The profile can enrich the session during the intro without changing
    // the account whose PIN we checked.
    final samePinAccount = session.sessionRevision == _pinSessionRevision &&
        _pinAccountId(session) == _pinStudentId;
    final shouldSetup = !session.isDemo &&
        (samePinAccount
            ? _needsSetup
            : ref.read(needsCgpaPinSetupProvider));
    ref.read(needsCgpaPinSetupProvider.notifier).state = shouldSetup;
    if (shouldSetup) {
      context.go('/setup-pin');
      return;
    }
    final pendingRoute = ref.read(pendingDeepLinkRouteProvider);
    context.go(pendingRoute == '/quizzes' ? '/quizzes' : '/home');
    if (pendingRoute != null && pendingRoute.isNotEmpty) {
      ref.read(pendingDeepLinkRouteProvider.notifier).state = null;
      if (pendingRoute != '/home' && pendingRoute != '/quizzes') {
        context.push(pendingRoute);
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) && !_introStarted) {
      _startTimer?.cancel();
      _introStarted = true;
      _reducedMotion = true;
      _controller.value = 1.0;
      _navTimer ??= Timer(SplashScreen.introDuration, _navigateNext);
    }
  }

  @override
  void dispose() {
    _startTimer?.cancel();
    _navTimer?.cancel();
    _controller.removeStatusListener(_onAnimationStatus);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDarkMode;
    final bg = isDark ? AmraustPalette.canvasDark : AmraustPalette.fillLight;

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Semantics(
          label: 'amraust',
          image: true,
          child: Center(
            child: AmraustIntroAnimation(
              progress: _controller,
              isDark: isDark,
            ),
          ),
        ),
      ),
    );
  }
}
