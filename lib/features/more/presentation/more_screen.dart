import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/update/app_update_models.dart';
import '../../../design/components/app_card.dart';
import '../../../design/components/section_header.dart';
import '../../../design/components/student_avatar.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../holidays/domain/holiday_models.dart';
import '../../update/presentation/app_update_sheet.dart';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  void _showAboutDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('About & Privacy — AUST IUMS'),
        content: const SingleChildScrollView(
          child: Text(
            'Student mobile companion for Ahsanullah University of Science & Technology (AUST).\n\n'
            'Privacy & Security:\n'
            '• Connects directly to iums.aust.edu and aust.edu over HTTPS.\n'
            '• Your student ID, name, email, CGPA, payments, and credentials NEVER leave your device (encrypted in Android Keystore).\n'
            '• Shared section quizzes upload only the subject, topic, date/time, section key, and an anonymous Firebase ID — never your student ID or name.\n\n'
            'Developed by Terminal_55',
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(appSessionProvider);
    final profile = ref.watch(profileProvider).valueOrNull;
    final photoBytes = ref.watch(profilePhotoProvider).valueOrNull;
    final unreadNotices = ref.watch(unreadNoticeCountProvider);
    final payments = ref.watch(paymentsProvider).valueOrNull;

    final now = DateTime.now();
    final holidayCalendar = ref.watch(holidaysProvider).valueOrNull ??
        AustHolidayCalendar.defaultCalendar;
    final nextHoliday = holidayCalendar.nextHoliday(now);
    final currencyFmt = NumberFormat('#,##0', 'en_US');
    final semantic = context.semantic;
    final primary = context.colors.primary;

    return Scaffold(
      appBar: AppBar(
        title: const Text('More & Services'),
      ),
      body: AdaptiveContent(
        maxWidth: 780,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
            AppSpacing.xxl,
          ),
          children: [
            // Student identity header
            AppCard(
              onTap: () => context.push('/profile'),
              child: Row(
                children: [
                  StudentAvatar(
                    initials: profile?.initials ?? 'ST',
                    seed: profile?.id ?? session.studentId,
                    photoBytes: photoBytes,
                    radius: 26,
                    borderColor: primary.withValues(alpha: 0.25),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          profile?.name ?? 'AUST Student',
                          style: context.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'ID: ${profile?.id ?? session.studentId ?? 'Portal'} · ${profile?.yearSemester ?? 'View Profile'}',
                          style: context.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // Slightly highlighted Upcoming Holidays section
            Container(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[
                    Color(0xFFECFDF5),
                    Color(0xFFD1FAE5),
                  ],
                ),
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(
                  color: primary.withValues(alpha: 0.32),
                  width: 1.2,
                ),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: primary.withValues(alpha: 0.08),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: primary,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.celebration_outlined,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    'Upcoming Holidays',
                    style: context.textTheme.titleSmall?.copyWith(
                      color: const Color(0xFF064E3B),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (nextHoliday != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.90),
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            border: Border.all(
                              color: primary.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Text(
                            '${nextHoliday.dayBadge} ${nextHoliday.monthShort}',
                            style: context.textTheme.labelSmall?.copyWith(
                              color: primary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      const SizedBox(width: 4),
                      Icon(Icons.chevron_right_rounded, color: primary),
                    ],
                  ),
                  onTap: () => context.push('/holidays'),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            const SectionHeader(title: 'Academics & Finance'),
            const SizedBox(height: AppSpacing.xs),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(
                      Icons.calendar_view_week_outlined,
                      color: primary,
                    ),
                    title: const Text('All Department Routines'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push('/all-routines'),
                  ),
                  const Divider(),
                  ListTile(
                    leading: Icon(
                      Icons.timer_outlined,
                      color: primary,
                    ),
                    title: const Text('Exam & Quiz Countdown'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push('/exams'),
                  ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.account_balance_wallet_outlined),
                    title: const Text('Tuition & Payments'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (payments != null && payments.hasDues)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: semantic.dangerContainer,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.pill),
                            ),
                            child: Text(
                              '৳${currencyFmt.format(payments.totalDueBdt)}',
                              style: context.textTheme.labelSmall?.copyWith(
                                color: semantic.danger,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        const SizedBox(width: 4),
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                    onTap: () => context.push('/payments'),
                  ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.campaign_outlined),
                    title: const Text('Notice Board'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (unreadNotices > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: semantic.infoContainer,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.pill),
                            ),
                            child: Text(
                              '$unreadNotices new',
                              style: context.textTheme.labelSmall?.copyWith(
                                color: semantic.info,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        const SizedBox(width: 4),
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                    onTap: () => context.push('/notices'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            const SectionHeader(title: 'Official IUMS Portal'),
            const SizedBox(height: AppSpacing.xs),
            AppCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: Icon(Icons.public_rounded, color: primary),
                title: const Text('Open Live IUMS Website'),
                trailing: const Icon(Icons.open_in_new_rounded, size: 20),
                onTap: () => context.push('/portal'),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            const SectionHeader(title: 'Support'),
            const SizedBox(height: AppSpacing.xs),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(
                      Icons.feedback_outlined,
                      color: primary,
                    ),
                    title: const Text('Send Feedback'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push('/feedback'),
                  ),
                  const Divider(),
                  const _CheckForUpdatesTile(),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.info_outline_rounded),
                    title: const Text('About App'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _showAboutDialog(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            const SectionHeader(title: 'Security & Notifications'),
            const SizedBox(height: AppSpacing.xs),
            const AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _StaySignedInTile(),
                  Divider(),
                  _NotificationSettingsTile(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CheckForUpdatesTile extends ConsumerStatefulWidget {
  const _CheckForUpdatesTile();

  @override
  ConsumerState<_CheckForUpdatesTile> createState() =>
      _CheckForUpdatesTileState();
}

class _CheckForUpdatesTileState extends ConsumerState<_CheckForUpdatesTile> {
  bool _checking = false;

  Future<void> _checkNow() async {
    if (_checking) return;
    setState(() => _checking = true);
    final service = ref.read(appUpdateServiceProvider);
    final result = await service.checkForUpdate(force: true);
    if (!mounted) return;
    setState(() => _checking = false);

    final messenger = ScaffoldMessenger.of(context);
    switch (result.status) {
      case AppUpdateCheckStatus.updateAvailable:
        final update = result.update;
        if (update != null) {
          ref.read(availableAppUpdateProvider.notifier).state = update;
          await showAppUpdateSheet(
            context: context,
            service: service,
            update: update,
          );
        }
      case AppUpdateCheckStatus.upToDate:
        ref.read(availableAppUpdateProvider.notifier).state = null;
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              "You're on the latest version (${result.currentVersion?.displayLabel ?? 'v1.0.0'}).",
            ),
          ),
        );
      case AppUpdateCheckStatus.unsupportedPlatform:
        messenger.showSnackBar(
          const SnackBar(
            content: Text('In-app updates are available on Android devices.'),
          ),
        );
      case AppUpdateCheckStatus.error:
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              result.errorMessage ??
                  'Could not check for updates. Please try again.',
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final availableUpdate = ref.watch(availableAppUpdateProvider);
    final semantic = context.semantic;
    final primary = context.colors.primary;

    return ListTile(
      leading: Icon(
        Icons.system_update_outlined,
        color: primary,
      ),
      title: const Text('Check for Updates'),
      trailing: _checking
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (availableUpdate != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: semantic.successContainer,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      'Update',
                      style: context.textTheme.labelSmall?.copyWith(
                        color: primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                const SizedBox(width: 4),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
      onTap: _checking ? null : _checkNow,
    );
  }
}

class _StaySignedInTile extends ConsumerStatefulWidget {
  const _StaySignedInTile();

  @override
  ConsumerState<_StaySignedInTile> createState() => _StaySignedInTileState();
}

class _StaySignedInTileState extends ConsumerState<_StaySignedInTile> {
  bool _busy = false;

  Future<void> _onToggle(bool nextValue) async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);

    if (!nextValue) {
      setState(() => _busy = true);
      await ref.read(autoSyncEnabledProvider.notifier).setEnabled(false);
      if (mounted) {
        setState(() => _busy = false);
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Auto-sync disabled and saved credentials removed.'),
          ),
        );
      }
      return;
    }

    // Gate enabling saved credentials behind device biometrics when available.
    setState(() => _busy = true);
    try {
      final biometrics = ref.read(biometricAuthServiceProvider);
      final bioAvailable = await biometrics.hasEnrolledBiometrics();
      if (bioAvailable) {
        final verified = await biometrics.authenticate(
          reason:
              'Verify your identity to enable Stay signed in (auto-sync)',
        );
        if (!verified) {
          if (mounted) {
            messenger.showSnackBar(
              const SnackBar(
                content: Text('Biometric verification cancelled.'),
              ),
            );
          }
          return;
        }
      }

      if (!mounted) return;
      final session = ref.read(appSessionProvider);
      final profile = ref.read(profileProvider).valueOrNull;
      final defaultId = profile?.id ??
          session.studentId ??
          ref.read(appPreferencesProvider)?.lastStudentId ??
          '';

      final entered = await _showCredentialDialog(defaultStudentId: defaultId);
      if (entered == null || !mounted) return;

      if (!session.isDemo) {
        final ok = await ref.read(iumsApiClientProvider).silentLogin(
              studentId: entered.studentId,
              password: entered.password,
              ignorePaused: true,
            );
        if (!ok) {
          if (mounted) {
            messenger.showSnackBar(
              const SnackBar(
                content: Text(
                  'Could not verify credentials with iums.aust.edu. Check your ID/password or sign in via the portal.',
                ),
              ),
            );
          }
          return;
        }
      }

      await ref.read(secureCredentialStoreProvider).saveCredentials(
            studentId: entered.studentId,
            password: entered.password,
          );
      await ref.read(autoSyncEnabledProvider.notifier).setEnabled(true);

      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Stay signed in enabled. Credentials stored in Android Keystore.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<({String studentId, String password})?> _showCredentialDialog({
    required String defaultStudentId,
  }) {
    final idController = TextEditingController(
      text: defaultStudentId == 'N/A' ? '' : defaultStudentId,
    );
    final pwController = TextEditingController();
    var obscure = true;

    return showDialog<({String studentId, String password})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Stay Signed In (Auto-Sync)'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Your credentials are encrypted in Android Keystore and sent only to https://iums.aust.edu when refreshing CGPA or dues.',
                style: ctx.textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: idController,
                decoration: const InputDecoration(
                  labelText: 'IUMS Student ID',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: pwController,
                obscureText: obscure,
                decoration: InputDecoration(
                  labelText: 'IUMS Password',
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                    onPressed: () =>
                        setDialogState(() => obscure = !obscure),
                    icon: Icon(
                      obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final id = idController.text.trim();
                final pw = pwController.text;
                if (id.isEmpty || pw.isEmpty) return;
                Navigator.of(ctx).pop((studentId: id, password: pw));
              },
              child: const Text('Verify & Enable'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final enabled = ref.watch(autoSyncEnabledProvider);
    final primary = context.colors.primary;

    return SwitchListTile(
      secondary: Icon(Icons.verified_user_outlined, color: primary),
      title: const Text('Stay signed in (auto-sync)'),
      subtitle: const Text(
        'Encrypted Keystore credentials for silent CGPA & dues sync',
      ),
      value: enabled,
      onChanged: _busy ? null : _onToggle,
    );
  }
}

class _NotificationSettingsTile extends ConsumerWidget {
  const _NotificationSettingsTile();

  void _openSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (_) => const _NotificationSettingsSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(notificationPrefsProvider);
    final enabledCount = [
      prefs.noticesEnabled,
      prefs.quizzesEnabled,
      prefs.paymentsEnabled,
      prefs.syncUpdatesEnabled,
    ].where((v) => v).length;
    final primary = context.colors.primary;

    return ListTile(
      leading: Icon(Icons.notifications_outlined, color: primary),
      title: const Text('Notification Preferences'),
      subtitle: Text('$enabledCount of 4 alert categories enabled'),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => _openSheet(context),
    );
  }
}

class _NotificationSettingsSheet extends ConsumerWidget {
  const _NotificationSettingsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(notificationPrefsProvider);
    final notifier = ref.read(notificationPrefsProvider.notifier);
    final primary = context.colors.primary;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.xs,
          AppSpacing.md,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              child: Text(
                'Notification Preferences',
                style: context.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            SwitchListTile(
              secondary: Icon(Icons.campaign_outlined, color: primary),
              title: const Text('AUST Notices'),
              subtitle: const Text('Official notices from aust.edu/notice'),
              value: prefs.noticesEnabled,
              onChanged: (v) =>
                  notifier.update(prefs.copyWith(noticesEnabled: v)),
            ),
            const Divider(),
            SwitchListTile(
              secondary: Icon(Icons.quiz_outlined, color: primary),
              title: const Text('Section Quizzes'),
              subtitle:
                  const Text('Quizzes added by classmates in your section'),
              value: prefs.quizzesEnabled,
              onChanged: (v) =>
                  notifier.update(prefs.copyWith(quizzesEnabled: v)),
            ),
            const Divider(),
            SwitchListTile(
              secondary:
                  Icon(Icons.account_balance_wallet_outlined, color: primary),
              title: const Text('Payment Due Alerts'),
              subtitle: const Text('New fee dues and D-7 / D-3 / D-1 reminders'),
              value: prefs.paymentsEnabled,
              onChanged: (v) =>
                  notifier.update(prefs.copyWith(paymentsEnabled: v)),
            ),
            const Divider(),
            SwitchListTile(
              secondary: Icon(Icons.sync_rounded, color: primary),
              title: const Text('Sync & Data Updates'),
              subtitle:
                  const Text('Result publication & semester sync reminders'),
              value: prefs.syncUpdatesEnabled,
              onChanged: (v) =>
                  notifier.update(prefs.copyWith(syncUpdatesEnabled: v)),
            ),
            const SizedBox(height: AppSpacing.sm),
            Container(
              margin: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: context.semantic.subtleSurface,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.battery_saver_outlined,
                    size: 18,
                    color: primary,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      'Tip (Xiaomi / Oppo / Vivo): Allow background activity & disable aggressive battery restrictions for AUST IUMS in Android Settings for reliable exam and quiz reminders.',
                      style: context.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
