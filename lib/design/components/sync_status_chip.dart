import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../theme/app_semantic_colors.dart';
import '../tokens/app_tokens.dart';

/// Compact sync-status pill shown on Home when data is cached or the
/// short-lived IUMS token needs refreshing.
class SyncStatusChip extends StatelessWidget {
  const SyncStatusChip({
    required this.sessionState,
    required this.onTap,
    super.key,
    this.lastSyncedAt,
    this.now,
  });

  final IumsSessionState sessionState;
  final DateTime? lastSyncedAt;
  final VoidCallback onTap;
  final DateTime? now;

  /// Formats a human-friendly relative timestamp such as `just now`, `5m ago`,
  /// `2h ago`, or `3d ago`.
  static String formatRelativeTime(DateTime syncedAt, DateTime now) {
    final diff = now.toUtc().difference(syncedAt.toUtc());
    if (diff.isNegative || diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  String _buildLabel() {
    final referenceNow = now ?? DateTime.now();
    switch (sessionState) {
      case IumsSessionState.syncing:
        return 'Syncing with IUMS…';
      case IumsSessionState.expired:
        if (lastSyncedAt != null) {
          return 'Last synced ${formatRelativeTime(lastSyncedAt!, referenceNow)} · Tap to sync';
        }
        return 'Session expired · Tap to sync';
      case IumsSessionState.active:
        if (lastSyncedAt != null) {
          return 'Synced ${formatRelativeTime(lastSyncedAt!, referenceNow)}';
        }
        return 'Live session';
    }
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final isExpired = sessionState == IumsSessionState.expired;
    final isSyncing = sessionState == IumsSessionState.syncing;

    final bgColor = isExpired
        ? semantic.warningContainer
        : semantic.subtleSurface;
    final fgColor = isExpired
        ? semantic.warning
        : context.textTheme.bodySmall?.color ?? context.colors.onSurfaceVariant;
    final borderColor = isExpired
        ? semantic.warning.withValues(alpha: 0.35)
        : context.colors.outlineVariant.withValues(alpha: 0.6);

    return Align(
      alignment: Alignment.centerLeft,
      child: Material(
        color: bgColor,
        shape: StadiumBorder(side: BorderSide(color: borderColor)),
        child: InkWell(
          onTap: isSyncing ? null : onTap,
          customBorder: const StadiumBorder(),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: 6,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isSyncing)
                  SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.8,
                      color: context.colors.primary,
                    ),
                  )
                else
                  Icon(
                    isExpired
                        ? Icons.sync_problem_rounded
                        : Icons.cloud_done_outlined,
                    size: 14,
                    color: isExpired ? semantic.warning : semantic.success,
                  ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    _buildLabel(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.labelSmall?.copyWith(
                      color: fgColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
