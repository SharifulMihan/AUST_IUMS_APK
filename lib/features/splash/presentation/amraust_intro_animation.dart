import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/tokens/app_tokens.dart';

/// Native Flutter 1:1 port of the approved 2.5-second (150 frame @ 60fps)
/// Amraust Remotion intro animation.
///
/// Renders exclusively inside a single [RepaintBoundary]-backed [CustomPainter]
/// using pre-decoded `ui.Image` elements and pre-allocated vector paths/springs:
/// - 0 widget rebuilds and 0 layout passes per frame
/// - 0 widget-tree `Opacity` / `ShaderMask` offscreen layers
/// - Tiny screen-resolution `saveLayer` only during the f95..f125 sheen pass,
///   with frame-0 shader pre-warming so low-end and high-end phones stay smooth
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

const int _idxMatra = 0;
const int _idxA1 = 1;
const int _idxM = 2;
const int _idxRo = 3;
const int _idxDot = 4;
const int _idxA2Bowl = 5;
const int _idxU = 6;
const int _idxS = 7;
const int _idxT = 8;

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

// Pre-allocated spring simulations (zero per-frame allocations).
final SpringSimulation _dropSpring = SpringSimulation(
  const SpringDescription(mass: 0.65, stiffness: 215.0, damping: 13.0),
  0.0,
  1.0,
  0.0,
);
final SpringSimulation _dotSpring = SpringSimulation(
  const SpringDescription(mass: 0.58, stiffness: 245.0, damping: 10.5),
  0.0,
  1.0,
  0.0,
);
final SpringSimulation _bowlSpring = SpringSimulation(
  const SpringDescription(mass: 0.68, stiffness: 195.0, damping: 12.5),
  0.0,
  1.0,
  0.0,
);
final SpringSimulation _cascadeSpring = SpringSimulation(
  const SpringDescription(mass: 0.64, stiffness: 215.0, damping: 13.5),
  0.0,
  1.0,
  0.0,
);
final SpringSimulation _pencilImpactSpring = SpringSimulation(
  const SpringDescription(mass: 0.55, stiffness: 260.0, damping: 12.0),
  0.0,
  1.0,
  0.0,
);

// Pre-allocated vector pencil geometry from `assets/app-icon/app-icon.svg`.
double _px(double vx) => (vx - 44.0) * (_pencilWidth / 17.5);
double _py(double vy) => (vy + 51.5) * (_pencilHeight / 66.7);

final Path _pencilBodyPath = Path()
  ..moveTo(_px(44), _py(-45))
  ..quadraticBezierTo(_px(44), _py(-51.5), _px(50.5), _py(-51.5))
  ..lineTo(_px(55.0), _py(-51.5))
  ..quadraticBezierTo(_px(61.5), _py(-51.5), _px(61.5), _py(-45))
  ..lineTo(_px(61.5), _py(-9))
  ..lineTo(_px(44), _py(-9))
  ..close();

final Path _pencilShadePath = Path()
  ..moveTo(_px(55.2), _py(-51.5))
  ..lineTo(_px(55.0), _py(-51.5))
  ..quadraticBezierTo(_px(61.5), _py(-51.5), _px(61.5), _py(-45))
  ..lineTo(_px(61.5), _py(-9))
  ..lineTo(_px(55.2), _py(-9))
  ..close();

final Path _pencilConePath = Path()
  ..moveTo(_px(44), _py(-9.5))
  ..quadraticBezierTo(_px(46.9), _py(-13), _px(49.8), _py(-9.5))
  ..quadraticBezierTo(_px(52.75), _py(-13), _px(55.7), _py(-9.5))
  ..quadraticBezierTo(_px(58.6), _py(-13), _px(61.5), _py(-9.5))
  ..lineTo(_px(52.75), _py(15.2))
  ..close();

final Path _pencilTipPath = Path()
  ..moveTo(_px(49.7), _py(6.6))
  ..lineTo(_px(55.8), _py(6.6))
  ..lineTo(_px(52.75), _py(15.2))
  ..close();

final Path _pencilSilhouettePath = Path()
  ..addPath(_pencilBodyPath, Offset.zero)
  ..addPath(_pencilConePath, Offset.zero);

final Rect _pencilFerruleRect = Rect.fromLTWH(
  _px(44),
  _py(-41.5),
  17.5 * (_pencilWidth / 17.5),
  4.6 * (_pencilHeight / 66.7),
);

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

