import 'dart:math' as math;
import 'dart:typed_data';

import 'filament_channel.dart';

String captureFileName(String modelName, DateTime timestamp) {
  final String leaf = modelName.split(RegExp(r'[/\\]')).last;
  final int extension = leaf.lastIndexOf('.');
  final String stem = extension > 0 ? leaf.substring(0, extension) : leaf;
  final String safeStem = stem
      .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  final String suffix = '_${timestamp.microsecondsSinceEpoch}';
  final int maxStemLength = 116 - suffix.length;
  final String baseName = safeStem.isEmpty ? 'modelo' : safeStem;
  final String base = baseName.substring(0, math.min(baseName.length, maxStemLength));
  return '$base$suffix.png';
}

bool captureContainsModelPixels({
  required Uint8List flutterRgba,
  required int flutterWidth,
  required int flutterHeight,
  required CapturedFrame nativeFrame,
}) {
  if (nativeFrame.modelPixelCount == 0 ||
      nativeFrame.capturedFromSurface ||
      flutterWidth <= 0 ||
      flutterHeight <= 0 ||
      flutterRgba.length != flutterWidth * flutterHeight * 4) {
    return false;
  }
  final List<int> background = _cornerAverage(nativeFrame);
  final int stepX = math.max(1, (flutterWidth + 63) ~/ 64).toInt();
  final int stepY = math.max(1, (flutterHeight + 63) ~/ 64).toInt();
  int candidates = 0;
  int matches = 0;
  for (int y = stepY ~/ 2; y < flutterHeight; y += stepY) {
    for (int x = stepX ~/ 2; x < flutterWidth; x += stepX) {
      final int nativeX = (x * nativeFrame.width ~/ flutterWidth)
          .clamp(0, nativeFrame.width - 1)
          .toInt();
      final int flutterY = (y * nativeFrame.height ~/ flutterHeight)
          .clamp(0, nativeFrame.height - 1)
          .toInt();
      final int nativeY = nativeFrame.height - 1 - flutterY;
      final int nativeOffset = (nativeY * nativeFrame.width + nativeX) * 4;
      if (nativeFrame.rgba[nativeOffset + 3] < 180) continue;
      final int red = nativeFrame.rgba[nativeOffset];
      final int green = nativeFrame.rgba[nativeOffset + 1];
      final int blue = nativeFrame.rgba[nativeOffset + 2];
      if (_colorDistance(red, green, blue, background) < 36) continue;
      candidates++;
      final int flutterOffset = (y * flutterWidth + x) * 4;
      if (_colorDistance(
            red,
            green,
            blue,
            <int>[
              flutterRgba[flutterOffset],
              flutterRgba[flutterOffset + 1],
              flutterRgba[flutterOffset + 2],
            ],
          ) <=
          72) {
        matches++;
      }
    }
  }
  return candidates >= 4 && matches >= math.max(3, (candidates * 0.02).ceil());
}

Uint8List compositeNativePixels({
  required Uint8List backgroundRgba,
  required int width,
  required int height,
  required CapturedFrame nativeFrame,
}) {
  if (width <= 0 ||
      height <= 0 ||
      backgroundRgba.length != width * height * 4) {
    throw ArgumentError('La imagen de fondo tiene dimensiones inválidas.');
  }
  final Uint8List result = Uint8List.fromList(backgroundRgba);
  for (int y = 0; y < height; y++) {
    final int nativeY =
        nativeFrame.height - 1 - (y * nativeFrame.height ~/ height);
    for (int x = 0; x < width; x++) {
      final int nativeX = x * nativeFrame.width ~/ width;
      final int nativeOffset = (nativeY * nativeFrame.width + nativeX) * 4;
      final int targetOffset = (y * width + x) * 4;
      final int alpha = nativeFrame.rgba[nativeOffset + 3];
      if (alpha == 0) continue;
      final int inverseAlpha = 255 - alpha;
      for (int channel = 0; channel < 3; channel++) {
        result[targetOffset + channel] =
            (nativeFrame.rgba[nativeOffset + channel] * alpha +
                    result[targetOffset + channel] * inverseAlpha +
                    127) ~/
                255;
      }
      result[targetOffset + 3] = 255;
    }
  }
  return result;
}

