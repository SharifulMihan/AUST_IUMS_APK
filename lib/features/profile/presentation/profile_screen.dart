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

/// Flat Amraust Profile screen matching `42-profile` (phone + 2-col tablet).
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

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
                            : () => context.go('/results'),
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
