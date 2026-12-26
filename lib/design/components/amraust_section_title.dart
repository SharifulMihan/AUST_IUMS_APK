import 'package:material_ui/material_ui.dart';

import '../theme/app_semantic_colors.dart';
import '../theme/app_typography.dart';
import '../tokens/app_tokens.dart';

/// Section header with 24dp above, 6dp below, and an optional green link.
class AmraustSectionTitle extends StatelessWidget {
  const AmraustSectionTitle({
    required this.title,
    super.key,
    this.subtitle,
    this.actionLabel,
    this.onActionTap,
    this.topPadding = AmraustSpacing.sectionTop,
    this.bottomPadding = AmraustSpacing.sectionBottom,
    this.horizontalPadding = AmraustSpacing.pageSide,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onActionTap;
  final double topPadding;
  final double bottomPadding;
  final double horizontalPadding;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        topPadding,
        horizontalPadding,
        bottomPadding,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AmraustText.sectionTitle(color: semantic.ink),
                ),
                if (subtitle != null && subtitle!.isNotEmpty)
                  Text(
                    subtitle!,
                    style: AmraustText.rowSubtitle(color: semantic.inkMuted),
                  ),
              ],
            ),
          ),
          if (actionLabel != null && onActionTap != null) ...[
            const SizedBox(width: 12),
            Semantics(
              button: true,
              child: InkWell(
                onTap: onActionTap,
                borderRadius: BorderRadius.circular(AmraustRadii.tile),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: AmraustSizes.touchMin,
                    minWidth: AmraustSizes.touchMin,
                  ),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        actionLabel!,
                        style: AmraustText.style(
                          size: 15,
                          weight: FontWeight.w600,
                          height: 1.2,
                          color: semantic.action,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
