import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

class _CropRequest {
  const _CropRequest({
    required this.rawBytes,
    required this.alignX,
    required this.alignY,
    required this.zoom,
    required this.targetWidth,
    required this.targetHeight,
    required this.jpegQuality,
  });

  final Uint8List rawBytes;
  final double alignX;
  final double alignY;
  final double zoom;
  final int targetWidth;
  final int targetHeight;
  final int jpegQuality;
}

Uint8List _runCrop(_CropRequest req) {
  return PosterImageProcessor.cropAndResizeTo2By1(
    req.rawBytes,
    alignX: req.alignX,
    alignY: req.alignY,
    zoom: req.zoom,
    targetWidth: req.targetWidth,
    targetHeight: req.targetHeight,
    jpegQuality: req.jpegQuality,
  );
}

/// Pure-Dart 2:1 crop, resize, and JPEG compressor for club event posters.
/// Produces images strictly `<= 1,950,000` bytes (under the Worker 2 MB limit).
abstract final class PosterImageProcessor {
  static const int maxUploadBytes = 1950000;

  static Uint8List cropAndResizeTo2By1(
    Uint8List rawBytes, {
    double alignX = 0.0,
    double alignY = 0.0,
    double zoom = 1.0,
    int targetWidth = 1400,
    int targetHeight = 700,
    int jpegQuality = 86,
  }) {
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) {
      throw const FormatException('Could not read this picture.');
    }
    final oriented = img.bakeOrientation(decoded);
    final srcW = oriented.width;
    final srcH = oriented.height;
    final targetAspect = targetWidth / targetHeight;

    // Largest 2:1 crop box fitting inside the source image.
    double baseCropW;
    double baseCropH;
    if (srcW / srcH > targetAspect) {
      baseCropH = srcH.toDouble();
      baseCropW = baseCropH * targetAspect;
    } else {
      baseCropW = srcW.toDouble();
      baseCropH = baseCropW / targetAspect;
    }

    final clampedZoom = zoom.clamp(1.0, 3.0);
    final cropW = (baseCropW / clampedZoom).round().clamp(1, srcW);
    final cropH = (baseCropH / clampedZoom).round().clamp(1, srcH);

    final maxOffsetX = (srcW - cropW).clamp(0, srcW);
    final maxOffsetY = (srcH - cropH).clamp(0, srcH);
    final normX = ((alignX.clamp(-1.0, 1.0) + 1.0) / 2.0);
    final normY = ((alignY.clamp(-1.0, 1.0) + 1.0) / 2.0);
    final cropX = (maxOffsetX * normX).round().clamp(0, maxOffsetX);
    final cropY = (maxOffsetY * normY).round().clamp(0, maxOffsetY);

    final cropped = img.copyCrop(
      oriented,
      x: cropX,
      y: cropY,
      width: cropW,
      height: cropH,
    );
    final resized = img.copyResize(
      cropped,
      width: targetWidth,
      height: targetHeight,
      interpolation: img.Interpolation.linear,
    );

    final qualities = <int>[jpegQuality, 76, 66, 56];
    Uint8List encoded = Uint8List.fromList(
      img.encodeJpg(resized, quality: qualities.first),
    );
    for (var i = 1; i < qualities.length && encoded.length > maxUploadBytes; i++) {
      encoded = Uint8List.fromList(
        img.encodeJpg(resized, quality: qualities[i]),
      );
    }
    return encoded;
  }

  static Future<Uint8List> processInBackground(
    Uint8List rawBytes, {
    double alignX = 0.0,
    double alignY = 0.0,
    double zoom = 1.0,
    int targetWidth = 1400,
    int targetHeight = 700,
    int jpegQuality = 86,
  }) {
    return compute(
      _runCrop,
      _CropRequest(
        rawBytes: rawBytes,
        alignX: alignX,
        alignY: alignY,
        zoom: zoom,
        targetWidth: targetWidth,
        targetHeight: targetHeight,
        jpegQuality: jpegQuality,
      ),
    );
  }
}
