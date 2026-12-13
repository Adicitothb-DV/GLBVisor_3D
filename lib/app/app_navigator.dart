import 'package:material_ui/material_ui.dart';

import '../features/viewer/data/viewer_source.dart';
import 'routes.dart';

/// Navigator global. Los archivos que llegan desde fuera de Flutter (canal
/// nativo) se abren sin contexto de widget.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

typedef ViewerSourceReplacer = void Function(ViewerSource source);

ViewerSourceReplacer? _activeViewerReplacer;

/// Registra el visor activo para reemplazar el modelo en sitio sin destruir la
/// sesion de Filament.
void registerActiveViewer(ViewerSourceReplacer replacer) {
  _activeViewerReplacer = replacer;
}

/// Quita el registro solo si sigue apuntando al mismo visor.
void unregisterActiveViewer(ViewerSourceReplacer replacer) {
  if (_activeViewerReplacer == replacer) {
    _activeViewerReplacer = null;
  }
}

/// Abre el visor con [source]. Si ya hay un visor encima, reemplaza el modelo
/// en la misma pantalla para no apilar rutas ni destruir la sesion nativa.
void openViewer(ViewerSource source) {
  final NavigatorState? navigator = appNavigatorKey.currentState;
  if (navigator == null) return;
  if (appTopRouteObserver.currentName == AppRoutes.viewer &&
      _activeViewerReplacer != null) {
    _activeViewerReplacer!(source);
    return;
  }
  navigator.pushNamed(AppRoutes.viewer, arguments: source);
}
