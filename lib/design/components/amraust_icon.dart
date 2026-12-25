import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_semantic_colors.dart';
import '../tokens/app_tokens.dart';

/// Renders one of the bundled Amraust line icons from `assets/icons/*.svg`,
/// tinted with the current theme colour.
class AmraustIcon extends StatelessWidget {
  const AmraustIcon(
    this.name, {
    super.key,
    this.size = AmraustSizes.icon,
    this.color,
    this.semanticLabel,
  });

  /// File stem inside `assets/icons/` (e.g. `'home'`, `'bell'`), or a full
  /// asset path starting with `'assets/'`.
  final String name;
  final double size;
  final Color? color;
  final String? semanticLabel;

  String get _assetPath {
    if (name.startsWith('assets/')) return name;
    final clean = name.endsWith('.svg') ? name : '$name.svg';
    return 'assets/icons/$clean';
  }

  @override
  Widget build(BuildContext context) {
    final tint = color ?? context.semantic.ink;
    final icon = SizedBox(
      width: size,
      height: size,
      child: SvgPicture.asset(
        _assetPath,
        width: size,
        height: size,
        fit: BoxFit.contain,
        excludeFromSemantics: true,
        colorFilter: ColorFilter.mode(tint, BlendMode.srcIn),
        placeholderBuilder: (_) => SizedBox(width: size, height: size),
      ),
    );
    if (semanticLabel == null) return icon;
    return Semantics(
      container: true,
      image: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: icon,
    );
  }
}

/// Renders the Amraust rounded app icon mark (`assets/app-icon/app-icon.svg`).
class AmraustAppIcon extends StatelessWidget {
  const AmraustAppIcon({
    super.key,
    this.size = 48,
    this.borderRadius = 12,
    this.semanticLabel = 'Amraust icon',
  });

  final double size;
  final double borderRadius;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      image: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: SizedBox(
        width: size,
        height: size,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(borderRadius),
          child: SvgPicture.asset(
            'assets/app-icon/app-icon.svg',
            width: size,
            height: size,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            placeholderBuilder: (_) => SizedBox(width: size, height: size),
          ),
        ),
      ),
    );
  }
}
