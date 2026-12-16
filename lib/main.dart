import 'package:flutter/foundation.dart'
    show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app_navigator.dart';
import 'app/file_open_coordinator.dart';
import 'app/routes.dart';
import 'core/system/system_ui.dart';
import 'core/theme/app_theme.dart';
import 'core/settings/app_settings.dart';
import 'core/theme/app_theme_pack.dart';
import 'core/theme/app_motion.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppSettings.instance.load();
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks(
      <String>['phosphoricons_flutter'],
      '''MIT License

Copyright (c) 2026 Lucas Zafret

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.''',
    );
    yield const LicenseEntryWithLineBreaks(
      <String>['Phosphor Icons'],
      '''MIT License

Copyright (c) 2020-2021 Phosphor Icons

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.''',
    );
    yield LicenseEntryWithLineBreaks(
      <String>['Inter'],
      await rootBundle.loadString('assets/fonts/Inter-OFL.txt'),
    );
    yield LicenseEntryWithLineBreaks(
      <String>['DM Serif Display'],
      await rootBundle.loadString('assets/fonts/DMSerifDisplay-OFL.txt'),
    );
    yield LicenseEntryWithLineBreaks(
      <String>['Silkscreen'],
      await rootBundle.loadString('assets/fonts/Silkscreen-OFL.txt'),
    );
    yield LicenseEntryWithLineBreaks(
      <String>['Google Filament 1.81.2'],
      await rootBundle.loadString('assets/licenses/Filament-Apache-2.0.txt'),
    );
    yield LicenseEntryWithLineBreaks(
      <String>['Khronos glTF Sample Asset: Duck'],
      await rootBundle.loadString('assets/licenses/Model-SCEA.txt'),
    );
  });
  await AppSystemUi.enableEdgeToEdge();
  runApp(const GlbVisorApp());
  // Un .glb abierto con "Abrir con..." va directo al visor.
  FileOpenCoordinator.start();
}

class GlbVisorApp extends StatelessWidget {
  const GlbVisorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppSettings.instance,
      builder: (BuildContext context, Widget? child) {
        final AppSettings settings = AppSettings.instance;
        final AppThemePack pack = settings.themePack;
        return MaterialApp(
          title: 'GLBVisor',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.forPack(
            settings.themePack,
            Brightness.light,
            accent: settings.accentColor,
          ),
          darkTheme: AppTheme.forPack(
            settings.themePack,
            Brightness.dark,
            accent: settings.accentColor,
          ),
          themeMode: settings.themeMode,
          themeAnimationDuration: settings.reduceMotion
              ? Duration.zero
              : Duration(
                milliseconds:
                  (300 * pack.motion.durationMultiplier).round(),
              ),
            themeAnimationCurve:
              pack.motion.curveFamily == AppCurveFamily.stepped
              ? AppCurves.stepped
              : Curves.easeInOut,
          initialRoute: AppRoutes.home,
          onGenerateRoute: AppRoutes.onGenerateRoute,
          navigatorKey: appNavigatorKey,
          navigatorObservers: <NavigatorObserver>[
            appRouteObserver,
            appTopRouteObserver,
          ],
          builder: (BuildContext context, Widget? child) {
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: AppSystemUi.styleFor(Theme.of(context).brightness),
              child: child ?? const SizedBox.shrink(),
            );
          },
        );
      },
    );
  }
}
