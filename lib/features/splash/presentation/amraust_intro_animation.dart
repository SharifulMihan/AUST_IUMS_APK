import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/tokens/app_tokens.dart';

/// Native Flutter 1:1 port of the approved 2.5-second (150 frame @ 60fps)
/// Amraust Remotion intro animation.
///
/// Renders the 9 separated transparent PNG logo elements plus a resolution-
/// independent vector pencil and deterministic spark effects so cold-start
/// frames stay crisp, lightweight, and theme-aware across light and dark mode.
class AmraustIntroAnimation extends StatefulWidget {
  const AmraustIntroAnimation({
    super.key,
    required this.progress,
    required this.isDark,
  });

  /// Normalized timeline progress (`0.0` at frame 0 to `1.0` at frame 150).
  final Animation<double> progress;

  /// Whether the splash screen is currently rendering in dark mode.
  final bool isDark;

  static const double totalFrames = 150.0;
  static const double fps = 60.0;
  static const double logoWidth = 2066.0;
  static const double logoHeight = 388.0;

  /// Decodes all separated logo PNG layers ahead of the first motion frame so
  /// low-end devices do not drop or stutter through the opening frames.
  static Future<void> precacheAssets(BuildContext context) async {
    try {
      await Future.wait<void>(
        _allRasterElements.map(
          (spec) => precacheImage(AssetImage(spec.asset), context)
              .catchError((_) {}),
        ),
      ).timeout(const Duration(milliseconds: 600), onTimeout: () => const <void>[]);
    } catch (_) {}
  }

  @override
  State<AmraustIntroAnimation> createState() => _AmraustIntroAnimationState();
}

class _ElementSpec {
  const _ElementSpec({
    required this.asset,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  final String asset;
  final double x;
  final double y;
  final double width;
  final double height;
}

const _matraSpec = _ElementSpec(
  asset: 'assets/logo/elements/matra.png',
  x: 0,
  y: 0,
  width: 1025,
  height: 71,
);
const _a1Spec = _ElementSpec(
  asset: 'assets/logo/elements/char_a1.png',
  x: 21,
  y: 68,
  width: 237,
  height: 252,
);
const _mSpec = _ElementSpec(
  asset: 'assets/logo/elements/char_m.png',
  x: 300,
  y: 68,
  width: 387,
  height: 246,
);
const _roSpec = _ElementSpec(
  asset: 'assets/logo/elements/char_ro.png',
  x: 718,
  y: 68,
  width: 256,
  height: 248,
);
const _dotSpec = _ElementSpec(
  asset: 'assets/logo/elements/dot_nukta.png',
  x: 749,
  y: 303,
  width: 85,
  height: 85,
);
const _a2BowlSpec = _ElementSpec(
  asset: 'assets/logo/elements/char_a2_bowl.png',
  x: 1047,
  y: 63,
  width: 255,
  height: 255,
);
const _uSpec = _ElementSpec(
  asset: 'assets/logo/elements/char_u.png',
  x: 1381,
  y: 74,
  width: 240,
  height: 246,
);
const _sSpec = _ElementSpec(
  asset: 'assets/logo/elements/char_s.png',
  x: 1652,
  y: 68,
  width: 213,
  height: 253,
);
const _tSpec = _ElementSpec(
  asset: 'assets/logo/elements/char_t.png',
  x: 1872,
  y: 12,
  width: 194,
  height: 308,
);

const double _pencilWidth = 86.0;
const double _pencilHeight = 325.0;
const double _pencilRestTipX = 1261.0 + _pencilWidth / 2; // 1304.0
const double _pencilRestTipY = 63.0 + _pencilHeight; // 388.0

const double _matraDrawStart = 16.0;
const double _matraDrawEnd = 44.0;
const double _matraStartX = 14.0;
const double _matraEndX = 1018.0;
const double _matraTipY = 38.0;

const Cubic _swoopCurve = Cubic(0.18, 0.85, 0.32, 1.0);
const Cubic _drawCurve = Cubic(0.32, 0.0, 0.22, 1.0);
const Cubic _vaultCurve = Cubic(0.32, 0.04, 0.62, 1.0);

const List<_ElementSpec> _allRasterElements = <_ElementSpec>[
  _matraSpec,
  _a1Spec,
  _mSpec,
  _roSpec,
  _dotSpec,
  _a2BowlSpec,
  _uSpec,
  _sSpec,
  _tSpec,
];

double _interp(
  double value,
  double inMin,
  double inMax,
  double outMin,
  double outMax, {
  Curve? curve,
}) {
  if (inMax == inMin) return outMax;
  final raw = ((value - inMin) / (inMax - inMin)).clamp(0.0, 1.0);
  final eased = curve != null ? curve.transform(raw) : raw;
  return outMin + (outMax - outMin) * eased;
}

double _interpStops(double value, List<double> inputs, List<double> outputs) {
  if (value <= inputs.first) return outputs.first;
  if (value >= inputs.last) return outputs.last;
  for (var i = 0; i < inputs.length - 1; i++) {
    if (value <= inputs[i + 1]) {
      return _interp(value, inputs[i], inputs[i + 1], outputs[i], outputs[i + 1]);
    }
  }
  return outputs.last;
}

double _remotionSpring(
  double frame,
  double startFrame, {
  required double damping,
  required double stiffness,
  required double mass,
}) {
  if (frame <= startFrame) return 0.0;
  final tSeconds = (frame - startFrame) / AmraustIntroAnimation.fps;
  final sim = SpringSimulation(
    SpringDescription(mass: mass, stiffness: stiffness, damping: damping),
    0.0,
    1.0,
    0.0,
  );
  return sim.x(tSeconds);
}

double _quadBezier(double p0, double p1, double p2, double t) {
  final u = 1.0 - t;
  return u * u * p0 + 2.0 * u * t * p1 + t * t * p2;
}

double _cubicBezier(double p0, double p1, double p2, double p3, double t) {
  final u = 1.0 - t;
  return u * u * u * p0 +
      3.0 * u * u * t * p1 +
      3.0 * u * t * t * p2 +
      t * t * t * p3;
}

double _getMatraTipX(double frame) {
  final t = _interp(frame, _matraDrawStart, _matraDrawEnd, 0.0, 1.0, curve: _drawCurve);
  return _matraStartX + (_matraEndX - _matraStartX) * t;
}

double _det(double seed, int i, double salt) {
  final x = math.sin(seed * 12.9898 + i * 78.233 + salt * 43.123) * 43758.5453;
  return x - x.floorToDouble();
}

class _AmraustIntroAnimationState extends State<AmraustIntroAnimation> {
  bool _precached = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_precached) return;
    _precached = true;
    for (final spec in _allRasterElements) {
      unawaited(precacheImage(AssetImage(spec.asset), context));
    }
  }

