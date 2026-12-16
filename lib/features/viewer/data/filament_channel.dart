import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'picked_file.dart';
import 'viewer_animation.dart';
import 'model_info.dart';
import 'piece_info.dart';

/// Codigos de error que envia el lado nativo. Deben coincidir con
/// `ViewerErrorCodes.kt`.
abstract final class ViewerErrorCodes {
  static const String loadFailed = 'load_failed';
  static const String unsupportedExtension = 'unsupported_extension';
  static const String outOfMemory = 'out_of_memory';
  static const String engineError = 'engine_error';
  static const String loadCancelled = 'load_cancelled';
  static const String invalidArgs = 'invalid_args';
  static const String pieceFailed = 'piece_failed';

  // Validacion del contenedor GLB y lectura del archivo.
  static const String notGlb = 'not_glb';
  static const String unsupportedVersion = 'unsupported_version';
  static const String truncated = 'truncated';
  static const String tooLarge = 'too_large';
  static const String readFailed = 'read_failed';
  static const String modelInfoFailed = 'model_info_failed';
  static const String captureFailed = 'capture_failed';
  static const String thumbnailFailed = 'thumbnail_failed';
  static const String appInfoFailed = 'app_info_failed';
  static const String repositoryFailed = 'repository_failed';
}

/// Error del visor nativo con un codigo estable y un mensaje legible.
class FilamentException implements Exception {
  const FilamentException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'FilamentException($code): $message';
}

class ViewerLoadResult {
  const ViewerLoadResult({
    this.heavyModel = false,
    this.warning,
    this.fileSizeBytes = 0,
    this.triangles = 0,
  });

  factory ViewerLoadResult.fromValue(Object? value) {
    if (value == null) return const ViewerLoadResult();
    if (value is! Map<Object?, Object?> ||
        value['heavyModel'] is! bool ||
        value['fileSizeBytes'] is! num ||
        value['triangles'] is! num ||
        (value['warning'] != null && value['warning'] is! String)) {
      throw const FormatException('El resultado de carga del modelo no es válido.');
    }
    final Object? rawWarning = value['warning'];
    final String? warning = rawWarning is String && rawWarning.trim().isNotEmpty
        ? rawWarning.trim()
        : null;
    return ViewerLoadResult(
      heavyModel: value['heavyModel']! as bool,
      warning: warning,
      fileSizeBytes: (value['fileSizeBytes']! as num).toInt(),
      triangles: (value['triangles']! as num).toInt(),
    );
  }

  final bool heavyModel;
  final String? warning;
  final int fileSizeBytes;
  final int triangles;
}

class AppBuildInfo {
  const AppBuildInfo({required this.versionName, required this.buildNumber});

  factory AppBuildInfo.fromValue(Object? value) {
    if (value is! Map<Object?, Object?> ||
        value['versionName'] is! String ||
        value['buildNumber'] is! num) {
      throw const FormatException('Los metadatos de la app no son válidos.');
    }
    final num buildNumber = value['buildNumber']! as num;
    if (!buildNumber.isFinite || buildNumber < 0) {
      throw const FormatException('El número de compilación no es válido.');
    }
    return AppBuildInfo(
      versionName: (value['versionName']! as String).trim(),
      buildNumber: buildNumber.toInt(),
    );
  }

  final String versionName;
  final int buildNumber;
}

class ThumbnailCacheStats {
  const ThumbnailCacheStats({required this.count, required this.bytes});

  factory ThumbnailCacheStats.fromValue(Object? value) {
    if (value is! Map<Object?, Object?> ||
        value['count'] is! num ||
        value['bytes'] is! num) {
      throw const FormatException('Las estadísticas de miniaturas no son válidas.');
    }
    final num count = value['count']! as num;
    final num bytes = value['bytes']! as num;
    if (!count.isFinite || !bytes.isFinite || count < 0 || bytes < 0) {
      throw const FormatException('Las estadísticas de miniaturas son inválidas.');
    }
    return ThumbnailCacheStats(count: count.toInt(), bytes: bytes.toInt());
  }

