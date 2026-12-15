import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:glbvisor/features/viewer/data/filament_channel.dart';
import 'package:glbvisor/features/viewer/data/viewer_source.dart';
import 'package:glbvisor/features/viewer/viewer_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Canal falso que registra las llamadas y permite simular fallos.
class _FakeChannel extends FilamentChannel {
  _FakeChannel({this.createError, this.textureSourceError});

  final FilamentException? createError;
  final FilamentException? textureSourceError;
  final List<String> calls = <String>[];
  int? lastCreateClearColor;
  bool? lastAutoRotate;
  String? lastQualityPreset;
  ViewerLoadResult loadResult = const ViewerLoadResult();
  String? lastLightingPreset;
  double? lastLightingIntensity;
  double? lastEnvironmentRotation;
  String? lastVisualMode;
  final List<String> cameraCalls = <String>[];
  double? lastFocalX;
  double? lastFocalY;
  String? lastBackgroundMode;

  /// Si no es null, loadModelUri espera este Future antes de responder.
  Completer<void>? loadGate;
  FilamentException? uriError;
  FilamentException? lightingError;
  FilamentException? visualModeError;
  int uriCalls = 0;

  @override
  Future<ViewerLoadResult> loadModelUri(String uri, {String? name}) async {
    calls.add('loadModelUri:$uri');
    uriCalls++;
    final Completer<void>? gate = loadGate;
    if (gate != null) await gate.future;
    if (uriError != null) throw uriError!;
    return loadResult;
  }

  @override
  Future<int> createViewer({
    required int widthPx,
    required int heightPx,
    required int clearColorArgb,
    String backgroundMode = 'transparent',
    bool msaa = true,
  }) async {
    calls.add('createViewer');
    lastCreateClearColor = clearColorArgb;
    lastBackgroundMode = backgroundMode;
    if (createError != null) throw createError!;
    return 7;
  }

  @override
  Future<void> resize({required int widthPx, required int heightPx}) async {
    calls.add('resize');
  }

  @override
  Future<ViewerLoadResult> loadModelAsset(String assetPath) async {
    calls.add('loadModelAsset');
    return loadResult;
  }

  @override
  Future<void> setAutoRotate(bool enabled) async {
    calls.add('setAutoRotate');
    lastAutoRotate = enabled;
  }

  @override
  Future<void> setQualityPreset(String preset) async {
    calls.add('setQualityPreset');
    lastQualityPreset = preset;
  }

  @override
  Future<void> setClearColor(int argb) async {
    calls.add('setClearColor');
  }

  @override
  Future<void> setBackgroundMode(String mode) async {
    calls.add('setBackgroundMode:$mode');
    lastBackgroundMode = mode;
  }

  @override
  Future<void> setLighting({
    required String preset,
    required double intensityMultiplier,
    required double environmentRotationDegrees,
  }) async {
    calls.add('setLighting');
    lastLightingPreset = preset;
    lastLightingIntensity = intensityMultiplier;
    lastEnvironmentRotation = environmentRotationDegrees;
    if (lightingError != null) throw lightingError!;
  }

  @override
  Future<void> setVisualMode(String mode) async {
    calls.add('setVisualMode');
    lastVisualMode = mode;
    if (visualModeError != null) throw visualModeError!;
  }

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
    lastFocalX = focalX;
    lastFocalY = focalY;
    cameraCalls.add('gesture:$orbitDx,$orbitDy,$panDx,$panDy,$zoomFactor');
  }

  @override
  Future<void> cameraFling({required double vx, required double vy}) async {
    cameraCalls.add('fling:$vx,$vy');
  }

  @override
  Future<void> cameraTouchDown() async {
    cameraCalls.add('down');
  }

  @override
  Future<void> cameraTouchUp() async {
    cameraCalls.add('up');
  }

  @override
  Future<void> resetCamera({required bool animated}) async {
    cameraCalls.add('reset:$animated');
  }

  @override
  Future<int> setTextureSource(String source) async {
    calls.add('setTextureSource:$source');
    if (textureSourceError != null) throw textureSourceError!;
    return 9;
  }

  @override
  Future<ViewerDiagnostics> getDiagnostics() async {
    calls.add('getDiagnostics');
    return const ViewerDiagnostics(
      viewerCreated: true,
      filamentVersion: '1.81.2',
      backend: 'OPENGL',
      widthPx: 1080,
      heightPx: 1920,
      frames: 12,
      modelLoaded: true,
      iblLoaded: true,
      msaa: true,
    );
  }

  @override
  Future<void> dispose() async {
    calls.add('dispose');
  }
}

