import 'package:flutter_test/flutter_test.dart';
import 'package:glbvisor/core/settings/app_settings.dart';
import 'package:glbvisor/core/theme/app_colors.dart';
import 'package:glbvisor/core/theme/app_theme.dart';
import 'package:glbvisor/core/theme/app_theme_pack.dart';
import 'package:glbvisor/features/viewer/data/scene_settings.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('restaura tema, acento y preferencias tipadas', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final SharedPreferences preferences =
        await SharedPreferences.getInstance();
    final AppSettings settings = AppSettings(preferences: preferences);

    await settings.load();
    await settings.setThemePack('ocean');
    await settings.setThemeMode(ThemeMode.dark);
    await settings.setAccentColor(AppSettings.accentChoices[2]);
    await settings.setInvertZoom(true);
    await settings.setRotationSensitivity(1.5);
    await settings.setViewerBackground('sand');
    await settings.setMeasurementUnit('mm');

    final AppSettings restored = AppSettings(preferences: preferences);
    await restored.load();

    expect(restored.themePackId, 'ocean');
    expect(restored.themeMode, ThemeMode.dark);
    expect(restored.accentColor, AppSettings.accentChoices[2]);
    expect(restored.invertZoom, isTrue);
    expect(restored.rotationSensitivity, 1.5);
    expect(restored.viewerBackground, 'sand');
    expect(restored.measurementUnit, 'mm');
  });

  test('ignora valores persistidos con tipos o rangos inválidos', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppSettings.themePackKey: true,
      AppSettings.themeModeKey: 42,
      AppSettings.accentColorKey: 0x1FFFFFFFF,
      AppSettings.invertZoomKey: 'yes',
      AppSettings.rotationSensitivityKey: 9.0,
      AppSettings.qualityKey: 'turbo',
    });
    final AppSettings settings = AppSettings(
      preferences: await SharedPreferences.getInstance(),
    );

    await settings.load();

    expect(settings.themePackId, 'original');
    expect(settings.themeMode, ThemeMode.system);
    expect(settings.accentColor, isNull);
    expect(settings.invertZoom, isFalse);
    expect(settings.rotationSensitivity, 1);
    expect(settings.qualityPreset, 'auto');
  });

  test('tema de modo único permanece oscuro y rechaza modo claro', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final AppSettings settings = AppSettings(
      preferences: await SharedPreferences.getInstance(),
    );

    await settings.setThemePack('arcade');
    await settings.setThemeMode(ThemeMode.light);

    expect(settings.themeMode, ThemeMode.dark);
    await settings.setThemePack('original');
    expect(settings.themeMode, ThemeMode.system);
  });

  test('acentos personalizados conservan contraste en ambos roles', () {
    for (final AppThemePack pack in AppThemePack.values) {
      final List<Brightness> modes = pack.darkOnly
          ? <Brightness>[Brightness.dark]
          : <Brightness>[Brightness.light, Brightness.dark];
      for (final Brightness brightness in modes) {
        for (final Color accent in AppSettings.accentChoices) {
          final AppPalette palette = AppTheme.forPack(
            pack,
            brightness,
            accent: accent,
          ).extension<AppPalette>()!;
          expect(_contrast(palette.onAccent, palette.accent), greaterThanOrEqualTo(4.5));
          expect(_contrast(palette.accentText, palette.background), greaterThanOrEqualTo(4.5));
        }
      }
    }
  });

  test('los controles mantienen contraste sobre cada fondo de visor', () {
    for (final AppThemePack pack in AppThemePack.values) {
      final List<Brightness> modes = pack.darkOnly
          ? <Brightness>[Brightness.dark]
          : <Brightness>[Brightness.light, Brightness.dark];
      for (final Brightness brightness in modes) {
        final AppPalette palette = pack.paletteFor(brightness);
        for (final ViewerBackgroundChoice choice
            in ViewerBackgroundChoice.values) {
          final List<Color> canvases = choice.color == null
              ? palette.canvasGradient
              : <Color>[choice.color!];
          for (final Color canvas in canvases) {
            expect(
              ViewerControlContrast.ratio(
                canvas: canvas,
                surface: palette.surface,
                text: palette.textPrimary,
              ),
              greaterThanOrEqualTo(4.5),
            );
            expect(
              ViewerControlContrast.ratio(
                canvas: canvas,
                surface: palette.surface,
                text: palette.textSecondary,
              ),
              greaterThanOrEqualTo(3),
            );
          }
          expect(_contrast(palette.border, palette.surface), greaterThanOrEqualTo(3));
        }
      }
    }
  });

  test('restablecer limpia también preferencias de escena heredadas', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'glbvisor_scene_light_preset_v1': 'soft',
      'glbvisor_scene_light_intensity_v1': 1.4,
      'glbvisor_scene_light_rotation_v1': 90.0,
      AppSettings.viewerBackgroundKey: 'sand',
    });
    final SharedPreferences preferences =
        await SharedPreferences.getInstance();
    final AppSettings settings = AppSettings(preferences: preferences);
    await settings.load();

    await settings.reset();

    expect(settings.viewerBackground, 'theme');
    expect(settings.qualityPreset, 'auto');
    expect(preferences.getString('glbvisor_scene_light_preset_v1'), isNull);
    expect(preferences.getDouble('glbvisor_scene_light_intensity_v1'), isNull);
    expect(preferences.getDouble('glbvisor_scene_light_rotation_v1'), isNull);
    expect(preferences.getString(AppSettings.viewerBackgroundKey), isNull);
  });

  for (final AppThemePack pack in AppThemePack.values) {
    final List<Brightness> modes = pack.darkOnly
        ? <Brightness>[Brightness.dark]
        : <Brightness>[Brightness.light, Brightness.dark];
    for (final Brightness brightness in modes) {
      test('contraste de ${pack.name}, modo $brightness', () {
        final AppPalette palette = pack.paletteFor(brightness);
        expect(_contrast(palette.textPrimary, palette.background), greaterThanOrEqualTo(4.5));
        expect(_contrast(palette.textSecondary, palette.background), greaterThanOrEqualTo(3));
        expect(_contrast(palette.accentText, palette.background), greaterThanOrEqualTo(4.5));
        expect(_contrast(palette.onAccent, palette.accent), greaterThanOrEqualTo(4.5));
        expect(_contrast(palette.border, palette.background), greaterThanOrEqualTo(3));
      });
    }
  }
}

double _contrast(Color first, Color second) {
  final double firstLuminance = first.computeLuminance();
  final double secondLuminance = second.computeLuminance();
  final double lighter =
      firstLuminance > secondLuminance ? firstLuminance : secondLuminance;
  final double darker =
      firstLuminance > secondLuminance ? secondLuminance : firstLuminance;
  return (lighter + 0.05) / (darker + 0.05);
}