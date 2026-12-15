import 'package:shared_preferences/shared_preferences.dart';

enum ViewerQualityPreset {
  auto('auto', 'Auto'),
  high('high', 'Alta'),
  saving('saving', 'Ahorro');

  const ViewerQualityPreset(this.id, this.label);

  static const String storageKey = 'glbvisor_quality_preset_v1';

  final String id;
  final String label;

  static ViewerQualityPreset fromStorage(String? value) {
    for (final ViewerQualityPreset preset in values) {
      if (preset.id == value) return preset;
    }
    return ViewerQualityPreset.auto;
  }

  static ViewerQualityPreset restore(SharedPreferences preferences) =>
      fromStorage(preferences.getString(storageKey));

  Future<bool> persist(SharedPreferences preferences) =>
      preferences.setString(storageKey, id);
}
