import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/admin_providers.dart';
import '../theme/admin_theme.dart';

class AccessDeniedScreen extends ConsumerStatefulWidget {
  const AccessDeniedScreen({
    super.key,
    required this.user,
    this.message,
  });

  final User user;
  final String? message;

  @override
  ConsumerState<AccessDeniedScreen> createState() => _AccessDeniedScreenState();
}

class _AccessDeniedScreenState extends ConsumerState<AccessDeniedScreen> {
  bool _rechecking = false;

  Future<void> _recheck() async {
    setState(() => _rechecking = true);
    try {
      await ref
          .read(adminAuthRepositoryProvider)
          .checkAdminAccess(widget.user, forceRefreshToken: true);
      ref.invalidate(adminAccessProvider);
    } finally {
      if (mounted) {
        setState(() => _rechecking = false);
      }
    }
  }

  Future<void> _copyUid() async {
    await Clipboard.setData(ClipboardData(text: widget.user.uid));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('UID copied to clipboard.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Admin Access Required')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: context.semantic.warningContainer,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            Icons.shield_outlined,
                            color: context.semantic.warning,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Not authorized yet',
                        style: context.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.message ??
                            'This account does not have admin permission in Firestore yet.',
                        style: context.textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: context.semantic.subtleSurface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: context.semantic.cardBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Signed in as', style: context.textTheme.labelMedium),
                            const SizedBox(height: 2),
                            Text(
                              widget.user.email ?? 'Unknown email',
                              style: context.textTheme.titleSmall,
                            ),
                            const SizedBox(height: 10),
                            Text('Firebase UID', style: context.textTheme.labelMedium),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Expanded(
                                  child: SelectableText(
                                    widget.user.uid,
                                    style: AdminTheme.tabular(
                                      context.textTheme.bodySmall!,
                                    ).copyWith(
                                      fontFamily: 'monospace',
                                      color: context.colors.onSurface,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Copy UID',
                                  onPressed: _copyUid,
                                  icon: const Icon(Icons.copy_rounded, size: 18),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'One-time setup in Firebase Console:',
                        style: context.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '1. Open Firestore Database in project "aust-iums-companion".\n'
                        '2. Create collection "admins" → document ID = the UID above → field "active" (boolean) = true.\n'
                        '3. Tap "Recheck Access" below.',
                        style: context.textTheme.bodySmall?.copyWith(height: 1.5),
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: _rechecking ? null : _recheck,
                        icon: _rechecking
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.refresh_rounded),
                        label: const Text('Recheck Access'),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () =>
                            ref.read(adminAuthRepositoryProvider).signOut(),
                        icon: const Icon(Icons.logout_rounded),
                        label: const Text('Sign Out'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
