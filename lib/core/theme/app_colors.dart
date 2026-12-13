import 'package:material_ui/material_ui.dart';

/// Paleta de un tema. Todos los colores son opacos salvo el degradado del lienzo.
@immutable
class AppPalette {
  const AppPalette({
    required this.background,
    required this.surface,
    required this.surfaceElevated,
    required this.textPrimary,
    required this.textSecondary,
    required this.border,
    required this.accent,
    required this.onAccent,
    required this.error,
    required this.success,
    required this.canvasGradient,
  });

  final Color background;
  final Color surface;
  final Color surfaceElevated;
  final Color textPrimary;
  final Color textSecondary;
  final Color border;
  final Color accent;
  final Color onAccent;
  final Color error;
  final Color success;

  /// Fondo del lienzo 3D: degradado muy sutil, nunca plano saturado.
  final List<Color> canvasGradient;
}

abstract final class AppColors {
  static const AppPalette light = AppPalette(
    background: Color(0xFFF5F5F7),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFFFFFFF),
    textPrimary: Color(0xFF1D1D1F),
    textSecondary: Color(0xFF6E6E73),
    border: Color(0xFFE5E5EA),
    accent: Color(0xFFE95420),
    onAccent: Color(0xFFFFFFFF),
    error: Color(0xFFBF4A42),
    success: Color(0xFF3F7D5A),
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
    textSecondary: Color(0xFF98989D),
    border: Color(0xFF3A3A3C),
    accent: Color(0xFFFF7A45),
    onAccent: Color(0xFF1C1C1E),
    error: Color(0xFFE0837A),
    success: Color(0xFF74BE97),
    canvasGradient: <Color>[
      Color(0xFF232326),
      Color(0xFF1F1F22),
      Color(0xFF19191B),
    ],
  );
}