  final int count;
  final int bytes;
}

/// Estado interno del visor nativo. Se usa solo en el panel de diagnostico
/// temporal de la pantalla "Viewer Test".
class ViewerDiagnostics {
  const ViewerDiagnostics({
    this.viewerCreated = false,
    this.filamentVersion = '—',
    this.backend = '—',
    this.gpu = '—',
    this.widthPx = 0,
    this.heightPx = 0,
    this.viewport = '—',
    this.frames = 0,
    this.beginFrameTrue = 0,
    this.beginFrameFalse = 0,
    this.modelLoaded = false,
    this.iblLoaded = false,
    this.iblEnabled = true,
    this.msaa = false,
    this.autoRotate = false,
    this.clearColorArgb = 0,
    this.lastError,
    this.entities = 0,
    this.renderables = 0,
    this.sceneEntities = 0,
    this.renderableDetail,
    this.materialCount = 0,
    this.boxBefore,
    this.boxAfter,
    this.transformApplied = false,
    this.boundsVisible = false,
    this.boundsError,
    this.dimensionX,
    this.dimensionY,
    this.dimensionZ,
    this.loadProgress = 0,
    this.camera = '—',
    this.cameraDistance = 0,
    this.nearPlane = 0,
    this.farPlane = 0,
    this.fovDegrees = 0,
    this.aspect = 0,
    this.lightCount = 0,
    this.sunIntensity = 0,
    this.cullingDisabled = false,
    this.iblMode = '—',
    this.iblIntensity = 0,
    this.iblError,
    this.surfaceSource = '—',
    this.pixelMeasured = false,
    this.pixelTotal = 0,
    this.pixelDifferent = 0,
    this.pixelCenterHex = '—',
    this.pixelAverageHex = '—',
    this.pixelBackgroundHex = '—',
    this.pixelError,
    this.backgroundMode = 'transparent',
    this.backgroundRequestedMode = 'transparent',
    this.backgroundFallbackReason,
    this.backgroundReadHex = '—',
    this.backgroundReadAlpha = -1,
    this.cameraInputEventsPerSecond = 0,
    this.gestureFramesPerSecond = 0,
    this.frameTimeAverageMs = 0,
    this.frameTimeP95Ms = 0,
    this.idleFrameCallbacks = 0,
    this.modelLoadTimeMs = 0,
    this.nativeHeapAllocatedBytes = 0,
    this.qualityPreset = 'auto',
    this.qualityScale = 1,
    this.heavyModel = false,
    this.modelFileSizeBytes = 0,
    this.modelTriangles = 0,
  });

