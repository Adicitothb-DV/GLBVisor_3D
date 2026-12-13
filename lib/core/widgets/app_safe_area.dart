import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Unica envoltura de safe area del proyecto.
///
/// Usa los insets reales (barra de estado, barra de navegacion de 3 botones o
/// de gestos, notch y recortes) que Flutter publica en `MediaQuery.padding`.
/// Los bordes se pueden desactivar cuando otra capa ya los consumio (por
/// ejemplo, un AppBar consume el borde superior).
class AppSafeArea extends StatelessWidget {
  const AppSafeArea({
    super.key,
    required this.child,
    this.top = true,
    this.bottom = true,
    this.left = true,
    this.right = true,
    this.minimum = EdgeInsets.zero,
    this.maintainBottomViewPadding = false,
  });

  final Widget child;
  final bool top;
  final bool bottom;
  final bool left;
  final bool right;

  /// Margen minimo adicional (estilo) sumado a los insets.
  final EdgeInsets minimum;

  /// Mantiene el inset inferior aunque el teclado empuje el contenido.
  final bool maintainBottomViewPadding;

  /// Insets del sistema que no se deben tapar. Toma el mayor entre el padding
  /// ya consumido por la ruta y el viewPadding real.
  static EdgeInsets insetsOf(BuildContext context) {
    final MediaQueryData data = MediaQuery.of(context);
    return EdgeInsets.fromLTRB(
      math.max(data.padding.left, data.viewPadding.left),
      math.max(data.padding.top, data.viewPadding.top),
      math.max(data.padding.right, data.viewPadding.right),
      math.max(data.padding.bottom, data.viewPadding.bottom),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: top,
      bottom: bottom,
      left: left,
      right: right,
      minimum: minimum,
      maintainBottomViewPadding: maintainBottomViewPadding,
      child: child,
    );
  }
}
