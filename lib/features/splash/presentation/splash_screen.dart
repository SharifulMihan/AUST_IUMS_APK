import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/storage/cgpa_pin_store.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';

/// Calm flat Amraust splash screen (`01-splash`).
///
/// Green in light mode, true black in dark mode, with the Amraust wordmark
/// and tagline. Transitions quickly so app startup never feels delayed.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeIn;
  Timer? _navTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _fadeIn = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    );
    _controller.forward();

    _navTimer = Timer(const Duration(milliseconds: 700), () async {
      if (!mounted) return;
      final session = ref.read(appSessionProvider);
      if (!session.isAuthenticated) {
        context.go('/login');
        return;
      }
      if (!session.isDemo) {
        final prefs = ref.read(appPreferencesProvider);
        final studentId = normalizeStudentAccountId(session.studentId) ??
            normalizeStudentAccountId(session.identity?.studentId) ??
            normalizeStudentAccountId(prefs?.lastStudentId) ??
            CgpaPinStore.defaultAccountKey;
        var hasPin = false;
        try {
          hasPin = await ref.read(cgpaPinStoreProvider).hasPin(studentId);
        } catch (_) {}
        if (!mounted) return;
        if (!hasPin) {
          ref.read(needsCgpaPinSetupProvider.notifier).state = true;
          context.go('/setup-pin');
          return;
        }
        ref.read(needsCgpaPinSetupProvider.notifier).state = false;
      }
      final pendingRoute = ref.read(pendingDeepLinkRouteProvider);
      context.go('/home');
      if (pendingRoute != null && pendingRoute.isNotEmpty) {
        ref.read(pendingDeepLinkRouteProvider.notifier).state = null;
        if (pendingRoute != '/home') {
          context.push(pendingRoute);
        }
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1.0;
    }
  }

  @override
  void dispose() {
    _navTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDarkMode;
    final bg = isDark ? AmraustPalette.canvasDark : AmraustPalette.fillLight;
    final logoAsset = isDark
        ? 'assets/logo/logo-on-dark.png'
        : 'assets/logo/logo-on-green.png';

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeIn,
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 40),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 290),
                      child: Image.asset(
                        logoAsset,
                        width: 290,
                        fit: BoxFit.contain,
                        semanticLabel: 'amraust',
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AmraustSpacing.pageSide,
                  0,
                  AmraustSpacing.pageSide,
                  40,
                ),
                child: Text(
                  'Made by students, for AUST students',
                  textAlign: TextAlign.center,
                  style: AmraustText.style(
                    size: 16,
                    weight: FontWeight.w500,
                    height: 1.3,
                    color: AmraustPalette.onFillMutedLight,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
