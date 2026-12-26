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
/// logo assets to finish decoding/painting before starting the 2.5-second
/// intro motion so low-end phones still see the full animation.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  /// Total duration of the intro motion graphics once playback starts.
  static const Duration introDuration = Duration(milliseconds: 2500);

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
  AppSessionState? _initialSession;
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
      _initialSession = initial;
      if (initial.isAuthenticated && !initial.isDemo) {
        final prefs = ref.read(appPreferencesProvider);
        final studentId = normalizeStudentAccountId(initial.studentId) ??
            normalizeStudentAccountId(initial.identity?.studentId) ??
            normalizeStudentAccountId(prefs?.lastStudentId) ??
            CgpaPinStore.defaultAccountKey;
        unawaited(
          shouldSetUpCgpaPin(
            ref.read(cgpaPinStoreProvider),
            studentId,
          ).then((value) => _needsSetup = value),
        );
      }
      unawaited(_beginWhenSplashReady());
    });
  }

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
    final initial = _initialSession;
    final shouldSetup = !session.isDemo &&
        (initial != null && session == initial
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
