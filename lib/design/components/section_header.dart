import 'package:material_ui/material_ui.dart';

import '../theme/app_semantic_colors.dart';
import '../tokens/app_tokens.dart';

/// Section title with optional count chip and >= 48dp accessible action button.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    required this.title,
    super.key,
    this.countLabel,
    this.actionLabel,
    this.onActionTap,
  });

  final String title;
  final String? countLabel;
  final String? actionLabel;
  final VoidCallback? onActionTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxActionWidth = constraints.maxWidth.isFinite
            ? (constraints.maxWidth * 0.42).clamp(64.0, 140.0)
            : 140.0;
        return Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      title,
                      style: context.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (countLabel != null) ...[
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      flex: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: semantic.subtleSurface,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(
                          countLabel!,
                          style: context.textTheme.labelSmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (actionLabel != null && onActionTap != null)
              Flexible(
                flex: 0,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxActionWidth),
                  child: TextButton(
                    onPressed: onActionTap,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      padding:
                          const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            actionLabel!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(Icons.chevron_right_rounded, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
