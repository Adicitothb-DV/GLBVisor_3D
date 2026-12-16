import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_motion.dart';
import 'app_spacing.dart';
import 'app_theme_pack.dart';
import '../icons/app_icons.dart';

/// Estilos que no encajan en TextTheme.
abstract final class AppType {
  /// Numero tecnico (tamano, triangulos, medidas) con cifras tabulares.
  static const TextStyle numeric = TextStyle(
    fontFamily: 'Inter',
    fontSize: 13,
    height: 1.3,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.2,
    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
  );

  static TextStyle numericFor(BuildContext context) {
    final AppThemeTypography typography =
        AppThemePack.of(context).typography;
    return numeric.copyWith(
      fontFamily: typography.numericFamily,
      fontWeight: typography.numericWeight,
      letterSpacing: typography.letterSpacing,
    );
  }
}

abstract final class AppTheme {
  static ThemeData light() =>
      forPack(AppThemePack.values.first, Brightness.light);

  static ThemeData dark() =>
      forPack(AppThemePack.values.first, Brightness.dark);

  static ThemeData forPack(
    AppThemePack pack,
    Brightness brightness, {
    Color? accent,
  }) {
    AppPalette palette = pack.paletteFor(brightness);
    if (accent != null) {
      final Color onAccent = _bestContrast(accent, Colors.black, Colors.white);
      final Color accentText = _bestContrast(
        palette.background,
        Colors.black,
        Colors.white,
      );
      palette = palette.copyWith(
        accent: accent,
        accentText: accentText,
        onAccent: onAccent,
      );
    }
    return _build(pack, palette, brightness);
  }

