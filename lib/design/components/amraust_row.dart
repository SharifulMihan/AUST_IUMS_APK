import 'package:material_ui/material_ui.dart';

import '../theme/app_semantic_colors.dart';
import '../theme/app_typography.dart';
import '../tokens/app_tokens.dart';

/// Standard divider-free list row matching DESIGN.md:
/// 20dp side padding, 9dp vertical padding, 14dp gap, >= 44dp tap target.
class AmraustRow extends StatelessWidget {
  const AmraustRow({
    required this.title,
    super.key,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.titleColor,
    this.subtitleColor,
    this.padding,
    this.borderRadius,
    this.backgroundColor,
    this.crossAxisAlignment = CrossAxisAlignment.center,
    this.semanticLabel,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? titleColor;
  final Color? subtitleColor;
  final EdgeInsetsGeometry? padding;
  final BorderRadius? borderRadius;
  final Color? backgroundColor;
  final CrossAxisAlignment crossAxisAlignment;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final effectivePadding = padding ??
        const EdgeInsets.symmetric(
          horizontal: AmraustSpacing.pageSide,
          vertical: AmraustSpacing.rowVertical,
        );

    Widget content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AmraustSizes.touchMin),
      child: Padding(
        padding: effectivePadding,
        child: Row(
          crossAxisAlignment: crossAxisAlignment,
          children: [
            if (leading != null) ...[
              leading!,
              const SizedBox(width: AmraustSpacing.rowGap),
            ],
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AmraustText.rowTitle(
                      color: titleColor ?? semantic.ink,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 1),
                    Text(
                      subtitle!,
                      style: AmraustText.rowSubtitle(
                        color: subtitleColor ?? semantic.inkMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: AmraustSpacing.rowGap),
              trailing!,
            ],
          ],
        ),
      ),
    );

    if (onTap != null || backgroundColor != null) {
      content = Material(
        color: backgroundColor ?? Colors.transparent,
        borderRadius: borderRadius,
        clipBehavior: borderRadius != null ? Clip.antiAlias : Clip.none,
        child: onTap != null
            ? InkWell(
                onTap: onTap,
                borderRadius: borderRadius,
                child: content,
              )
            : content,
      );
    }

    if (semanticLabel != null) {
      return Semantics(
        label: semanticLabel,
        button: onTap != null,
        child: content,
      );
    }
    return content;
  }
}
