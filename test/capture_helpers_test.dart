import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:glbvisor/features/viewer/data/capture_helpers.dart';
import 'package:glbvisor/features/viewer/data/filament_channel.dart';

void main() {
  test('capture filename is a safe PNG name derived from model name', () {
    final DateTime timestamp = DateTime.utc(2026, 12, 15, 5, 12, 44);
    final String name = captureFileName(
      '/models/mi modelo (final).GLB',
      timestamp,
    );

    expect(
      name,
      'mi_modelo_final_${timestamp.microsecondsSinceEpoch}.png',
    );
    expect(name.contains('/'), isFalse);
  });

  test('capture filename stays within the native FileProvider limit', () {
    final String name = captureFileName(
      '${List<String>.filled(200, 'x').join()}.glb',
      DateTime.utc(2026, 12, 15),
    );

    expect(name.length, lessThanOrEqualTo(120));
    expect(name.endsWith('.png'), isTrue);
  });

  test(
    'thumbnail capture resolution is bounded without changing screenshots',
    () {
      expect(
        capturePixelRatio(
          devicePixelRatio: 3,
          logicalWidth: 400,
          logicalHeight: 900,
          maxPixelDimension: 512,
        ),
        closeTo(512 / 900, 0.0001),
      );
      expect(
        capturePixelRatio(
          devicePixelRatio: 2,
          logicalWidth: 400,
          logicalHeight: 600,
        ),
        2,
      );
    },
  );

  test('thumbnail waits for ready model and a rendered frame, only once', () {
    bool shouldGenerate({
      bool ready = true,
      int frames = 1,
      bool hasThumbnail = false,
      bool generating = false,
    }) {
      return shouldGenerateThumbnail(
        modelReady: ready,
        renderedFrames: frames,
        hasThumbnail: hasThumbnail,
        alreadyGenerating: generating,
      );
    }

    expect(shouldGenerate(ready: false), isFalse);
    expect(shouldGenerate(frames: 0), isFalse);
    expect(shouldGenerate(hasThumbnail: true), isFalse);
    expect(shouldGenerate(generating: true), isFalse);
    expect(shouldGenerate(), isTrue);
  });

  test('Texture presence can be checked and native pixels composited', () {
    final Uint8List native = Uint8List(8 * 8 * 4);
    final Uint8List flutter = Uint8List(8 * 8 * 4);
    for (int pixel = 0; pixel < 64; pixel++) {
      native[pixel * 4 + 3] = 255;
      flutter[pixel * 4 + 3] = 255;
    }
    for (int y = 2; y < 6; y++) {
      for (int x = 2; x < 6; x++) {
        final int offset = (y * 8 + x) * 4;
        native[offset] = 240;
        flutter[offset] = 240;
      }
    }
    final CapturedFrame frame = CapturedFrame(
      width: 8,
      height: 8,
      rgba: native,
      modelPixelCount: 16,
    );

    expect(
      captureContainsModelPixels(
        flutterRgba: flutter,
        flutterWidth: 8,
        flutterHeight: 8,
        nativeFrame: frame,
      ),
      isTrue,
    );
    expect(
      captureContainsModelPixels(
        flutterRgba: Uint8List(8 * 8 * 4),
        flutterWidth: 8,
        flutterHeight: 8,
        nativeFrame: frame,
      ),
      isFalse,
    );

    final Uint8List nativeTwoPixels = Uint8List.fromList(<int>[
      255, 0, 0, 255,
      0, 0, 255, 255,
    ]);
    final Uint8List composed = compositeNativePixels(
      backgroundRgba: Uint8List(8),
      width: 1,
      height: 2,
      nativeFrame: CapturedFrame(
        width: 1,
        height: 2,
        rgba: nativeTwoPixels,
        modelPixelCount: 2,
      ),
    );
    expect(composed.sublist(0, 4), <int>[0, 0, 255, 255]);
    expect(composed.sublist(4, 8), <int>[255, 0, 0, 255]);
  });
}