  factory ViewerDiagnostics.fromMap(Map<Object?, Object?> map) {
    return ViewerDiagnostics(
      viewerCreated: _bool(map['viewerCreated']),
      filamentVersion: _text(map['filamentVersion'], '—'),
      backend: _text(map['backend'], '—'),
      gpu: _text(map['gpu'], '—'),
      widthPx: _int(map['widthPx']),
      heightPx: _int(map['heightPx']),
      viewport: _text(map['viewport'], '—'),
      frames: _int(map['frames']),
      beginFrameTrue: _int(map['beginFrameTrue']),
      beginFrameFalse: _int(map['beginFrameFalse']),
      modelLoaded: _bool(map['modelLoaded']),
      iblLoaded: _bool(map['iblLoaded']),
      iblEnabled: map['iblEnabled'] is bool ? map['iblEnabled']! as bool : true,
      msaa: _bool(map['msaa']),
      autoRotate: _bool(map['autoRotate']),
      clearColorArgb: _int(map['clearColorArgb']),
      lastError: _nullableText(map['lastError']),
      entities: _int(map['entities']),
      renderables: _int(map['renderables']),
      sceneEntities: _int(map['sceneEntities']),
      renderableDetail: _nullableText(map['renderableDetail']),
      materialCount: _int(map['materialCount']),
      boxBefore: _nullableText(map['boxBefore']),
      boxAfter: _nullableText(map['boxAfter']),
      transformApplied: _bool(map['transformApplied']),
      boundsVisible: _bool(map['boundsVisible']),
      boundsError: _nullableText(map['boundsError']),
      dimensionX: _nullableDouble(map['dimensionX']),
      dimensionY: _nullableDouble(map['dimensionY']),
      dimensionZ: _nullableDouble(map['dimensionZ']),
      loadProgress: _double(map['loadProgress']),
      camera: _text(map['camera'], '—'),
      cameraDistance: _double(map['cameraDistance']),
      nearPlane: _double(map['nearPlane']),
      farPlane: _double(map['farPlane']),
      fovDegrees: _double(map['fovDegrees']),
      aspect: _double(map['aspect']),
      lightCount: _int(map['lightCount']),
      sunIntensity: _double(map['sunIntensity']),
      cullingDisabled: _bool(map['cullingDisabled']),
      iblMode: _text(map['iblMode'], '—'),
      iblIntensity: _double(map['iblIntensity']),
      iblError: _nullableText(map['iblError']),
      surfaceSource: _text(map['surfaceSource'], '—'),
      pixelMeasured: _bool(map['pixelMeasured']),
      pixelTotal: _int(map['pixelTotal']),
      pixelDifferent: _int(map['pixelDifferent']),
      pixelCenterHex: _text(map['pixelCenterHex'], '—'),
      pixelAverageHex: _text(map['pixelAverageHex'], '—'),
      pixelBackgroundHex: _text(map['pixelBackgroundHex'], '—'),
      pixelError: _nullableText(map['pixelError']),
      backgroundMode: _text(map['backgroundMode'], 'transparent'),
      backgroundRequestedMode: _text(
        map['backgroundRequestedMode'],
        'transparent',
      ),
      backgroundFallbackReason: _nullableText(map['backgroundFallbackReason']),
      backgroundReadHex: _text(map['backgroundReadHex'], '—'),
      backgroundReadAlpha: _int(map['backgroundReadAlpha'], fallback: -1),
      cameraInputEventsPerSecond: _int(map['cameraInputEventsPerSecond']),
      gestureFramesPerSecond: _int(map['gestureFramesPerSecond']),
      frameTimeAverageMs: _double(map['frameTimeAverageMs']),
      frameTimeP95Ms: _double(map['frameTimeP95Ms']),
      idleFrameCallbacks: _int(map['idleFrameCallbacks']),
      modelLoadTimeMs: _int(map['modelLoadTimeMs']),
      nativeHeapAllocatedBytes: _int(map['nativeHeapAllocatedBytes']),
      qualityPreset: _text(map['qualityPreset'], 'auto'),
      qualityScale: _double(map['qualityScale'], fallback: 1),
      heavyModel: _bool(map['heavyModel']),
      modelFileSizeBytes: _int(map['modelFileSizeBytes']),
      modelTriangles: _int(map['modelTriangles']),
    );
  }

  final bool viewerCreated;
  final String filamentVersion;
  final String backend;

  /// GPU y version de OpenGL ES leidas de un contexto EGL temporal.
  final String gpu;
  final int widthPx;
  final int heightPx;

  /// Viewport de Filament: origen y tamano en pixeles.
  final String viewport;
  final int frames;

  /// Frames en los que renderer.beginFrame devolvio true.
  final int beginFrameTrue;

  /// Frames en los que renderer.beginFrame devolvio false.
  final int beginFrameFalse;
  final bool modelLoaded;
  final bool iblLoaded;

  /// El IBL esta aplicado a la escena (se puede apagar con la prueba).
  final bool iblEnabled;
  final bool msaa;
  final bool autoRotate;
  final int clearColorArgb;
  final String? lastError;

  /// Entidades del asset y renderables que contiene.
  final int entities;
  final int renderables;
  final int sceneEntities;

  /// Datos por renderable: capa, culling, primitivas y material.
  final String? renderableDetail;
  final int materialCount;

