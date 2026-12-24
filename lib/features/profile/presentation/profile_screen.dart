import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../design/components/app_card.dart';
import '../../../design/components/section_header.dart';
import '../../../design/components/state_views.dart';
import '../../../design/components/student_avatar.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_theme.dart';
import '../../../design/tokens/app_tokens.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);
    final photoBytes = ref.watch(profilePhotoProvider).valueOrNull;
    final cgpaUnlocked = ref.watch(cgpaUnlockedProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Student Profile')),
      body: profileAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => ErrorStateView(
          title: 'Could not load profile',
          message: err.toString(),
          onRetry: () => ref.invalidate(profileProvider),
          onOpenPortal: () => context.push('/portal'),
        ),
        data: (profile) => AdaptiveContent(
          maxWidth: 780,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              AppSpacing.xxl,
            ),
          children: [
            // Digital Student ID card with live IUMS photo
            Container(
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[Color(0xFF065F2D), Color(0xFF0C7B40)],
                ),
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: Row(
                children: [
                  StudentAvatar(
                    initials: profile.initials,
                    seed: profile.id,
                    photoBytes: photoBytes,
                    radius: 30,
                    borderColor: Colors.white.withValues(alpha: 0.55),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          profile.name,
                          style: context.textTheme.titleMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'ID: ${profile.id}',
                          style: AppTheme.tabularNumbersStyle(
                            context.textTheme.bodyMedium!.copyWith(
                              color: Colors.white.withValues(alpha: 0.9),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            const SectionHeader(title: 'Academic Information'),
            const SizedBox(height: AppSpacing.xs),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _DetailRow(
                    icon: Icons.account_balance_outlined,
                    label: 'Department',
                    value: profile.department,
                  ),
                  const Divider(),
                  _DetailRow(
                    icon: Icons.timeline_rounded,
                    label: 'Current Level',
                    value: profile.yearSemester,
                  ),
                  const Divider(),
                  _DetailRow(
                    icon: Icons.groups_outlined,
                    label: 'Section & Group',
                    value: profile.section,
                  ),
                  const Divider(),
                  _DetailRow(
                    icon: Icons.supervisor_account_outlined,
                    label: 'Academic Advisor',
                    value: profile.advisor,
                  ),
                  const Divider(),
                  _DetailRow(
                    icon: Icons.verified_outlined,
                    label: 'Academic Standing',
                    value: cgpaUnlocked
                        ? profile.standing
                        : 'Locked (unlock in Results)',
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            const SectionHeader(title: 'Contact & Personal'),
            const SizedBox(height: AppSpacing.xs),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _DetailRow(
                    icon: Icons.email_outlined,
                    label: 'University Email',
                    value: profile.email,
                  ),
                  const Divider(),
                  _DetailRow(
                    icon: Icons.phone_outlined,
                    label: 'Mobile',
                    value: profile.phone,
                  ),
                  const Divider(),
                  _DetailRow(
                    icon: Icons.bloodtype_outlined,
                    label: 'Blood Group',
                    value: profile.bloodGroup,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            const SectionHeader(title: 'Account'),
            const SizedBox(height: AppSpacing.xs),
            AppCard(
              padding: EdgeInsets.zero,
              borderColor: context.semantic.danger.withValues(alpha: 0.25),
              child: ListTile(
                leading: Icon(
                  Icons.logout_rounded,
                  color: context.semantic.danger,
                ),
                title: Text(
                  'Sign Out',
                  style: TextStyle(
                    color: context.semantic.danger,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: context.semantic.danger.withValues(alpha: 0.7),
                ),
                onTap: () async {
                  await ref.read(appSessionProvider.notifier).signOut();
                  if (context.mounted) {
                    context.go('/login');
                  }
                },
              ),
            ),
          ],
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: context.colors.primary),
      title: Text(label, style: context.textTheme.bodySmall),
      subtitle: Text(
        value,
        style: context.textTheme.bodyLarge?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
