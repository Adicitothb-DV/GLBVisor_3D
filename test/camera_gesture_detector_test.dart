import 'package:flutter_test/flutter_test.dart';
import 'package:glbvisor/features/viewer/data/filament_channel.dart';
import 'package:glbvisor/features/viewer/viewer_controller.dart';
import 'package:glbvisor/features/viewer/widgets/camera_gesture_detector.dart';
import 'package:material_ui/material_ui.dart';

class _CameraChannel extends FilamentChannel {
  final List<Map<String, double>> gestures = <Map<String, double>>[];
  final List<String> commands = <String>[];

  @override
  Future<int> createViewer({
    required int widthPx,
    required int heightPx,
    required int clearColorArgb,
    String backgroundMode = 'transparent',
    bool msaa = true,
  }) async => 1;

  @override
  Future<void> cameraGesture({
    required double orbitDx,
    required double orbitDy,
    required double panDx,
    required double panDy,
    required double zoomFactor,
    double? focalX,
    double? focalY,
  }) async {
    final Map<String, double> gesture = <String, double>{
      'orbitDx': orbitDx,
      'orbitDy': orbitDy,
      'panDx': panDx,
      'panDy': panDy,
      'zoomFactor': zoomFactor,
    };
    if (focalX != null) gesture['focalX'] = focalX;
    if (focalY != null) gesture['focalY'] = focalY;
    gestures.add(gesture);
  }

  @override
  Future<void> cameraFling({required double vx, required double vy}) async {
    commands.add('fling');
  }

  @override
  Future<void> cameraTouchDown() async {
    commands.add('down');
  }

  @override
  Future<void> cameraTouchUp() async {
    commands.add('up');
  }

  @override
  Future<void> resetCamera({required bool animated}) async {
    commands.add('reset:$animated');
  }
}

Future<ViewerController> _pumpGestureArea(
  WidgetTester tester,
  _CameraChannel channel, {
  Widget? overlay,
  FakeViewPadding gestureInsets = const FakeViewPadding(),
  ValueChanged<Offset>? onTap,
  bool invertZoom = false,
  bool invertVerticalRotation = false,
  double rotationSensitivity = 1,
  bool zoomToFocalPoint = true,
}) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 2;
  tester.view.systemGestureInsets = gestureInsets;
  final ViewerController controller = ViewerController(channel: channel);
  await controller.initialize(
    widthPx: 400,
    heightPx: 800,
    clearColor: const Color(0xFFF5F5F7),
  );
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Stack(
          children: <Widget>[
            Positioned.fill(
              child: CameraGestureDetector(
                controller: controller,
                invertZoom: invertZoom,
                invertVerticalRotation: invertVerticalRotation,
                rotationSensitivity: rotationSensitivity,
                zoomToFocalPoint: zoomToFocalPoint,
                onTap: onTap,
                child: const ColoredBox(color: Color(0x00000000)),
              ),
            ),
            if (overlay case final Widget overlayWidget) overlayWidget,
          ],
        ),
      ),
    ),
  );
  return controller;
}

