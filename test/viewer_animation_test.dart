import 'package:flutter_test/flutter_test.dart';
import 'package:glbvisor/features/viewer/data/viewer_animation.dart';

void main() {
  test('parses clips and bounds the current slider time', () {
    final ViewerAnimationInfo info = ViewerAnimationInfo.fromMap(
      <Object?, Object?>{
        'count': 1,
        'animations': <Object?>[
          <Object?, Object?>{
            'index': 0,
            'name': 'Walk',
            'duration': 4.0,
          },
        ],
        'selectedIndex': 0,
        'currentTime': 9.0,
        'playing': false,
        'speed': 1.0,
        'loop': false,
      },
    );

    expect(info.hasAnimations, isTrue);
    expect(info.selectedAnimation?.name, 'Walk');
    expect(info.currentTime, 4.0);
  });

  test('accepts empty animation lists and rejects malformed playback state', () {
    final ViewerAnimationInfo info = ViewerAnimationInfo.fromMap(
      <Object?, Object?>{
        'count': 0,
        'animations': <Object?>[],
        'selectedIndex': null,
        'currentTime': 0.0,
        'playing': false,
        'speed': 1.0,
        'loop': false,
      },
    );
    expect(info.hasAnimations, isFalse);

    expect(
      () => ViewerAnimationInfo.fromMap(<Object?, Object?>{
        'count': 0,
        'animations': <Object?>[],
        'selectedIndex': null,
        'currentTime': double.nan,
        'playing': false,
        'speed': 1.5,
        'loop': false,
      }),
      throwsFormatException,
    );
  });
}
