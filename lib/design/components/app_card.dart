import 'package:material_ui/material_ui.dart';

import '../theme/app_semantic_colors.dart';
import '../tokens/app_tokens.dart';

/// Base surface container with consistent border, radius, and ripple.
class AppCard extends StatelessWidget {
  const AppCard({
    required this.child,
    super.key,
    this.onTap,
    this.padding = const EdgeInsets.all(AppSpacing.md),
    this.color,
    this.borderColor,
    this.radius = AppRadius.lg,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final cardColor = color ?? Theme.of(context).cardTheme.color ?? context.colors.surfaceContainerLowest;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(color: borderColor ?? semantic.cardBorder),
    );

    return Material(
      color: cardColor,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : InkWell(
              onTap: onTap,
              child: Padding(padding: padding, child: child),
            ),
    );
  }
}