  /// Caja del modelo antes y despues del escalado de encuadre.
  final String? boxBefore;
  final String? boxAfter;
  final bool transformApplied;
  final bool boundsVisible;
  final String? boundsError;
  final double? dimensionX;
  final double? dimensionY;
  final double? dimensionZ;
  final double loadProgress;

  /// Camara: ojo, objetivo, distancia, planos y campo de vision.
  final String camera;
  final double cameraDistance;
  final double nearPlane;
  final double farPlane;
  final double fovDegrees;
  final double aspect;

  final int lightCount;
  final double sunIntensity;

  /// El culling esta apagado en todos los renderables.
  final bool cullingDisabled;
  final String iblMode;
  final double iblIntensity;
  final String? iblError;

  /// Origen de la superficie: "producer" o "surfaceTexture".
  final String surfaceSource;

  /// Medicion de pixeles del ultimo frame leido.
  final bool pixelMeasured;
  final int pixelTotal;
  final int pixelDifferent;
  final String pixelCenterHex;
  final String pixelAverageHex;
  final String pixelBackgroundHex;
  final String? pixelError;
  final String backgroundMode;
  final String backgroundRequestedMode;
  final String? backgroundFallbackReason;
  final String backgroundReadHex;
  final int backgroundReadAlpha;
  final int cameraInputEventsPerSecond;
  final int gestureFramesPerSecond;
  final double frameTimeAverageMs;
  final double frameTimeP95Ms;
  final int idleFrameCallbacks;
  final int modelLoadTimeMs;
  final int nativeHeapAllocatedBytes;
  final String qualityPreset;
  final double qualityScale;
  final bool heavyModel;
  final int modelFileSizeBytes;
  final int modelTriangles;

  /// Color de limpieza que recibio el lado nativo, como #AARRGGBB.
  String get clearColorHex =>
      '#${clearColorArgb.toUnsigned(32).toRadixString(16).padLeft(8, '0').toUpperCase()}';

  String get requestedBackgroundHex => '#${clearColorHex.substring(3)}';

  static bool _bool(Object? value) => value is bool && value;

  static int _int(Object? value, {int fallback = 0}) =>
      value is num ? value.toInt() : fallback;

  static double _double(Object? value, {double fallback = 0}) =>
      value is num ? value.toDouble() : fallback;
  static double? _nullableDouble(Object? value) =>
      value is num ? value.toDouble() : null;

  static String _text(Object? value, String fallback) {
    final String? text = _nullableText(value);
    return text ?? fallback;
  }

