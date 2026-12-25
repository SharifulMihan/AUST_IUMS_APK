import 'package:material_ui/material_ui.dart';

import '../theme/app_semantic_colors.dart';
import '../theme/app_typography.dart';
import '../tokens/app_tokens.dart';
import 'amraust_icon.dart';

enum AmraustButtonVariant { primary, secondary, danger, text }

/// Fully rounded Amraust action button matching DESIGN.md.
///
/// Height is 54dp by default (44dp when [compact] is true).
class AmraustButton extends StatelessWidget {
  const AmraustButton({
    required this.label,
    required this.onPressed,
    super.key,
    this.variant = AmraustButtonVariant.primary,
    this.iconName,
    this.leading,
    this.compact = false,
    this.loading = false,
    this.expanded,
    this.onDarkSurface = false,
    this.padding,
  });

  final String label;
  final VoidCallback? onPressed;
  final AmraustButtonVariant variant;
  final String? iconName;
  final Widget? leading;
  final bool compact;
  final bool loading;
  final bool? expanded;
  final bool onDarkSurface;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final height =
        compact ? AmraustSizes.smallButtonHeight : AmraustSizes.buttonHeight;
    final isExpanded = expanded ??
        (!compact && variant != AmraustButtonVariant.text);
    final enabled = onPressed != null && !loading;

    final Color bg;
    final Color fg;
    switch (variant) {
      case AmraustButtonVariant.primary:
        bg = semantic.fill;
        fg = semantic.onFill;
      case AmraustButtonVariant.secondary:
        bg = onDarkSurface ? semantic.raisedTile : semantic.tint;
        fg = semantic.action;
      case AmraustButtonVariant.danger:
        bg = semantic.dangerTint;
        fg = semantic.danger;
      case AmraustButtonVariant.text:
        bg = Colors.transparent;
        fg = semantic.action;
    }

    final effectiveBg = enabled || variant == AmraustButtonVariant.text
        ? bg
        : bg.withValues(alpha: 0.45);
    final effectiveFg = enabled ? fg : fg.withValues(alpha: 0.55);

    final textStyle = compact
        ? AmraustText.chip(color: effectiveFg)
        : AmraustText.button(color: effectiveFg);

    final effectivePadding = padding ??
        EdgeInsets.symmetric(
          horizontal: variant == AmraustButtonVariant.text
              ? 8
              : (compact ? 16 : 20),
        );

    final iconWidget = leading ??
        (iconName != null
            ? AmraustIcon(
                iconName!,
                size: compact ? 19 : 21,
                color: effectiveFg,
              )
            : null);

    final content = Row(
      mainAxisSize: isExpanded ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading) ...[
          SizedBox(
            width: compact ? 16 : 19,
            height: compact ? 16 : 19,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              valueColor: AlwaysStoppedAnimation<Color>(effectiveFg),
            ),
          ),
          const SizedBox(width: 9),
        ] else if (iconWidget != null) ...[
          iconWidget,
          SizedBox(width: compact ? 7 : 9),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textStyle,
          ),
        ),
      ],
    );

    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(height / 2),
    );

    final button = Material(
      color: effectiveBg,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onPressed : null,
        customBorder: shape,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: height,
            minWidth: AmraustSizes.touchMin,
          ),
          child: Padding(
            padding: effectivePadding,
            child: content,
          ),
        ),
      ),
    );

    if (isExpanded) {
      return SizedBox(width: double.infinity, child: button);
    }
    return button;
  }
}