double _evalSpring(SpringSimulation sim, double frame, double startFrame) {
  if (frame <= startFrame) return 0.0;
  return sim.x((frame - startFrame) / AmraustIntroAnimation.fps);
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
  final ValueNotifier<int> _imagesReadyNotifier = ValueNotifier<int>(0);
  final List<ui.Image?> _images = List<ui.Image?>.filled(_allRasterElements.length, null);
  final List<ImageInfo?> _imageInfos = List<ImageInfo?>.filled(_allRasterElements.length, null);
  final List<ImageStream?> _streams = List<ImageStream?>.filled(_allRasterElements.length, null);
  final List<ImageStreamListener?> _listeners =
      List<ImageStreamListener?>.filled(_allRasterElements.length, null);
  late Listenable _repaintListenable;
  bool _streamsSubscribed = false;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _repaintListenable = Listenable.merge(<Listenable>[
      widget.progress,
      _imagesReadyNotifier,
    ]);
  }

  @override
  void didUpdateWidget(AmraustIntroAnimation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.progress != widget.progress) {
      _repaintListenable = Listenable.merge(<Listenable>[
        widget.progress,
        _imagesReadyNotifier,
      ]);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_streamsSubscribed) return;
    _streamsSubscribed = true;

    final config = createLocalImageConfiguration(context);
    var inSubscribe = true;
    for (var i = 0; i < _allRasterElements.length; i++) {
      final spec = _allRasterElements[i];
      final stream = AssetImage(spec.asset).resolve(config);
      final listener = ImageStreamListener(
        (ImageInfo info, bool synchronousCall) {
          if (_disposed) {
            info.dispose();
            return;
          }
          final prev = _imageInfos[i];
          if (identical(prev, info)) return;
          _imageInfos[i] = info;
          _images[i] = info.image;
          prev?.dispose();
          if (!inSubscribe && !synchronousCall) {
            _imagesReadyNotifier.value++;
          }
        },
        onError: (_, _) {},
      );
      _streams[i] = stream;
      _listeners[i] = listener;
      stream.addListener(listener);
    }
    inSubscribe = false;
  }

  @override
  void dispose() {
    _disposed = true;
    for (var i = 0; i < _allRasterElements.length; i++) {
      final stream = _streams[i];
      final listener = _listeners[i];
      if (stream != null && listener != null) {
        stream.removeListener(listener);
      }
      _streams[i] = null;
      _listeners[i] = null;
      _imageInfos[i]?.dispose();
      _imageInfos[i] = null;
      _images[i] = null;
    }
    _imagesReadyNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableW = constraints.maxWidth.isFinite ? constraints.maxWidth : 390.0;
        final targetLogoWidth = (availableW * 0.746).clamp(180.0, 360.0);
        final targetLogoHeight = targetLogoWidth *
            (AmraustIntroAnimation.logoHeight / AmraustIntroAnimation.logoWidth);

        return SizedBox.expand(
          child: RepaintBoundary(
            child: CustomPaint(
              isComplex: true,
              willChange: true,
              painter: _AmraustIntroPainter(
                repaint: _repaintListenable,
                progress: widget.progress,
                images: _images,
                isDark: widget.isDark,
              ),
              child: Center(
                child: SizedBox(
                  key: const ValueKey<String>('amraust_logo_stage'),
                  width: targetLogoWidth,
                  height: targetLogoHeight,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AmraustIntroPainter extends CustomPainter {
  _AmraustIntroPainter({
    required Listenable repaint,
    required this.progress,
    required this.images,
    required this.isDark,
  }) : super(repaint: repaint);

  final Animation<double> progress;
  final List<ui.Image?> images;
  final bool isDark;

  // Reusable Paint & Path instances (zero per-frame allocations).
  final Paint _imgPaint = Paint()..filterQuality = FilterQuality.medium;
  final Paint _shapePaint = Paint()..isAntiAlias = true;
  final Paint _strokePaint = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke;
  final Paint _layerPaint = Paint();
  final Paint _sheenPaint = Paint()..blendMode = BlendMode.srcATop;
  final Path _matraClipPath = Path();
  bool _sheenPrewarmed = false;

  static const double _logoW = AmraustIntroAnimation.logoWidth;
  static const double _logoH = AmraustIntroAnimation.logoHeight;
  static const Color _lightGlowBase = Color(0xFF158A47);
  static const Color _pencilShadeColor = Color(0xFFF2C61B);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final frame = progress.value.clamp(0.0, 1.0) * AmraustIntroAnimation.totalFrames;

    // Pre-warm the SrcATop linear-gradient sheen shader on frame 0 while parked
    // on the static splash frame so Skia/Impeller never stalls at frame 95.
    if (frame <= 0.01 && !_sheenPrewarmed) {
      _sheenPrewarmed = true;
      canvas.saveLayer(const Rect.fromLTWH(0, 0, 1, 1), _layerPaint);
      _sheenPaint.shader = ui.Gradient.linear(
        const Offset(0, 0),
        const Offset(1, 0),
        const <Color>[
          Color(0x00FFFFFF),
          Color(0x01FFFFFF),
          Color(0x00FFE645),
        ],
        const <double>[0.0, 0.5, 1.0],
      );
      canvas.drawRect(const Rect.fromLTWH(0, 0, 1, 1), _sheenPaint);
      _sheenPaint.shader = null;
      canvas.restore();
    }

    final targetLogoWidth = (size.width * 0.746).clamp(180.0, 360.0);
    final targetLogoHeight = targetLogoWidth * (_logoH / _logoW);
    final logoScale = targetLogoWidth / _logoW;

    // Ambient radial glow drawn directly with alpha in colors (no Opacity layer).
    final glowOpacity = _interpStops(
      frame,
      const <double>[0, 35, 95, 130],
      const <double>[0.18, 0.36, 0.22, 0.0],
    );
    if (glowOpacity > 0.004) {
      final glowScale = _interp(
        frame,
        0,
        120,
        0.75,
        1.35,
        curve: Curves.easeOutCubic,
      );
      final glowRadius = (math.max(size.width, size.height) * 0.46) * glowScale;
      final center = Offset(size.width / 2.0, size.height / 2.0);
      final baseColor = isDark
          ? AmraustPalette.fillLight.withValues(alpha: 0.45 * glowOpacity)
          : _lightGlowBase.withValues(alpha: glowOpacity);
      _shapePaint
        ..style = PaintingStyle.fill
        ..shader = ui.Gradient.radial(
          center,
          glowRadius,
          <Color>[baseColor, baseColor.withValues(alpha: 0.0)],
          const <double>[0.0, 0.68],
        );
      canvas.drawCircle(center, glowRadius, _shapePaint);
      _shapePaint.shader = null;
    }

    // Subtle camera settle + tactile landing punch on pencil slam (f61).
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
    final effectiveScale = logoScale * cameraSettle;
    final stageCenterX = size.width / 2.0;
    final stageCenterY = size.height / 2.0 + impactPunchY * logoScale * 1.4;

    canvas.save();
    canvas.translate(stageCenterX, stageCenterY);
    canvas.scale(effectiveScale);
    canvas.translate(-_logoW / 2.0, -_logoH / 2.0);

    // Subtle transient drafting baseline during matra draw.
    final guideOpacity = _interpStops(
      frame,
      const <double>[10.0, 20.0, 48.0, 66.0],
      const <double>[0.0, 0.22, 0.14, 0.0],
    );
    if (guideOpacity > 0.004) {
      final lineColor =
          AmraustPalette.onFillMutedLight.withValues(alpha: 0.5 * guideOpacity);
      _shapePaint
        ..style = PaintingStyle.fill
        ..shader = ui.Gradient.linear(
          const Offset(0, 322),
          const Offset(_logoW, 322),
          <Color>[
            AmraustPalette.onFillMutedLight.withValues(alpha: 0.0),
            lineColor,
            lineColor,
            AmraustPalette.onFillMutedLight.withValues(alpha: 0.0),
          ],
          const <double>[0.0, 0.2, 0.8, 1.0],
        );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(0, 320, _logoW, 4),
          const Radius.circular(2),
        ),
        _shapePaint,
      );
      _shapePaint.shader = null;
    }

    // Expanding yellow impact ring under pencil landing tip.
    final ringLocal = frame - 60.0;
    final ringOpacity = _interpStops(
      ringLocal,
      const <double>[0.0, 3.0, 20.0],
      const <double>[0.0, 0.9, 0.0],
    );
    if (ringOpacity > 0.005) {
      final ringProgress = _interp(
        ringLocal,
        0.0,
        20.0,
        0.0,
        1.0,
        curve: Curves.easeOutCubic,
      );
      final ringSize = 40.0 + ringProgress * 310.0;
      _strokePaint
        ..color = AmraustPalette.highlightLight.withValues(alpha: ringOpacity)
        ..strokeWidth = math.max(3.0, 14.0 * (1.0 - ringProgress));
      canvas.drawCircle(
        const Offset(_pencilRestTipX, _pencilRestTipY - 6.0),
        ringSize / 2.0,
        _strokePaint,
      );
    }

    // Restore to screen coordinates only when applying the compact screen-space
    // sheen saveLayer so GPU fill cost stays tiny (~291x55 instead of 2066x388).
    canvas.restore();

    final sheenVisible = frame >= 95.0 && frame <= 125.0;
    if (sheenVisible) {
      final sheenW = targetLogoWidth * cameraSettle + 16.0;
      final sheenH = targetLogoHeight * cameraSettle + 16.0;
      final screenLogoRect = Rect.fromCenter(
        center: Offset(stageCenterX, stageCenterY),
        width: sheenW,
        height: sheenH,
      );
      canvas.saveLayer(screenLogoRect, _layerPaint);
    }

    canvas.save();
    canvas.translate(stageCenterX, stageCenterY);
    canvas.scale(effectiveScale);
    canvas.translate(-_logoW / 2.0, -_logoH / 2.0);

    _paintAssembledLogo(canvas, frame);

    if (sheenVisible) {
      final sheenProgress = _interp(
        frame,
        95.0,
        125.0,
        -0.35,
        1.35,
        curve: Curves.easeInOutCubic,
      );
      const halfWidth = 0.14;
      _sheenPaint.shader = ui.Gradient.linear(
        const Offset(0.0, _logoH * 0.34),
        const Offset(_logoW, _logoH * 0.66),
        <Color>[
          const Color(0x00FFFFFF),
          const Color(0xA6FFFFFF), // white @ 0.65
          AmraustPalette.highlightLight.withValues(alpha: 0.42),
          const Color(0x00FFFFFF),
        ],
        <double>[
          (sheenProgress - halfWidth).clamp(0.0, 1.0),
          (sheenProgress - 0.02).clamp(0.0, 1.0),
          (sheenProgress + 0.03).clamp(0.0, 1.0),
          (sheenProgress + halfWidth).clamp(0.0, 1.0),
        ],
      );
      canvas.drawRect(const Rect.fromLTWH(0, 0, _logoW, _logoH), _sheenPaint);
      _sheenPaint.shader = null;
    }

    canvas.restore();
    if (sheenVisible) {
      canvas.restore();
    }

    // Draw tip glow bead and chalk sparks in master space outside the sheen layer.
    canvas.save();
    canvas.translate(stageCenterX, stageCenterY);
    canvas.scale(effectiveScale);
    canvas.translate(-_logoW / 2.0, -_logoH / 2.0);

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
    if (matraGlowOpacity > 0.01) {
      final gx = _getMatraTipX(frame);
      const gy = 35.0;
      _shapePaint
        ..style = PaintingStyle.fill
        ..shader = ui.Gradient.radial(
          Offset(gx, gy),
          29.0,
          <Color>[
            AmraustPalette.highlightLight.withValues(alpha: 0.92 * matraGlowOpacity),
            AmraustPalette.highlightLight.withValues(alpha: 0.0),
          ],
          const <double>[0.0, 0.72],
        );
      canvas.drawCircle(Offset(gx, gy), 29.0, _shapePaint);
      _shapePaint.shader = null;
    }

    if (frame >= _matraDrawStart && frame <= 82.0) {
      _paintSparks(canvas, frame);
    }

    canvas.restore();
  }

  void _drawElement(
    Canvas canvas,
    int idx,
    _ElementSpec spec,
    Rect dstRect, {
    double opacity = 1.0,
  }) {
    final img = images[idx];
    if (img == null || opacity <= 0.004) return;
    _imgPaint.color = opacity >= 0.996
        ? const Color(0xFFFFFFFF)
        : Color.fromRGBO(255, 255, 255, opacity.clamp(0.0, 1.0));
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      dstRect,
      _imgPaint,
    );
  }

  void _paintDropLetter(
    Canvas canvas,
    double frame,
    int idx,
    _ElementSpec spec,
    double startFrame,
  ) {
    if (frame < startFrame) return;
    final s = _evalSpring(_dropSpring, frame, startFrame);
    final ty = -268.0 * (1.0 - s);
    final sy = _interpStops(
      s,
      const <double>[0.0, 0.55, 1.0],
      const <double>[1.08, 1.03, 1.0],
    );

    canvas.save();
    canvas.clipRect(
      Rect.fromLTWH(spec.x - 10.0, spec.y, spec.width + 20.0, spec.height + 55.0),
    );
    canvas.translate(spec.x + spec.width / 2.0, spec.y + ty);
    canvas.scale(1.0, sy);
    _drawElement(
      canvas,
      idx,
      spec,
      Rect.fromLTWH(-spec.width / 2.0, 0.0, spec.width, spec.height),
    );
    canvas.restore();
  }

  void _paintCascadeLetter(
    Canvas canvas,
    double frame,
    int idx,
    _ElementSpec spec,
    double startFrame,
    double rotFromDeg,
  ) {
    if (frame < startFrame) return;
    final opacity = _interp(frame, startFrame, startFrame + 4.0, 0.0, 1.0);
    if (opacity <= 0.004) return;
    final s = _evalSpring(_cascadeSpring, frame, startFrame);
    final tx = -68.0 * (1.0 - s);
    final ty = 24.0 * (1.0 - s);
    final sc = 0.82 + (1.0 - 0.82) * s;
    final rot = rotFromDeg * (1.0 - s) * math.pi / 180.0;
    final ax = spec.width * 0.20;
    final ay = spec.height * 0.78;

    canvas.save();
    canvas.translate(spec.x + ax + tx, spec.y + ay + ty);
    canvas.rotate(rot);
    canvas.scale(sc, sc);
    _drawElement(
      canvas,
      idx,
      spec,
      Rect.fromLTWH(-ax, -ay, spec.width, spec.height),
      opacity: opacity,
    );
    canvas.restore();
  }

  void _paintAssembledLogo(Canvas canvas, double frame) {
    _paintDropLetter(canvas, frame, _idxA1, _a1Spec, 22.0);
    _paintDropLetter(canvas, frame, _idxM, _mSpec, 29.0);
    _paintDropLetter(canvas, frame, _idxRo, _roSpec, 36.0);

    // Yellow nukta dot under র with bouncy squash-and-stretch.
    const dotStart = 43.0;
    final dotOpacity = _interp(frame, dotStart, dotStart + 4.0, 0.0, 1.0);
    if (dotOpacity > 0.004) {
      final dotS = _evalSpring(_dotSpring, frame, dotStart);
      final dotTy = -48.0 * (1.0 - dotS);
      final dotBaseScale = _interpStops(
        dotS,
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
      canvas.save();
      canvas.translate(
        _dotSpec.x + _dotSpec.width / 2.0,
        _dotSpec.y + _dotSpec.height + dotTy,
      );
      canvas.scale(
        dotBaseScale * (1.0 + dotSquash),
        dotBaseScale * (1.0 - dotSquash * 0.85),
      );
      _drawElement(
        canvas,
        _idxDot,
        _dotSpec,
        Rect.fromLTWH(-_dotSpec.width / 2.0, -_dotSpec.height, _dotSpec.width, _dotSpec.height),
        opacity: dotOpacity,
      );
      canvas.restore();
    }

    // Complete white bowl ring behind the pencil.
    const bowlStart = 58.0;
    final bowlOpacity = _interp(frame, bowlStart, bowlStart + 3.0, 0.0, 1.0);
    if (bowlOpacity > 0.004) {
      final bowlS = _evalSpring(_bowlSpring, frame, bowlStart);
      final bowlScale = 0.16 + (1.0 - 0.16) * bowlS;
      final bowlTx = 74.0 * (1.0 - bowlS);
      canvas.save();
      canvas.translate(_a2BowlSpec.x + 214.0 + bowlTx, _a2BowlSpec.y + 127.0);
      canvas.scale(bowlScale, bowlScale);
      _drawElement(
        canvas,
        _idxA2Bowl,
        _a2BowlSpec,
        Rect.fromLTWH(-214.0, -127.0, _a2BowlSpec.width, _a2BowlSpec.height),
        opacity: bowlOpacity,
      );
      canvas.restore();
    }

    _paintCascadeLetter(canvas, frame, _idxU, _uSpec, 63.0, -4.0);
    _paintCascadeLetter(canvas, frame, _idxS, _sSpec, 68.0, -5.0);
    _paintCascadeLetter(canvas, frame, _idxT, _tSpec, 73.0, -8.0);

    // Matra bar rendered above a/m/র so tuck seam is 100% invisible.
    if (frame > _matraDrawEnd) {
      _drawElement(
        canvas,
        _idxMatra,
        _matraSpec,
        Rect.fromLTWH(_matraSpec.x, _matraSpec.y, _matraSpec.width, _matraSpec.height),
      );
    } else if (frame >= _matraDrawStart) {
      final matraProgressX = _getMatraTipX(frame) + 6.0;
      final topX = matraProgressX.clamp(0.0, _matraSpec.width);
      final bottomX = (matraProgressX - 18.0).clamp(0.0, _matraSpec.width);
      if (topX > 0.0 || bottomX > 0.0) {
        _matraClipPath
          ..reset()
          ..moveTo(_matraSpec.x, _matraSpec.y)
          ..lineTo(_matraSpec.x + topX, _matraSpec.y)
          ..lineTo(_matraSpec.x + bottomX, _matraSpec.y + _matraSpec.height)
          ..lineTo(_matraSpec.x, _matraSpec.y + _matraSpec.height)
          ..close();
        canvas.save();
        canvas.clipPath(_matraClipPath);
        _drawElement(
          canvas,
          _idxMatra,
          _matraSpec,
          Rect.fromLTWH(_matraSpec.x, _matraSpec.y, _matraSpec.width, _matraSpec.height),
        );
        canvas.restore();
      }
    }

    _paintPencil(canvas, frame);
  }

  void _paintPencil(Canvas canvas, double frame) {
    var tipX = _pencilRestTipX;
    var tipY = _pencilRestTipY;
    var rotateDeg = 0.0;
    var scaleX = 1.0;
    var scaleY = 1.0;
    var opacity = 1.0;
    var shadowStrength = 0.0;

    if (frame < _matraDrawStart) {
      final t = _interp(frame, 0, _matraDrawStart, 0.0, 1.0, curve: _swoopCurve);
      tipX = _quadBezier(1180, 380, _matraStartX, t);
      tipY = _quadBezier(-360, -290, _matraTipY, t);
      rotateDeg = _interpStops(
        t,
        const <double>[0.0, 0.7, 1.0],
        const <double>[-42.0, -31.0, -27.0],
      );
      final s = _interp(t, 0.0, 1.0, 1.1, 1.0);
      scaleX = s;
      scaleY = s;
      opacity = _interp(frame, 0.0, 4.0, 0.0, 1.0);
      shadowStrength = _interpStops(
        t,
        const <double>[0.0, 0.85, 1.0],
        const <double>[0.9, 0.35, 0.08],
      );
    } else if (frame <= _matraDrawEnd) {
      final t = _interp(frame, _matraDrawStart, _matraDrawEnd, 0.0, 1.0, curve: _drawCurve);
      tipX = _getMatraTipX(frame);
      tipY = _matraTipY + math.sin(t * math.pi * 5.0) * 3.2;
      rotateDeg = _interpStops(
            t,
            const <double>[0.0, 0.5, 1.0],
            const <double>[-27.0, -21.0, -18.0],
          ) +
          math.sin(t * math.pi * 4.0) * 2.5;
      shadowStrength = 0.06;
    } else if (frame < 61.0) {
      final t = _interp(frame, _matraDrawEnd, 61.0, 0.0, 1.0, curve: _vaultCurve);
      tipX = _cubicBezier(_matraEndX, 1110, 1304, _pencilRestTipX, t);
      tipY = _cubicBezier(_matraTipY, -295, -90, _pencilRestTipY, t);
      rotateDeg = _interpStops(
        t,
        const <double>[0.0, 0.25, 0.62, 0.88, 1.0],
        const <double>[-18.0, -32.0, 11.0, -3.0, 0.0],
      );
      final stretch = _interpStops(
        t,
        const <double>[0.0, 0.55, 0.82, 1.0],
        const <double>[1.0, 1.04, 1.09, 1.02],
      );
      scaleY = stretch;
      scaleX = 1.0 / math.sqrt(stretch);
      shadowStrength = _interpStops(
        t,
        const <double>[0.0, 0.45, 0.9, 1.0],
        const <double>[0.15, 0.85, 0.25, 0.0],
      );
    } else {
      final impactS = _evalSpring(_pencilImpactSpring, frame, 61.0);
      final squashAmt = (1.0 - impactS) * 0.14;
      final snapCompress = _interpStops(
        frame,
        const <double>[61.0, 63.0, 68.0],
        const <double>[1.0, 0.94, 1.0],
      );
      scaleY = math.min(1.0, snapCompress) * (1.0 - squashAmt * 0.22);
      scaleX = 1.0 / math.max(0.92, scaleY);
      rotateDeg = frame <= 76.0
          ? _interpStops(
              frame,
              const <double>[61.0, 63.0, 67.0, 72.0, 76.0],
              const <double>[0.0, 1.8, -1.0, 0.3, 0.0],
            )
          : 0.0;
    }

    if (opacity <= 0.004) return;

    canvas.save();
    canvas.translate(tipX, tipY);
    canvas.rotate(rotateDeg * math.pi / 180.0);
    canvas.scale(scaleX, scaleY);
    canvas.translate(-_pencilWidth / 2.0, -_pencilHeight);

    _shapePaint
      ..style = PaintingStyle.fill
      ..shader = null;

    // Fast translucent silhouette shadow while airborne (zero Gaussian blur cost).
    if (shadowStrength > 0.01) {
      canvas.save();
      canvas.translate(0.0, 10.0 * shadowStrength);
      _shapePaint.color = Colors.black.withValues(alpha: 0.16 * shadowStrength * opacity);
      canvas.drawPath(_pencilSilhouettePath, _shapePaint);
      canvas.restore();
    }

    _shapePaint.color = AmraustPalette.highlightLight.withValues(alpha: opacity);
    canvas.drawPath(_pencilBodyPath, _shapePaint);

    _shapePaint.color = _pencilShadeColor.withValues(alpha: opacity);
    canvas.drawPath(_pencilShadePath, _shapePaint);

    _shapePaint.color = Colors.white.withValues(alpha: opacity);
    canvas.drawRect(_pencilFerruleRect, _shapePaint);
    canvas.drawPath(_pencilConePath, _shapePaint);

    _shapePaint.color = (isDark ? AmraustPalette.highlightLight : AmraustPalette.inkLight)
        .withValues(alpha: opacity);
    canvas.drawPath(_pencilTipPath, _shapePaint);

    canvas.restore();
  }

  void _paintSparks(Canvas canvas, double frame) {
    _paintBurst(
      canvas,
      frame: frame,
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
    _paintMatraTrail(canvas, frame);
    _paintBurst(
      canvas,
      frame: frame,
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

  void _paintMatraTrail(Canvas canvas, double frame) {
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
        final color = (idx % 3 == 0 ? AmraustPalette.highlightLight : Colors.white)
            .withValues(alpha: opacity);
        _drawSparkShape(canvas, sx, sy, sz, isDiamond: idx % 2 == 1, t: t, color: color);
      }
      idx++;
    }
  }

  void _paintBurst(
    Canvas canvas, {
    required double frame,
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
      final sz = particleSize * (0.55 + _det(seed, i, 3.0) * 0.65) * (1.0 - t * 0.72);
      final opacity = _interpStops(
        t,
        const <double>[0.0, 0.15, 0.72, 1.0],
        const <double>[0.0, 1.0, 0.85, 0.0],
      );
      final baseColor = i.isEven ? AmraustPalette.highlightLight : Colors.white;
      _drawSparkShape(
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

  void _drawSparkShape(
    Canvas canvas,
    double cx,
    double cy,
    double sz, {
    required bool isDiamond,
    required double t,
    required Color color,
  }) {
    _shapePaint
      ..style = PaintingStyle.fill
      ..shader = null
      ..color = color;
    if (!isDiamond) {
      canvas.drawCircle(Offset(cx, cy), sz / 2.0, _shapePaint);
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
      _shapePaint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AmraustIntroPainter oldDelegate) {
    return oldDelegate.isDark != isDark ||
        oldDelegate.progress != progress ||
        oldDelegate.images != images;
  }
}