void main() {
  testWidgets('una secuencia de un dedo acumula órbita una vez por frame', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.reset);
    final _CameraChannel channel = _CameraChannel();
    final ViewerController controller = await _pumpGestureArea(tester, channel);
    addTearDown(controller.dispose);

    final TestGesture gesture = await tester.startGesture(
      const Offset(100, 160),
    );
    expect(
      find.byKey(const ValueKey<String>('camera-focal-pointer')),
      findsNothing,
    );
    expect(channel.commands, contains('down'));
    await gesture.moveBy(const Offset(10, 4));
    await gesture.moveBy(const Offset(20, 6));
    await tester.pump();

    expect(channel.gestures, hasLength(1));
    expect(channel.gestures.single['orbitDx'], 60);
    expect(channel.gestures.single['orbitDy'], 20);
    expect(channel.gestures.single['panDx'], 0);
    expect(channel.gestures.single['zoomFactor'], 1);

    await gesture.up();
    await tester.pump();
    expect(channel.commands, contains('fling'));
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('abrir dos dedos envia zoom y el foco sigue su centro', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.reset);
    final _CameraChannel channel = _CameraChannel();
    final ViewerController controller = await _pumpGestureArea(tester, channel);
    addTearDown(controller.dispose);

    final TestGesture first = await tester.startGesture(
      const Offset(70, 180),
      pointer: 1,
    );
    final TestGesture second = await tester.startGesture(
      const Offset(130, 180),
      pointer: 2,
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey<String>('camera-focal-pointer')),
      findsOneWidget,
    );
    await first.moveBy(const Offset(-10, 3));
    await second.moveBy(const Offset(20, 3));
    await tester.pump();

    expect(channel.gestures, hasLength(1));
    expect(channel.gestures.single['orbitDx'], 0);
    expect(channel.gestures.single['panDx'], greaterThan(0));
    expect(channel.gestures.single['panDy'], greaterThan(0));
    expect(channel.gestures.single['zoomFactor'], greaterThan(1));
    expect(channel.gestures.single['focalX'], 210);
    expect(channel.gestures.single['focalY'], 366);

    await second.up();
    await first.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    expect(
      find.byKey(const ValueKey<String>('camera-focal-pointer')),
      findsNothing,
    );
    expect(channel.commands, isNot(contains('fling')));
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('invierte zoom y puede omitir el zoom focal', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.reset);
    final _CameraChannel channel = _CameraChannel();
    final ViewerController controller = await _pumpGestureArea(
      tester,
      channel,
      invertZoom: true,
      zoomToFocalPoint: false,
    );
    addTearDown(controller.dispose);

    final TestGesture first = await tester.startGesture(
      const Offset(70, 180),
      pointer: 1,
    );
    final TestGesture second = await tester.startGesture(
      const Offset(130, 180),
      pointer: 2,
    );
    await first.moveBy(const Offset(-10, 0));
    await second.moveBy(const Offset(20, 0));
    await tester.pump();

    expect(channel.gestures.single['zoomFactor'], lessThan(1));
    expect(channel.gestures.single.containsKey('focalX'), isFalse);

    await second.up();
    await first.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('invierte giro vertical y aplica sensibilidad', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.reset);
    final _CameraChannel channel = _CameraChannel();
    final ViewerController controller = await _pumpGestureArea(
      tester,
      channel,
      invertVerticalRotation: true,
      rotationSensitivity: 1.5,
    );
    addTearDown(controller.dispose);

    final TestGesture gesture = await tester.startGesture(
      const Offset(100, 160),
    );
    await gesture.moveBy(const Offset(10, 4));
    await tester.pump();

    expect(channel.gestures.single['orbitDx'], 30);
    expect(channel.gestures.single['orbitDy'], -12);

    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('el puntero focal se desvanece al cancelar dos dedos', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.reset);
    final _CameraChannel channel = _CameraChannel();
    final ViewerController controller = await _pumpGestureArea(tester, channel);
    addTearDown(controller.dispose);

    final TestGesture first = await tester.startGesture(
      const Offset(70, 180),
      pointer: 1,
    );
    final TestGesture second = await tester.startGesture(
      const Offset(130, 180),
      pointer: 2,
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey<String>('camera-focal-pointer')),
      findsOneWidget,
    );

    await second.cancel();
    await first.cancel();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));

    expect(
      find.byKey(const ValueKey<String>('camera-focal-pointer')),
      findsNothing,
    );
    expect(channel.commands, contains('up'));
    expect(channel.commands, isNot(contains('fling')));
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('doble toque reinicia la cámara con animación', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.reset);
    final _CameraChannel channel = _CameraChannel();
    final ViewerController controller = await _pumpGestureArea(tester, channel);
    addTearDown(controller.dispose);

    await tester.tapAt(const Offset(100, 160));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(const Offset(100, 160));
    await tester.pump(const Duration(milliseconds: 400));

    expect(channel.commands, contains('reset:true'));
  });

  testWidgets('un toque pasa coordenadas locales y omite los insets del sistema', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.reset);
    final _CameraChannel channel = _CameraChannel();
    Offset? tapped;
    final ViewerController controller = await _pumpGestureArea(
      tester,
      channel,
      onTap: (Offset position) => tapped = position,
      gestureInsets: const FakeViewPadding(left: 30),
    );
    addTearDown(controller.dispose);

    await tester.tapAt(const Offset(100, 160));
    await tester.pump();
    expect(tapped, const Offset(100, 160));

    tapped = null;
    await tester.tapAt(const Offset(10, 160));
    await tester.pump();
    expect(tapped, isNull);
  });

  testWidgets('cancelar un gesto termina sin enviar fling', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.reset);
    final _CameraChannel channel = _CameraChannel();
    final ViewerController controller = await _pumpGestureArea(tester, channel);
    addTearDown(controller.dispose);

    final TestGesture gesture = await tester.startGesture(
      const Offset(100, 160),
    );
    await gesture.moveBy(const Offset(30, 0));
    await tester.pump();
    await gesture.cancel();
    await tester.pump();

    expect(channel.commands, isNot(contains('fling')));
    expect(channel.commands, contains('up'));
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('el boton superpuesto y el margen del sistema no mueven cámara', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.reset);
    final _CameraChannel channel = _CameraChannel();
    final ViewerController controller = await _pumpGestureArea(
      tester,
      channel,
      gestureInsets: const FakeViewPadding(left: 30),
      overlay: Align(
        alignment: Alignment.bottomCenter,
        child: ElevatedButton(
          key: const ValueKey<String>('overlay-button'),
          onPressed: () {},
          child: const Text('Botón'),
        ),
      ),
    );
    addTearDown(controller.dispose);

    await tester.tap(find.byKey(const ValueKey<String>('overlay-button')));
    await tester.pump();
    final TestGesture edge = await tester.startGesture(const Offset(10, 160));
    await edge.moveBy(const Offset(40, 0));
    await tester.pump();
    await edge.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(channel.gestures, isEmpty);
    expect(channel.commands, isEmpty);
  });
}
