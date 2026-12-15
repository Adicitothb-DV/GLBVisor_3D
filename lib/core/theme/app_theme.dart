import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_motion.dart';
import 'app_spacing.dart';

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
}

abstract final class AppTheme {
  static ThemeData light() => _build(AppColors.light, Brightness.light);

  static ThemeData dark() => _build(AppColors.dark, Brightness.dark);

  static ThemeData _build(AppPalette p, Brightness brightness) {
    final ColorScheme scheme = _scheme(p, brightness);
    final TextTheme text = _textTheme(p);
    final BorderSide hairline = BorderSide(color: p.border, width: 1);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: 'Inter',
      scaffoldBackgroundColor: p.background,
      canvasColor: p.background,
      textTheme: text,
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
            top: Radius.circular(AppRadius.lg),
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
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.smAll),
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
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.smAll),
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.accentText,
          disabledForegroundColor: p.textSecondary,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          shape: const RoundedRectangleBorder(borderRadius: AppRadius.smAll),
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

  static TextTheme _textTheme(AppPalette p) {
    final TextStyle base = TextStyle(
      fontFamily: 'Inter',
      color: p.textPrimary,
      height: 1.35,
    );

    return TextTheme(
      headlineLarge: base.copyWith(
        fontSize: 32,
        height: 1.15,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.6,
      ),
      headlineMedium: base.copyWith(
        fontSize: 26,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.4,
      ),
      titleLarge: base.copyWith(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
      ),
      titleMedium: base.copyWith(fontSize: 16, fontWeight: FontWeight.w500),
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
}
