import 'package:material_ui/material_ui.dart';

import '../theme/app_semantic_colors.dart';
import '../theme/app_theme.dart';
import '../tokens/app_tokens.dart';

/// Accessible semantic pill displaying an academic letter grade.
class GradeBadge extends StatelessWidget {
  const GradeBadge({
    required this.grade,
    super.key,
    this.compact = false,
  });

  final String grade;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final normalized = grade.trim().toUpperCase();

    final (fg, bg) = switch (normalized) {
      'A+' || 'A' || 'A-' => (semantic.success, semantic.successContainer),
      'B+' || 'B' || 'B-' => (semantic.info, semantic.infoContainer),
      'C+' || 'C' || 'D' => (semantic.warning, semantic.warningContainer),
      'F' => (semantic.danger, semantic.dangerContainer),
      _ => (context.colors.primary, semantic.subtleSurface),
    };

    return Container(
      constraints: BoxConstraints(minWidth: compact ? 38 : 44),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 4 : 6,
      ),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: fg.withValues(alpha: 0.25)),
      ),
      child: Text(
        normalized,
        style: AppTheme.tabularNumbersStyle(
          context.textTheme.labelMedium!.copyWith(
            color: fg,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}