void main() {
  test('el diagnóstico decodifica las nuevas métricas de rendimiento', () {
    final ViewerDiagnostics diagnostics = ViewerDiagnostics.fromMap(
      <Object?, Object?>{
        'frameTimeAverageMs': 14.5,
        'frameTimeP95Ms': 22.0,
        'idleFrameCallbacks': 0,
        'modelLoadTimeMs': 1350,
        'nativeHeapAllocatedBytes': 2097152,
        'qualityPreset': 'auto',
        'qualityScale': 0.82,
        'heavyModel': true,
        'modelFileSizeBytes': 1024,
        'modelTriangles': 500,
      },
    );

    expect(diagnostics.frameTimeAverageMs, 14.5);
    expect(diagnostics.frameTimeP95Ms, 22.0);
    expect(diagnostics.idleFrameCallbacks, 0);
    expect(diagnostics.modelLoadTimeMs, 1350);
    expect(diagnostics.nativeHeapAllocatedBytes, 2097152);
    expect(diagnostics.qualityPreset, 'auto');
    expect(diagnostics.qualityScale, 0.82);
    expect(diagnostics.heavyModel, isTrue);
    expect(diagnostics.modelFileSizeBytes, 1024);
    expect(diagnostics.modelTriangles, 500);
  });

  // 0xFFF5F5F7 no cabe en un Int de 32 bits con signo: Flutter lo envia como
  // Long y el lado nativo debe convertirlo con Number.
  const int bigArgb = 0xFFF5F5F7;

  test('los colores mayores que Int.MAX_VALUE llegan intactos', () async {
    final _FakeChannel channel = _FakeChannel();
    final ViewerController controller = ViewerController(channel: channel);

    await controller.initialize(
      widthPx: 1080,
      heightPx: 1920,
      clearColor: const Color(bigArgb),
    );

    expect(channel.lastCreateClearColor, bigArgb);
    expect(controller.textureId, 7);
    expect(controller.hasViewer, isTrue);
    expect(controller.status, ViewerStatus.idle);
  });

  test('si createViewer falla, no se encadenan mas errores', () async {
    final _FakeChannel channel = _FakeChannel(
      createError: const FilamentException(
        ViewerErrorCodes.engineError,
        'java.lang.Long cannot be cast to java.lang.Integer',
      ),
    );
    final ViewerController controller = ViewerController(channel: channel);

    await controller.initialize(
      widthPx: 10,
      heightPx: 10,
      clearColor: const Color(bigArgb),
    );
    expect(controller.status, ViewerStatus.error);
    expect(controller.errorCode, ViewerErrorCodes.engineError);
    expect(controller.textureId, isNull);

    await controller.setAutoRotate(true);
    await controller.resize(widthPx: 20, heightPx: 20);
    await controller.loadModel('assets/models/test.glb');

    expect(channel.calls, <String>['createViewer']);
    expect(controller.autoRotate, isFalse);
    expect(controller.status, ViewerStatus.error);
    expect(
      controller.errorMessage,
      'java.lang.Long cannot be cast to java.lang.Integer',
    );
  });

  test('sin visor creado se ignoran las ordenes', () async {
    final _FakeChannel channel = _FakeChannel();
    final ViewerController controller = ViewerController(channel: channel);

    await controller.loadModel('assets/models/test.glb');
    await controller.setAutoRotate(true);
    await controller.resize(widthPx: 100, heightPx: 100);
    await controller.setClearColor(const Color(bigArgb));

    expect(channel.calls, isEmpty);
    expect(controller.status, ViewerStatus.idle);
    expect(controller.autoRotate, isFalse);
  });

  test(
    'tras cargar el modelo el visor queda listo y el giro funciona',
    () async {
      final _FakeChannel channel = _FakeChannel();
      final ViewerController controller = ViewerController(channel: channel);

      await controller.initialize(
        widthPx: 800,
        heightPx: 600,
        clearColor: const Color(bigArgb),
      );
      await controller.loadModel('assets/models/test.glb');
      expect(controller.isModelReady, isTrue);

      final bool applied = await controller.setAutoRotate(true);
      expect(applied, isTrue);
      expect(channel.lastAutoRotate, isTrue);
      expect(controller.autoRotate, isTrue);
      expect(channel.calls, contains('setAutoRotate'));
    },
  );

  test(
    'se puede cambiar el origen de la textura y llega el nuevo id',
    () async {
      final _FakeChannel channel = _FakeChannel();
      final ViewerController controller = ViewerController(channel: channel);

      await controller.initialize(
        widthPx: 1080,
        heightPx: 1920,
        clearColor: const Color(bigArgb),
      );
      final bool switched = await controller.switchTextureSource(
        'surfaceTexture',
      );

      expect(switched, isTrue);
      expect(controller.textureId, 9);
      expect(controller.probeMessage, contains('surfaceTexture'));
      expect(channel.calls, contains('setTextureSource:surfaceTexture'));
    },
  );

  test('si el cambio de textura falla se conserva la textura actual', () async {
    final _FakeChannel channel = _FakeChannel(
      textureSourceError: const FilamentException(
        ViewerErrorCodes.engineError,
        'sin surface',
      ),
    );
    final ViewerController controller = ViewerController(channel: channel);

    await controller.initialize(
      widthPx: 1080,
      heightPx: 1920,
      clearColor: const Color(bigArgb),
    );
    final bool switched = await controller.switchTextureSource(
      'surfaceTexture',
    );

    expect(switched, isFalse);
    expect(controller.textureId, 7);
    expect(controller.status, isNot(ViewerStatus.error));
    expect(controller.probeMessage, contains('sin surface'));
  });

  test('un modelo se puede cargar desde una URI', () async {
    final _FakeChannel channel = _FakeChannel();
    channel.loadResult = const ViewerLoadResult(
      heavyModel: true,
      warning: 'Modelo pesado',
      fileSizeBytes: 200,
      triangles: 300,
    );
    final ViewerController controller = ViewerController(channel: channel);

    await controller.initialize(
      widthPx: 800,
      heightPx: 600,
      clearColor: const Color(bigArgb),
    );
    await controller.loadSource(
      const FileSource(uri: 'content://doc/1', name: 'duck.glb'),
    );

    expect(controller.isModelReady, isTrue);
    expect(controller.loadWarning, 'Modelo pesado');
    expect(channel.calls, contains('loadModelUri:content://doc/1'));
  });

  test('el controlador reenvia la calidad al canal nativo', () async {
    final _FakeChannel channel = _FakeChannel();
    final ViewerController controller = ViewerController(channel: channel);
    await controller.initialize(
      widthPx: 800,
      heightPx: 600,
      clearColor: const Color(bigArgb),
    );

    expect(await controller.setQualityPreset('saving'), isTrue);
    expect(channel.lastQualityPreset, 'saving');
  });

  test('el controlador reenvia ajustes de escena al canal nativo', () async {
    final _FakeChannel channel = _FakeChannel();
    final ViewerController controller = ViewerController(channel: channel);
    await controller.initialize(
      widthPx: 800,
      heightPx: 600,
      clearColor: const Color(bigArgb),
    );

    expect(
      await controller.setLighting(
        preset: 'front',
        intensityMultiplier: 1.4,
        environmentRotationDegrees: 135,
      ),
      isTrue,
    );
    expect(await controller.setVisualMode('clay'), isTrue);
    expect(channel.lastLightingPreset, 'front');
    expect(channel.lastLightingIntensity, 1.4);
    expect(channel.lastEnvironmentRotation, 135);
    expect(channel.lastVisualMode, 'clay');
    expect(channel.calls, containsAll(<String>['setLighting', 'setVisualMode']));
  });

  test('el controlador reenvia el foco fisico del gesto al canal', () async {
    final _FakeChannel channel = _FakeChannel();
    final ViewerController controller = ViewerController(channel: channel);
    await controller.initialize(
      widthPx: 800,
      heightPx: 600,
      clearColor: const Color(bigArgb),
    );

    await controller.cameraGesture(
      orbitDx: 0,
      orbitDy: 0,
      panDx: 0,
      panDy: 0,
      zoomFactor: 1.2,
      focalX: 314,
      focalY: 207,
    );

    expect(channel.lastFocalX, 314);
    expect(channel.lastFocalY, 207);
  });

  test('una carga vieja no pisa el resultado de la nueva', () async {
    final _FakeChannel channel = _FakeChannel();
    final ViewerController controller = ViewerController(channel: channel);
    await controller.initialize(
      widthPx: 800,
      heightPx: 600,
      clearColor: const Color(bigArgb),
    );

    final Completer<void> gate = Completer<void>();
    channel.loadGate = gate;
    final Future<void> first = controller.loadSource(
      const FileSource(uri: 'content://doc/1', name: 'uno.glb'),
    );
    channel.loadGate = null;
    channel.uriError = const FilamentException(
      ViewerErrorCodes.notGlb,
      'no es glb',
    );
    await controller.loadSource(
      const FileSource(uri: 'content://doc/2', name: 'dos.glb'),
    );

    expect(controller.status, ViewerStatus.error);
    expect(controller.errorCode, ViewerErrorCodes.notGlb);

    // La primera carga termina despues y no cambia nada.
    gate.complete();
    await first;
    expect(controller.status, ViewerStatus.error);
    expect(controller.errorCode, ViewerErrorCodes.notGlb);
  });

  test('reintentar vuelve a pedir el mismo origen', () async {
    final _FakeChannel channel = _FakeChannel();
    final ViewerController controller = ViewerController(channel: channel);
    await controller.initialize(
      widthPx: 800,
      heightPx: 600,
      clearColor: const Color(bigArgb),
    );

    channel.uriError = const FilamentException(
      ViewerErrorCodes.truncated,
      'corto',
    );
    await controller.loadSource(
      const FileSource(uri: 'content://doc/9', name: 'roto.glb'),
    );
    expect(controller.status, ViewerStatus.error);

    channel.uriError = null;
    await controller.reload();

    expect(controller.status, ViewerStatus.ready);
    expect(channel.uriCalls, 2);
  });

  test('el panel de diagnostico lee el estado nativo', () async {
    final _FakeChannel channel = _FakeChannel();
    final ViewerController controller = ViewerController(channel: channel);
    int controllerNotifications = 0;
    int diagnosticsNotifications = 0;
    controller.addListener(() => controllerNotifications++);
    controller.diagnosticsListenable.addListener(
      () => diagnosticsNotifications++,
    );

    await controller.initialize(
      widthPx: 1080,
      heightPx: 1920,
      clearColor: const Color(bigArgb),
    );
    controllerNotifications = 0;
    await controller.refreshDiagnostics();

    final ViewerDiagnostics? data = controller.diagnostics;
    expect(data, isNotNull);
    expect(data!.filamentVersion, '1.81.2');
    expect(data.backend, 'OPENGL');
    expect(data.widthPx, 1080);
    expect(data.frames, 12);
    expect(data.modelLoaded, isTrue);
    expect(controllerNotifications, 0);
    expect(diagnosticsNotifications, 1);
    expect(controller.diagnosticsListenable.value, same(data));
    controller.dispose();
  });
}
