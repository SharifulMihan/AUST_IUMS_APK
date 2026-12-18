import 'package:material_ui/material_ui.dart';

import '../theme/app_semantic_colors.dart';
import '../tokens/app_tokens.dart';

enum BannerTone { info, success, warning, danger }

/// Tonal alert banner with accessible icon, text, and optional tap target.
class StatusBanner extends StatelessWidget {
  const StatusBanner({
    required this.tone,
    required this.title,
    super.key,
    this.subtitle,
    this.icon,
    this.onTap,
    this.trailing,
  });

  final BannerTone tone;
  final String title;
  final String? subtitle;
  final IconData? icon;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final (fg, bg, defaultIcon) = switch (tone) {
      BannerTone.info => (
          semantic.info,
          semantic.infoContainer,
          Icons.info_outline_rounded,
        ),
      BannerTone.success => (
          semantic.success,
          semantic.successContainer,
          Icons.check_circle_outline_rounded,
        ),
      BannerTone.warning => (
          semantic.warning,
          semantic.warningContainer,
          Icons.warning_amber_rounded,
        ),
      BannerTone.danger => (
          semantic.danger,
          semantic.dangerContainer,
          Icons.error_outline_rounded,
        ),
    };

    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: BorderSide(color: fg.withValues(alpha: 0.25)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              Icon(icon ?? defaultIcon, color: fg, size: 22),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: context.textTheme.titleSmall?.copyWith(color: fg),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: context.textTheme.bodySmall?.copyWith(
                          color: fg.withValues(alpha: 0.9),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null)
                trailing!
              else if (onTap != null)
                Icon(Icons.chevron_right_rounded, color: fg),
            ],
          ),
        ),
      ),
    );
  }
}
