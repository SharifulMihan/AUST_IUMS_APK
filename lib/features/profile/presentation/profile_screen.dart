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
  const _ProfileCgpaCard({required this.profile, required this.unlocked, required this.onTap, required this.onHide});

  final StudentProfile profile;
  final bool unlocked;
  final VoidCallback onTap;
  final VoidCallback onHide;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final remaining = (profile.totalCredits - profile.completedCredits).clamp(0.0, double.infinity);
    return AmraustCard(
      key: const Key('profile_cgpa_card'),
      color: AmraustPalette.fillLight,
      radius: AmraustRadii.hero,
      padding: const EdgeInsets.all(14),
      margin: EdgeInsets.zero,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('CGPA', style: AmraustText.style(size: 14, weight: FontWeight.w700, color: Colors.white)),
                    if (unlocked)
                      Text(
                        profile.cgpa > 0 ? profile.cgpa.toStringAsFixed(2) : '—',
                        style: AmraustText.style(size: 23, weight: FontWeight.w800, color: Colors.white),
                      )
                    else
                      Semantics(
                        key: const Key('profile_cgpa_hidden_dots'),
                        label: 'CGPA hidden',
                        excludeSemantics: true,
                        child: const Text('••••', style: TextStyle(fontSize: 17, letterSpacing: 2, color: Colors.white)),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: unlocked ? 'Hide CGPA' : 'Unlock CGPA',
                child: FilledButton(
                  onPressed: unlocked ? onHide : onTap,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AmraustPalette.inkLight,
                    minimumSize: const Size(78, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    textStyle: AmraustText.style(size: 14, weight: FontWeight.w700),
                  ),
                  child: Text(unlocked ? 'Hide' : 'Unlock'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Semantics(
            label: 'Credit progress',
            value: '${(profile.creditCompletionRatio * 100).round()}%',
            child: ExcludeSemantics(
              child: Row(
                children: [
                  for (var i = 0; i < 8; i++) ...[
                    if (i > 0) const SizedBox(width: 4),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          minHeight: 6,
                          value: (profile.creditCompletionRatio * 8 - i).clamp(0.0, 1.0),
                          backgroundColor: const Color(0x44FFFFFF),
                          color: semantic.highlight,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${profile.completedCredits.toStringAsFixed(1)} of ${profile.totalCredits.toStringAsFixed(0)} credits done',
                  style: AmraustText.style(size: 13, color: Colors.white),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '${remaining.toStringAsFixed(1)} to go',
                  textAlign: TextAlign.end,
                  style: AmraustText.style(size: 12, color: semantic.onFillMuted),
                ),
              ),
            ],
          ),
          if (unlocked) ...[
            const SizedBox(height: 4),
            Text(
              'tab for details',
              textAlign: TextAlign.end,
              style: AmraustText.style(size: 12, weight: FontWeight.w600, color: semantic.onFillMuted),
            ),
          ],
        ],
      ),
    );
  }
}