  static ThemeData _build(
    AppThemePack pack,
    AppPalette p,
    Brightness brightness,
  ) {
    final ColorScheme scheme = _scheme(p, brightness);
    final TextTheme text = _textTheme(p, pack.typography);
    final BorderSide hairline = BorderSide(
      color: p.border,
      width: pack.shape.borderWidth,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: pack.typography.bodyFamily,
      scaffoldBackgroundColor: p.background,
      canvasColor: p.background,
      textTheme: text,
      extensions: <ThemeExtension<dynamic>>[
        p,
        pack,
        AppIconStyle(pack.iconWeight),
      ],
      pageTransitionsTheme: AppMotion.pageTransitions,
      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: p.background,
        foregroundColor: p.textPrimary,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
        iconTheme: IconThemeData(color: p.textPrimary, size: 22),
      ),
      dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
      iconTheme: IconThemeData(color: p.textPrimary, size: 22),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface,
        modalBackgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        showDragHandle: true,
        dragHandleColor: p.border,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(pack.shape.largeRadius),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.surfaceElevated,
        contentTextStyle: text.bodyMedium?.copyWith(color: p.textPrimary),
        elevation: 0,
        insetPadding: const EdgeInsets.all(AppSpacing.lg),
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.mdAll,
          side: hairline,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.accent,
          foregroundColor: p.onAccent,
          disabledBackgroundColor: p.background,
          disabledForegroundColor: p.textSecondary,
          elevation: 0,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(pack.shape.smallRadius),
          ),
          textStyle: text.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.textPrimary,
          backgroundColor: p.surface,
          disabledForegroundColor: p.textSecondary,
          side: hairline,
          elevation: 0,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(pack.shape.smallRadius),
          ),
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.accentText,
          disabledForegroundColor: p.textSecondary,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(pack.shape.smallRadius),
          ),
          textStyle: text.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: p.textPrimary,
          minimumSize: const Size(48, 48),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith<Color>((states) {
          return states.contains(WidgetState.selected) ? p.onAccent : p.surface;
        }),
        trackColor: WidgetStateProperty.resolveWith<Color>((states) {
          return states.contains(WidgetState.selected) ? p.accent : p.border;
        }),
        trackOutlineColor: const WidgetStatePropertyAll<Color>(
          Colors.transparent,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: p.accent,
        inactiveTrackColor: p.border,
        thumbColor: p.accent,
        overlayColor: p.accent.withValues(alpha: 0.12),
        trackHeight: 4,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
      ),
    );
  }

  static ColorScheme _scheme(AppPalette p, Brightness brightness) {
    final Color onStatusColor = brightness == Brightness.light
        ? Colors.white
        : p.onAccent;
    return ColorScheme(
      brightness: brightness,
      primary: p.accent,
      onPrimary: p.onAccent,
      primaryContainer: p.accent.withValues(alpha: 0.14),
      onPrimaryContainer: p.textPrimary,
      secondary: p.textSecondary,
      onSecondary: p.surface,
      secondaryContainer: p.border.withValues(alpha: 0.6),
      onSecondaryContainer: p.textPrimary,
      tertiary: p.success,
      onTertiary: onStatusColor,
      tertiaryContainer: p.success.withValues(alpha: 0.14),
      onTertiaryContainer: p.textPrimary,
      error: p.error,
      onError: onStatusColor,
      errorContainer: p.error.withValues(alpha: 0.14),
      onErrorContainer: p.textPrimary,
      surface: p.surface,
      onSurface: p.textPrimary,
      onSurfaceVariant: p.textSecondary,
      surfaceContainerLowest: p.background,
      surfaceContainerLow: p.surface,
      surfaceContainer: p.surface,
      surfaceContainerHigh: p.surfaceElevated,
      surfaceContainerHighest: p.surfaceElevated,
      outline: p.border,
      outlineVariant: p.border,
      shadow: Colors.transparent,
      scrim: Colors.black.withValues(alpha: 0.4),
      inverseSurface: p.textPrimary,
      onInverseSurface: p.surface,
      inversePrimary: p.surface,
      surfaceTint: Colors.transparent,
    );
  }

  static TextTheme _textTheme(AppPalette p, AppThemeTypography typography) {
    final TextStyle base = TextStyle(
      fontFamily: typography.bodyFamily,
      color: p.textPrimary,
      fontWeight: typography.bodyWeight,
      height: 1.35,
      letterSpacing: typography.letterSpacing,
    );
    final TextStyle heading = base.copyWith(
      fontFamily: typography.titleFamily,
      fontWeight: typography.titleWeight,
    );

    return TextTheme(
      headlineLarge: heading.copyWith(
        fontSize: 32,
        height: 1.15,
        fontWeight: typography.titleWeight,
        letterSpacing: -0.6,
      ),
      headlineMedium: heading.copyWith(
        fontSize: 26,
        height: 1.2,
        fontWeight: typography.titleWeight,
        letterSpacing: -0.4,
      ),
      titleLarge: heading.copyWith(
        fontSize: 20,
        fontWeight: typography.titleWeight,
        letterSpacing: -0.3,
      ),
      titleMedium: heading.copyWith(fontSize: 16),
      bodyLarge: base.copyWith(fontSize: 16, fontWeight: FontWeight.w400),
      bodyMedium: base.copyWith(fontSize: 14, fontWeight: FontWeight.w400),
      bodySmall: base.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w400,
        color: p.textSecondary,
      ),
      labelLarge: base.copyWith(fontSize: 14, fontWeight: FontWeight.w500),
      labelMedium: base.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.2,
        color: p.textSecondary,
      ),
      labelSmall: base.copyWith(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.3,
        color: p.textSecondary,
      ),
    );
  }

  static Color _bestContrast(Color background, Color first, Color second) {
    return _contrast(background, first) >= _contrast(background, second)
        ? first
        : second;
  }

  static double _contrast(Color first, Color second) {
    final double firstLuminance = first.computeLuminance();
    final double secondLuminance = second.computeLuminance();
    final double lighter =
        firstLuminance > secondLuminance ? firstLuminance : secondLuminance;
    final double darker =
        firstLuminance > secondLuminance ? secondLuminance : firstLuminance;
    return (lighter + 0.05) / (darker + 0.05);
  }
}
