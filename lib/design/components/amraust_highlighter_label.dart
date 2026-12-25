import 'package:material_ui/material_ui.dart';

import '../theme/app_semantic_colors.dart';
import '../theme/app_typography.dart';
import '../tokens/app_tokens.dart';

/// Yellow highlighter mark (`#FFE645` with `#10201A` ink) with uneven corners.
/// Use strictly for "now", "today", or items that need attention (<= 7 days).
class AmraustHighlighterLabel extends StatelessWidget {
  const AmraustHighlighterLabel({
    required this.label,
    super.key,
    this.large = false,
    this.style,
    this.padding,
  });

  final String label;
  final bool large;
  final TextStyle? style;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final effectivePadding = padding ??
        (large
            ? const EdgeInsets.fromLTRB(10, 5, 10, 2)
            : const EdgeInsets.fromLTRB(8, 2, 8, 1));
    final effectiveStyle = (style ??
            (large
                ? AmraustText.countdownHome(color: semantic.onHighlight)
                : AmraustText.style(
                    size: 16,
                    weight: FontWeight.w700,
                    height: 1.25,
                    color: semantic.onHighlight,
                  )))
        .copyWith(color: semantic.onHighlight);

    return Container(
      padding: effectivePadding,
      decoration: BoxDecoration(
        color: semantic.highlight,
        borderRadius:
            large ? AmraustRadii.highlighterLarge : AmraustRadii.highlighter,
      ),
      child: Text(
        label,
        style: effectiveStyle,
      ),
    );
  }
}
