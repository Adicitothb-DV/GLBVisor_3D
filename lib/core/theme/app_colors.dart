import 'package:material_ui/material_ui.dart';

/// Paleta de un tema. Todos los colores son opacos salvo el degradado del lienzo.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.background,
    required this.surface,
    required this.surfaceElevated,
    required this.textPrimary,
    required this.textSecondary,
    required this.border,
    required this.accent,
    required this.accentText,
    required this.onAccent,
    required this.error,
    required this.success,
    required this.warning,
    required this.canvasGradient,
  });

  final Color background;
  final Color surface;
  final Color surfaceElevated;
  final Color textPrimary;
  final Color textSecondary;
  final Color border;
  final Color accent;
  final Color accentText;
  final Color onAccent;
  final Color error;
  final Color success;
  final Color warning;

  /// Fondo del lienzo 3D: degradado muy sutil, nunca plano saturado.
  final List<Color> canvasGradient;

  @override
  AppPalette copyWith({
    Color? background,
    Color? surface,
    Color? surfaceElevated,
    Color? textPrimary,
    Color? textSecondary,
    Color? border,
    Color? accent,
    Color? accentText,
    Color? onAccent,
    Color? error,
    Color? success,
    Color? warning,
    List<Color>? canvasGradient,
  }) {
    return AppPalette(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      border: border ?? this.border,
      accent: accent ?? this.accent,
      accentText: accentText ?? this.accentText,
      onAccent: onAccent ?? this.onAccent,
      error: error ?? this.error,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      canvasGradient: canvasGradient ?? this.canvasGradient,
    );
  }

  @override
  AppPalette lerp(covariant AppPalette? other, double t) {
    if (other == null) return this;
    return AppPalette(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      border: Color.lerp(border, other.border, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentText: Color.lerp(accentText, other.accentText, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      error: Color.lerp(error, other.error, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      canvasGradient: _lerpGradient(canvasGradient, other.canvasGradient, t),
    );
  }

  static List<Color> _lerpGradient(List<Color> a, List<Color> b, double t) {
    final int count = a.length > b.length ? a.length : b.length;
    if (count == 0) return const <Color>[];
    return List<Color>.generate(count, (int index) {
      final Color first = a[index < a.length ? index : a.length - 1];
      final Color second = b[index < b.length ? index : b.length - 1];
      return Color.lerp(first, second, t)!;
    }, growable: false);
  }

  static AppPalette of(BuildContext context) =>
      Theme.of(context).extension<AppPalette>() ??
      (Theme.of(context).brightness == Brightness.dark
          ? AppColors.dark
          : AppColors.light);
}

abstract final class AppColors {
  static const AppPalette light = AppPalette(
    background: Color(0xFFF5F5F7),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFFFFFFF),
    textPrimary: Color(0xFF1D1D1F),
    textSecondary: Color(0xFF6E6E73),
    border: Color(0xFF85858B),
    accent: Color(0xFFE95420),
    accentText: Color(0xFFB9431A),
    onAccent: Color(0xFF1D1D1F),
    error: Color(0xFFBF4A42),
    success: Color(0xFF397350),
    warning: Color(0xFF805400),
    canvasGradient: <Color>[
      Color(0xFFF8F8FB),
      Color(0xFFEDEDF3),
      Color(0xFFE2E2E9),
    ],
  );

  static const AppPalette dark = AppPalette(
    background: Color(0xFF1C1C1E),
    surface: Color(0xFF2C2C2E),
    surfaceElevated: Color(0xFF3A3A3C),
    textPrimary: Color(0xFFF5F5F7),
    textSecondary: Color(0xFFA6A6AB),
    border: Color(0xFF88888E),
    accent: Color(0xFFFF7A45),
    accentText: Color(0xFFFF9B73),
    onAccent: Color(0xFF1C1C1E),
    error: Color(0xFFED928A),
    success: Color(0xFF78C99C),
    warning: Color(0xFFE7BD70),
    canvasGradient: <Color>[
      Color(0xFF232326),
      Color(0xFF1F1F22),
      Color(0xFF19191B),
    ],
  );
}
