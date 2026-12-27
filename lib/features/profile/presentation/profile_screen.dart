import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/components/state_views.dart';
import '../../../design/components/student_avatar.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';

import '../../home/presentation/cgpa_pin_dialog.dart';
import '../../shared/domain/models/student_profile.dart';

BuildContext? _activeProfileUnlockContext;
int _activeProfileUnlockToken = 0;

/// Flat Amraust Profile screen matching `42-profile` (phone + 2-col tablet).
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _onCgpaCardTap(
    BuildContext context,
    WidgetRef ref,
    String studentId,
  ) async {
    final isUnlocked = ref.read(cgpaUnlockedProvider);
    if (isUnlocked) {
      context.push('/results');
      return;
    }
    if (_activeProfileUnlockContext != null &&
        _activeProfileUnlockContext!.mounted) {
      return;
    }
    final token = ++_activeProfileUnlockToken;
    _activeProfileUnlockContext = context;
    try {
      final resolvedId =
          await resolveCgpaAccountId(ref, preferredId: studentId);
      if (!context.mounted) return;

      final store = ref.read(cgpaPinStoreProvider);
      final biometrics = ref.read(biometricAuthServiceProvider);
      final unlocked = await showCgpaPinModal(
        context: context,
        store: store,
        biometrics: biometrics,
        studentId: resolvedId,
        onForgotPinReset: () async {
          await store.clearPin(resolvedId);
          await ref.read(appSessionProvider.notifier).signOut();
          if (context.mounted) {
            context.go('/login');
          }
        },
      );
      if (unlocked && context.mounted) {
        ref.read(cgpaUnlockedProvider.notifier).state = true;
      }
    } finally {
      if (_activeProfileUnlockToken == token) {
        _activeProfileUnlockContext = null;
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);
    final photoBytes = ref.watch(profilePhotoProvider).valueOrNull;
    final cgpaUnlocked = ref.watch(cgpaUnlockedProvider);
    final semantic = context.semantic;
    final isDark = context.isDarkMode;
    final isLargeTablet = context.isLargeTablet;

    final header = Padding(
      padding: EdgeInsets.fromLTRB(
        10,
        isLargeTablet ? 20 : 10,
        16,
        isLargeTablet ? 14 : 10,
      ),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: 'Back',
            child: Tooltip(
              message: 'Back',
              child: InkWell(
                onTap: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/more');
                  }
                },
                customBorder: const CircleBorder(),
                child: SizedBox(
                  width: AmraustSizes.touchMin,
                  height: AmraustSizes.touchMin,
                  child: Center(
                    child: AmraustIcon('back', size: 24, color: semantic.ink),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              'Profile',
              style: AmraustText.pageTitle(
                isTablet: isLargeTablet,
                color: semantic.ink,
              ),
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            header,
            Expanded(
              child: profileAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => ErrorStateView(
                  title: 'Could not load profile',
                  message: err.toString(),
                  onRetry: () => ref.invalidate(profileProvider),
                  showOpenPortalAction: true,
                  onOpenPortal: () => context.push('/portal'),
                ),
                data: (profile) {
                  final visitKey = MoreExplorationSections.profileForStudent(profile.id);
                  if (!ref.watch(visitedMoreSectionsProvider).contains(visitKey)) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (context.mounted) {
                        ref.read(visitedMoreSectionsProvider.notifier).markVisited(visitKey);
                      }
                    });
                  }
                  final identityCard = AmraustCard(
                    color: isDark ? semantic.card : semantic.tint,
                    radius: AmraustRadii.hero,
                    margin: EdgeInsets.zero,
                    padding: const EdgeInsets.all(18),
                    child: Row(
                      children: [
                        StudentAvatar(
                          initials: profile.initials,
                          seed: profile.id,
                          photoBytes: photoBytes,
                          radius: 36,
                          borderColor: Colors.transparent,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                profile.name,
                                style: AmraustText.style(
                                  size: 23,
                                  weight: FontWeight.w700,
                                  height: 1.18,
                                  color: semantic.ink,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'ID ${profile.id}',
                                style: AmraustText.style(
                                  size: 15.5,
                                  weight: FontWeight.w400,
                                  height: 1.3,
                                  color: semantic.inkMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );

                  final cgpaCard = _ProfileCgpaCard(
                    profile: profile,
                    unlocked: cgpaUnlocked,
                    onTap: () => _onCgpaCardTap(context, ref, profile.id),
                    onHide: () => ref.read(cgpaUnlockedProvider.notifier).state = false,
                  );

                  final academicSection = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const AmraustSectionTitle(
                        title: 'Academic',
                        horizontalPadding: 0,
                      ),
                      _ProfileDetailRow(
                        iconName: 'results-cap',
                        label: 'Department',
                        value: profile.department,
                      ),
                      _ProfileDetailRow(
                        iconName: 'routine-calendar',
                        label: 'Level',
                        value: profile.yearSemester,
                      ),
                      _ProfileDetailRow(
                        iconName: 'users',
                        label: 'Section and lab group',
                        value: profile.section,
                      ),
                      _ProfileDetailRow(
                        iconName: 'user',
                        label: 'Advisor',
                        value: profile.advisor,
                      ),
                      _ProfileDetailRow(
                        iconName: 'lock',
                        label: 'Academic standing',
                        value: cgpaUnlocked
                            ? profile.standing
                            : 'Unlock in Results',
                        onTap: cgpaUnlocked
                            ? null
                            : () => context.push('/results'),
                      ),
                    ],
                  );

                  final contactSection = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AmraustSectionTitle(
                        title: 'Contact',
                        topPadding: isLargeTablet ? 0 : AmraustSpacing.sectionTop,
                        horizontalPadding: 0,
                      ),
                      _ProfileDetailRow(
                        iconName: 'feedback',
                        label: 'University email',
                        value: profile.email,
                      ),
                      _ProfileDetailRow(
                        iconName: 'phone',
                        label: 'Mobile',
                        value: profile.phone,
                      ),
                      _ProfileDetailRow(
                        iconName: 'info',
                        label: 'Blood group',
                        value: profile.bloodGroup,
                      ),
                    ],
                  );

                  final signOutButton = Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: AmraustButton(
                      label: 'Sign out',
                      variant: AmraustButtonVariant.danger,
                      onPressed: () async {
                        await ref.read(appSessionProvider.notifier).signOut();
                        if (context.mounted) {
                          context.go('/login');
                        }
                      },
                    ),
                  );

                  if (isLargeTablet) {
                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        AmraustSpacing.pageSide,
                        4,
                        AmraustSpacing.pageSide,
                        32,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                identityCard,
                                const SizedBox(height: 12),
                                cgpaCard,
                                academicSection,
                              ],
                            ),
                          ),
                          const SizedBox(width: 28),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                contactSection,
                                signOutButton,
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AmraustSpacing.pageSide,
                      4,
                      AmraustSpacing.pageSide,
                      32,
                    ),
                    child: AdaptiveContent(
                      maxWidth: 640,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          identityCard,
                          const SizedBox(height: 12),
                          cgpaCard,
                          academicSection,
                          contactSection,
                          signOutButton,
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}



class _ProfileDetailRow extends StatelessWidget {
  const _ProfileDetailRow({
    required this.iconName,
    required this.label,
    required this.value,
    this.onTap,
  });

  final String iconName;
  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: AmraustSpacing.rowVertical),
      child: Row(
        children: [
          AmraustIconTile(iconName: iconName),
          const SizedBox(width: AmraustSpacing.rowGap),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: AmraustText.rowSubtitle(color: semantic.inkMuted),
                ),
                const SizedBox(height: 1),
                Text(
                  value,
                  style: AmraustText.rowTitle(color: semantic.ink),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (onTap == null) return row;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AmraustRadii.tile),
      child: row,
    );
  }
}

