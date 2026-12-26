import 'package:material_ui/material_ui.dart';

import '../theme/app_semantic_colors.dart';
import '../tokens/app_tokens.dart';

/// Flat rounded card with no borders, shadows, or gradients.
class AmraustCard extends StatelessWidget {
  const AmraustCard({
    required this.child,
    super.key,
    this.color,
    this.radius = AmraustRadii.card,
    this.margin = const EdgeInsets.symmetric(horizontal: AmraustSpacing.pageSide),
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.semanticLabel,
  });

  final Widget child;
  final Color? color;
  final double radius;
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final bg = color ?? context.semantic.card;
    final borderRadius = BorderRadius.circular(radius);

    final inner = Padding(
      padding: padding,
      child: child,
    );

    final card = Container(
      margin: margin,
      child: Material(
        color: bg,
        borderRadius: borderRadius,
        clipBehavior: Clip.antiAlias,
        child: onTap != null
            ? InkWell(
                onTap: onTap,
                borderRadius: borderRadius,
                child: inner,
              )
            : inner,
      ),
    );

    if (semanticLabel != null) {
      return Semantics(
        label: semanticLabel,
        button: onTap != null,
        child: card,
      );
    }
    return card;
  }
}
