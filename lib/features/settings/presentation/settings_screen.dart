import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../design/components/app_card.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/tokens/app_tokens.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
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
          children: const [
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _AutoSyncTile(),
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

class _AutoSyncTile extends ConsumerStatefulWidget {
  const _AutoSyncTile();

  @override
  ConsumerState<_AutoSyncTile> createState() => _AutoSyncTileState();
}

class _AutoSyncTileState extends ConsumerState<_AutoSyncTile> {
  bool _busy = false;
  bool _confirmingDisable = false;

  Future<void> _onToggle(bool nextValue) async {
    if (_busy || _confirmingDisable) return;
    final messenger = ScaffoldMessenger.of(context);

    if (!nextValue) {
      _confirmingDisable = true;
      final bool confirmed;
      try {
        confirmed = await _showDisableConfirmationDialog();
      } finally {
        _confirmingDisable = false;
      }
      if (!confirmed || !mounted) return;

      setState(() => _busy = true);
      try {
        await ref.read(autoSyncEnabledProvider.notifier).setEnabled(false);
        if (mounted) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text('Auto-sync disabled.'),
            ),
          );
        }
      } catch (_) {
        if (mounted) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text('Could not disable Auto-sync. Please try again.'),
            ),
          );
        }
      } finally {
        if (mounted) setState(() => _busy = false);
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
          reason: 'Verify your identity to enable Auto-Sync',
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
      final lockedId = normalizeStudentAccountId(defaultId);

      final entered = await _showCredentialDialog(defaultStudentId: defaultId);
      if (entered == null || !mounted) return;

      if (lockedId != null && entered.studentId != lockedId) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'Sign out first before enabling Auto-Sync for a different account.',
            ),
          ),
        );
        return;
      }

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
                  'Could not verify credentials. Check your ID and password.',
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
            content: Text('Auto-sync enabled.'),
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
    final lockedId = normalizeStudentAccountId(defaultStudentId);
    final idController = TextEditingController(
      text: lockedId ?? (defaultStudentId == 'N/A' ? '' : defaultStudentId),
    );
    final pwController = TextEditingController();
    var obscure = true;

    return showDialog<({String studentId, String password})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Enable Auto-Sync'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Credentials stay encrypted on your device and are sent only to iums.aust.edu.',
                style: ctx.textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: idController,
                readOnly: lockedId != null,
                decoration: InputDecoration(
                  labelText: 'IUMS Student ID',
                  prefixIcon: const Icon(Icons.badge_outlined),
                  helperText: lockedId != null
                      ? 'Sign out first to use a different account'
                      : null,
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

  Future<bool> _showDisableConfirmationDialog() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(
          Icons.sync_disabled_rounded,
          color: ctx.colors.error,
          size: 28,
        ),
        title: const Text('Disable Auto-Sync?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you sure to disable auto sync with your IUMS account?',
              style: ctx.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Your saved encrypted credentials will be removed from this device.',
              style: ctx.textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: ctx.colors.error,
              foregroundColor: ctx.colors.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Sure'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  @override
  Widget build(BuildContext context) {
    final enabled = ref.watch(autoSyncEnabledProvider);
    final primary = context.colors.primary;

    return SwitchListTile(
      secondary: _busy
          ? const SizedBox(
              width: 24,
              height: 24,
              child: Padding(
                padding: EdgeInsets.all(2),
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          : Icon(Icons.sync_rounded, color: primary),
      title: const Text('Auto-Sync'),
      subtitle: const Text('Keep CGPA & dues up to date'),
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
      title: const Text('Notifications'),
      subtitle: Text('$enabledCount of 4 enabled'),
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
                'Notifications',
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
              onChanged: (v) {
                if (v) {
                  unawaited(
                    ref.read(examNotificationServiceProvider).requestPermission(),
                  );
                }
                notifier.update(prefs.copyWith(noticesEnabled: v));
              },
            ),
            const Divider(),
            SwitchListTile(
              secondary: Icon(Icons.quiz_outlined, color: primary),
              title: const Text('Section Quizzes'),
              subtitle:
                  const Text('Quizzes added by classmates in your section'),
              value: prefs.quizzesEnabled,
              onChanged: (v) {
                if (v) {
                  unawaited(
                    ref.read(examNotificationServiceProvider).requestPermission(),
                  );
                }
                notifier.update(prefs.copyWith(quizzesEnabled: v));
              },
            ),
            const Divider(),
            SwitchListTile(
              secondary:
                  Icon(Icons.account_balance_wallet_outlined, color: primary),
              title: const Text('Payment Due Alerts'),
              subtitle: const Text('New fee dues and D-7 / D-3 / D-1 reminders'),
              value: prefs.paymentsEnabled,
              onChanged: (v) {
                if (v) {
                  unawaited(
                    ref.read(examNotificationServiceProvider).requestPermission(),
                  );
                }
                notifier.update(prefs.copyWith(paymentsEnabled: v));
              },
            ),
            const Divider(),
            SwitchListTile(
              secondary: Icon(Icons.sync_rounded, color: primary),
              title: const Text('Sync & Data Updates'),
              subtitle:
                  const Text('Result publication & semester sync reminders'),
              value: prefs.syncUpdatesEnabled,
              onChanged: (v) {
                if (v) {
                  unawaited(
                    ref.read(examNotificationServiceProvider).requestPermission(),
                  );
                }
                notifier.update(prefs.copyWith(syncUpdatesEnabled: v));
              },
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
                      'Tip: Allow background activity in Android battery settings for reliable reminders.',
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
