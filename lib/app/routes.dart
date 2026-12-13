import 'package:material_ui/material_ui.dart';

import '../features/home/home_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/viewer/data/viewer_source.dart';
import '../features/viewer/viewer_screen.dart';

/// Observador global de rutas. Permite pausar animaciones cuando otra ruta
/// tapa la pantalla (por ejemplo, la ilustracion del inicio).
final RouteObserver<ModalRoute<dynamic>> appRouteObserver =
    RouteObserver<ModalRoute<dynamic>>();

/// Nombre de la ruta que esta arriba. Asi el visor sabe si reemplazarse o
/// apilarse cuando llega un archivo desde otra app.
final TopRouteObserver appTopRouteObserver = TopRouteObserver();

class TopRouteObserver extends NavigatorObserver {
  String? currentName;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    currentName = route.settings.name;
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    currentName = previousRoute?.settings.name;
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    currentName = newRoute?.settings.name;
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    currentName = previousRoute?.settings.name;
  }
}

/// Rutas con nombre de la app. La transicion suave la define el tema.
abstract final class AppRoutes {
  static const String home = '/';
  static const String viewer = '/viewer';
  static const String settings = '/settings';

  /// Asset de prueba que se abre desde Inicio.
  static const String exampleAsset = 'assets/models/test.glb';

  static Route<dynamic>? onGenerateRoute(RouteSettings routeSettings) {
    final WidgetBuilder? builder = switch (routeSettings.name) {
      home => (_) => const HomeScreen(),
      viewer => (_) => ViewerScreen(
        source: _sourceOf(routeSettings.arguments),
      ),
      settings => (_) => const SettingsScreen(),
      _ => null,
    };
    if (builder == null) return null;
    return MaterialPageRoute<dynamic>(
      builder: builder,
      settings: routeSettings,
    );
  }

  static ViewerSource _sourceOf(Object? arguments) {
    if (arguments is ViewerSource) return arguments;
    return const AssetSource(exampleAsset);
  }
}
