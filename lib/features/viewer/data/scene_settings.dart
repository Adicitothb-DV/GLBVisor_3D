import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum ViewerLightPreset {
  studio('studio', 'Estudio', 0),
  soft('soft', 'Suave', 60),
  contrast('contrast', 'Contraste', 225),
  front('front', 'Frontal', 0);

  const ViewerLightPreset(this.id, this.label, this.defaultRotationDegrees);

  final String id;
  final String label;
  final double defaultRotationDegrees;

  static ViewerLightPreset? fromStorage(String? value) {
    for (final ViewerLightPreset preset in values) {
      if (preset.id == value) return preset;
    }
    return null;
  }
}

enum ViewerBackgroundChoice {
  theme('theme', 'Tema'),
  white('white', 'Blanco'),
  lightGray('light_gray', 'Gris claro'),
  darkGray('dark_gray', 'Gris oscuro'),
  softBlack('soft_black', 'Negro suave'),
  blueGray('blue_gray', 'Azul grisáceo'),
  sand('sand', 'Arena');

  const ViewerBackgroundChoice(this.id, this.label);

  final String id;
  final String label;

  Color? get color => switch (this) {
    theme => null,
    white => const Color(0xFFF9F9F9),
    lightGray => const Color(0xFFD9DADD),
    darkGray => const Color(0xFF45464A),
    softBlack => const Color(0xFF222326),
    blueGray => const Color(0xFF8D9AA8),
    sand => const Color(0xFFC8B99F),
  };

  static ViewerBackgroundChoice? fromStorage(String? value) {
    for (final ViewerBackgroundChoice choice in values) {
      if (choice.id == value) return choice;
    }
    return null;
  }
}

enum ViewerVisualizationMode {
  normal('normal', 'Normal'),
  clay('clay', 'Sin texturas (arcilla)');

  const ViewerVisualizationMode(this.id, this.label);

  final String id;
  final String label;
}

class ViewerSceneSettings {
  const ViewerSceneSettings({
    this.lightPreset = ViewerLightPreset.studio,
    this.intensityMultiplier = 1,
    this.environmentRotationDegrees = 0,
    this.background = ViewerBackgroundChoice.theme,
  });

  static const String lightPresetKey = 'glbvisor_scene_light_preset_v1';
  static const String intensityKey = 'glbvisor_scene_light_intensity_v1';
  static const String rotationKey = 'glbvisor_scene_light_rotation_v1';
  static const String backgroundKey = 'glbvisor_scene_background_v1';

  final ViewerLightPreset lightPreset;
  final double intensityMultiplier;
  final double environmentRotationDegrees;
  final ViewerBackgroundChoice background;

  ViewerSceneSettings copyWith({
    ViewerLightPreset? lightPreset,
    double? intensityMultiplier,
    double? environmentRotationDegrees,
    ViewerBackgroundChoice? background,
  }) {
    return ViewerSceneSettings(
      lightPreset: lightPreset ?? this.lightPreset,
      intensityMultiplier: intensityMultiplier ?? this.intensityMultiplier,
      environmentRotationDegrees:
          environmentRotationDegrees ?? this.environmentRotationDegrees,
      background: background ?? this.background,
    );
  }

  factory ViewerSceneSettings.restore(SharedPreferences preferences) {
    final double intensity = preferences.getDouble(intensityKey) ?? 1;
    final double rotation = preferences.getDouble(rotationKey) ?? 0;
    return ViewerSceneSettings(
      lightPreset:
          ViewerLightPreset.fromStorage(preferences.getString(lightPresetKey)) ??
          ViewerLightPreset.studio,
      intensityMultiplier: intensity.isFinite && intensity >= 0.2 && intensity <= 2
          ? intensity
          : 1,
      environmentRotationDegrees:
          rotation.isFinite && rotation >= 0 && rotation <= 360 ? rotation : 0,
      background:
          ViewerBackgroundChoice.fromStorage(
            preferences.getString(backgroundKey),
          ) ??
          ViewerBackgroundChoice.theme,
    );
  }

  Future<bool> persist(SharedPreferences preferences) async {
    final bool presetSaved = await preferences.setString(
      lightPresetKey,
      lightPreset.id,
    );
    final bool intensitySaved = await preferences.setDouble(
      intensityKey,
      intensityMultiplier,
    );
    final bool rotationSaved = await preferences.setDouble(
      rotationKey,
      environmentRotationDegrees,
    );
    final bool backgroundSaved = await preferences.setString(
      backgroundKey,
      background.id,
    );
    return presetSaved && intensitySaved && rotationSaved && backgroundSaved;
  }
}

abstract final class ViewerControlContrast {
  static const double panelOpacity = 0.98;

  static double ratio({
    required Color canvas,
    required Color surface,
    required Color text,
  }) {
    final Color panel = _composite(surface, canvas, panelOpacity);
    final double panelLuminance = _luminance(panel);
    final double textLuminance = _luminance(text);
    final double brighter = panelLuminance > textLuminance
        ? panelLuminance
        : textLuminance;
    final double darker = panelLuminance > textLuminance
        ? textLuminance
        : panelLuminance;
    return (brighter + 0.05) / (darker + 0.05);
  }

  static Color _composite(Color foreground, Color background, double opacity) {
    final int foregroundArgb = foreground.toARGB32();
    final int backgroundArgb = background.toARGB32();
    int channel(int shift) {
      final int front = (foregroundArgb >> shift) & 0xFF;
      final int back = (backgroundArgb >> shift) & 0xFF;
      return (front * opacity + back * (1 - opacity)).round();
    }

    return Color(
      0xFF000000 |
          (channel(16) << 16) |
          (channel(8) << 8) |
          channel(0),
    );
  }

  static double _luminance(Color color) {
    final int argb = color.toARGB32();
    double linear(int shift) {
      final double value = ((argb >> shift) & 0xFF) / 255;
      return value <= 0.04045
          ? value / 12.92
          : _power((value + 0.055) / 1.055, 2.4);
    }

    return 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0);
  }

  static double _power(double value, double exponent) {
    if (value == 0) return 0;
    return math.pow(value, exponent).toDouble();
  }
}
