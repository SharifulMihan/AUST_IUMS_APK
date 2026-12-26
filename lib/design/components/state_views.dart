import 'package:material_ui/material_ui.dart';

import '../theme/app_semantic_colors.dart';
import '../theme/app_typography.dart';
import '../tokens/app_tokens.dart';
import 'amraust_button.dart';
import 'amraust_icon.dart';

/// Friendly flat empty state with icon, explanation, and optional action.
class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    required this.icon,
    required this.title,
    required this.message,
    super.key,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: semantic.tint,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 32, color: semantic.action),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: AmraustText.style(
                  size: 22,
                  weight: FontWeight.w700,
                  height: 1.2,
                  color: semantic.ink,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                message,
                style: AmraustText.body(color: semantic.inkMuted),
                textAlign: TextAlign.center,
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 20),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: AmraustButton(
                    label: actionLabel!,
                    variant: AmraustButtonVariant.secondary,
                    onPressed: onAction,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Flat Amraust error state matching `52-error-results`.
///
/// Defaults [showOpenPortalAction] to `false` and [retryLabel] to `'Retry'`
/// so narrow/inline callers stay concise; full-page screens like Results pass
/// `retryLabel: 'Try again'` and `showOpenPortalAction: true`.
class ErrorStateView extends StatelessWidget {
  const ErrorStateView({
    required this.title,
    required this.message,
    required this.onRetry,
    super.key,
    this.onOpenPortal,
    this.retryLabel = 'Retry',
    this.showOpenPortalAction = false,
    this.openPortalLabel = 'Open the IUMS website',
  });

  final String title;
  final String message;
  final VoidCallback onRetry;
  final VoidCallback? onOpenPortal;
  final String retryLabel;
  final bool showOpenPortalAction;
  final String openPortalLabel;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: semantic.dangerTint,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: AmraustIcon(
                  'cloud-off',
                  size: 32,
                  color: semantic.danger,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: AmraustText.style(
                  size: 24,
                  weight: FontWeight.w700,
                  height: 1.2,
                  color: semantic.ink,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                message,
                style: AmraustText.body(color: semantic.inkMuted),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: AmraustButton(
                  label: retryLabel,
                  iconName: 'sync',
                  variant: AmraustButtonVariant.primary,
                  onPressed: onRetry,
                ),
              ),
              if (showOpenPortalAction && onOpenPortal != null) ...[
                const SizedBox(height: AmraustSpacing.sectionBottom),
                AmraustButton(
                  label: openPortalLabel,
                  variant: AmraustButtonVariant.text,
                  expanded: false,
                  onPressed: onOpenPortal,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
