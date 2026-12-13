import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app_navigator.dart';
import 'app/file_open_coordinator.dart';
import 'app/routes.dart';
import 'core/system/system_ui.dart';
import 'core/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppSystemUi.enableEdgeToEdge();
  runApp(const GlbVisorApp());
  // Un .glb abierto con "Abrir con..." va directo al visor.
  FileOpenCoordinator.start();
}

class GlbVisorApp extends StatelessWidget {
  const GlbVisorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GLBVisor',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      initialRoute: AppRoutes.home,
      onGenerateRoute: AppRoutes.onGenerateRoute,
      navigatorKey: appNavigatorKey,
      navigatorObservers: <NavigatorObserver>[
        appRouteObserver,
        appTopRouteObserver,
      ],
      builder: (BuildContext context, Widget? child) {
        // Aplica el color de iconos de las barras segun el tema activo.
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: AppSystemUi.styleFor(Theme.of(context).brightness),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
