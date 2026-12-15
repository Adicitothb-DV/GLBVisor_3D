import 'package:flutter_test/flutter_test.dart';
import 'package:glbvisor/core/theme/app_colors.dart';
import 'package:glbvisor/features/viewer/data/scene_settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'las preferencias de escena persisten y se restauran globalmente',
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SharedPreferences preferences =
          await SharedPreferences.getInstance();
      const ViewerSceneSettings selected = ViewerSceneSettings(
        lightPreset: ViewerLightPreset.front,
        intensityMultiplier: 1.7,
        environmentRotationDegrees: 240,
        background: ViewerBackgroundChoice.blueGray,
      );

      expect(await selected.persist(preferences), isTrue);
      final ViewerSceneSettings restored =
          ViewerSceneSettings.restore(preferences);

      expect(restored.lightPreset, ViewerLightPreset.front);
      expect(restored.intensityMultiplier, 1.7);
      expect(restored.environmentRotationDegrees, 240);
      expect(restored.background, ViewerBackgroundChoice.blueGray);
    },
  );

  test(
    'las preferencias invalidas vuelven a los valores predeterminados',
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        ViewerSceneSettings.lightPresetKey: 'not-a-preset',
        ViewerSceneSettings.intensityKey: 3.1,
        ViewerSceneSettings.rotationKey: -10.0,
        ViewerSceneSettings.backgroundKey: 'unknown',
      });

      final SharedPreferences preferences =
          await SharedPreferences.getInstance();
      final ViewerSceneSettings restored = ViewerSceneSettings.restore(
        preferences,
      );

      expect(restored.lightPreset, ViewerLightPreset.studio);
      expect(restored.intensityMultiplier, 1);
      expect(restored.environmentRotationDegrees, 0);
      expect(restored.background, ViewerBackgroundChoice.theme);
    },
  );

  test(
    'los controles flotantes mantienen contraste sobre todos los fondos',
    () {
      final List<Color> canvases = <Color>[
        for (final ViewerBackgroundChoice choice
            in ViewerBackgroundChoice.values)
          if (choice.color != null) choice.color!,
        ...AppColors.light.canvasGradient,
        ...AppColors.dark.canvasGradient,
      ];
      for (final AppPalette palette in <AppPalette>[
        AppColors.light,
        AppColors.dark,
      ]) {
        for (final Color canvas in canvases) {
          for (final (Color text, double minimum) in <(Color, double)>[
            (palette.textPrimary, 4.5),
            (palette.textSecondary, 4.5),
            (palette.accent, 3),
          ]) {
            expect(
              ViewerControlContrast.ratio(
                canvas: canvas,
                surface: palette.surface,
                text: text,
              ),
              greaterThanOrEqualTo(minimum),
              reason: 'Contraste insuficiente con el fondo $canvas.',
            );
          }
        }
      }
    },
  );
}
