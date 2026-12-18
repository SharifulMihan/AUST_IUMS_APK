import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

/// Displays the live IUMS student photo when available, or a deterministic
/// studio-crafted generative geometric crest avatar seeded by the student's ID
/// so every profile looks bold, distinctive, and polished.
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
    final size = radius * 2;
    final avatarSeed = (seed != null && seed!.trim().isNotEmpty)
        ? seed!.trim()
        : initials;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: borderColor != null
            ? Border.all(color: borderColor!, width: 2)
            : Border.all(
                color: Colors.white.withValues(alpha: 0.75),
                width: 1.5,
              ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: const Color(0xFF064E3B).withValues(alpha: 0.22),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: photoBytes != null && photoBytes!.isNotEmpty
          ? Image.memory(
              photoBytes!,
              width: size,
              height: size,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => _CreativeMonogramAvatar(
                seed: avatarSeed,
                initials: initials,
                size: size,
              ),
            )
          : _CreativeMonogramAvatar(
              seed: avatarSeed,
              initials: initials,
              size: size,
            ),
    );
  }
}

class _CreativeMonogramAvatar extends StatelessWidget {
  const _CreativeMonogramAvatar({
    required this.seed,
    required this.initials,
    required this.size,
  });

  final String seed;
  final String initials;
  final double size;

  @override
  Widget build(BuildContext context) {
    final monogram = initials.trim().isEmpty
        ? 'ST'
        : initials.trim().toUpperCase().substring(
              0,
              math.min(2, initials.trim().length),
            );

    return Stack(
      fit: StackFit.expand,
      children: [
        CustomPaint(
          size: Size.square(size),
          painter: _GenerativeStudioAvatarPainter(seed: seed),
        ),
        Center(
          child: Text(
            monogram,
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: size * 0.36,
              letterSpacing: 0.8,
              height: 1.0,
              shadows: <Shadow>[
                Shadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _GenerativeStudioAvatarPainter extends CustomPainter {
  const _GenerativeStudioAvatarPainter({required this.seed});

  final String seed;

  static const List<_AvatarTheme> _themes = <_AvatarTheme>[
    // Emerald Jade & Sunlit Gold
    _AvatarTheme(
      baseDark: Color(0xFF05382B),
      baseMid: Color(0xFF047857),
      ribbon: Color(0xFF34D399),
      spark: Color(0xFFFDE68A),
    ),
    // Royal Sapphire & Glacier Cyan
    _AvatarTheme(
      baseDark: Color(0xFF172554),
      baseMid: Color(0xFF1D4ED8),
      ribbon: Color(0xFF38BDF8),
      spark: Color(0xFFBAE6FD),
    ),
    // Deep Ocean Teal & Mint Aurora
    _AvatarTheme(
      baseDark: Color(0xFF0B3540),
      baseMid: Color(0xFF0F766E),
      ribbon: Color(0xFF2DD4BF),
      spark: Color(0xFFCCFBF1),
    ),
    // Midnight Indigo & Electric Violet
    _AvatarTheme(
      baseDark: Color(0xFF1E1B4B),
      baseMid: Color(0xFF4338CA),
      ribbon: Color(0xFF818CF8),
      spark: Color(0xFFE0E7FF),
    ),
    // Forest Pine & Luminous Lime
    _AvatarTheme(
      baseDark: Color(0xFF14532D),
      baseMid: Color(0xFF15803D),
      ribbon: Color(0xFF4ADE80),
      spark: Color(0xFFFEF08A),
    ),
    // Obsidian Slate & Cobalt Glow
    _AvatarTheme(
      baseDark: Color(0xFF0F172A),
      baseMid: Color(0xFF0369A1),
      ribbon: Color(0xFF38BDF8),
      spark: Color(0xFFA7F3D0),
    ),
  ];

  int _hash(String input) {
    var h = 2166136261;
    for (final unit in input.codeUnits) {
      h ^= unit;
      h = (h * 16777619) & 0x7FFFFFFF;
    }
    return h;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final hash = _hash(seed);
    final theme = _themes[hash % _themes.length];
    final rect = Offset.zero & size;
    final w = size.width;
    final h = size.height;
    final center = Offset(w * 0.5, h * 0.5);
    final rot = ((hash >> 3) % 360) * math.pi / 180.0;

    // 1. Deep luxury mesh-style gradient base
    final bgPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[theme.baseDark, theme.baseMid],
      ).createShader(rect);
    canvas.drawRect(rect, bgPaint);

    // 2. Sculpted Bauhaus ribbon crescent sweeping across the canvas
    final wavePath = Path()
      ..moveTo(-w * 0.1, h * 0.68)
      ..cubicTo(
        w * 0.24,
        h * (0.28 + 0.12 * math.sin(rot)),
        w * 0.68,
        h * (0.86 - 0.12 * math.cos(rot)),
        w * 1.12,
        h * 0.34,
      )
      ..lineTo(w * 1.12, h * 1.15)
      ..lineTo(-w * 0.1, h * 1.15)
      ..close();
    final wavePaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: <Color>[
          theme.ribbon.withValues(alpha: 0.44),
          theme.baseDark.withValues(alpha: 0.12),
        ],
      ).createShader(rect);
    canvas.drawPath(wavePath, wavePaint);

    // 3. Soft radial top-left specular aurora bloom
    final bloomCenter = Offset(
      w * (0.26 + 0.14 * math.cos(rot)),
      h * (0.22 + 0.10 * math.sin(rot)),
    );
    final bloomPaint = Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          theme.spark.withValues(alpha: 0.42),
          theme.spark.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: bloomCenter, radius: w * 0.48));
    canvas.drawCircle(bloomCenter, w * 0.48, bloomPaint);

    // 4. Precision orbital ring + constellation accent dots
    final ringPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.26)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.1, w * 0.024)
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: w * 0.41),
      rot,
      math.pi * 1.25,
      false,
      ringPaint,
    );

    final starAngle = rot + math.pi * 1.25;
    final starDot = Offset(
      center.dx + w * 0.41 * math.cos(starAngle),
      center.dy + w * 0.41 * math.sin(starAngle),
    );
    canvas.drawCircle(
      starDot,
      math.max(1.6, w * 0.042),
      Paint()..color = theme.spark.withValues(alpha: 0.92),
    );

    // 5. Center frosted-glass diamond/hex medallion behind monogram
    final medallionRadius = w * 0.30;
    final hexPath = Path();
    for (var i = 0; i < 6; i++) {
      final a = (math.pi / 3) * i - math.pi / 6;
      final pt = Offset(
        center.dx + medallionRadius * math.cos(a),
        center.dy + medallionRadius * math.sin(a),
      );
      if (i == 0) {
        hexPath.moveTo(pt.dx, pt.dy);
      } else {
        hexPath.lineTo(pt.dx, pt.dy);
      }
    }
    hexPath.close();

    canvas.drawPath(
      hexPath,
      Paint()..color = Colors.white.withValues(alpha: 0.14),
    );
    canvas.drawPath(
      hexPath,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.30)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.9, w * 0.018),
    );
  }

  @override
  bool shouldRepaint(covariant _GenerativeStudioAvatarPainter oldDelegate) =>
      oldDelegate.seed != seed;
}

class _AvatarTheme {
  const _AvatarTheme({
    required this.baseDark,
    required this.baseMid,
    required this.ribbon,
    required this.spark,
  });

  final Color baseDark;
  final Color baseMid;
  final Color ribbon;
  final Color spark;
}
