import 'package:flutter_test/flutter_test.dart';
import 'package:glbvisor/core/icons/app_icons.dart';

void main() {
  test('cada significado semántico usa un glifo regular único', () {
    final Map<int, AppIconMeaning> meaningsByCodePoint =
        <int, AppIconMeaning>{};

    for (final AppIconMeaning meaning in AppIconMeaning.values) {
      final int codePoint = AppIcons.data(meaning).codePoint;
      final AppIconMeaning? previous = meaningsByCodePoint[codePoint];

      expect(
        previous,
        isNull,
        reason: '${meaning.name} comparte glifo con ${previous?.name}.',
      );
      meaningsByCodePoint[codePoint] = meaning;
    }

    expect(meaningsByCodePoint, hasLength(AppIconMeaning.values.length));
  });
}
