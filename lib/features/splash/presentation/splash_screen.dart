import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../app/startup.dart';
import '../../../core/storage/cgpa_pin_store.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/tokens/app_tokens.dart';
import 'amraust_intro_animation.dart';

/// Animated Amraust splash screen (`01-splash`).
///
/// The vector pencil opens the intro while the painter decodes the letters.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  /// Total duration of the intro motion graphics once playback starts.
  static const Duration introDuration = Duration(seconds: 2);

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  final _sessionPrepared = Completer<void>();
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
      // A Flutter post-frame callback can precede native rasterization.
      // Restore the account now, but keep the full motion visible.
      final firstFrame = ref.read(firstFrameProvider);
      if (firstFrame == null) {
        _startIntro();
      } else {
        unawaited(firstFrame.then((_) => _startIntro()));
      }
      unawaited(_prepareSession());
    });
  }

  Future<void> _prepareSession() async {
    if (!ref.read(sessionReadyProvider)) {
      await ref.read(localSessionProvider.future);
      if (!mounted) return;
    }
    final initial = ref.read(appSessionProvider);
    if (initial.isAuthenticated) {
      ref.read(profileProvider.future).ignore();
      ref.read(routineProvider.future).ignore();
      ref.read(sectionSharedQuizzesProvider);
      if (!initial.isDemo) {
        final studentId = _pinAccountId(initial);
        _pinSessionRevision = initial.sessionRevision;
        _pinStudentId = studentId;
        _needsSetup = await shouldSetUpCgpaPin(
          ref.read(cgpaPinStoreProvider),
          studentId,
        );
        StartupTrace.mark('pin-decision');
      }
    }
    _sessionPrepared.complete();
  }

  String _pinAccountId(AppSessionState session) =>
      normalizeStudentAccountId(session.studentId) ??
      normalizeStudentAccountId(session.identity?.studentId) ??
      normalizeStudentAccountId(
        ref.read(appPreferencesProvider)?.lastStudentId,
      ) ??
      CgpaPinStore.defaultAccountKey;

  void _startIntro() {
    if (!mounted || _introStarted) return;
    _introStarted = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _reducedMotion = true;
      _controller.value = 1.0;
      _navTimer ??= Timer(SplashScreen.introDuration, _navigateNext);
      return;
    }
    StartupTrace.mark('intro-start');
    _controller.forward(from: 0.0);
  }

  void _onAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && !_reducedMotion) {
      _navigateNext();
    }
  }

  Future<void> _navigateNext() async {
    StartupTrace.mark('intro-end');
    if (!_sessionPrepared.isCompleted) await _sessionPrepared.future;
    if (!mounted || _hasNavigated) return;
    _hasNavigated = true;
    final session = ref.read(appSessionProvider);
    if (!session.isAuthenticated) {
      context.go('/login');
      return;
    }
    // The profile can enrich the session during the intro without changing
    // the account whose PIN we checked.
    final samePinAccount =
        session.sessionRevision == _pinSessionRevision &&
        _pinAccountId(session) == _pinStudentId;
    final shouldSetup =
        !session.isDemo &&
        (samePinAccount ? _needsSetup : ref.read(needsCgpaPinSetupProvider));
    ref.read(needsCgpaPinSetupProvider.notifier).state = shouldSetup;
    if (shouldSetup) {
      context.go('/setup-pin');
      return;
    }
    final pendingRoute = ref.read(pendingDeepLinkRouteProvider);
    final tab = switch (pendingRoute) {
      '/quizzes' => '/quizzes',
      '/routine' => '/routine',
      _ => '/home',
    };
    context.go(tab);
    if (pendingRoute != null && pendingRoute.isNotEmpty) {
      ref.read(pendingDeepLinkRouteProvider.notifier).state = null;
      if (pendingRoute != tab) {
        context.push(pendingRoute);
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) && !_introStarted) {
      _introStarted = true;
      _reducedMotion = true;
      _controller.value = 1.0;
      _navTimer ??= Timer(SplashScreen.introDuration, _navigateNext);
    }
  }

  @override
  void dispose() {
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
            child: AmraustIntroAnimation(progress: _controller, isDark: isDark),
          ),
        ),
      ),
    );
  }
}