class _ProfileCgpaCard extends StatelessWidget {
  const _ProfileCgpaCard({
    required this.profile,
    required this.unlocked,
    required this.onTap,
    required this.onHide,
  });

  final StudentProfile profile;
  final bool unlocked;
  final VoidCallback onTap;
  final VoidCallback onHide;

  static String _formatCredits(double value) {
    final rounded = (value * 100).round() / 100;
    if ((rounded - rounded.roundToDouble()).abs() < 0.001) {
      return rounded.round().toString();
    }
    if ((rounded * 10 - (rounded * 10).roundToDouble()).abs() < 0.001) {
      return rounded.toStringAsFixed(1);
    }
    return rounded.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final remaining = (profile.totalCredits - profile.completedCredits)
        .clamp(0.0, double.infinity);
    final progress = profile.creditCompletionRatio;
    final highlight = context.semantic.highlight;
    const muted = AmraustPalette.onFillMutedLight;
    const ink = AmraustPalette.inkLight;

    return Material(
      key: const Key('profile_cgpa_card'),
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(AmraustRadii.card),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment(-0.9, -1.52),
            end: Alignment(0.9, 1.52),
            colors: <Color>[Color(0xFF063D2C), Color(0xFF0D783F)],
            stops: <double>[0.0, 0.926],
          ),
        ),
        child: Stack(
          children: [
            const Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _CgpaContourPainter(),
                ),
              ),
            ),
            InkWell(
              onTap: onTap,
              splashColor: Colors.white.withValues(alpha: 0.10),
              highlightColor: Colors.white.withValues(alpha: 0.06),
              excludeFromSemantics: true,
              canRequestFocus: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 13),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OverflowBar(
                      spacing: 8,
                      overflowSpacing: 8,
                      alignment: MainAxisAlignment.spaceBetween,
                      overflowAlignment: OverflowBarAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'CGPA',
                                    style: AmraustText.style(
                                      size: 14,
                                      weight: FontWeight.w600,
                                      height: 17 / 14,
                                      color: muted,
                                    ),
                                  ),
                                  if (unlocked)
                                    Text(
                                      profile.cgpa > 0
                                          ? profile.cgpa.toStringAsFixed(2)
                                          : '—',
                                      style: AmraustText.style(
                                        size: 39,
                                        weight: FontWeight.w700,
                                        height: 1,
                                        color: Colors.white,
                                        tabular: true,
                                      ),
                                    )
                                  else
                                    Semantics(
                                      key: const Key('profile_cgpa_hidden_dots'),
                                      label: 'CGPA hidden',
                                      excludeSemantics: true,
                                      child: SizedBox(
                                        height: 39,
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            for (var i = 0; i < 4; i++) ...[
                                              if (i > 0) const SizedBox(width: 6),
                                              const SizedBox.square(
                                                dimension: 11,
                                                child: DecoratedBox(
                                                  decoration: BoxDecoration(
                                                    color: Colors.white,
                                                    shape: BoxShape.circle,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (unlocked) ...[
                              const SizedBox(width: 6),
                              IconButton(
                                tooltip: 'Hide CGPA',
                                onPressed: onHide,
                                style: IconButton.styleFrom(
                                  minimumSize: const Size(44, 44),
                                  fixedSize: const Size(44, 44),
                                  padding: const EdgeInsets.only(top: 12),
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  foregroundColor: muted,
                                  overlayColor: Colors.white.withValues(alpha: 0.12),
                                ),
                                icon: const AmraustIcon(
                                  'eye-off',
                                  size: 21,
                                  color: muted,
                                ),
                              ),
                            ],
                          ],
                        ),
                        FilledButton(
                          onPressed: onTap,
                          style: FilledButton.styleFrom(
                            backgroundColor: unlocked ? highlight : Colors.white,
                            foregroundColor: ink,
                            overlayColor: ink.withValues(alpha: 0.08),
                            elevation: 0,
                            minimumSize: const Size(0, 42),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 7,
                            ),
                            shape: const StadiumBorder(),
                            tapTargetSize: MaterialTapTargetSize.padded,
                            textStyle: AmraustText.style(
                              size: 16,
                              weight: FontWeight.w700,
                              height: 21 / 16,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!unlocked) ...[
                                const AmraustIcon(
                                  'fingerprint',
                                  size: 22,
                                  color: AmraustPalette.fillLight,
                                ),
                                const SizedBox(width: 6),
                              ],
                              Flexible(
                                child: Text(
                                  unlocked ? 'View results' : 'Unlock CGPA',
                                ),
                              ),
                              if (unlocked) ...[
                                const SizedBox(width: 6),
                                const AmraustIcon(
                                  'chevron-right',
                                  size: 18,
                                  color: ink,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Semantics(
                      label: 'Credit progress',
                      value: '${(progress * 100).round()}%',
                      child: ExcludeSemantics(
                        child: Row(
                          children: [
                            for (var i = 0; i < 8; i++) ...[
                              if (i > 0) const SizedBox(width: 4),
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(3),
                                  child: SizedBox(
                                    height: 6,
                                    child: DecoratedBox(
                                      decoration: const BoxDecoration(
                                        color: Color(0x38FFFFFF),
                                      ),
                                      child: (progress * 8 - i).clamp(0.0, 1.0) > 0
                                          ? FractionallySizedBox(
                                              alignment: AlignmentDirectional.centerStart,
                                              widthFactor: (progress * 8 - i).clamp(0.0, 1.0),
                                              child: DecoratedBox(
                                                decoration: BoxDecoration(
                                                  color: highlight,
                                                  borderRadius: BorderRadius.circular(3),
                                                ),
                                              ),
                                            )
                                          : null,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 7),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          flex: 2,
                          child: Text(
                            '${_formatCredits(profile.completedCredits)} of '
                            '${_formatCredits(profile.totalCredits)} credits done',
                            style: AmraustText.style(
                              size: 14,
                              weight: FontWeight.w500,
                              height: 18 / 14,
                              color: Colors.white,
                              tabular: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            '${_formatCredits(remaining)} to go',
                            textAlign: TextAlign.end,
                            style: AmraustText.style(
                              size: 14,
                              weight: FontWeight.w500,
                              height: 18 / 14,
                              color: muted,
                              tabular: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CgpaContourPainter extends CustomPainter {
  const _CgpaContourPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF90F1A8).withValues(alpha: 0.13)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..isAntiAlias = true;

    for (var i = 0; i < 12; i++) {
      final w = 116.0 + 15.0 * i;
      final h = 124.0 + 10.0 * i;
      final rightInset = 8.0 - 6.0 * i;
      final left = size.width - rightInset - w;
      final top = -82.0 - 3.0 * i;
      canvas.drawOval(Rect.fromLTWH(left, top, w, h).deflate(0.5), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CgpaContourPainter oldDelegate) => false;
}
