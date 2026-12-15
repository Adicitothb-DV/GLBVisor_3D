import 'package:flutter_test/flutter_test.dart';
import 'package:glbvisor/features/viewer/data/quality_preset.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'the quality preset defaults to Auto and restores persisted values',
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      SharedPreferences preferences = await SharedPreferences.getInstance();

      expect(
        ViewerQualityPreset.restore(preferences),
        ViewerQualityPreset.auto,
      );

      expect(await ViewerQualityPreset.saving.persist(preferences), isTrue);
      preferences = await SharedPreferences.getInstance();
      expect(
        ViewerQualityPreset.restore(preferences),
        ViewerQualityPreset.saving,
      );
      expect(
        ViewerQualityPreset.fromStorage('invalid'),
        ViewerQualityPreset.auto,
      );
    },
  );
}
