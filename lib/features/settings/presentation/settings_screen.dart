import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/notifications/routine_notification.dart';
import '../../../core/storage/cgpa_pin_store.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';

/// Flat Amraust Settings screen matching `44-settings` and `45-auto-sync`.
///
/// Omits "Club announcements" and "App updates" switches until Phase 9.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final semantic = context.semantic;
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
              'Settings',
              style: AmraustText.pageTitle(
                isTablet: isLargeTablet,
                color: semantic.ink,
              ),
            ),
          ),
        ],
      ),
    );

    const syncSection = _SyncSection();
    const privacyLockSection = _PrivacyLockSection();
    const appearanceSection = _AppearanceSection();
    const notificationsSection = _NotificationsSection();

    final batteryTip = Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: AmraustIcon('info', size: 20, color: semantic.inkMuted),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Reminders late? Allow background activity for amraust in Android battery settings.',
              style: AmraustText.rowSubtitle(color: semantic.inkMuted),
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
              child: isLargeTablet
                  ? SingleChildScrollView(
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
                                appearanceSection,
                                syncSection,
                                privacyLockSection,
                                batteryTip,
                              ],
                            ),
                          ),
                          const SizedBox(width: 28),
                          const Expanded(child: notificationsSection),
                        ],
                      ),
                    )
                  : SingleChildScrollView(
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
                            appearanceSection,
                            syncSection,
                            notificationsSection,
                            privacyLockSection,
                            batteryTip,
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SyncSection extends ConsumerStatefulWidget {
  const _SyncSection();

  @override
  ConsumerState<_SyncSection> createState() => _SyncSectionState();
}

class _SyncSectionState extends ConsumerState<_SyncSection> {
  bool _busy = false;
  bool _confirmingDisable = false;

  Future<void> _onToggle(bool nextValue) async {
    if (_busy || _confirmingDisable) return;
    final messenger = ScaffoldMessenger.of(context);

    if (!nextValue) {
      _confirmingDisable = true;
      final bool confirmed;
      try {
        confirmed = await _showDisableConfirmationSheet();
      } finally {
        _confirmingDisable = false;
      }
      if (!confirmed || !mounted) return;

      setState(() => _busy = true);
      try {
        await ref.read(autoSyncEnabledProvider.notifier).setEnabled(false);
        if (mounted) {
          messenger.showSnackBar(
            const SnackBar(content: Text('Auto-sync disabled.')),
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

      final entered = await _showEnableAutoSyncSheet(
        defaultStudentId: defaultId,
      );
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
          const SnackBar(content: Text('Auto-sync enabled.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<({String studentId, String password})?> _showEnableAutoSyncSheet({
    required String defaultStudentId,
  }) {
    final lockedId = normalizeStudentAccountId(defaultStudentId);
    final idController = TextEditingController(
      text: lockedId ?? (defaultStudentId == 'N/A' ? '' : defaultStudentId),
    );
    final pwController = TextEditingController();
    var obscure = true;

    return showAmraustSheetOrDialog<({String studentId, String password})>(
      context: context,
      title: 'Turn on auto-sync',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final semantic = ctx.semantic;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'amraust signs in to IUMS for you once a day, so your CGPA and dues are always current.',
                style: AmraustText.body(color: semantic.inkMuted),
              ),
              const SizedBox(height: 18),
              AmraustTextField(
                label: 'Student ID',
                controller: idController,
                readOnly: lockedId != null,
                autocorrect: false,
                enableSuggestions: false,
                helperText: lockedId != null
                    ? 'Sign out first to use a different account.'
                    : null,
                suffixIcon: lockedId != null
                    ? Padding(
                        padding: const EdgeInsets.all(14),
                        child: AmraustIcon(
                          'lock',
                          size: 19,
                          color: semantic.inkMuted,
                        ),
                      )
                    : null,
              ),
              const SizedBox(height: 14),
              AmraustTextField(
                label: 'IUMS password',
                controller: pwController,
                hintText: 'Enter your password',
                obscureText: obscure,
                autocorrect: false,
                enableSuggestions: false,
                suffixIcon: Semantics(
                  button: true,
                  label: obscure ? 'Show password' : 'Hide password',
                  child: InkWell(
                    onTap: () => setSheetState(() => obscure = !obscure),
                    customBorder: const CircleBorder(),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: AmraustIcon(
                        obscure ? 'eye' : 'eye-off',
                        size: 21,
                        color: semantic.inkMuted,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: AmraustIcon(
                      'lock',
                      size: 18,
                      color: semantic.inkMuted,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Saved sign-in credentials are encrypted on this device. PIN recovery asks for your IUMS password separately.',
                      style: AmraustText.rowSubtitle(color: semantic.inkMuted),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              AmraustButton(
                label: 'Verify and turn on',
                onPressed: () {
                  final id = idController.text.trim();
                  final pw = pwController.text;
                  if (id.isEmpty || pw.isEmpty) return;
                  Navigator.of(ctx).pop((studentId: id, password: pw));
                },
              ),
              const SizedBox(height: 6),
              AmraustButton(
                label: 'Cancel',
                variant: AmraustButtonVariant.text,
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<bool> _showDisableConfirmationSheet() async {
    final confirmed = await showAmraustSheetOrDialog<bool>(
      context: context,
      title: 'Disable Auto-Sync?',
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Are you sure to disable auto sync with your IUMS account?',
            style: AmraustText.body(color: ctx.semantic.ink),
          ),
          const SizedBox(height: 8),
          Text(
            'Your saved encrypted credentials will be removed from this device.',
            style: AmraustText.rowSubtitle(color: ctx.semantic.inkMuted),
          ),
          const SizedBox(height: 22),
          AmraustButton(
            label: 'Sure',
            variant: AmraustButtonVariant.danger,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
          const SizedBox(height: 6),
          AmraustButton(
            label: 'Cancel',
            variant: AmraustButtonVariant.text,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  @override
  Widget build(BuildContext context) {
    final enabled = ref.watch(autoSyncEnabledProvider);
    final semantic = context.semantic;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AmraustSectionTitle(
          title: 'Sync',
          horizontalPadding: 0,
        ),
        AmraustRow(
          padding: const EdgeInsets.symmetric(vertical: 6),
          leading: const AmraustIconTile(iconName: 'sync'),
          title: 'Auto-sync',
          subtitle: 'Keeps CGPA and dues up to date',
          trailing: _busy
              ? SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: semantic.action,
                  ),
                )
              : Switch(
                  key: const Key('settings_auto_sync_switch'),
                  value: enabled,
                  onChanged: _busy ? null : _onToggle,
                ),
        ),
      ],
    );
  }
}

class _NotificationsSection extends ConsumerWidget {
  const _NotificationsSection();

  void _toggleWithPermission(WidgetRef ref, bool value, void Function() apply) {
    if (value) {
      unawaited(
        ref.read(examNotificationServiceProvider).requestPermission().then((granted) {
          if (granted && ref.context.mounted) {
            ref.read(notificationPermissionRevisionProvider.notifier).state++;
          }
        }),
      );
    }
    apply();
  }

  Future<void> _previewRoutine(BuildContext context, WidgetRef ref) async {
    final granted = await ref
        .read(examNotificationServiceProvider)
        .requestPermission();
    if (!context.mounted) return;

    final posted = granted ? await RoutineNotification.showPreview() : false;
    if (!context.mounted) return;

    final message = switch (posted) {
      true => 'Test scheduled. You can close the app and check the shade in about 30 seconds.',
      false => 'Allow Live class routine notifications in Android settings to preview.',
      null => 'Could not show the test notification. Try again.',
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _previewStudentMessage(BuildContext context, WidgetRef ref) async {
    final service = ref.read(examNotificationServiceProvider);
    final granted = await service.requestPermission();
    String message;
    if (!granted) {
      message = 'Allow Amraust notifications in Android settings to run the test.';
    } else if (!await service.canScheduleExactly() &&
        !(context.mounted && await service.canScheduleExactly(request: true))) {
      message = 'Allow Alarms & reminders, then tap the test again.';
    } else {
      if (!context.mounted) return;
      final scheduled = await service.scheduleStudentTestNotification();
      message = scheduled
          ? 'Test scheduled for 10 seconds from now. You can lock your phone.'
          : 'Could not schedule the test notification. Try again.';
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(notificationPrefsProvider);
    final notifier = ref.read(notificationPrefsProvider.notifier);
    final isLargeTablet = context.isLargeTablet;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AmraustSectionTitle(
          title: 'Notify me about',
          topPadding: isLargeTablet ? 4 : AmraustSpacing.sectionTop,
          horizontalPadding: 0,
        ),
        if (RoutineNotification.supported) ...[
          AmraustRow(
            padding: const EdgeInsets.symmetric(vertical: 6),
            leading: const AmraustIconTile(iconName: 'routine-calendar'),
            title: 'Live class routine',
            subtitle: 'Show classes and rooms on your lock screen',
            trailing: Switch(
              key: const Key('settings_notif_routine_switch'),
              value: prefs.routineEnabled,
              onChanged: (value) async {
                if (value) {
                  final granted = await ref
                      .read(examNotificationServiceProvider)
                      .requestPermission();
                  if (!context.mounted || !granted) return;
                }
                await notifier.update(
                  ref.read(notificationPrefsProvider).copyWith(
                        routineEnabled: value,
                      ),
                );
              },
            ),
          ),
          AmraustRow(
            padding: const EdgeInsets.symmetric(vertical: 6),
            leading: const AmraustIconTile(iconName: 'bell'),
            title: 'Send test notification',
            subtitle: 'Show a sample class routine after 30 seconds',
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _previewRoutine(context, ref),
          ),
          if (prefs.routineEnabled &&
              ref.watch(routineExactAlarmProvider).valueOrNull == false)
            AmraustRow(
              padding: const EdgeInsets.symmetric(vertical: 6),
              leading: const AmraustIconTile(iconName: 'timer'),
              title: 'Allow precise routine timing',
              subtitle: 'Enable Alarms & reminders for a live countdown '
                  'and a reminder 10 minutes before class.',
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                await ref
                    .read(examNotificationServiceProvider)
                    .canScheduleExactly(request: true);
                if (context.mounted) {
                  ref.invalidate(routineExactAlarmProvider);
                  ref.invalidate(routineNotificationProvider);
                }
              },
            ),
        ],
        AmraustRow(
          padding: const EdgeInsets.symmetric(vertical: 6),
          leading: const AmraustIconTile(iconName: 'announcement'),
          title: 'AUST notices',
          subtitle: 'New posts on aust.edu/notice',
          trailing: Switch(
            key: const Key('settings_notif_notices_switch'),
            value: prefs.noticesEnabled,
            onChanged: (v) => _toggleWithPermission(
              ref,
              v,
              () => notifier.update(prefs.copyWith(noticesEnabled: v)),
            ),
          ),
        ),
        AmraustRow(
          padding: const EdgeInsets.symmetric(vertical: 6),
          leading: const AmraustIconTile(iconName: 'flag'),
          title: 'Club announcements',
          subtitle: 'From clubs you follow',
          trailing: Switch(
            key: const Key('settings_notif_clubs_switch'),
            value: prefs.clubsEnabled,
            onChanged: (v) => _toggleWithPermission(
              ref,
              v,
              () => notifier.update(prefs.copyWith(clubsEnabled: v)),
            ),
          ),
        ),
        AmraustRow(
          padding: const EdgeInsets.symmetric(vertical: 6),
          leading: const AmraustIconTile(iconName: 'download'),
          title: 'App updates',
          subtitle: 'New features and versions',
          trailing: Switch(
            key: const Key('settings_notif_app_updates_switch'),
            value: prefs.appUpdatesEnabled,
            onChanged: (v) => _toggleWithPermission(
              ref,
              v,
              () => notifier.update(prefs.copyWith(appUpdatesEnabled: v)),
            ),
          ),
        ),
        AmraustRow(
          padding: const EdgeInsets.symmetric(vertical: 6),
          leading: const AmraustIconTile(iconName: 'users'),
          title: 'Section quizzes',
          subtitle: 'Quizzes your classmates add',
          trailing: Switch(
            key: const Key('settings_notif_quizzes_switch'),
            value: prefs.quizzesEnabled,
            onChanged: (v) => _toggleWithPermission(
              ref,
              v,
              () => notifier.update(prefs.copyWith(quizzesEnabled: v)),
            ),
          ),
        ),
        AmraustRow(
          padding: const EdgeInsets.symmetric(vertical: 6),
          leading: const AmraustIconTile(iconName: 'wallet'),
          title: 'Payments due',
          subtitle: '7, 3 and 1 day before',
          trailing: Switch(
            key: const Key('settings_notif_payments_switch'),
            value: prefs.paymentsEnabled,
            onChanged: (v) => _toggleWithPermission(
              ref,
              v,
              () => notifier.update(prefs.copyWith(paymentsEnabled: v)),
            ),
          ),
        ),
        AmraustRow(
          padding: const EdgeInsets.symmetric(vertical: 6),
          leading: const AmraustIconTile(iconName: 'sun'),
          title: 'Weekend tips and holidays',
          subtitle: 'Thursday adda, weekend ideas and greetings',
          trailing: Switch(
            key: const Key('settings_notif_student_messages_switch'),
            value: prefs.studentMessagesEnabled,
            onChanged: (v) => _toggleWithPermission(
              ref,
              v,
              () => notifier.update(prefs.copyWith(studentMessagesEnabled: v)),
            ),
          ),
        ),
        if (RoutineNotification.supported)
          AmraustRow(
            key: const Key('settings_student_message_test'),
            padding: const EdgeInsets.symmetric(vertical: 6),
            leading: const AmraustIconTile(iconName: 'bell'),
            title: 'Test student notification',
            subtitle: 'Send a test alert after 10 seconds',
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _previewStudentMessage(context, ref),
          ),
        AmraustRow(
          padding: const EdgeInsets.symmetric(vertical: 6),
          leading: const AmraustIconTile(iconName: 'announcement'),
          title: 'Campus announcements',
          subtitle: 'Scheduled date updates and reminders',
          trailing: Switch(
            key: const Key('settings_notif_student_announcements_switch'),
            value: prefs.studentAnnouncementsEnabled,
            onChanged: (v) => _toggleWithPermission(
              ref,
              v,
              () => notifier.update(
                prefs.copyWith(studentAnnouncementsEnabled: v),
              ),
            ),
          ),
        ),
        AmraustRow(
          padding: const EdgeInsets.symmetric(vertical: 6),
          leading: const AmraustIconTile(iconName: 'results-cap'),
          title: 'Results and data',
          subtitle: 'New results, new semester routine',
          trailing: Switch(
            key: const Key('settings_notif_sync_switch'),
            value: prefs.syncUpdatesEnabled,
            onChanged: (v) => _toggleWithPermission(
              ref,
              v,
              () => notifier.update(prefs.copyWith(syncUpdatesEnabled: v)),
            ),
          ),
        ),
      ],
    );
  }
}

class _PrivacyLockSection extends ConsumerStatefulWidget {
  const _PrivacyLockSection();

  @override
  ConsumerState<_PrivacyLockSection> createState() =>
      _PrivacyLockSectionState();
}

class _PrivacyLockSectionState extends ConsumerState<_PrivacyLockSection> {
  String _studentId = CgpaPinStore.defaultAccountKey;
  bool _hasPin = false;
  bool _bioAvailable = false;
  bool _bioEnabled = false;
  bool _busyBio = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadState());
  }

  Future<void> _loadState() async {
    final directId =
        normalizeStudentAccountId(ref.read(profileProvider).valueOrNull?.id) ??
            normalizeStudentAccountId(ref.read(appSessionProvider).studentId) ??
            normalizeStudentAccountId(
              ref.read(appPreferencesProvider)?.lastStudentId,
            ) ??
            CgpaPinStore.defaultAccountKey;
    final store = ref.read(cgpaPinStoreProvider);
    final biometrics = ref.read(biometricAuthServiceProvider);

    var hasPin = false;
    var bioEnabled = false;
    try {
      hasPin = await store.hasPin(directId);
      bioEnabled = hasPin && await store.isBiometricEnabled(directId);
    } on CgpaPinPersistenceException {
      // Retry on demand when the student opens the PIN settings.
    }
    if (!mounted) return;
    setState(() {
      _studentId = directId;
      _hasPin = hasPin;
      _bioEnabled = bioEnabled;
    });

    // Non-blocking biometric hardware check so tests without overrides never stall.
    final bioAvailable = await biometrics.hasEnrolledBiometrics();
    if (!mounted) return;
    setState(() => _bioAvailable = bioAvailable);
  }

  Future<void> _openChangePinSheet() async {
    final store = ref.read(cgpaPinStoreProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final hasPin = await store.hasPin(_studentId);
      if (!mounted) return;
      setState(() => _hasPin = hasPin);
    } on CgpaPinPersistenceException catch (error) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.message)));
      }
      return;
    }
    final currentCtrl = TextEditingController();
    final nextCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? error;

    final saved = await showAmraustSheetOrDialog<bool>(
      context: context,
      title: _hasPin ? 'Change PIN' : 'Set a 4-digit PIN',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_hasPin) ...[
              AmraustTextField(
                label: 'Current PIN',
                controller: currentCtrl,
                hintText: '4 digits',
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 4,
              ),
              const SizedBox(height: 12),
            ],
            AmraustTextField(
              label: 'New PIN',
              controller: nextCtrl,
              hintText: '4 digits',
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 4,
            ),
            const SizedBox(height: 12),
            AmraustTextField(
              label: 'Confirm new PIN',
              controller: confirmCtrl,
              hintText: '4 digits',
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 4,
              errorText: error,
            ),
            const SizedBox(height: 20),
            AmraustButton(
              label: 'Save PIN',
              onPressed: () async {
                final next = nextCtrl.text.trim();
                final confirm = confirmCtrl.text.trim();
                if (!CgpaPinStore.isValidPin(next)) {
                  setSheetState(() => error = 'Enter exactly 4 digits.');
                  return;
                }
                if (next != confirm) {
                  setSheetState(() => error = 'PINs do not match.');
                  return;
                }
                try {
                  await store.savePin(
                    _studentId,
                    next,
                    currentPin: _hasPin ? currentCtrl.text.trim() : null,
                  );
                  if (ctx.mounted) Navigator.of(ctx).pop(true);
                } on CgpaPinPersistenceException catch (e) {
                  if (ctx.mounted) setSheetState(() => error = e.message);
                }
              },
            ),
            const SizedBox(height: 6),
            AmraustButton(
              label: 'Cancel',
              variant: AmraustButtonVariant.text,
              onPressed: () => Navigator.of(ctx).pop(false),
            ),
          ],
        ),
      ),
    );

    if (saved == true && mounted) {
      setState(() => _hasPin = true);
      ref.read(cgpaUnlockedProvider.notifier).state = false;
      await _loadState();
      if (!mounted) return;
      messenger.showSnackBar(const SnackBar(content: Text('CGPA PIN saved.')));
    }
  }

  Future<void> _toggleFingerprint(bool next) async {
    if (_busyBio) return;
    final messenger = ScaffoldMessenger.of(context);
    if (!_hasPin) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Set a 4-digit PIN first.')),
      );
      return;
    }
    setState(() => _busyBio = true);
    try {
      final store = ref.read(cgpaPinStoreProvider);
      if (next) {
        final biometrics = ref.read(biometricAuthServiceProvider);
        final ok = await biometrics.authenticate(
          reason: 'Verify your fingerprint to unlock CGPA and results',
        );
        if (!ok) {
          if (mounted) {
            messenger.showSnackBar(
              const SnackBar(content: Text('Fingerprint verification failed.')),
            );
          }
          return;
        }
      }
      await store.setBiometricEnabled(_studentId, next);
      if (mounted) setState(() => _bioEnabled = next);
    } on CgpaPinPersistenceException catch (error) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _busyBio = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AmraustSectionTitle(title: 'Privacy lock', horizontalPadding: 0),
        AmraustRow(
          padding: const EdgeInsets.symmetric(vertical: 6),
          leading: const AmraustIconTile(iconName: 'lock'),
          title: _hasPin ? 'Change PIN' : 'Set PIN',
          trailing: AmraustIcon(
            'chevron-right',
            size: 18,
            color: semantic.inkMuted,
          ),
          onTap: _openChangePinSheet,
        ),
        if (_bioAvailable || _bioEnabled)
          AmraustRow(
            padding: const EdgeInsets.symmetric(vertical: 6),
            leading: const AmraustIconTile(iconName: 'fingerprint'),
            title: 'Unlock with fingerprint',
            trailing: Switch(
              key: const Key('settings_fingerprint_switch'),
              value: _bioEnabled,
              onChanged: _busyBio ? null : _toggleFingerprint,
            ),
          ),
      ],
    );
  }
}

class _AppearanceSection extends ConsumerWidget {
  const _AppearanceSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AmraustSectionTitle(
          title: 'Appearance',
          horizontalPadding: 0,
          topPadding: 0,
        ),
        const SizedBox(height: 6),
        AmraustSegmentedSwitch<ThemeMode>(
          height: 48,
          value: mode,
          onChanged: (next) =>
              ref.read(themeModeProvider.notifier).setMode(next),
          options: const <AmraustSwitchOption<ThemeMode>>[
            AmraustSwitchOption<ThemeMode>(
              value: ThemeMode.system,
              label: 'Auto',
            ),
            AmraustSwitchOption<ThemeMode>(
              value: ThemeMode.light,
              label: 'Light',
            ),
            AmraustSwitchOption<ThemeMode>(
              value: ThemeMode.dark,
              label: 'Dark',
            ),
          ],
        ),
      ],
    );
  }
}
