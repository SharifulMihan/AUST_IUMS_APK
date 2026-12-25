import 'package:material_ui/material_ui.dart';

import '../theme/app_semantic_colors.dart';
import '../theme/app_typography.dart';
import '../tokens/app_tokens.dart';
import 'amraust_icon.dart';

/// 66 x 52 rounded lead tile used at the start of Routine, Results, and
/// Holidays rows. Turns yellow when [highlighted] (today or active).
class AmraustLeadTile extends StatelessWidget {
  const AmraustLeadTile({
    required this.primaryText,
    super.key,
    this.secondaryText,
    this.highlighted = false,
    this.muted = false,
    this.onDarkCard = false,
    this.backgroundColor,
    this.foregroundColor,
    this.width = AmraustSizes.leadTileWidth,
    this.height = AmraustSizes.leadTileHeight,
  });

  final String primaryText;
  final String? secondaryText;
  final bool highlighted;
  final bool muted;
  final bool onDarkCard;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final bg = backgroundColor ??
        (highlighted
            ? semantic.highlight
            : (onDarkCard ? semantic.raisedTile : semantic.tint));
    final fg = foregroundColor ??
        (highlighted
            ? semantic.onHighlight
            : (muted ? semantic.inkMuted : semantic.action));

    final hasSecondary = secondaryText != null && secondaryText!.isNotEmpty;

    return Container(
      constraints: BoxConstraints(
        minWidth: width,
        maxWidth: width,
        minHeight: height,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AmraustRadii.tile),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              primaryText,
              textAlign: TextAlign.center,
              maxLines: 1,
              softWrap: false,
              style: hasSecondary
                  ? AmraustText.style(
                      size: 20,
                      weight: FontWeight.w700,
                      width: 88,
                      height: 1.05,
                      color: fg,
                    )
                  : AmraustText.roomTile(color: fg),
            ),
            if (hasSecondary)
              Text(
                secondaryText!,
                textAlign: TextAlign.center,
                maxLines: 1,
                softWrap: false,
                style: AmraustText.style(
                  size: 13,
                  weight: FontWeight.w600,
                  height: 1.1,
                  color: fg,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 50 x 50 rounded icon tile used for settings, More, and club rows.
class AmraustIconTile extends StatelessWidget {
  const AmraustIconTile({
    required this.iconName,
    super.key,
    this.size = AmraustSizes.iconTile,
    this.iconSize = AmraustSizes.icon,
    this.borderRadius = AmraustRadii.tile,
    this.backgroundColor,
    this.iconColor,
    this.onDarkCard = false,
    this.danger = false,
  });

  final String iconName;
  final double size;
  final double iconSize;
  final double borderRadius;
  final Color? backgroundColor;
  final Color? iconColor;
  final bool onDarkCard;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final bg = backgroundColor ??
        (danger
            ? semantic.dangerTint
            : (onDarkCard ? semantic.raisedTile : semantic.tint));
    final fg = iconColor ?? (danger ? semantic.danger : semantic.action);

    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: AmraustIcon(
        iconName,
        size: iconSize,
        color: fg,
      ),
    );
  }
}