List<int> _cornerAverage(CapturedFrame frame) {
  final List<int> sums = <int>[0, 0, 0];
  int samples = 0;
  for (final (int, int) point in <(int, int)>[
    (0, 0),
    (frame.width - 1, 0),
    (0, frame.height - 1),
    (frame.width - 1, frame.height - 1),
  ]) {
    final int offset = ((frame.height - 1 - point.$2) * frame.width + point.$1) * 4;
    if (frame.rgba[offset + 3] < 180) continue;
    for (int channel = 0; channel < 3; channel++) {
      sums[channel] += frame.rgba[offset + channel];
    }
    samples++;
  }
  return samples == 0
      ? <int>[0, 0, 0]
      : sums.map((int value) => value ~/ samples).toList(growable: false);
}

int _colorDistance(int red, int green, int blue, List<int> other) {
  return (red - other[0]).abs() +
      (green - other[1]).abs() +
      (blue - other[2]).abs();
}

double capturePixelRatio({
  required double devicePixelRatio,
  required double logicalWidth,
  required double logicalHeight,
  int? maxPixelDimension,
}) {
  if (!devicePixelRatio.isFinite ||
      devicePixelRatio <= 0 ||
      !logicalWidth.isFinite ||
      logicalWidth <= 0 ||
      !logicalHeight.isFinite ||
      logicalHeight <= 0) {
    throw ArgumentError('Las dimensiones de captura deben ser positivas.');
  }
  if (maxPixelDimension == null) return devicePixelRatio;
  if (maxPixelDimension <= 0) {
    throw ArgumentError.value(maxPixelDimension, 'maxPixelDimension');
  }
  final double logicalExtent = math.max(logicalWidth, logicalHeight).toDouble();
  return math
      .min(devicePixelRatio, maxPixelDimension / logicalExtent)
      .toDouble();
}

bool shouldGenerateThumbnail({
  required bool modelReady,
  required bool hasThumbnail,
  required bool alreadyGenerating,
}) {
  return modelReady && !hasThumbnail && !alreadyGenerating;
}

bool shouldRetryThumbnail(int attempts) => attempts < 2;

enum CapturePhase {
  idle,
  waitingForFrame,
  capturing,
  success,
  error,
}

class CaptureRequestState {
  CaptureRequestState({this.phase = CapturePhase.idle, this.attemptCount = 0});

  final CapturePhase phase;
  final int attemptCount;
  int elapsedMilliseconds = 0;

  CaptureRequestState requestFrame() {
    final CaptureRequestState next = CaptureRequestState(
      phase: CapturePhase.waitingForFrame,
      attemptCount: attemptCount,
    );
    next.elapsedMilliseconds = elapsedMilliseconds;
    return next;
  }

  CaptureRequestState frameCompleted() {
    if (phase != CapturePhase.waitingForFrame) return this;
    final CaptureRequestState next = CaptureRequestState(
      phase: CapturePhase.capturing,
      attemptCount: attemptCount,
    );
    next.elapsedMilliseconds = elapsedMilliseconds;
    return next;
  }

  CaptureRequestState captureSucceeded() {
    final CaptureRequestState next = CaptureRequestState(
      phase: CapturePhase.success,
      attemptCount: attemptCount,
    );
    next.elapsedMilliseconds = elapsedMilliseconds;
    return next;
  }

  CaptureRequestState captureFailed({required bool allowRetry}) {
    final CaptureRequestState next;
    if (allowRetry && attemptCount == 0) {
      next = CaptureRequestState(
        phase: CapturePhase.waitingForFrame,
        attemptCount: attemptCount + 1,
      );
    } else {
      next = CaptureRequestState(
        phase: CapturePhase.error,
        attemptCount: attemptCount + 1,
      );
    }
    next.elapsedMilliseconds = elapsedMilliseconds;
    return next;
  }

  void advanceFakeClock(Duration duration) {
    elapsedMilliseconds += duration.inMilliseconds;
  }
}
