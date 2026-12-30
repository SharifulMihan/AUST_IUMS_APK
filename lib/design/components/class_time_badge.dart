import 'package:material_ui/material_ui.dart';

import '../theme/app_semantic_colors.dart';
import '../theme/app_typography.dart';
import '../tokens/app_tokens.dart';

enum ClassTimeBadgeSize { regular, compact, grid }

/// Highlights a class time on a schedule card or timetable block.
class ClassTimeBadge extends StatelessWidget {
  const ClassTimeBadge({
    required this.label,
    super.key,
    this.size = ClassTimeBadgeSize.regular,
    this.onGreen = false,
    this.scale = 1.0,
  });

  final String label;
  final ClassTimeBadgeSize size;
  final bool onGreen;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final (baseFontSize, hPad, vPad) = switch (size) {
      ClassTimeBadgeSize.regular => (16.0, 9.0, 5.0),
      ClassTimeBadgeSize.compact => (12.5, 5.0, 3.0),
      ClassTimeBadgeSize.grid => (11.0, 3.0, 1.0),
    };
    final isGrid = size == ClassTimeBadgeSize.grid;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: hPad * scale,
        vertical: vPad * scale,
      ),
      decoration: BoxDecoration(
        color: onGreen ? semantic.onFillMuted : semantic.fill,
        borderRadius: BorderRadius.circular((isGrid ? 4.0 : 8.0) * scale),
      ),
      child: Text(
        label,
        maxLines: isGrid ? 1 : null,
        style: AmraustText.style(
          size: baseFontSize * scale,
          weight: FontWeight.w800,
          width: isGrid ? 78 : 100,
          height: isGrid ? 1.05 : 1.15,
          color: onGreen ? AmraustPalette.widgetFillLight : semantic.onFill,
          tabular: true,
        ),
      ),
    );
  }
}
