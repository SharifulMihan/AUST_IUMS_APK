import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/tokens/app_tokens.dart';

const Color _austEmerald = Color(0xFF047857);
const Color _austEmeraldDeep = Color(0xFF064E3B);

/// Studio-crafted logo motion graphics splash screen for AUST IUMS.
///
/// Choreography (2000ms, no generic loading bar):
/// 1. Dual precision emerald arcs draw and converge around center
/// 2. AUST shield emblem enters with 3D perspective turn + spring overshoot
/// 3. Staggered double sonar ripples radiate outward on lock-in
/// 4. Diagonal specular light sheen sweeps across the emblem
/// 5. Kinetic brand typography reveals with tightening letter-spacing
/// 6. Graceful dissolve into `/home` or `/login`
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  late final Animation<double> _arcDraw;
  late final Animation<double> _logoScale;
  late final Animation<double> _logoOpacity;
  late final Animation<double> _logoTurnY;
  late final Animation<double> _logoLift;
  late final Animation<double> _rippleOne;
  late final Animation<double> _rippleTwo;
  late final Animation<double> _sheenSweep;
  late final Animation<double> _titleOpacity;
  late final Animation<double> _titleSpacing;
  late final Animation<double> _ruleWidth;
  late final Animation<double> _subtitleOpacity;
  late final Animation<double> _exitOpacity;
  late final Animation<double> _exitScale;

  Timer? _navTimer;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );

    _arcDraw = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.50, curve: Curves.easeOutCubic),
    );
    _logoScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.32, end: 1.07)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 68,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.07, end: 1.0)
            .chain(CurveTween(curve: Curves.easeInOutSine)),
        weight: 32,
      ),
    ]).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.12, 0.54),
      ),
    );
    _logoOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.12, 0.34, curve: Curves.easeOut),
    );
    _logoTurnY = Tween<double>(begin: 0.48, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.12, 0.52, curve: Curves.easeOutExpo),
      ),
    );
    _logoLift = Tween<double>(begin: 24.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.12, 0.50, curve: Curves.easeOutCubic),
      ),
    );

    _rippleOne = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.36, 0.78, curve: Curves.easeOutQuart),
    );
    _rippleTwo = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.46, 0.88, curve: Curves.easeOutQuart),
    );
    _sheenSweep = Tween<double>(begin: -1.4, end: 1.6).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.50, 0.82, curve: Curves.easeInOutCubic),
      ),
    );

    _titleOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.46, 0.70, curve: Curves.easeOut),
    );
    _titleSpacing = Tween<double>(begin: 6.5, end: 0.6).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.46, 0.76, curve: Curves.easeOutCubic),
      ),
    );
    _ruleWidth = Tween<double>(begin: 0.0, end: 48.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.56, 0.80, curve: Curves.easeOutExpo),
      ),
    );
    _subtitleOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.60, 0.84, curve: Curves.easeOut),
    );

    _exitOpacity = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.90, 1.0, curve: Curves.easeIn),
      ),
    );
    _exitScale = Tween<double>(begin: 1.0, end: 1.035).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.90, 1.0, curve: Curves.easeIn),
      ),
    );

    _controller.forward();

    _navTimer = Timer(const Duration(milliseconds: 1980), () {
      if (!mounted) return;
      final session = ref.read(appSessionProvider);
      context.go(session.isAuthenticated ? '/home' : '/login');
    });
  }

  @override
  void dispose() {
    _navTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final logoMatrix = Matrix4.identity()
            ..setEntry(3, 2, 0.0018)
            ..rotateY(_logoTurnY.value);

          return Opacity(
            opacity: _exitOpacity.value,
            child: Transform.scale(
              scale: _exitScale.value,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0.0, -0.14),
                    radius: 0.95,
                    colors: <Color>[
                      Color(0xFFECFDF5),
                      Color(0xFFF8FCFA),
                      Colors.white,
                    ],
                    stops: <double>[0.0, 0.48, 1.0],
                  ),
                ),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xl,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Motion-graphics emblem stage
                        SizedBox(
                          width: 224,
                          height: 224,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              // Staggered double sonar ripples + precision orbital rings
                              CustomPaint(
                                size: const Size(224, 224),
                                painter: _CrestMotionPainter(
                                  arcProgress: _arcDraw.value,
                                  rippleOne: _rippleOne.value,
                                  rippleTwo: _rippleTwo.value,
                                ),
                              ),

                              // 3D perspective spring-animated AUST logo with diagonal sheen
                              Opacity(
                                opacity: _logoOpacity.value,
                                child: Transform.translate(
                                  offset: Offset(0, _logoLift.value),
                                  child: Transform(
                                    alignment: Alignment.center,
                                    transform: logoMatrix,
                                    child: Transform.scale(
                                      scale: _logoScale.value,
                                      child: Container(
                                        width: 118,
                                        height: 118,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: Colors.white,
                                          border: Border.all(
                                            color: _austEmerald
                                                .withValues(alpha: 0.16),
                                            width: 2.5,
                                          ),
                                          boxShadow: <BoxShadow>[
                                            BoxShadow(
                                              color: _austEmerald
                                                  .withValues(alpha: 0.24),
                                              blurRadius: 28,
                                              spreadRadius: 2,
                                              offset: const Offset(0, 12),
                                            ),
                                          ],
                                        ),
                                        child: ClipOval(
                                          child: Stack(
                                            fit: StackFit.expand,
                                            children: [
                                              Padding(
                                                padding:
                                                    const EdgeInsets.all(8),
                                                child: Image.asset(
                                                  'assets/app-icon/app-icon-1024.png',
                                                  fit: BoxFit.contain,
                                                  semanticLabel:
                                                      'Amraust Logo',
                                                ),
                                              ),
                                              // Specular glossy light sweep across emblem
                                              Positioned.fill(
                                                child: FractionalTranslation(
                                                  translation: Offset(
                                                    _sheenSweep.value,
                                                    0,
                                                  ),
                                                  child: Transform.rotate(
                                                    angle: -0.45,
                                                    child: Container(
                                                      width: 44,
                                                      decoration: BoxDecoration(
                                                        gradient:
                                                            LinearGradient(
                                                          colors: <Color>[
                                                            Colors.white
                                                                .withValues(
                                                              alpha: 0.0,
                                                            ),
                                                            Colors.white
                                                                .withValues(
                                                              alpha: 0.45,
                                                            ),
                                                            Colors.white
                                                                .withValues(
                                                              alpha: 0.0,
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: AppSpacing.md),

                        // Kinetic brand title with tightening letter-spacing
                        Opacity(
                          opacity: _titleOpacity.value,
                          child: Transform.translate(
                            offset: Offset(
                              0,
                              14 * (1 - _titleOpacity.value),
                            ),
                            child: Text(
                              'Amraust',
                              style: context.textTheme.headlineMedium?.copyWith(
                                color: _austEmeraldDeep,
                                fontWeight: FontWeight.w800,
                                letterSpacing: _titleSpacing.value,
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 10),

                        // Expanding emerald signature accent bar
                        Container(
                          width: _ruleWidth.value,
                          height: 3,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            gradient: const LinearGradient(
                              colors: <Color>[
                                Color(0xFF064E3B),
                                Color(0xFF10B981),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: 10),

                        Opacity(
                          opacity: _subtitleOpacity.value,
                          child: Transform.translate(
                            offset: Offset(
                              0,
                              8 * (1 - _subtitleOpacity.value),
                            ),
                            child: Text(
                              'Ahsanullah University of Science & Technology',
                              textAlign: TextAlign.center,
                              style: context.textTheme.bodySmall?.copyWith(
                                color: const Color(0xFF3E594E),
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.15,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CrestMotionPainter extends CustomPainter {
  const _CrestMotionPainter({
    required this.arcProgress,
    required this.rippleOne,
    required this.rippleTwo,
  });

  final double arcProgress;
  final double rippleOne;
  final double rippleTwo;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    // 1. Soft emerald aura bloom behind crest
    if (arcProgress > 0) {
      final auraRadius = 64.0 + 18.0 * arcProgress;
      final auraPaint = Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            _austEmerald.withValues(alpha: 0.16 * arcProgress),
            _austEmerald.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: auraRadius));
      canvas.drawCircle(center, auraRadius, auraPaint);
    }

    // 2. Outer clockwise orbital ring drawing itself around the crest
    if (arcProgress > 0) {
      const outerRadius = 74.0;
      final outerAlpha = (1.0 - (arcProgress * 0.55)).clamp(0.18, 0.85);
      final outerPaint = Paint()
        ..color = _austEmerald.withValues(alpha: outerAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round;

      final startAngle = -math.pi / 2 + (arcProgress * math.pi * 0.65);
      final sweepAngle = math.pi * 2 * arcProgress;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: outerRadius),
        startAngle,
        sweepAngle,
        false,
        outerPaint,
      );

      // Leading luminous dot on the outer orbital arc
      if (arcProgress < 0.96) {
        final tipAngle = startAngle + sweepAngle;
        final tip = Offset(
          center.dx + outerRadius * math.cos(tipAngle),
          center.dy + outerRadius * math.sin(tipAngle),
        );
        final dotPaint = Paint()
          ..color = const Color(0xFF10B981)
              .withValues(alpha: (1.0 - arcProgress).clamp(0.0, 1.0));
        canvas.drawCircle(tip, 4.0, dotPaint);
      }

      // Inner counter-clockwise accent arc
      const innerRadius = 66.0;
      final innerPaint = Paint()
        ..color = const Color(0xFF10B981).withValues(alpha: 0.35 * arcProgress)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: innerRadius),
        math.pi / 2 - (arcProgress * math.pi * 0.5),
        -math.pi * 1.5 * arcProgress,
        false,
        innerPaint,
      );
    }

    // 3. Staggered double sonar ripples expanding outward on logo lock-in
    _drawRipple(canvas, center, rippleOne, maxRadius: 108.0, baseAlpha: 0.34);
    _drawRipple(canvas, center, rippleTwo, maxRadius: 112.0, baseAlpha: 0.22);
  }

  void _drawRipple(
    Canvas canvas,
    Offset center,
    double t, {
    required double maxRadius,
    required double baseAlpha,
  }) {
    if (t <= 0.0 || t >= 1.0) return;
    final radius = 58.0 + (maxRadius - 58.0) * t;
    final opacity = (1.0 - t) * baseAlpha;
    final paint = Paint()
      ..color = _austEmerald.withValues(alpha: opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2 * (1.0 - t * 0.6);
    canvas.drawCircle(center, radius, paint);
  }

  @override
  bool shouldRepaint(covariant _CrestMotionPainter oldDelegate) {
    return oldDelegate.arcProgress != arcProgress ||
        oldDelegate.rippleOne != rippleOne ||
        oldDelegate.rippleTwo != rippleTwo;
  }
}
