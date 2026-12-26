import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../home/presentation/cgpa_pin_dialog.dart';

/// Full-screen mandatory CGPA PIN setup shown right after a new student signs
/// in, before entering the Home dashboard.
class CgpaPinSetupScreen extends ConsumerStatefulWidget {
  const CgpaPinSetupScreen({super.key});

  @override
  ConsumerState<CgpaPinSetupScreen> createState() => _CgpaPinSetupScreenState();
}

class _CgpaPinSetupScreenState extends ConsumerState<CgpaPinSetupScreen> {
  ({String studentId, bool hasBiometrics})? _state;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final store = ref.read(cgpaPinStoreProvider);
    final biometrics = ref.read(biometricAuthServiceProvider);
    final studentId = await resolveCgpaAccountId(ref);
    if (!mounted) return;

    final needsSetup = ref.read(needsCgpaPinSetupProvider) ||
        await shouldSetUpCgpaPin(store, studentId);
    if (!mounted) return;

    if (!needsSetup) {
      _completeAndGoHome();
      return;
    }

    var hasBiometrics = false;
    try {
      hasBiometrics = await biometrics.hasEnrolledBiometrics();
    } catch (_) {}
    if (!mounted) return;

    setState(() {
      _state = (studentId: studentId, hasBiometrics: hasBiometrics);
    });
  }

  void _completeAndGoHome() {
    ref.read(cgpaUnlockedProvider.notifier).state = false;
    ref.read(needsCgpaPinSetupProvider.notifier).state = false;
    if (!mounted) return;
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
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final isLargeTablet = context.isLargeTablet;
    final loaded = _state;

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: semantic.canvas,
        body: SafeArea(
          child: loaded == null
              ? const Center(child: CircularProgressIndicator())
              : Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: isLargeTablet ? 40 : AmraustSpacing.pageSide,
                      vertical: 24,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: isLargeTablet ? 860 : 420,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: semantic.tint,
                              borderRadius: BorderRadius.circular(
                                AmraustRadii.pill,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AmraustIcon(
                                  'lock',
                                  size: 16,
                                  color: semantic.action,
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  'Protect your CGPA',
                                  style: AmraustText.style(
                                    size: 13.5,
                                    weight: FontWeight.w700,
                                    height: 1.2,
                                    color: semantic.action,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                          AmraustPinFlowView(
                            store: ref.read(cgpaPinStoreProvider),
                            biometrics: ref.read(biometricAuthServiceProvider),
                            studentId: loaded.studentId,
                            hasBiometrics: loaded.hasBiometrics,
                            hasExistingPin: false,
                            biometricEnabled: false,
                            embeddedInPage: true,
                            onDarkSurface: false,
                            onUnlocked: (_) => _completeAndGoHome(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
