import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

class PosterCompressionResult {
  const PosterCompressionResult({
    required this.bytes,
    required this.originalBytes,
    required this.compressedBytes,
    required this.width,
    required this.height,
    required this.qualityUsed,
  });

  final Uint8List bytes;
  final int originalBytes;
  final int compressedBytes;
  final int width;
  final int height;
  final int qualityUsed;

  int get savedPercent {
    if (originalBytes <= 0 || compressedBytes >= originalBytes) return 0;
    return (((originalBytes - compressedBytes) / originalBytes) * 100)
        .round()
        .clamp(0, 99);
  }

  String get formattedSize {
    if (compressedBytes < 1024) return '$compressedBytes B';
    final kb = compressedBytes / 1024;
    if (kb < 1024) return '${kb.round()} KB';
    return '${(kb / 1024).toStringAsFixed(1)} MB';
  }
}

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

PosterCompressionResult _runCropWithStats(_CropRequest req) {
  return PosterImageProcessor.cropAndResizeTo2By1WithStats(
    req.rawBytes,
    alignX: req.alignX,
    alignY: req.alignY,
    zoom: req.zoom,
    targetWidth: req.targetWidth,
    targetHeight: req.targetHeight,
    jpegQuality: req.jpegQuality,
  );
}

/// Pure-Dart 2:1 crop, resize, and adaptive JPEG compressor for club posters.
/// Targets `<= 280 KB` and stays well below the Worker 2 MB upload limit.
abstract final class PosterImageProcessor {
  static const int targetCompressedBytes = 280 * 1024;
  static const int maxUploadBytes = 600 * 1024;

  static PosterCompressionResult cropAndResizeTo2By1WithStats(
    Uint8List rawBytes, {
    double alignX = 0.0,
    double alignY = 0.0,
    double zoom = 1.0,
    int targetWidth = 1200,
    int targetHeight = 600,
    int jpegQuality = 78,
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
    final normX = (alignX.clamp(-1.0, 1.0) + 1.0) / 2.0;
    final normY = (alignY.clamp(-1.0, 1.0) + 1.0) / 2.0;
    final cropX = (maxOffsetX * normX).round().clamp(0, maxOffsetX);
    final cropY = (maxOffsetY * normY).round().clamp(0, maxOffsetY);

    final cropped = img.copyCrop(
      oriented,
      x: cropX,
      y: cropY,
      width: cropW,
      height: cropH,
    );

    final downscaling = cropW > targetWidth || cropH > targetHeight;
    var resized = img.copyResize(
      cropped,
      width: targetWidth,
      height: targetHeight,
      interpolation:
          downscaling ? img.Interpolation.average : img.Interpolation.linear,
    );

    final qualities = <int>[
      jpegQuality,
      70,
      62,
      54,
      46,
    ];
    var usedWidth = targetWidth;
    var usedHeight = targetHeight;
    var usedQuality = qualities.first;
    var encoded = Uint8List.fromList(
      img.encodeJpg(resized, quality: usedQuality),
    );

    for (var i = 1;
        i < qualities.length && encoded.length > targetCompressedBytes;
        i++) {
      usedQuality = qualities[i];
      encoded = Uint8List.fromList(
        img.encodeJpg(resized, quality: usedQuality),
      );
    }

    if (encoded.length > targetCompressedBytes &&
        targetWidth > 960 &&
        targetHeight > 480) {
      usedWidth = 960;
      usedHeight = 480;
      resized = img.copyResize(
        cropped,
        width: usedWidth,
        height: usedHeight,
        interpolation: img.Interpolation.average,
      );
      const fallbackQualities = <int>[68, 58, 48];
      for (final q in fallbackQualities) {
        usedQuality = q;
        encoded = Uint8List.fromList(img.encodeJpg(resized, quality: q));
        if (encoded.length <= targetCompressedBytes) break;
      }
    }

    return PosterCompressionResult(
      bytes: encoded,
      originalBytes: rawBytes.length,
      compressedBytes: encoded.length,
      width: usedWidth,
      height: usedHeight,
      qualityUsed: usedQuality,
    );
  }

  static Uint8List cropAndResizeTo2By1(
    Uint8List rawBytes, {
    double alignX = 0.0,
    double alignY = 0.0,
    double zoom = 1.0,
    int targetWidth = 1200,
    int targetHeight = 600,
    int jpegQuality = 78,
  }) {
    return cropAndResizeTo2By1WithStats(
      rawBytes,
      alignX: alignX,
      alignY: alignY,
      zoom: zoom,
      targetWidth: targetWidth,
      targetHeight: targetHeight,
      jpegQuality: jpegQuality,
    ).bytes;
  }

  static Future<PosterCompressionResult> processWithStatsInBackground(
    Uint8List rawBytes, {
    double alignX = 0.0,
    double alignY = 0.0,
    double zoom = 1.0,
    int targetWidth = 1200,
    int targetHeight = 600,
    int jpegQuality = 78,
  }) {
    return compute(
      _runCropWithStats,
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

  static Future<Uint8List> processInBackground(
    Uint8List rawBytes, {
    double alignX = 0.0,
    double alignY = 0.0,
    double zoom = 1.0,
    int targetWidth = 1200,
    int targetHeight = 600,
    int jpegQuality = 78,
  }) async {
    final result = await processWithStatsInBackground(
      rawBytes,
      alignX: alignX,
      alignY: alignY,
      zoom: zoom,
      targetWidth: targetWidth,
      targetHeight: targetHeight,
      jpegQuality: jpegQuality,
    );
    return result.bytes;
  }
}
