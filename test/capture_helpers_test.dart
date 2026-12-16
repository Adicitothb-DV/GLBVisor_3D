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

  test('capture state machine completes and retries once without sleeping', () {
    var state = CaptureRequestState();
    state.advanceFakeClock(const Duration(milliseconds: 10));
    state = state.requestFrame();
    expect(state.phase, CapturePhase.waitingForFrame);
    state.advanceFakeClock(const Duration(milliseconds: 20));
    state = state.frameCompleted();
    expect(state.phase, CapturePhase.capturing);
    expect(state.elapsedMilliseconds, 30);
    state = state.captureSucceeded();
    expect(state.phase, CapturePhase.success);

    state = CaptureRequestState().requestFrame().frameCompleted();
    state = state.captureFailed(allowRetry: true);
    expect(state.phase, CapturePhase.waitingForFrame);
    expect(state.attemptCount, 1);
    state = state.frameCompleted().captureFailed(allowRetry: true);
    expect(state.phase, CapturePhase.error);
  });

  test('thumbnail policy generates once and retries only one time', () {
    bool shouldGenerate({
      bool ready = true,
      bool hasThumbnail = false,
      bool generating = false,
    }) {
      return shouldGenerateThumbnail(
        modelReady: ready,
        hasThumbnail: hasThumbnail,
        alreadyGenerating: generating,
      );
    }

    expect(shouldGenerate(ready: false), isFalse);
    expect(shouldGenerate(hasThumbnail: true), isFalse);
    expect(shouldGenerate(generating: true), isFalse);
    expect(shouldGenerate(), isTrue);
    expect(shouldRetryThumbnail(0), isTrue);
    expect(shouldRetryThumbnail(1), isTrue);
    expect(shouldRetryThumbnail(2), isFalse);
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
    expect(
      captureContainsModelPixels(
        flutterRgba: flutter,
        flutterWidth: 8,
        flutterHeight: 8,
        nativeFrame: CapturedFrame(
          width: 8,
          height: 8,
          rgba: native,
          modelPixelCount: 16,
          capturedFromSurface: true,
        ),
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
