import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glbvisor/app/routes.dart';
import 'package:glbvisor/core/settings/app_settings.dart';
import 'package:glbvisor/core/theme/app_theme.dart';
import 'package:glbvisor/features/viewer/data/scene_settings.dart';
import 'package:glbvisor/features/viewer/data/viewer_source.dart';
import 'package:glbvisor/features/viewer/viewer_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const MethodChannel _viewerChannel = MethodChannel('glbvisor/viewer');

Future<void> _pumpViewer(
  WidgetTester tester, {
  Size size = const Size(412, 915),
  double textScale = 1,
  List<String>? calls,
  String? failingMethod,
  bool animatedModel = false,
  bool piecesModel = false,
  bool heavyModel = false,
  bool settingsAware = false,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  final FakeViewPadding insets = FakeViewPadding(
    left: size.width > size.height ? 48 : 0,
    top: 48,
    right: size.width > size.height ? 48 : 0,
    bottom: 48,
  );
  tester.view.padding = insets;
  tester.view.viewPadding = insets;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;

  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  final TestDefaultBinaryMessenger messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  bool playing = false;
  messenger.setMockMethodCallHandler(_viewerChannel, (MethodCall call) async {
    calls?.add(call.method);
    if (call.method == 'playAnimation') playing = true;
    if (call.method == 'pauseAnimation') playing = false;
    if (call.method == failingMethod) {
      throw PlatformException(
        code: 'engine_error',
        message: 'Fallo simulado',
      );
    }
    if (call.method == 'createViewer' || call.method == 'setTextureSource') {
      return 7;
    }
    if (call.method == 'loadModelAsset' || call.method == 'loadModelUri') {
      return <String, Object?>{
        'heavyModel': heavyModel,
        'warning': heavyModel
            ? 'Este modelo es pesado; se abrió inicialmente en calidad Ahorro.'
            : null,
        'fileSizeBytes': heavyModel ? 157286401 : 1024,
        'triangles': heavyModel ? 2000001 : 500,
      };
    }
    if (call.method == 'getDiagnostics') {
      return <String, Object>{
        'viewerCreated': true,
        'filamentVersion': '1.81.2',
        'backend': 'OPENGL',
        'gpu': 'Test GPU',
        'widthPx': 412,
        'heightPx': 915,
        'viewport': '0,0 412×915',
        'frames': 12,
        'beginFrameTrue': 12,
        'beginFrameFalse': 0,
        'modelLoaded': true,
        'iblLoaded': true,
        'iblEnabled': true,
        'iblMode': 'KTX',
        'iblIntensity': 22000,
        'msaa': true,
        'autoRotate': false,
        'entities': 4,
        'renderables': 2,
        'sceneEntities': 3,
        'materialCount': 1,
        'dimensionX': 1.65,
        'dimensionY': 1.54,
        'dimensionZ': 1.15,
        'camera': 'eye (0,0,3) target (0,0,0)',
        'cameraDistance': 3,
        'nearPlane': 0.1,
        'farPlane': 100,
        'fovDegrees': 45,
        'aspect': 0.45,
        'lightCount': 1,
        'sunIntensity': 40000,
        'surfaceSource': 'producer',
        'backgroundMode': 'transparent',
      };
    }
    if (call.method == 'animationInfo') {
      return <String, Object?>{
        'count': animatedModel ? 2 : 0,
        'animations': animatedModel
            ? <Map<String, Object>>[
                <String, Object>{
                  'index': 0,
                  'name': 'Walk',
                  'duration': 4.0,
                },
                <String, Object>{
                  'index': 1,
                  'name': 'Run',
                  'duration': 2.5,
                },
              ]
            : <Map<String, Object>>[],
        'selectedIndex': animatedModel ? 0 : null,
        'currentTime': 0.0,
        'playing': playing,
        'speed': 1.0,
        'loop': false,
      };
    }
    if (call.method == 'listPieces') {
      final List<Map<String, Object?>> pieces = <Map<String, Object?>>[
        <String, Object?>{
          'id': 'piece-1',
          'name': 'Pieza 1',
          'parentId': null,
          'depth': 0,
          'hasGeometry': true,
          'visible': true,
        },
        if (piecesModel)
          <String, Object?>{
            'id': 'piece-2',
            'name': 'Pieza 2',
            'parentId': null,
            'depth': 0,
            'hasGeometry': true,
            'visible': true,
          },
      ];
      return <String, Object?>{
        'pieces': pieces,
        'pieceCount': pieces.length,
        'visibleCount': pieces.length,
        'isolationActive': false,
        'cameraFocused': false,
        'selectedPieceId': null,
        'isolatedPieceId': null,
      };
    }
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(_viewerChannel, null));

  Widget app = MaterialApp(
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    navigatorObservers: <NavigatorObserver>[appRouteObserver],
    home: const ViewerScreen(source: AssetSource('assets/models/test.glb')),
  );
  if (settingsAware) {
    app = ListenableBuilder(
      listenable: AppSettings.instance,
      builder: (BuildContext context, Widget? _) {
        final AppSettings settings = AppSettings.instance;
        return MaterialApp(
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
          navigatorObservers: <NavigatorObserver>[appRouteObserver],
          home: const ViewerScreen(
            source: AssetSource('assets/models/test.glb'),
          ),
        );
      },
    );
  }
  await tester.pumpWidget(app);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump(const Duration(milliseconds: 250));
}

Future<void> _ensureMenuGroupVisible(
  WidgetTester tester,
  Finder group,
) async {
  final Finder groupList = find.byKey(
    const ValueKey<String>('viewer-menu-groups'),
  );
  for (final double delta in <double>[144, -144]) {
    for (int attempt = 0; attempt < 4; attempt++) {
      if (group.evaluate().isNotEmpty) {
        await tester.ensureVisible(group);
        return;
      }
      await tester.drag(groupList, Offset(0, delta));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }
  await tester.ensureVisible(group);
}

void main() {
  testWidgets('cambiar tema no recrea State ni textura del visor', (
    WidgetTester tester,
  ) async {
    final List<String> calls = <String>[];
    await AppSettings.instance.setThemePack('original');
    await _pumpViewer(tester, calls: calls, settingsAware: true);

    final State<ViewerScreen> viewerState = tester.state<State<ViewerScreen>>(
      find.byType(ViewerScreen),
    );
    final int textureId = tester.widget<Texture>(find.byType(Texture)).textureId;
    expect(textureId, 7);

    await AppSettings.instance.setThemePack('ocean');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 320));

    expect(
      tester.state<State<ViewerScreen>>(find.byType(ViewerScreen)),
      same(viewerState),
    );
    expect(tester.widget<Texture>(find.byType(Texture)).textureId, textureId);
    expect(calls.where((String call) => call == 'createViewer'), hasLength(1));
  });

  testWidgets('avisa cuando el modelo requiere calidad Ahorro', (
    WidgetTester tester,
  ) async {
    await _pumpViewer(tester, heavyModel: true);

    expect(
      find.text(
        'Este modelo es pesado; se abrió inicialmente en calidad Ahorro.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('el polling de diagnostico se detiene al cubrir el visor', (
    WidgetTester tester,
  ) async {
    final List<String> calls = <String>[];
    await _pumpViewer(tester, calls: calls);

    await tester.tap(find.byTooltip('Diagnóstico'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    final int readsBeforeNavigation = calls
        .where((String call) => call == 'getDiagnostics')
        .length;

    final NavigatorState navigator = tester.state<NavigatorState>(
      find.byType(Navigator),
    );
    unawaited(
      navigator.push<void>(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => const SizedBox.shrink(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    final int readsWhenCovered = calls
        .where((String call) => call == 'getDiagnostics')
        .length;
    await tester.pump(const Duration(seconds: 2));

    expect(readsWhenCovered, greaterThanOrEqualTo(readsBeforeNavigation));
    expect(
      calls.where((String call) => call == 'getDiagnostics').length,
      readsWhenCovered,
    );
  });

  testWidgets('sin animaciones no muestra controles ni hace polling', (
    WidgetTester tester,
  ) async {
    final List<String> calls = <String>[];
    await _pumpViewer(tester, calls: calls);

    expect(find.byTooltip('Reproducir animación'), findsNothing);
    final int initialReads = calls
        .where((String call) => call == 'animationInfo')
        .length;
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      calls.where((String call) => call == 'animationInfo').length,
      initialReads,
    );

    await tester.tap(find.byTooltip('Herramientas'));
    await tester.pump(const Duration(milliseconds: 240));
    expect(find.byTooltip('Animación'), findsNothing);
  });

  testWidgets('la barra animada aparece y consulta estado solo visible', (
    WidgetTester tester,
  ) async {
    final List<String> calls = <String>[];
    await _pumpViewer(tester, calls: calls, animatedModel: true);

    expect(find.byTooltip('Reproducir animación'), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);
    expect(find.byType(DropdownButton<int>), findsOneWidget);
    expect(find.text('Walk'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final int beforePolling = calls
        .where((String call) => call == 'animationInfo')
        .length;
    await tester.pump(const Duration(milliseconds: 300));
    final int whileVisible = calls
        .where((String call) => call == 'animationInfo')
        .length;
    expect(whileVisible - beforePolling, inInclusiveRange(1, 7));

    await tester.tap(find.byTooltip('Reproducir animación'));
    await tester.pump();
    expect(calls, contains('playAnimation'));

    await tester.tap(find.byTooltip('Velocidad'));
    await tester.pump(const Duration(milliseconds: 240));
    await tester.tap(find.text('2×').last);
    await tester.pump();
    expect(calls, contains('setAnimationSpeed'));

    await tester.tap(find.byTooltip('Activar bucle'));
    await tester.pump();
    expect(calls, contains('setAnimationLoop'));

    await tester.drag(find.byType(Slider), const Offset(70, 0));
    await tester.pump();
    expect(calls, contains('seekAnimation'));

    await tester.tap(find.byTooltip('Herramientas'));
    await tester.pump(const Duration(milliseconds: 240));
    expect(find.byTooltip('Animación'), findsOneWidget);
    await tester.tap(find.byTooltip('Animación'));
    await tester.pump(const Duration(milliseconds: 420));
    expect(find.byTooltip('Pausar'), findsOneWidget);
    expect(find.byTooltip('Reiniciar'), findsOneWidget);
    await tester.tap(find.byTooltip('Cerrar herramientas'));
    await tester.pump(const Duration(milliseconds: 240));

    await tester.tapAt(const Offset(206, 460));
    await tester.pump(const Duration(milliseconds: 250));
    final int afterHide = calls
        .where((String call) => call == 'animationInfo')
        .length;
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      calls.where((String call) => call == 'animationInfo').length,
      afterHide,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('el menú cambia de grupo y se cierra al tocar fuera', (
    WidgetTester tester,
  ) async {
    await _pumpViewer(tester);

    await tester.tap(find.byTooltip('Herramientas'));
    await tester.pump(const Duration(milliseconds: 260));
    expect(find.byTooltip('Cámara'), findsOneWidget);
    expect(find.byTooltip('Vista'), findsNothing);
    expect(find.byTooltip('Desarrollador'), findsNothing);

    await tester.tap(find.byTooltip('Cámara'));
    await tester.pump(const Duration(milliseconds: 420));
    expect(find.byTooltip('Reiniciar cámara'), findsOneWidget);
    expect(find.byTooltip('Auto-giro'), findsOneWidget);

    await tester.tap(find.byTooltip('Escena'));
    await tester.pump(const Duration(milliseconds: 420));
    expect(find.byTooltip('Reiniciar cámara'), findsNothing);
    expect(find.byTooltip('Luz'), findsOneWidget);

    await tester.tap(find.byTooltip('Escena'));
    await tester.pump();
    expect(find.byTooltip('Luz'), findsNothing);
    expect(find.byTooltip('Cámara'), findsOneWidget);

    await tester.tap(find.byTooltip('Cerrar herramientas'));
    await tester.pump(const Duration(milliseconds: 240));
    expect(find.byTooltip('Escena'), findsNothing);

    await tester.tap(find.byTooltip('Herramientas'));
    await tester.pump(const Duration(milliseconds: 240));
    await tester.tapAt(const Offset(300, 450));
    await tester.pump(const Duration(milliseconds: 240));
    expect(find.byTooltip('Cámara'), findsNothing);
    expect(find.byTooltip('Escena'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final (String viewportLabel, Size size) in <(String, Size)>[
    ('320x568', const Size(320, 568)),
    ('412x915', const Size(412, 915)),
    ('apaisado', const Size(915, 412)),
  ]) {
    testWidgets(
      'cada grupo ancla sus acciones y respeta los insets en $viewportLabel',
      (WidgetTester tester) async {
        await _pumpViewer(
          tester,
          size: size,
          textScale: 1.3,
          animatedModel: true,
          piecesModel: true,
        );

        const Map<String, List<String>> groupActions = <String, List<String>>{
          'Cámara': <String>['Reiniciar cámara', 'Auto-giro'],
          'Animación': <String>['Reproducir', 'Reiniciar'],
          'Escena': <String>['Luz', 'Fondo', 'Visualización'],
          'Medir': <String>['Mostrar caja'],
          'Piezas': <String>['Abrir piezas'],
          'Información': <String>['Datos del modelo'],
          'Captura': <String>['Captura'],
        };
        final double horizontalInset = size.width > size.height ? 48 : 0;
        const double verticalInset = 48;
        double? firstCircleY;

        await tester.tap(find.byTooltip('Herramientas'));
        await tester.pump(const Duration(milliseconds: 260));
        expect(find.byTooltip('Vista'), findsNothing);
        expect(find.byTooltip('Desarrollador'), findsNothing);

        for (final MapEntry<String, List<String>> entry
            in groupActions.entries) {
          final Finder group = find.byTooltip(entry.key).first;
          await _ensureMenuGroupVisible(tester, group);
          await tester.tap(group);
          await tester.pump(const Duration(milliseconds: 500));

          final Rect groupRect = tester.getRect(
            find.byTooltip(entry.key).first,
          );
          if (entry.key == 'Cámara') firstCircleY = groupRect.center.dy;
          if (viewportLabel == '412x915' && entry.key == 'Captura') {
            expect((groupRect.center.dy - firstCircleY!).abs(), greaterThan(100));
          }
          final List<Rect> actionRects = <Rect>[
            for (final String action in entry.value)
              tester.getRect(find.byTooltip(action).last),
          ];
          double firstTop = actionRects.first.top;
          double lastBottom = actionRects.first.bottom;
          for (final Rect rect in actionRects) {
            firstTop = rect.top < firstTop ? rect.top : firstTop;
            lastBottom = rect.bottom > lastBottom ? rect.bottom : lastBottom;
            expect(rect.left, greaterThanOrEqualTo(horizontalInset - 0.5));
            expect(
              rect.right,
              lessThanOrEqualTo(size.width - horizontalInset + 0.5),
            );
            expect(rect.top, greaterThanOrEqualTo(verticalInset - 0.5));
            expect(
              rect.bottom,
              lessThanOrEqualTo(size.height - verticalInset + 0.5),
            );
          }
          expect(
            ((firstTop + lastBottom) / 2 - groupRect.center.dy).abs(),
            lessThanOrEqualTo(1),
            reason: 'Las acciones de ${entry.key} deben seguir su círculo.',
          );
        }

        await tester.tap(find.byTooltip('Cerrar herramientas'));
        await tester.pump(const Duration(milliseconds: 240));
        expect(find.byTooltip('Captura'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('la fila de acciones sigue al grupo durante el scroll', (
    WidgetTester tester,
  ) async {
    await _pumpViewer(
      tester,
      size: const Size(915, 412),
      animatedModel: true,
      piecesModel: true,
    );

    await tester.tap(find.byTooltip('Herramientas'));
    await tester.pump(const Duration(milliseconds: 260));
    final Finder piecesGroup = find.byTooltip('Piezas').first;
    final Finder groupList = find.byKey(
      const ValueKey<String>('viewer-menu-groups'),
    );
    await _ensureMenuGroupVisible(tester, piecesGroup);
    await Scrollable.ensureVisible(
      tester.element(piecesGroup),
      alignment: 0.5,
    );
    await tester.pump();
    await tester.tap(piecesGroup);
    await tester.pump(const Duration(milliseconds: 500));
    final double initialGroupY = tester.getCenter(piecesGroup).dy;
    final double initialActionY = tester
        .getCenter(find.byTooltip('Abrir piezas'))
        .dy;

    await tester.drag(groupList, const Offset(0, -24));
    await tester.pump(const Duration(milliseconds: 250));

    double movedGroupY = tester.getCenter(piecesGroup).dy;
    double movedActionY = tester
        .getCenter(find.byTooltip('Abrir piezas'))
        .dy;
    if ((movedGroupY - initialGroupY).abs() <= 1) {
      await tester.drag(groupList, const Offset(0, 24));
      await tester.pump(const Duration(milliseconds: 250));
      movedGroupY = tester.getCenter(piecesGroup).dy;
      movedActionY = tester.getCenter(find.byTooltip('Abrir piezas')).dy;
    }
    expect((movedGroupY - initialGroupY).abs(), greaterThan(1));
    expect(
      (movedActionY - initialActionY - (movedGroupY - initialGroupY)).abs(),
      lessThanOrEqualTo(1),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Escena abre Luz, Fondo y Visualización', (
    WidgetTester tester,
  ) async {
    final List<String> calls = <String>[];
    await _pumpViewer(tester, calls: calls);

    await tester.tap(find.byTooltip('Herramientas'));
    await tester.pump(const Duration(milliseconds: 260));
    await tester.tap(find.byTooltip('Escena'));
    await tester.pump(const Duration(milliseconds: 420));
    expect(find.byTooltip('Luz'), findsOneWidget);
    expect(find.byTooltip('Fondo'), findsOneWidget);
    expect(find.byTooltip('Visualización'), findsOneWidget);

    await tester.tap(find.byTooltip('Luz'));
    await tester.pumpAndSettle();
    expect(find.text('Presets'), findsOneWidget);
    expect(find.text('Estudio'), findsOneWidget);
    expect(find.text('Suave'), findsOneWidget);
    expect(find.text('Contraste'), findsOneWidget);
    expect(find.text('Frontal'), findsOneWidget);
    expect(find.byType(Slider), findsNWidgets(2));
    expect(find.text('Restablecer'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Contraste'));
    await tester.pump();
    expect(calls, contains('setLighting'));
    await tester.tap(find.text('Restablecer'));
    await tester.pump();

    final SharedPreferences preferences =
        await SharedPreferences.getInstance();
    expect(
      preferences.getString(ViewerSceneSettings.lightPresetKey),
      ViewerLightPreset.studio.id,
    );
    expect(preferences.getDouble(ViewerSceneSettings.intensityKey), 1);
    expect(preferences.getDouble(ViewerSceneSettings.rotationKey), 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Fondo persiste el color y Visualización cambia sin recargar', (
    WidgetTester tester,
  ) async {
    final List<String> calls = <String>[];
    await _pumpViewer(tester, calls: calls);

    await tester.tap(find.byTooltip('Herramientas'));
    await tester.pump(const Duration(milliseconds: 260));
    await tester.tap(find.byTooltip('Escena'));
    await tester.pump(const Duration(milliseconds: 420));
    await tester.tap(find.byTooltip('Fondo'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Azul grisáceo'));
    await tester.pump();

    final SharedPreferences preferences =
        await SharedPreferences.getInstance();
    expect(
      preferences.getString(ViewerSceneSettings.backgroundKey),
      ViewerBackgroundChoice.blueGray.id,
    );
    expect(find.byType(Texture), findsOneWidget);

    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Herramientas'));
    await tester.pump(const Duration(milliseconds: 260));
    await tester.tap(find.byTooltip('Escena'));
    await tester.pump(const Duration(milliseconds: 420));
    await tester.tap(find.byTooltip('Visualización'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(ChoiceChip, 'Sin texturas (arcilla)'),
    );
    await tester.pump();
    expect(calls, contains('setVisualMode'));
    expect(find.byType(Texture), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Normal'));
    await tester.pump();
    expect(calls.where((String call) => call == 'loadModelAsset').length, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Atrás cierra el menú completo antes de navegar', (
    WidgetTester tester,
  ) async {
    await _pumpViewer(tester);

    await tester.tap(find.byTooltip('Herramientas'));
    await tester.pump(const Duration(milliseconds: 240));
    await tester.tap(find.byTooltip('Cámara'));
    await tester.pump(const Duration(milliseconds: 420));

    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.byTooltip('Herramientas'), findsOneWidget);
    expect(find.byTooltip('Cámara'), findsNothing);
    expect(find.byTooltip('Reiniciar cámara'), findsNothing);
    expect(find.byType(ViewerScreen), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 240));
    expect(find.byTooltip('Cámara'), findsNothing);
    expect(find.byType(ViewerScreen), findsOneWidget);
  });

  testWidgets('diagnóstico es de solo lectura y copia todas las secciones', (
    WidgetTester tester,
  ) async {
    String? copiedText;
    final TestDefaultBinaryMessenger messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (
      MethodCall call,
    ) async {
      if (call.method == 'Clipboard.setData' &&
          call.arguments is Map<Object?, Object?>) {
        copiedText =
            (call.arguments! as Map<Object?, Object?>)['text'] as String?;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await _pumpViewer(tester);
    await tester.tap(find.byTooltip('Diagnóstico'));
    await tester.pump();

    expect(find.text('Motor'), findsOneWidget);
    expect(find.text('Escena'), findsOneWidget);
    expect(find.text('Cámara'), findsOneWidget);
    expect(find.text('Rendimiento'), findsOneWidget);
    expect(find.text('Fondo magenta'), findsNothing);
    expect(find.text('Medir píxeles'), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
    expect(find.text('Filament'), findsNothing);
    await tester.tap(find.text('Motor'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Filament'), findsOneWidget);

    await tester.tap(find.text('Copiar'));
    await tester.pump();
    await tester.pump();
    expect(copiedText, contains('Filament: 1.81.2'));
    expect(copiedText, contains('Escena'));
    expect(copiedText, contains('Cámara'));
    expect(copiedText, contains('Rendimiento'));
    expect(find.text('Diagnóstico copiado'), findsOneWidget);
  });

  testWidgets('el diagnóstico actualiza solo mientras está abierto', (
    WidgetTester tester,
  ) async {
    final List<String> calls = <String>[];
    await _pumpViewer(tester, calls: calls);

    int diagnosticReads() => calls
        .where((String call) => call == 'getDiagnostics')
        .length;
    final int beforeOpen = diagnosticReads();
    await tester.tap(find.byTooltip('Diagnóstico'));
    await tester.pump();
    expect(diagnosticReads(), greaterThan(beforeOpen));

    await tester.pump(const Duration(milliseconds: 820));
    final int whileOpen = diagnosticReads();
    expect(whileOpen, greaterThan(beforeOpen + 1));

    await tester.tap(find.byTooltip('Cerrar diagnóstico'));
    await tester.pump();
    final int afterClose = diagnosticReads();
    await tester.pump(const Duration(milliseconds: 900));
    expect(diagnosticReads(), afterClose);
  });

  testWidgets('toque simple oculta controles sin reconstruir Texture', (
    WidgetTester tester,
  ) async {
    await _pumpViewer(tester);

    final Element texture = tester.element(find.byType(Texture));
    await tester.tapAt(const Offset(206, 460));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 220));

    expect(find.byTooltip('Diagnóstico'), findsNothing);
    expect(find.byTooltip('Herramientas'), findsNothing);
    expect(tester.element(find.byType(Texture)), same(texture));

    await tester.tapAt(const Offset(206, 460));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.byTooltip('Diagnóstico'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tocar un círculo del menú no envía gestos de cámara', (
    WidgetTester tester,
  ) async {
    final List<String> calls = <String>[];
    await _pumpViewer(tester, calls: calls);

    await tester.tap(find.byTooltip('Herramientas'));
    await tester.pump(const Duration(milliseconds: 240));
    await tester.tap(find.byTooltip('Cámara'));
    await tester.pump(const Duration(milliseconds: 420));
    await tester.tap(find.byTooltip('Auto-giro'));
    await tester.pump();

    expect(calls, isNot(contains('cameraTouchDown')));
    expect(calls, isNot(contains('cameraTouchUp')));
    expect(calls, isNot(contains('cameraFling')));
    expect(calls, isNot(contains('cameraGesture')));
    expect(calls, isNot(contains('resetCamera')));
  });

  testWidgets('los fallos de la caja aparecen en pantalla', (
    WidgetTester tester,
  ) async {
    await _pumpViewer(tester, failingMethod: 'setBoundsVisible');

    await tester.tap(find.byTooltip('Herramientas'));
    await tester.pump(const Duration(milliseconds: 240));
    await tester.tap(find.byTooltip('Medir'));
    await tester.pump(const Duration(milliseconds: 420));
    await tester.tap(find.byTooltip('Mostrar caja'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.textContaining('engine_error'), findsOneWidget);
  });

  testWidgets('Caja muestra dimensiones y conserva la unidad elegida', (
    WidgetTester tester,
  ) async {
    await _pumpViewer(tester);

    await tester.tap(find.byTooltip('Herramientas'));
    await tester.pump(const Duration(milliseconds: 240));
    await tester.tap(find.byTooltip('Medir'));
    await tester.pump(const Duration(milliseconds: 420));
    final Icon initialBoundsIcon = tester.widget<Icon>(
      find
          .descendant(
            of: find.byTooltip('Mostrar caja'),
            matching: find.byType(Icon),
          )
          .first,
    );
    final IconData? initialBoundsData = initialBoundsIcon.icon;
    expect(initialBoundsData, isNotNull);
    await tester.tap(find.byTooltip('Mostrar caja'));
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.textContaining('1.65'), findsOneWidget);
    expect(find.byTooltip('Ocultar caja'), findsOneWidget);
    expect(
      (tester
                  .getCenter(find.bySemanticsLabel('Vista actual: Isométrica'))
                  .dy -
              tester.getCenter(find.byTooltip('Herramientas')).dy)
          .abs(),
      lessThanOrEqualTo(1),
    );
    final Icon visibleBoundsIcon = tester.widget<Icon>(
      find
          .descendant(
            of: find.byTooltip('Ocultar caja'),
            matching: find.byType(Icon),
          )
          .first,
    );
    expect(
      visibleBoundsIcon.icon?.codePoint,
      isNot(initialBoundsData?.codePoint),
    );
    expect(find.byType(ActionChip), findsOneWidget);

    await tester.tap(find.byType(ActionChip));
    await tester.pump();
    expect(find.textContaining('165.0'), findsOneWidget);
    expect(find.text('cm'), findsOneWidget);

    final SharedPreferences preferences =
        await SharedPreferences.getInstance();
    expect(preferences.getString('glbvisor_measure_unit_v1'), 'cm');
    expect(tester.takeException(), isNull);
  });

  testWidgets('el boton de vistas cicla y la camara manual muestra Libre', (
    WidgetTester tester,
  ) async {
    final List<String> calls = <String>[];
    await _pumpViewer(tester, calls: calls);

    expect(find.bySemanticsLabel('Vista actual: Isométrica'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Vista actual: Isométrica'));
    await tester.pump();
    expect(find.bySemanticsLabel('Vista actual: Frente'), findsOneWidget);
    expect(calls, contains('setViewPreset'));

    await tester.drag(find.byType(Texture), const Offset(36, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 32));
    expect(find.bySemanticsLabel('Vista actual: Libre'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (String label, Size size) in <(String, Size)>[
    ('320x568', const Size(320, 568)),
    ('apaisado', const Size(915, 412)),
  ]) {
    testWidgets('sin overflow en $label con textScaler 1.3', (
      WidgetTester tester,
    ) async {
      await _pumpViewer(tester, size: size, textScale: 1.3);

      expect(
        tester.getTopLeft(find.byTooltip('Atrás')).dy,
        greaterThanOrEqualTo(48),
      );
      expect(
        tester.getBottomLeft(find.byTooltip('Herramientas')).dy,
        lessThanOrEqualTo(size.height - 48 + 0.5),
      );

      await tester.tap(find.byTooltip('Herramientas'));
      await tester.pump(const Duration(milliseconds: 240));
      await tester.tap(find.byTooltip('Cámara'));
      await tester.pump(const Duration(milliseconds: 240));
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('Diagnóstico'));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }
}
