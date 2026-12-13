import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Modo edge-to-edge y estilo de las barras del sistema segun el tema.
///
/// El contenido dibuja detras de las barras (transparentes) y cada pantalla
/// respeta los insets con [AppSafeArea]. Los iconos se oscurecen en tema claro
/// y se aclaran en tema oscuro.
abstract final class AppSystemUi {
  static const SystemUiOverlayStyle _light = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.dark,
    systemStatusBarContrastEnforced: false,
    systemNavigationBarContrastEnforced: false,
  );

  static const SystemUiOverlayStyle _dark = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.light,
    systemStatusBarContrastEnforced: false,
    systemNavigationBarContrastEnforced: false,
  );

  static SystemUiOverlayStyle styleFor(Brightness brightness) {
    return brightness == Brightness.dark ? _dark : _light;
  }

  /// Activa el modo edge-to-edge. Se llama una vez al arrancar.
  static Future<void> enableEdgeToEdge() async {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    // Valor provisional: el AnnotatedRegion del MaterialApp aplica el real.
    SystemChrome.setSystemUIOverlayStyle(_light);
  }
}
