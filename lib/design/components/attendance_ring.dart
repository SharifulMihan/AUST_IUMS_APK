import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_semantic_colors.dart';
import '../theme/app_theme.dart';

/// Circular attendance progress indicator with rounded stroke caps and threshold tinting.
class AttendanceRing extends StatelessWidget {
  const AttendanceRing({
    required this.percentage,
    super.key,
    this.size = 76,
    this.strokeWidth = 7.5,
    this.showPercentSign = true,
  });

  final double percentage;
  final double size;
  final double strokeWidth;
  final bool showPercentSign;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final clamped = percentage.clamp(0.0, 100.0);

    final ringColor = clamped >= 75
        ? semantic.success
        : clamped >= 60
            ? semantic.warning
            : semantic.danger;

    final trackColor = semantic.subtleSurface;
    final label = '${clamped.round()}${showPercentSign ? '%' : ''}';

    return Semantics(
      label: 'Attendance ${clamped.toStringAsFixed(0)} percent',
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(
            progress: clamped / 100,
            color: ringColor,
            trackColor: trackColor,
            strokeWidth: strokeWidth,
          ),
          child: Center(
            child: Text(
              label,
              style: AppTheme.tabularNumbersStyle(
                context.textTheme.titleSmall!.copyWith(
                  fontSize: size * 0.22,
                  fontWeight: FontWeight.w800,
                  color: ringColor,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
  });

  final double progress;
  final Color color;
  final Color trackColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    if (radius <= 0) {
      return;
    }

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    if (progress <= 0) {
      return;
    }

    final arcPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final rect = Rect.fromCircle(center: center, radius: radius);
    const startAngle = -math.pi / 2;
    final sweepAngle = 2 * math.pi * progress.clamp(0.0, 1.0);
    canvas.drawArc(rect, startAngle, sweepAngle, false, arcPaint);
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}