  static String? _nullableText(Object? value) {
    if (value is! String) return null;
    final String trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

class CapturedFrame {
  const CapturedFrame({
    required this.width,
    required this.height,
    required this.rgba,
    required this.modelPixelCount,
    this.capturedFromSurface = false,
  });

  final int width;
  final int height;
  final Uint8List rgba;
  final int modelPixelCount;
  final bool capturedFromSurface;
}

class ScreenshotReceipt {
  const ScreenshotReceipt({
    required this.fileName,
    required this.shareToken,
    required this.savedToPictures,
    this.mediaUri,
  });

  final String fileName;
  final String shareToken;
  final bool savedToPictures;
  final String? mediaUri;
}

/// Envoltura tipada del MethodChannel "glbvisor/viewer".
class FilamentChannel {
  const FilamentChannel();

  static const MethodChannel _channel = MethodChannel('glbvisor/viewer');

  /// La app ya estaba abierta y otra app pidio abrir un .glb.
  static void setFileOpenedHandler(
    Future<Object?> Function(MethodCall call)? handler,
  ) {
    _channel.setMethodCallHandler(handler);
  }

  /// Abre el selector del sistema. Devuelve null si el usuario cancela.
  Future<PickedFile?> pickFile() async {
    final Object? raw = await _invokeRaw('pickFile');
    return PickedFile.fromMap(raw);
  }

  /// Archivo con el que arranco la app ("Abrir con..." en frio).
  Future<PickedFile?> getInitialFile() async {
    final Object? raw = await _invokeRaw('getInitialFile');
    return PickedFile.fromMap(raw);
  }

  /// Carga un GLB del telefono. Los bytes no pasan por el canal.
  Future<ViewerLoadResult> loadModelUri(String uri, {String? name}) async {
    final Object? result = await _invokeRaw('loadModelUri', <String, Object?>{
      'uri': uri,
      if (name != null) 'name': name,
    });
    try {
      return ViewerLoadResult.fromValue(result);
    } on FormatException catch (error) {
      throw FilamentException(
        ViewerErrorCodes.loadFailed,
        'La respuesta de carga del modelo no es válida: ${error.message}',
      );
    }
  }

  Future<ModelInfo> modelInfo() async {
    final Object? raw = await _invoke<Object?>('modelInfo');
    try {
      return ModelInfo.fromMap(raw);
    } on FormatException catch (error) {
      throw FilamentException(
        ViewerErrorCodes.modelInfoFailed,
        'La información recibida del modelo no es válida: ${error.message}',
      );
    }
  }

  Future<CapturedFrame> capturePixels() async {
    final Map<Object?, Object?>? raw = await _invoke<Map<Object?, Object?>>(
      'capturePixels',
    );
    if (raw == null ||
        raw['width'] is! num ||
        raw['height'] is! num ||
        raw['modelPixelCount'] is! num ||
        raw['rgba'] is! Uint8List) {
      throw const FilamentException(
        ViewerErrorCodes.captureFailed,
        'La lectura de píxeles del visor no es válida.',
      );
    }
    final int width = (raw['width']! as num).toInt();
    final int height = (raw['height']! as num).toInt();
    final Uint8List rgba = raw['rgba']! as Uint8List;
    if (width <= 0 ||
        height <= 0 ||
        rgba.length != width * height * 4) {
      throw const FilamentException(
        ViewerErrorCodes.captureFailed,
        'El tamaño de la lectura de píxeles no coincide.',
      );
    }
    return CapturedFrame(
      width: width,
      height: height,
      rgba: rgba,
      modelPixelCount: (raw['modelPixelCount']! as num).toInt(),
      capturedFromSurface: raw['capturedFromSurface'] == true,
    );
  }

  Future<ScreenshotReceipt> saveScreenshot({
    required Uint8List png,
    required String fileName,
  }) async {
    final Map<Object?, Object?>? raw = await _invoke<Map<Object?, Object?>>(
      'saveScreenshot',
      <String, Object?>{'png': png, 'fileName': fileName},
    );
    if (raw == null ||
        raw['fileName'] is! String ||
        raw['shareToken'] is! String ||
        raw['savedToPictures'] is! bool) {
      throw const FilamentException(
        ViewerErrorCodes.captureFailed,
        'El sistema no devolvió el resultado del guardado.',
      );
    }
    return ScreenshotReceipt(
      fileName: raw['fileName']! as String,
      shareToken: raw['shareToken']! as String,
      savedToPictures: raw['savedToPictures']! as bool,
      mediaUri: raw['mediaUri'] is String ? raw['mediaUri']! as String : null,
    );
  }

  Future<void> shareScreenshot(String shareToken) {
    return _invoke<void>(
      'shareScreenshot',
      <String, Object?>{'shareToken': shareToken},
    );
  }

  Future<String> saveThumbnail({
    required Uint8List png,
    required String uri,
  }) async {
    final String? path = await _invoke<String>(
      'saveThumbnail',
      <String, Object?>{'png': png, 'uri': uri},
    );
    if (path == null || path.isEmpty) {
      throw const FilamentException(
        ViewerErrorCodes.thumbnailFailed,
        'El sistema no devolvió la ruta de la miniatura.',
      );
    }
    return path;
  }

  Future<void> deleteThumbnail(String uri) {
    return _invoke<void>(
      'deleteThumbnail',
      <String, Object?>{'uri': uri},
    );
  }

  Future<void> clearThumbnails() => _invoke<void>('clearThumbnails');

  Future<ThumbnailCacheStats> thumbnailStats() async {
    final Object? raw = await _invokeRaw('getThumbnailStats');
    try {
      return ThumbnailCacheStats.fromValue(raw);
    } on FormatException catch (error) {
      throw FilamentException(
        ViewerErrorCodes.thumbnailFailed,
        'La respuesta de miniaturas no es válida: ${error.message}',
      );
    }
  }

  Future<AppBuildInfo> appBuildInfo() async {
    final Object? raw = await _invokeRaw('getAppInfo');
    try {
      return AppBuildInfo.fromValue(raw);
    } on FormatException catch (error) {
      throw FilamentException(
        ViewerErrorCodes.appInfoFailed,
        'La información de versión no es válida: ${error.message}',
      );
    }
  }

  Future<void> openRepository() => _invoke<void>('openRepository');

  Future<int> createViewer({
    required int widthPx,
    required int heightPx,
    required int clearColorArgb,
    String backgroundMode = 'transparent',
    bool msaa = true,
  }) async {
    final int? id = await _invoke<int>('createViewer', <String, Object?>{
      'widthPx': widthPx,
      'heightPx': heightPx,
      'clearColorArgb': clearColorArgb,
      'backgroundMode': backgroundMode,
      'msaa': msaa,
    });
    if (id == null) {
      throw const FilamentException(
        ViewerErrorCodes.engineError,
        'El visor no devolvio un textureId.',
      );
    }
    return id;
  }

  Future<void> resize({required int widthPx, required int heightPx}) {
    return _invoke<void>('resize', <String, Object?>{
      'widthPx': widthPx,
      'heightPx': heightPx,
    });
  }

  Future<ViewerLoadResult> loadModelAsset(String assetPath) async {
    final Object? result = await _invokeRaw('loadModelAsset', <String, Object?>{
      'assetPath': assetPath,
    });
    try {
      return ViewerLoadResult.fromValue(result);
    } on FormatException catch (error) {
      throw FilamentException(
        ViewerErrorCodes.loadFailed,
        'La respuesta de carga del modelo no es válida: ${error.message}',
      );
    }
  }

  Future<void> setAutoRotate(bool enabled) {
    return _invoke<void>('setAutoRotate', <String, Object?>{
      'enabled': enabled,
    });
  }

  Future<void> setQualityPreset(String preset) {
    return _invoke<void>(
      'setQualityPreset',
      <String, Object?>{'preset': preset},
    );
  }

  Future<void> setMsaaEnabled(bool enabled) {
    return _invoke<void>('setMsaaEnabled', <String, Object?>{
      'enabled': enabled,
    });
  }

  Future<ViewerAnimationInfo> animationInfo() async {
    final Map<Object?, Object?>? raw = await _invoke<Map<Object?, Object?>>(
      'animationInfo',
    );
    if (raw == null) {
      throw const FilamentException(
        ViewerErrorCodes.engineError,
        'El visor no devolvió el estado de animación.',
      );
    }
    try {
      return ViewerAnimationInfo.fromMap(raw);
    } on FormatException catch (error) {
      throw FilamentException(
        ViewerErrorCodes.engineError,
        'El estado de animación del visor no es válido: ${error.message}',
      );
    }
  }

  Future<void> playAnimation(int index) {
    return _invoke<void>('playAnimation', <String, Object?>{'index': index});
  }

  Future<void> pauseAnimation() => _invoke<void>('pauseAnimation');

  Future<void> seekAnimation(double time) {
    return _invoke<void>('seekAnimation', <String, Object?>{'time': time});
  }

  Future<void> setAnimationSpeed(double speed) {
    return _invoke<void>(
      'setAnimationSpeed',
      <String, Object?>{'speed': speed},
    );
  }

  Future<void> setAnimationLoop(bool enabled) {
    return _invoke<void>(
      'setAnimationLoop',
      <String, Object?>{'enabled': enabled},
    );
  }

  Future<void> setClearColor(int argb) {
    return _invoke<void>('setClearColor', <String, Object?>{'argb': argb});
  }

  Future<void> setBackgroundMode(String mode) {
    return _invoke<void>('setBackgroundMode', <String, Object?>{'mode': mode});
  }

  Future<void> setLighting({
    required String preset,
    required double intensityMultiplier,
    required double environmentRotationDegrees,
  }) {
    return _invoke<void>('setLighting', <String, Object?>{
      'preset': preset,
      'intensityMultiplier': intensityMultiplier,
      'environmentRotationDegrees': environmentRotationDegrees,
    });
  }

  Future<void> setVisualMode(String mode) {
    return _invoke<void>('setVisualMode', <String, Object?>{'mode': mode});
  }

  Future<void> cameraGesture({
    required double orbitDx,
    required double orbitDy,
    required double panDx,
    required double panDy,
    required double zoomFactor,
    double? focalX,
    double? focalY,
  }) {
    if ((focalX == null) != (focalY == null)) {
      throw ArgumentError('focalX and focalY must be supplied together.');
    }
    final Map<String, Object?> arguments = <String, Object?>{
      'orbitDx': orbitDx,
      'orbitDy': orbitDy,
      'panDx': panDx,
      'panDy': panDy,
      'zoomFactor': zoomFactor,
    };
    if (focalX != null && focalY != null) {
      arguments['focalX'] = focalX;
      arguments['focalY'] = focalY;
    }
    return _invoke<void>('cameraGesture', arguments);
  }

  Future<void> cameraFling({required double vx, required double vy}) {
    return _invoke<void>('cameraFling', <String, Object?>{'vx': vx, 'vy': vy});
  }

  Future<void> cameraTouchDown() => _invoke<void>('cameraTouchDown');

  Future<void> cameraTouchUp() => _invoke<void>('cameraTouchUp');

  Future<void> resetCamera({required bool animated}) {
    return _invoke<void>('resetCamera', <String, Object?>{
      'animated': animated,
    });
  }

  Future<void> setBoundsVisible(bool visible) {
    return _invoke<void>(
      'setBoundsVisible',
      <String, Object?>{'visible': visible},
    );
  }

  Future<void> setViewPreset(String preset) {
    return _invoke<void>(
      'setViewPreset',
      <String, Object?>{'preset': preset},
    );
  }

  Future<PieceSnapshot> listPieces() => _pieceSnapshot('listPieces');

  Future<String?> pickPiece({required int x, required int y}) async {
    final Object? raw = await _invokeRaw(
      'pickPiece',
      <String, Object?>{'x': x, 'y': y},
    );
    if (raw == null) return null;
    if (raw is String) return raw;
    throw const FilamentException(
      ViewerErrorCodes.pieceFailed,
      'La respuesta de selección de pieza no es válida.',
    );
  }

  Future<PieceSnapshot> selectPiece(String? id) =>
      _pieceSnapshot('selectPiece', <String, Object?>{'id': id});

  Future<PieceSnapshot> setPieceVisible({
    required String id,
    required bool visible,
  }) {
    return _pieceSnapshot('setPieceVisible', <String, Object?>{
      'id': id,
      'visible': visible,
    });
  }

  Future<PieceSnapshot> isolatePiece(String id) =>
      _pieceSnapshot('isolatePiece', <String, Object?>{'id': id});

  Future<PieceSnapshot> clearIsolation() => _pieceSnapshot('clearIsolation');

  Future<PieceSnapshot> focusPiece(String id) =>
      _pieceSnapshot('focusPiece', <String, Object?>{'id': id});

  Future<PieceSnapshot> restoreCamera() => _pieceSnapshot('restoreCamera');

  Future<PieceInfo> getPieceInfo(String id) async {
    final Object? raw = await _invokeRaw(
      'getPieceInfo',
      <String, Object?>{'id': id},
    );
    if (raw is! Map) {
      throw const FilamentException(
        ViewerErrorCodes.pieceFailed,
        'El visor no devolvió información válida de la pieza.',
      );
    }
    try {
      return PieceInfo.fromMap(Map<Object?, Object?>.from(raw));
    } on FormatException catch (error) {
      throw FilamentException(
        ViewerErrorCodes.pieceFailed,
        'La información de la pieza no es válida: ${error.message}',
      );
    }
  }

  Future<PieceSnapshot> resetPieces() => _pieceSnapshot('resetPieces');

  Future<PieceSnapshot> _pieceSnapshot(
    String method, [
    Map<String, Object?>? arguments,
  ]) async {
    final Object? raw = await _invokeRaw(method, arguments);
    if (raw is! Map) {
      throw const FilamentException(
        ViewerErrorCodes.pieceFailed,
        'El visor no devolvió un estado de piezas válido.',
      );
    }
    try {
      return PieceSnapshot.fromMap(Map<Object?, Object?>.from(raw));
    } on FormatException catch (error) {
      throw FilamentException(
        ViewerErrorCodes.pieceFailed,
        'El estado de piezas no es válido: ${error.message}',
      );
    }
  }

  /// Cambia el origen de la superficie nativa y devuelve el nuevo textureId.
  Future<int> setTextureSource(String source) async {
    final int? id = await _invoke<int>('setTextureSource', <String, Object?>{
      'source': source,
    });
    if (id == null) {
      throw const FilamentException(
        ViewerErrorCodes.engineError,
        'El visor no devolvio un textureId al cambiar la textura.',
      );
    }
    return id;
  }

  /// Pide al visor que lea el frame y cuente los pixeles que no son fondo.
  Future<void> measurePixels() {
    return _invoke<void>('measurePixels');
  }

  /// Prueba de aislamiento: "culling", "sun" o "ibl".
  Future<void> probeToggle(String probe) {
    return _invoke<void>('probeToggle', <String, Object?>{'probe': probe});
  }

  Future<ViewerDiagnostics> getDiagnostics() async {
    final Map<Object?, Object?>? raw = await _invoke<Map<Object?, Object?>>(
      'getDiagnostics',
    );
    return ViewerDiagnostics.fromMap(raw ?? const <Object?, Object?>{});
  }

  /// Libera el permiso persistente de una URI (si lo habia).
  Future<void> releaseUri(String uri) {
    return _invoke<void>('releaseUri', <String, Object?>{'uri': uri});
  }

  /// Comprueba rapidamente si el archivo sigue accesible.
  Future<bool> checkUri(String uri) async {
    final bool? result = await _invoke<bool>('checkUri', <String, Object?>{
      'uri': uri,
    });
    return result ?? false;
  }

  Future<void> dispose() {
    return _invoke<void>('dispose');
  }

  Future<T?> _invoke<T>(
    String method, [
    Map<String, Object?>? arguments,
  ]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (error) {
      throw FilamentException(error.code, error.message ?? 'Sin detalle.');
    } on MissingPluginException {
      throw const FilamentException(
        ViewerErrorCodes.engineError,
        'El visor nativo no esta disponible en esta compilacion.',
      );
    } on TypeError catch (error) {
      throw FilamentException(
        ViewerErrorCodes.engineError,
        'Respuesta inesperada del visor nativo: $error',
      );
    }
  }

  Future<Object?> _invokeRaw(
    String method, [
    Map<String, Object?>? arguments,
  ]) async {
    try {
      return await _channel.invokeMethod<Object?>(method, arguments);
    } on PlatformException catch (error) {
      throw FilamentException(error.code, error.message ?? 'Sin detalle.');
    } on MissingPluginException {
      throw const FilamentException(
        ViewerErrorCodes.engineError,
        'El visor nativo no esta disponible en esta compilacion.',
      );
    } on TypeError catch (error) {
      throw FilamentException(
        ViewerErrorCodes.engineError,
        'Respuesta inesperada del visor nativo: $error',
      );
    }
  }
}