  Widget _raster(_ElementSpec spec) {
    return Image.asset(
      spec.asset,
      width: spec.width,
      height: spec.height,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      fit: BoxFit.fill,
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableW = constraints.maxWidth.isFinite ? constraints.maxWidth : 390.0;
        final availableH = constraints.maxHeight.isFinite ? constraints.maxHeight : 844.0;
        final targetLogoWidth = (availableW * 0.746).clamp(180.0, 360.0);
        final targetLogoHeight = targetLogoWidth *
            (AmraustIntroAnimation.logoHeight / AmraustIntroAnimation.logoWidth);
        final logoScale = targetLogoWidth / AmraustIntroAnimation.logoWidth;

        return AnimatedBuilder(
          animation: widget.progress,
          builder: (context, _) {
            final frame = (widget.progress.value.clamp(0.0, 1.0)) *
                AmraustIntroAnimation.totalFrames;
            final isDark = widget.isDark;

            // Ambient radial glow fading cleanly back to flat scaffold fill
            final glowOpacity = _interpStops(
              frame,
              const <double>[0, 35, 95, 130],
              const <double>[0.18, 0.36, 0.22, 0.0],
            );
            final glowScale = _interp(
              frame,
              0,
              120,
              0.75,
              1.35,
              curve: Curves.easeOutCubic,
            );
            final glowColor = isDark
                ? AmraustPalette.fillLight.withValues(alpha: 0.45)
                : const Color(0xFF158A47);

            // Subtle camera settle + tactile landing punch on pencil slam (f61)
            final cameraSettle = _interp(
              frame,
              0,
              118,
              1.055,
              1.0,
              curve: Curves.easeOutCubic,
            );
            final impactPunchY = (frame >= 60 && frame <= 74)
                ? _interpStops(
                    frame,
                    const <double>[60, 62, 66, 74],
                    const <double>[0, 12, -4, 0],
                  )
                : 0.0;

            // ===========================================================
            // BEAT 1 / 2 / 3 — MASTER PENCIL KINEMATICS (TIP-PIVOTED)
            // ===========================================================
            var pencilTipX = _pencilRestTipX;
            var pencilTipY = _pencilRestTipY;
            var pencilRotateDeg = 0.0;
            var pencilScaleX = 1.0;
            var pencilScaleY = 1.0;
            var pencilOpacity = 1.0;
            var pencilShadow = 0.0;

            if (frame < _matraDrawStart) {
              final t = _interp(frame, 0, _matraDrawStart, 0.0, 1.0, curve: _swoopCurve);
              pencilTipX = _quadBezier(1180, 380, _matraStartX, t);
              pencilTipY = _quadBezier(-360, -290, _matraTipY, t);
              pencilRotateDeg = _interpStops(
                t,
                const <double>[0.0, 0.7, 1.0],
                const <double>[-42.0, -31.0, -27.0],
              );
              final s = _interp(t, 0.0, 1.0, 1.1, 1.0);
              pencilScaleX = s;
              pencilScaleY = s;
              pencilOpacity = _interp(frame, 0.0, 4.0, 0.0, 1.0);
              pencilShadow = _interpStops(
                t,
                const <double>[0.0, 0.85, 1.0],
                const <double>[0.9, 0.35, 0.08],
              );
            } else if (frame <= _matraDrawEnd) {
              final t = _interp(
                frame,
                _matraDrawStart,
                _matraDrawEnd,
                0.0,
                1.0,
                curve: _drawCurve,
              );
              pencilTipX = _getMatraTipX(frame);
              pencilTipY = _matraTipY + math.sin(t * math.pi * 5.0) * 3.2;
              pencilRotateDeg = _interpStops(
                    t,
                    const <double>[0.0, 0.5, 1.0],
                    const <double>[-27.0, -21.0, -18.0],
                  ) +
                  math.sin(t * math.pi * 4.0) * 2.5;
              pencilShadow = 0.06;
            } else if (frame < 61.0) {
              final t = _interp(
                frame,
                _matraDrawEnd,
                61.0,
                0.0,
                1.0,
                curve: _vaultCurve,
              );
              pencilTipX = _cubicBezier(_matraEndX, 1110, 1304, _pencilRestTipX, t);
              pencilTipY = _cubicBezier(_matraTipY, -295, -90, _pencilRestTipY, t);
              pencilRotateDeg = _interpStops(
                t,
                const <double>[0.0, 0.25, 0.62, 0.88, 1.0],
                const <double>[-18.0, -32.0, 11.0, -3.0, 0.0],
              );
              final stretch = _interpStops(
                t,
                const <double>[0.0, 0.55, 0.82, 1.0],
                const <double>[1.0, 1.04, 1.09, 1.02],
              );
              pencilScaleY = stretch;
              pencilScaleX = 1.0 / math.sqrt(stretch);
              pencilShadow = _interpStops(
                t,
                const <double>[0.0, 0.45, 0.9, 1.0],
                const <double>[0.15, 0.85, 0.25, 0.0],
              );
            } else {
              final impactSpring = _remotionSpring(
                frame,
                61.0,
                damping: 12.0,
                stiffness: 260.0,
                mass: 0.55,
              );
              final squashAmt = (1.0 - impactSpring) * 0.14;
              final snapCompress = _interpStops(
                frame,
                const <double>[61.0, 63.0, 68.0],
                const <double>[1.0, 0.94, 1.0],
              );
              pencilScaleY = math.min(1.0, snapCompress) * (1.0 - squashAmt * 0.22);
              pencilScaleX = 1.0 / math.max(0.92, pencilScaleY);
              pencilRotateDeg = frame <= 76.0
                  ? _interpStops(
                      frame,
                      const <double>[61.0, 63.0, 67.0, 72.0, 76.0],
                      const <double>[0.0, 1.8, -1.0, 0.3, 0.0],
                    )
                  : 0.0;
            }

            // Matra reveal locked to pencil tip X
            final matraProgressX = frame < _matraDrawStart
                ? -100.0
                : frame > _matraDrawEnd
                    ? _matraSpec.width + 60.0
                    : _getMatraTipX(frame) + 6.0;
            final matraTopX = matraProgressX.clamp(0.0, _matraSpec.width);
            final matraBottomX = (matraProgressX - 18.0).clamp(0.0, _matraSpec.width);

            final matraGlowOpacity =
                (frame >= _matraDrawStart && frame <= _matraDrawEnd + 6.0)
                    ? _interpStops(
                        frame,
                        const <double>[
                          _matraDrawStart,
                          _matraDrawStart + 3.0,
                          _matraDrawEnd,
                          _matraDrawEnd + 6.0,
                        ],
                        const <double>[0.0, 1.0, 1.0, 0.0],
                      )
                    : 0.0;

            // Transient drafting baseline during matra draw
            final guideOpacity = _interpStops(
              frame,
              const <double>[10.0, 20.0, 48.0, 66.0],
              const <double>[0.0, 0.22, 0.14, 0.0],
            );

            // Beat 2: Unfolding a, m, র out from under matra
            Widget dropLetter(_ElementSpec spec, double startFrame) {
              final s = _remotionSpring(
                frame,
                startFrame,
                damping: 13.0,
                stiffness: 215.0,
                mass: 0.65,
              );
              final ty = -268.0 * (1.0 - s);
              final sy = _interpStops(
                s,
                const <double>[0.0, 0.55, 1.0],
                const <double>[1.08, 1.03, 1.0],
              );
              final visible = frame >= startFrame;
              return Positioned(
                left: spec.x - 10.0,
                top: spec.y,
                width: spec.width + 20.0,
                height: spec.height + 55.0,
                child: ClipRect(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: <Widget>[
                      Positioned(
                        left: 10.0,
                        top: 0.0,
                        width: spec.width,
                        height: spec.height,
                        child: Opacity(
                          opacity: visible ? 1.0 : 0.0,
                          child: Transform(
                            alignment: Alignment.topCenter,
                            transform: Matrix4.identity()
                              ..translateByDouble(0.0, ty, 0.0, 1.0)
                              ..scaleByDouble(1.0, sy, 1.0, 1.0),
                            child: _raster(spec),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            // Dot nukta bounce beneath র
            const dotStart = 43.0;
            final dotSpring = _remotionSpring(
              frame,
              dotStart,
              damping: 10.5,
              stiffness: 245.0,
              mass: 0.58,
            );
            final dotTy = -48.0 * (1.0 - dotSpring);
            final dotBaseScale = _interpStops(
              dotSpring,
              const <double>[0.0, 0.45, 1.0],
              const <double>[0.22, 1.0, 1.0],
            );
            final dotSquash = (frame >= dotStart + 5.0 && frame <= dotStart + 20.0)
                ? _interpStops(
                    frame,
                    const <double>[
                      dotStart + 5.0,
                      dotStart + 8.0,
                      dotStart + 12.0,
                      dotStart + 16.0,
                      dotStart + 20.0,
                    ],
                    const <double>[0.0, 0.22, -0.09, 0.04, 0.0],
                  )
                : 0.0;
            final dotOpacity = _interp(frame, dotStart, dotStart + 4.0, 0.0, 1.0);

            // Beat 3: a2 bowl bloom + expanding impact ring
            const bowlStart = 58.0;
            final bowlSpring = _remotionSpring(
              frame,
              bowlStart,
              damping: 12.5,
              stiffness: 195.0,
              mass: 0.68,
            );
            final bowlScale = 0.16 + (1.0 - 0.16) * bowlSpring;
            final bowlTx = 74.0 * (1.0 - bowlSpring);
            final bowlOpacity = _interp(frame, bowlStart, bowlStart + 3.0, 0.0, 1.0);

            final ringLocal = frame - 60.0;
            final ringProgress = _interp(
              ringLocal,
              0.0,
              20.0,
              0.0,
              1.0,
              curve: Curves.easeOutCubic,
            );
            final ringOpacity = _interpStops(
              ringLocal,
              const <double>[0.0, 3.0, 20.0],
              const <double>[0.0, 0.9, 0.0],
            );
            final ringSize = 40.0 + ringProgress * 310.0;

            // Beat 4: Kinetic cascade of u, s, t
            Widget cascadeLetter(
              _ElementSpec spec,
              double startFrame,
              double rotFromDeg,
            ) {
              final s = _remotionSpring(
                frame,
                startFrame,
                damping: 13.5,
                stiffness: 215.0,
                mass: 0.64,
              );
              final tx = -68.0 * (1.0 - s);
              final ty = 24.0 * (1.0 - s);
              final sc = 0.82 + (1.0 - 0.82) * s;
              final rot = rotFromDeg * (1.0 - s) * math.pi / 180.0;
              final opacity = _interp(frame, startFrame, startFrame + 4.0, 0.0, 1.0);
              return Positioned(
                left: spec.x,
                top: spec.y,
                width: spec.width,
                height: spec.height,
                child: Opacity(
                  opacity: opacity,
                  child: Transform(
                    alignment: const Alignment(-0.6, 0.56), // ~20% 78%
                    transform: Matrix4.identity()
                      ..translateByDouble(tx, ty, 0.0, 1.0)
                      ..rotateZ(rot)
                      ..scaleByDouble(sc, sc, 1.0, 1.0),
                    child: _raster(spec),
                  ),
                ),
              );
            }

            // Beat 5: Masked diagonal sheen wave (f95..f125, zero bleed on bg)
            final sheenVisible = frame >= 95.0 && frame <= 125.0;
            final sheenProgress = _interp(
              frame,
              95.0,
              125.0,
              -0.35,
              1.35,
              curve: Curves.easeInOutCubic,
            );

            Widget assembledLogo = SizedBox(
              width: AmraustIntroAnimation.logoWidth,
              height: AmraustIntroAnimation.logoHeight,
              child: Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  dropLetter(_a1Spec, 22.0),
                  dropLetter(_mSpec, 29.0),
                  dropLetter(_roSpec, 36.0),
                  // Yellow nukta dot under র
                  Positioned(
                    left: _dotSpec.x,
                    top: _dotSpec.y,
                    width: _dotSpec.width,
                    height: _dotSpec.height,
                    child: Opacity(
                      opacity: dotOpacity,
                      child: Transform(
                        alignment: Alignment.bottomCenter,
                        transform: Matrix4.identity()
                          ..translateByDouble(0.0, dotTy, 0.0, 1.0)
                          ..scaleByDouble(
                            dotBaseScale * (1.0 + dotSquash),
                            dotBaseScale * (1.0 - dotSquash * 0.85),
                            1.0,
                            1.0,
                          ),
                        child: _raster(_dotSpec),
                      ),
                    ),
                  ),
                  // Complete white bowl ring behind the pencil
                  Positioned(
                    left: _a2BowlSpec.x,
                    top: _a2BowlSpec.y,
                    width: _a2BowlSpec.width,
                    height: _a2BowlSpec.height,
                    child: Opacity(
                      opacity: bowlOpacity,
                      child: Transform(
                        alignment: Alignment(
                          (214.0 / _a2BowlSpec.width) * 2.0 - 1.0,
                          (127.0 / _a2BowlSpec.height) * 2.0 - 1.0,
                        ),
                        transform: Matrix4.identity()
                          ..translateByDouble(bowlTx, 0.0, 0.0, 1.0)
                          ..scaleByDouble(bowlScale, bowlScale, 1.0, 1.0),
                        child: _raster(_a2BowlSpec),
                      ),
                    ),
                  ),
                  cascadeLetter(_uSpec, 63.0, -4.0),
                  cascadeLetter(_sSpec, 68.0, -5.0),
                  cascadeLetter(_tSpec, 73.0, -8.0),
                  // Matra bar rendered above a/m/র so tuck seam is invisible
                  Positioned(
                    left: _matraSpec.x,
                    top: _matraSpec.y,
                    width: _matraSpec.width,
                    height: _matraSpec.height,
                    child: frame > _matraDrawEnd
                        ? _raster(_matraSpec)
                        : ClipPath(
                            clipper: _MatraSlantClipper(
                              topX: matraTopX,
                              bottomX: matraBottomX,
                            ),
                            child: _raster(_matraSpec),
                          ),
                  ),
                  // Hero vector pencil (foreground, exact graphite tip pivot)
                  Positioned(
                    left: pencilTipX - _pencilWidth / 2,
                    top: pencilTipY - _pencilHeight,
                    width: _pencilWidth,
                    height: _pencilHeight,
                    child: Opacity(
                      opacity: pencilOpacity,
                      child: Transform(
                        alignment: Alignment.bottomCenter,
                        transform: Matrix4.identity()
                          ..rotateZ(pencilRotateDeg * math.pi / 180.0)
                          ..scaleByDouble(pencilScaleX, pencilScaleY, 1.0, 1.0),
                        child: CustomPaint(
                          size: const Size(_pencilWidth, _pencilHeight),
                          painter: _PencilPainter(
                            isDark: isDark,
                            shadowStrength: pencilShadow,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );

            if (sheenVisible) {
              assembledLogo = ShaderMask(
                blendMode: BlendMode.srcATop,
                shaderCallback: (bounds) {
                  final center = sheenProgress;
                  const halfWidth = 0.14;
                  return LinearGradient(
                    begin: const Alignment(-1.0, -0.32),
                    end: const Alignment(1.0, 0.32),
                    colors: <Color>[
                      Colors.white.withValues(alpha: 0.0),
                      Colors.white.withValues(alpha: 0.65),
                      AmraustPalette.highlightLight.withValues(alpha: 0.42),
                      Colors.white.withValues(alpha: 0.0),
                    ],
                    stops: <double>[
                      (center - halfWidth).clamp(0.0, 1.0),
                      (center - 0.02).clamp(0.0, 1.0),
                      (center + 0.03).clamp(0.0, 1.0),
                      (center + halfWidth).clamp(0.0, 1.0),
                    ],
                  ).createShader(bounds);
                },
                child: assembledLogo,
              );
            }

            final glowDiameter = math.max(availableW, availableH) * 0.92;

            return ClipRect(
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  // Ambient radial glow behind the logo stage
                  if (glowOpacity > 0.004)
                    IgnorePointer(
                      child: Opacity(
                        opacity: glowOpacity,
                        child: Transform.scale(
                          scale: glowScale,
                          child: Container(
                            width: glowDiameter,
                            height: glowDiameter,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: <Color>[
                                  glowColor,
                                  glowColor.withValues(alpha: 0.0),
                                ],
                                stops: const <double>[0.0, 0.68],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  // Centered single-scale logo stage (avoids FittedBox double-scaling)
                  Transform.translate(
                    offset: Offset(0.0, impactPunchY * logoScale * 1.4),
                    child: RepaintBoundary(
                      child: SizedBox(
                        key: const ValueKey<String>('amraust_logo_stage'),
                        width: targetLogoWidth,
                        height: targetLogoHeight,
                        child: OverflowBox(
                          minWidth: AmraustIntroAnimation.logoWidth,
                          maxWidth: AmraustIntroAnimation.logoWidth,
                          minHeight: AmraustIntroAnimation.logoHeight,
                          maxHeight: AmraustIntroAnimation.logoHeight,
                          child: Transform.scale(
                            scale: logoScale * cameraSettle,
                            child: SizedBox(
                              width: AmraustIntroAnimation.logoWidth,
                              height: AmraustIntroAnimation.logoHeight,
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: <Widget>[
                                  // Subtle transient drafting baseline
                                  if (guideOpacity > 0.004)
                                    Positioned(
                                      left: 0,
                                      top: 320,
                                      width: AmraustIntroAnimation.logoWidth,
                                      height: 4,
                                      child: IgnorePointer(
                                        child: Opacity(
                                          opacity: guideOpacity,
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              borderRadius: BorderRadius.circular(2),
                                              gradient: LinearGradient(
                                                colors: <Color>[
                                                  AmraustPalette.onFillMutedLight
                                                      .withValues(alpha: 0.0),
                                                  AmraustPalette.onFillMutedLight
                                                      .withValues(alpha: 0.5),
                                                  AmraustPalette.onFillMutedLight
                                                      .withValues(alpha: 0.5),
                                                  AmraustPalette.onFillMutedLight
                                                      .withValues(alpha: 0.0),
                                                ],
                                                stops: const <double>[0.0, 0.2, 0.8, 1.0],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  // Expanding yellow impact ring under pencil tip
                                  if (ringOpacity > 0.005)
                                    Positioned(
                                      left: _pencilRestTipX - ringSize / 2,
                                      top: _pencilRestTipY - 6.0 - ringSize / 2,
                                      width: ringSize,
                                      height: ringSize,
                                      child: IgnorePointer(
                                        child: Opacity(
                                          opacity: ringOpacity,
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: AmraustPalette.highlightLight,
                                                width: math.max(
                                                  3.0,
                                                  14.0 * (1.0 - ringProgress),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  // Assembled logo (+ optional masked diagonal sheen)
                                  assembledLogo,
                                  // Leading yellow glow bead at pencil tip during matra draw
                                  if (matraGlowOpacity > 0.01)
                                    Positioned(
                                      left: _getMatraTipX(frame) - 24.0,
                                      top: 6.0,
                                      width: 48.0,
                                      height: 58.0,
                                      child: IgnorePointer(
                                        child: Opacity(
                                          opacity: matraGlowOpacity,
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              gradient: RadialGradient(
                                                colors: <Color>[
                                                  AmraustPalette.highlightLight
                                                      .withValues(alpha: 0.92),
                                                  AmraustPalette.highlightLight
                                                      .withValues(alpha: 0.0),
                                                ],
                                                stops: const <double>[0.0, 0.72],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  // Trailing chalk micro-sparks & touch-down / impact bursts
                                  if (frame >= _matraDrawStart && frame <= 82.0)
                                    Positioned.fill(
                                      child: IgnorePointer(
                                        child: CustomPaint(
                                          painter: _SparksPainter(frame: frame),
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
            );
          },
        );
      },
    );
  }
}

class _MatraSlantClipper extends CustomClipper<Path> {
  const _MatraSlantClipper({required this.topX, required this.bottomX});

  final double topX;
  final double bottomX;

  @override
  Path getClip(Size size) {
    if (topX <= 0.0 && bottomX <= 0.0) return Path();
    return Path()
      ..moveTo(0, 0)
      ..lineTo(topX, 0)
      ..lineTo(bottomX, size.height)
      ..lineTo(0, size.height)
      ..close();
  }

  @override
  bool shouldReclip(_MatraSlantClipper oldClipper) {
    return oldClipper.topX != topX || oldClipper.bottomX != bottomX;
  }
}

/// Exact vector pencil paths copied from `assets/app-icon/app-icon.svg`.
class _PencilPainter extends CustomPainter {
  const _PencilPainter({
    required this.isDark,
    required this.shadowStrength,
  });

  final bool isDark;
  final double shadowStrength;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 17.5;
    final sy = size.height / 66.7;
    double mx(double vx) => (vx - 44.0) * sx;
    double my(double vy) => (vy + 51.5) * sy;

    final body = Path()
      ..moveTo(mx(44), my(-45))
      ..quadraticBezierTo(mx(44), my(-51.5), mx(50.5), my(-51.5))
      ..lineTo(mx(55.0), my(-51.5))
      ..quadraticBezierTo(mx(61.5), my(-51.5), mx(61.5), my(-45))
      ..lineTo(mx(61.5), my(-9))
      ..lineTo(mx(44), my(-9))
      ..close();

    final shade = Path()
      ..moveTo(mx(55.2), my(-51.5))
      ..lineTo(mx(55.0), my(-51.5))
      ..quadraticBezierTo(mx(61.5), my(-51.5), mx(61.5), my(-45))
      ..lineTo(mx(61.5), my(-9))
      ..lineTo(mx(55.2), my(-9))
      ..close();

    final cone = Path()
      ..moveTo(mx(44), my(-9.5))
      ..quadraticBezierTo(mx(46.9), my(-13), mx(49.8), my(-9.5))
      ..quadraticBezierTo(mx(52.75), my(-13), mx(55.7), my(-9.5))
      ..quadraticBezierTo(mx(58.6), my(-13), mx(61.5), my(-9.5))
      ..lineTo(mx(52.75), my(15.2))
      ..close();

    final tip = Path()
      ..moveTo(mx(49.7), my(6.6))
      ..lineTo(mx(55.8), my(6.6))
      ..lineTo(mx(52.75), my(15.2))
      ..close();

    // Subtle soft shadow while airborne
    if (shadowStrength > 0.01) {
      final silhouette = Path()
        ..addPath(body, Offset.zero)
        ..addPath(cone, Offset.zero);
      canvas.drawShadow(
        silhouette.shift(Offset(0, 10.0 * shadowStrength)),
        Colors.black.withValues(alpha: 0.35 * shadowStrength),
        14.0 * shadowStrength,
        true,
      );
    }

    canvas.drawPath(
      body,
      Paint()..color = AmraustPalette.highlightLight,
    );
    canvas.drawPath(
      shade,
      Paint()..color = const Color(0xFFF2C61B),
    );
    canvas.drawRect(
      Rect.fromLTWH(mx(44), my(-41.5), 17.5 * sx, 4.6 * sy),
      Paint()..color = Colors.white,
    );
    canvas.drawPath(
      cone,
      Paint()..color = Colors.white,
    );
    canvas.drawPath(
      tip,
      Paint()
        ..color = isDark
            ? AmraustPalette.highlightLight
            : AmraustPalette.inkLight,
    );
  }

  @override
  bool shouldRepaint(_PencilPainter oldDelegate) {
    return oldDelegate.isDark != isDark ||
        (oldDelegate.shadowStrength - shadowStrength).abs() > 0.005;
  }
}

class _SparksPainter extends CustomPainter {
  const _SparksPainter({required this.frame});

  final double frame;

  @override
  void paint(Canvas canvas, Size size) {
    _paintBurst(
      canvas,
      startFrame: _matraDrawStart,
      originX: _matraStartX,
      originY: _matraTipY,
      count: 5,
      radius: 82.0,
      duration: 14.0,
      seed: 3.0,
      particleSize: 14.0,
      angleOffset: math.pi,
      spreadDeg: 150.0,
    );
    _paintMatraTrail(canvas);
    _paintBurst(
      canvas,
      startFrame: 60.0,
      originX: _pencilRestTipX,
      originY: _pencilRestTipY - 6.0,
      count: 10,
      radius: 165.0,
      duration: 20.0,
      seed: 11.0,
      particleSize: 18.0,
      angleOffset: 0.0,
      spreadDeg: 360.0,
    );
  }

  void _paintMatraTrail(Canvas canvas) {
    const life = 16.0;
    var idx = 0;
    for (var sf = _matraDrawStart; sf <= _matraDrawEnd; sf += 2.0) {
      final age = frame - sf;
      if (age >= 0.0 && age <= life) {
        final t = age / life;
        final sx = _getMatraTipX(sf) - 18.0 * t - _det(19.0, idx, 1.0) * 14.0 * t;
        final vy = (_det(19.0, idx, 2.0) - 0.6) * 110.0;
        final sy = _matraTipY + vy * math.pow(t, 0.85).toDouble() + 45.0 * t * t;
        final sz = (10.0 + _det(19.0, idx, 3.0) * 10.0) * (1.0 - t * 0.78);
        final opacity = _interpStops(
          t,
          const <double>[0.0, 0.15, 1.0],
          const <double>[0.95, 0.8, 0.0],
        );
        final color =
            (idx % 3 == 0 ? AmraustPalette.highlightLight : Colors.white)
                .withValues(alpha: opacity);
        _drawShape(canvas, sx, sy, sz, isDiamond: idx % 2 == 1, t: t, color: color);
      }
      idx++;
    }
  }

  void _paintBurst(
    Canvas canvas, {
    required double startFrame,
    required double originX,
    required double originY,
    required int count,
    required double radius,
    required double duration,
    required double seed,
    required double particleSize,
    required double angleOffset,
    required double spreadDeg,
  }) {
    final local = frame - startFrame;
    if (local < 0.0 || local > duration) return;
    final t = local / duration;
    final easeOut = 1.0 - math.pow(1.0 - t, 3.0).toDouble();

    for (var i = 0; i < count; i++) {
      final baseAngle = spreadDeg >= 360.0
          ? (i / count) * math.pi * 2.0 + angleOffset
          : angleOffset +
              ((i / math.max(1, count - 1)) - 0.5) * (spreadDeg * math.pi / 180.0);
      final angle = baseAngle + (_det(seed, i, 1.0) - 0.5) * 0.28;
      final dist = radius * (0.55 + _det(seed, i, 2.0) * 0.55) * easeOut;
      final px = originX + math.cos(angle) * dist;
      final py = originY + math.sin(angle) * dist;
      final sz = particleSize *
          (0.55 + _det(seed, i, 3.0) * 0.65) *
          (1.0 - t * 0.72);
      final opacity = _interpStops(
        t,
        const <double>[0.0, 0.15, 0.72, 1.0],
        const <double>[0.0, 1.0, 0.85, 0.0],
      );
      final baseColor = i.isEven ? AmraustPalette.highlightLight : Colors.white;
      _drawShape(
        canvas,
        px,
        py,
        sz,
        isDiamond: _det(seed, i, 4.0) > 0.52,
        t: t,
        color: baseColor.withValues(alpha: opacity),
      );
    }
  }

  void _drawShape(
    Canvas canvas,
    double cx,
    double cy,
    double sz, {
    required bool isDiamond,
    required double t,
    required Color color,
  }) {
    final paint = Paint()..color = color;
    if (!isDiamond) {
      canvas.drawCircle(Offset(cx, cy), sz / 2.0, paint);
      return;
    }
    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate((45.0 + t * 90.0) * math.pi / 180.0);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: sz, height: sz),
        const Radius.circular(2.0),
      ),
      paint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SparksPainter oldDelegate) {
    return (oldDelegate.frame - frame).abs() > 0.01;
  }
}
