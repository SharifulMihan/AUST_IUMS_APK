import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../theme/app_semantic_colors.dart';
import '../theme/app_typography.dart';

/// Displays the live IUMS student photo when available, or a flat Amraust
/// circular initials avatar using semantic tokens.
class StudentAvatar extends StatelessWidget {
  const StudentAvatar({
    required this.initials,
    super.key,
    this.seed,
    this.photoBytes,
    this.radius = 22,
    this.backgroundColor,
    this.foregroundColor,
    this.borderColor,
  });

  final String initials;
  final String? seed;
  final Uint8List? photoBytes;
  final double radius;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final size = radius * 2;
    final bg = backgroundColor ??
        (context.isDarkMode ? semantic.raisedTile : semantic.surface);
    final fg = foregroundColor ?? semantic.action;
    final hasBorder = borderColor != null && borderColor != Colors.transparent;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: bg,
      ),
      foregroundDecoration: hasBorder
          ? BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: borderColor!, width: 1.5),
            )
          : null,
      child: ClipOval(
        child: photoBytes != null && photoBytes!.isNotEmpty
            ? Image.memory(
                photoBytes!,
                width: size,
                height: size,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => _InitialsAvatar(
                  initials: initials,
                  size: size,
                  backgroundColor: bg,
                  foregroundColor: fg,
                ),
              )
            : _InitialsAvatar(
                initials: initials,
                size: size,
                backgroundColor: bg,
                foregroundColor: fg,
              ),
      ),
    );
  }
}

class _InitialsAvatar extends StatelessWidget {
  const _InitialsAvatar({
    required this.initials,
    required this.size,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final String initials;
  final double size;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    final trimmed = initials.trim();
    final monogram = trimmed.isEmpty
        ? 'ST'
        : trimmed.toUpperCase().substring(0, math.min(2, trimmed.length));

    return ColoredBox(
      color: backgroundColor,
      child: Center(
        child: Text(
          monogram,
          style: AmraustText.style(
            size: size * 0.34,
            weight: FontWeight.w700,
            height: 1.0,
            color: foregroundColor,
          ),
        ),
      ),
    );
  }
}
