import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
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
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(_viewerChannel, null));

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: const ViewerScreen(
        source: AssetSource('assets/models/test.glb'),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump(const Duration(milliseconds: 250));
}

void main() {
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

  testWidgets('el menú abre por niveles y se cierra al tocar fuera', (
    WidgetTester tester,
  ) async {
    await _pumpViewer(tester);

    await tester.tap(find.byTooltip('Herramientas'));
    await tester.pump(const Duration(milliseconds: 260));
    expect(find.byTooltip('Cámara'), findsOneWidget);
    expect(find.byTooltip('Desarrollador'), findsOneWidget);

    await tester.tap(find.byTooltip('Cámara'));
    await tester.pump(const Duration(milliseconds: 420));
    expect(find.byTooltip('Reiniciar cámara'), findsOneWidget);
    expect(find.byTooltip('Auto-giro'), findsOneWidget);

    await tester.tap(find.byTooltip('Desarrollador'));
    await tester.pump(const Duration(milliseconds: 420));
    expect(find.byTooltip('Reiniciar cámara'), findsNothing);
    expect(find.byTooltip('Fondo magenta'), findsOneWidget);
    expect(find.byTooltip('Desactivar IBL'), findsOneWidget);
    expect(
      tester.getCenter(find.byTooltip('Fondo magenta')).dx,
      greaterThan(tester.getCenter(find.byTooltip('Desarrollador')).dx),
    );

    await tester.tap(find.byTooltip('Desarrollador'));
    await tester.pump();
    expect(find.byTooltip('Fondo magenta'), findsNothing);
    expect(find.byTooltip('Cámara'), findsOneWidget);

    await tester.tap(find.byTooltip('Desarrollador'));
    await tester.pump(const Duration(milliseconds: 420));
    await tester.tap(find.byTooltip('Cerrar herramientas'));
    await tester.pump(const Duration(milliseconds: 240));
    expect(find.byTooltip('Desarrollador'), findsNothing);

    await tester.tap(find.byTooltip('Herramientas'));
    await tester.pump(const Duration(milliseconds: 240));
    await tester.tapAt(const Offset(300, 450));
    await tester.pump(const Duration(milliseconds: 240));
    expect(find.byTooltip('Cámara'), findsNothing);
    expect(find.byTooltip('Desarrollador'), findsNothing);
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

  testWidgets('los fallos de herramientas aparecen en pantalla', (
    WidgetTester tester,
  ) async {
    await _pumpViewer(tester, failingMethod: 'measurePixels');

    await tester.tap(find.byTooltip('Herramientas'));
    await tester.pump(const Duration(milliseconds: 240));
    for (int attempt = 0;
        attempt < 4 &&
            find.byTooltip('Desarrollador').evaluate().isEmpty;
        attempt++) {
      await tester.drag(
        find.byKey(const ValueKey<String>('viewer-menu-groups')),
        Offset(0, attempt < 2 ? 180 : -180),
      );
      await tester.pump();
    }
    await tester.ensureVisible(find.byTooltip('Desarrollador'));
    await tester.tap(find.byTooltip('Desarrollador'));
    await tester.pump(const Duration(milliseconds: 420));
    await tester.tap(find.byTooltip('Medir píxeles'));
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
      await tester.tap(find.byTooltip('Desarrollador'));
      await tester.pump(const Duration(milliseconds: 240));
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('Diagnóstico'));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }
}
