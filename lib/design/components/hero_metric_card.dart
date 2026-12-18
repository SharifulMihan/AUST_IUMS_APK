import 'package:material_ui/material_ui.dart';

import '../theme/app_semantic_colors.dart';
import '../theme/app_theme.dart';
import '../tokens/app_tokens.dart';
import 'app_card.dart';

/// Prominent KPI metric card for CGPA, credits, and summary totals.
class HeroMetricCard extends StatelessWidget {
  const HeroMetricCard({
    required this.label,
    required this.value,
    super.key,
    this.subtitle,
    this.deltaLabel,
    this.deltaPositive = true,
    this.progress,
    this.icon,
    this.accentColor,
    this.highlighted = false,
    this.headerTrailing,
    this.onTap,
  });

  final String label;
  final String value;
  final String? subtitle;
  final String? deltaLabel;
  final bool deltaPositive;
  final double? progress;
  final IconData? icon;
  final Color? accentColor;
  final bool highlighted;
  final Widget? headerTrailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final accent = accentColor ?? context.colors.primary;

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: 17,
                    color: highlighted ? const Color(0xFFA7F3D0) : accent,
                  ),
                  const SizedBox(width: AppSpacing.xxs + 2),
                ],
                Expanded(
                  child: Text(
                    label,
                    style: context.textTheme.labelMedium?.copyWith(
                      color: highlighted
                          ? Colors.white.withValues(alpha: 0.90)
                          : null,
                      fontWeight: highlighted ? FontWeight.w600 : null,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ?headerTrailing,
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(
                  flex: 3,
                  child: Text(
                    value,
                    style: AppTheme.tabularNumbersStyle(
                      context.textTheme.headlineSmall!.copyWith(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: highlighted ? Colors.white : null,
                      ),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (deltaLabel != null) ...[
                  const SizedBox(width: AppSpacing.xs),
                  Flexible(
                    flex: 2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: highlighted
                            ? Colors.white.withValues(alpha: 0.18)
                            : (deltaPositive
                                ? semantic.successContainer
                                : semantic.warningContainer),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        deltaLabel!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.tabularNumbersStyle(
                          context.textTheme.labelSmall!.copyWith(
                            color: highlighted
                                ? (deltaPositive
                                    ? const Color(0xFFD1FAE5)
                                    : const Color(0xFFFDE68A))
                                : (deltaPositive
                                    ? semantic.success
                                    : semantic.warning),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (subtitle != null) ...[
              const SizedBox(height: AppSpacing.xxs),
              Text(
                subtitle!,
                style: context.textTheme.bodySmall?.copyWith(
                  color: highlighted
                      ? Colors.white.withValues(alpha: 0.84)
                      : null,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
        if (progress != null) ...[
          const SizedBox(height: AppSpacing.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: LinearProgressIndicator(
              value: progress!.clamp(0.0, 1.0),
              minHeight: 6,
              backgroundColor: highlighted
                  ? Colors.white.withValues(alpha: 0.22)
                  : semantic.subtleSurface,
              valueColor: AlwaysStoppedAnimation<Color>(
                highlighted ? const Color(0xFFA7F3D0) : accent,
              ),
            ),
          ),
        ],
      ],
    );

    if (!highlighted) {
      return AppCard(
        onTap: onTap,
        child: content,
      );
    }

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color(0xFF064E3B),
            Color(0xFF0B6B4F),
            Color(0xFF047857),
          ],
        ),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0xFF064E3B).withValues(alpha: 0.20),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          splashColor: Colors.white.withValues(alpha: 0.12),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: content,
          ),
        ),
      ),
    );
  }
}
