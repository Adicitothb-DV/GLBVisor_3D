import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'data/filament_channel.dart';
import 'data/viewer_animation.dart';
import 'data/model_info.dart';
import 'data/piece_info.dart';
import 'data/viewer_source.dart';

enum ViewerStatus { idle, creating, loading, ready, error }

/// Estado del visor 3D. ChangeNotifier simple, sin librerias de estado.
///
/// Las ordenes que necesitan el visor creado (resize, loadModel, setAutoRotate,
/// setClearColor) se ignoran si no hay visor o si el visor fallo. Asi no se
/// reemplaza el error original por un segundo error confuso.
class ViewerController extends ChangeNotifier {
  ViewerController({FilamentChannel? channel})
    : _channel = channel ?? const FilamentChannel();

  final FilamentChannel _channel;

  ViewerStatus _status = ViewerStatus.idle;
  int? _textureId;
  String? _errorCode;
  String? _errorMessage;
  bool _autoRotate = false;
  String _backgroundMode = 'transparent';
  bool _disposed = false;
  int? _widthPx;
  int? _heightPx;
  ViewerDiagnostics? _diagnostics;
  final ValueNotifier<ViewerDiagnostics?> diagnosticsListenable =
      ValueNotifier<ViewerDiagnostics?>(null);
  ViewerAnimationInfo? _animationInfo;
  PieceSnapshot? _pieceSnapshot;
  PieceInfo? _selectedPiece;
  String? _pieceError;
  String? _loadWarning;
  int _pieceSnapshotGeneration = -1;
  int _loadingPiecesGeneration = -1;
  int _pieceRequestGeneration = 0;
  int _pieceSelectionGeneration = 0;
  ModelInfo? _modelInfo;
  Future<ModelInfo>? _modelInfoFuture;
  int _modelInfoGeneration = -1;
  String? _probeMessage;
  ViewerSource? _source;
  bool _refreshingAnimationInfo = false;

  /// Cada carga incrementa el contador. Las respuestas de una carga vieja se
  /// descartan cuando el usuario abre otro archivo.
  int _loadGeneration = 0;

  /// Numero de la carga actual (para saber si ya se registro en recientes).
  int get loadGeneration => _loadGeneration;

  ViewerStatus get status => _status;
  int? get textureId => _textureId;
  String? get errorCode => _errorCode;
  String? get errorMessage => _errorMessage;
  bool get autoRotate => _autoRotate;
  String get backgroundMode => _backgroundMode;
  ViewerDiagnostics? get diagnostics => _diagnostics;
  ViewerAnimationInfo? get animationInfo => _animationInfo;
  ModelInfo? get modelInfo => _modelInfo;
  PieceSnapshot? get pieceSnapshot => _pieceSnapshot;
  PieceInfo? get selectedPiece => _selectedPiece;
  String? get pieceError => _pieceError;
  String? get loadWarning => _loadWarning;

  ViewerSource? get source => _source;

  /// Resultado del ultimo cambio de origen de textura (prueba temporal).
  String? get probeMessage => _probeMessage;

  /// La textura nativa existe y el visor no esta en error.
  bool get hasViewer => _textureId != null && _status != ViewerStatus.error;

  /// El modelo termino de cargar sin errores.
  bool get isModelReady => _status == ViewerStatus.ready;

  /// Crea la textura nativa. Si ya existe, solo ajusta el tamano.
  Future<void> initialize({
    required int widthPx,
    required int heightPx,
    required Color clearColor,
    String backgroundMode = 'transparent',
    bool msaa = true,
  }) async {
    if (_disposed) return;
    if (_textureId != null) {
      await resize(widthPx: widthPx, heightPx: heightPx);
      return;
    }
    if (_status == ViewerStatus.creating || _status == ViewerStatus.error) {
      return;
    }

    _widthPx = widthPx;
    _heightPx = heightPx;
    _status = ViewerStatus.creating;
    _clearError();
    _notify();

    try {
      final int id = await _channel.createViewer(
        widthPx: widthPx,
        heightPx: heightPx,
        clearColorArgb: clearColor.toARGB32(),
        backgroundMode: backgroundMode,
        msaa: msaa,
      );
      if (_disposed) return;
      _textureId = id;
      _status = ViewerStatus.idle;
      _notify();
    } on FilamentException catch (error) {
      // Sin visor creado no hay textura que mostrar: se descarta el id.
      _fail(error, dropViewer: true);
    }
  }

  Future<void> resize({required int widthPx, required int heightPx}) async {
    if (_disposed || !hasViewer) return;
    if (_widthPx == widthPx && _heightPx == heightPx) return;
    _widthPx = widthPx;
    _heightPx = heightPx;
    try {
      await _channel.resize(widthPx: widthPx, heightPx: heightPx);
    } on FilamentException catch (error) {
      _fail(error);
    }
  }

  Future<void> loadModel(String assetPath) =>
      loadSource(AssetSource(assetPath));

  ///
  /// Carga un modelo desde cualquier origen. Se permite mientras otra carga
  /// esta en curso: el lado nativo cancela la anterior y aqui se descarta su
  /// respuesta por numero de carga.
  Future<void> loadSource(ViewerSource source) async {
    if (_disposed || _textureId == null) return;
    _source = source;
    final int generation = ++_loadGeneration;
    _animationInfo = null;
    _pieceSnapshot = null;
    _selectedPiece = null;
    _pieceError = null;
    _pieceSnapshotGeneration = -1;
    _loadingPiecesGeneration = -1;
    _pieceRequestGeneration++;
    _pieceSelectionGeneration++;
    _modelInfo = null;
    _modelInfoFuture = null;
    _modelInfoGeneration = generation;
    _loadWarning = null;
    _diagnostics = null;
    diagnosticsListenable.value = null;
    _status = ViewerStatus.loading;
    _clearError();
    _notify();
    try {
      ViewerLoadResult? loadResult;
      if (source is AssetSource) {
        loadResult = await _channel.loadModelAsset(source.assetPath);
      } else if (source is FileSource) {
        loadResult = await _channel.loadModelUri(source.uri, name: source.name);
      }
      if (_disposed || generation != _loadGeneration) return;
      _loadWarning = loadResult?.warning;
      _status = ViewerStatus.ready;
      _notify();
      unawaited(refreshDiagnostics());
    } on FilamentException catch (error) {
      if (_disposed || generation != _loadGeneration) return;
      _fail(error);
    }
  }

  /// Vuelve a cargar el mismo origen ("Reintentar" y "Recargar modelo").
  Future<void> reload() async {
    final ViewerSource? source = _source;
    if (source == null) return;
    await loadSource(source);
  }

  /// Devuelve true si la orden se aplico. Si no hay visor, se ignora y el
  /// interruptor vuelve a su posicion.
  Future<bool> setAutoRotate(bool enabled) async {
    if (_disposed) return false;
    if (!hasViewer) {
      if (_autoRotate) {
        _autoRotate = false;
        _notify();
      }
      return false;
    }
    if (_autoRotate == enabled) return true;
    _autoRotate = enabled;
    _notify();
    try {
      await _channel.setAutoRotate(enabled);
      return true;
    } on FilamentException catch (error) {
      _autoRotate = !enabled;
      _notify();
      _fail(error);
      return false;
    }
  }

  Future<bool> refreshAnimationInfo() async {
    if (_disposed ||
        _textureId == null ||
        !isModelReady ||
        _refreshingAnimationInfo) {
      return false;
    }
    _refreshingAnimationInfo = true;
    final int generation = _loadGeneration;
    try {
      final ViewerAnimationInfo snapshot = await _channel.animationInfo();
      if (_disposed || generation != _loadGeneration || !isModelReady) {
        return false;
      }
      _animationInfo = snapshot;
      _notify();
      return true;
    } on FilamentException catch (error) {
      if (_disposed || generation != _loadGeneration) return false;
      _probeMessage = '${error.code}: ${error.message}';
      _notify();
      return false;
    } finally {
      _refreshingAnimationInfo = false;
    }
  }

  Future<ModelInfo> loadModelInfo() {
    if (_disposed || !isModelReady) {
      return Future<ModelInfo>.error(
        const FilamentException(
          ViewerErrorCodes.modelInfoFailed,
          'El modelo todavía no está listo.',
        ),
      );
    }
    final ModelInfo? cachedInfo = _modelInfo;
    if (cachedInfo != null && _modelInfoGeneration == _loadGeneration) {
      return Future<ModelInfo>.value(cachedInfo);
    }
    final Future<ModelInfo>? current = _modelInfoFuture;
    if (current != null && _modelInfoGeneration == _loadGeneration) {
      return current;
    }

    final int generation = _loadGeneration;
    _modelInfoGeneration = generation;
    late final Future<ModelInfo> tracked;
    tracked = _channel.modelInfo().then((ModelInfo info) {
      if (_disposed || generation != _loadGeneration || !isModelReady) {
        throw const FilamentException(
          ViewerErrorCodes.loadCancelled,
          'La carga del modelo cambió antes de recibir su información.',
        );
      }
      _modelInfo = info;
      return info;
    }).whenComplete(() {
      if (identical(_modelInfoFuture, tracked)) _modelInfoFuture = null;
    });
    _modelInfoFuture = tracked;
    return tracked;
  }

  Future<CapturedFrame> capturePixels() => _channel.capturePixels();

  Future<ScreenshotReceipt> saveScreenshot({
    required Uint8List png,
    required String fileName,
  }) {
    return _channel.saveScreenshot(png: png, fileName: fileName);
  }

  Future<void> shareScreenshot(String shareToken) =>
      _channel.shareScreenshot(shareToken);

  Future<String> saveThumbnail({
    required Uint8List png,
    required String uri,
  }) {
    return _channel.saveThumbnail(png: png, uri: uri);
  }

  Future<void> deleteThumbnail(String uri) => _channel.deleteThumbnail(uri);

  Future<bool> playAnimation(int index) {
    return _animationAction(() => _channel.playAnimation(index));
  }

  Future<bool> pauseAnimation() =>
      _animationAction(_channel.pauseAnimation);

  Future<bool> seekAnimation(double time) =>
      _animationAction(() => _channel.seekAnimation(time));

  Future<bool> setAnimationSpeed(double speed) =>
      _animationAction(() => _channel.setAnimationSpeed(speed));

  Future<bool> setAnimationLoop(bool enabled) =>
      _animationAction(() => _channel.setAnimationLoop(enabled));

  Future<bool> _animationAction(Future<void> Function() action) async {
    if (_disposed || !isModelReady) return false;
    try {
      await action();
      _probeMessage = null;
      return true;
    } on FilamentException catch (error) {
      _probeMessage = '${error.code}: ${error.message}';
      _notify();
      return false;
    }
  }

  ///
  /// Cambia el origen de la superficie nativa ("producer" o "surfaceTexture").
  /// Si falla, la textura anterior sigue en pantalla y el motivo queda en
  /// [probeMessage]. Devuelve true si el cambio se aplico.
  Future<bool> switchTextureSource(String source) async {
    if (_disposed || !hasViewer || _status == ViewerStatus.loading) {
      return false;
    }
    try {
      final int id = await _channel.setTextureSource(source);
      if (_disposed) return false;
      _textureId = id;
      _probeMessage = 'Textura: $source';
      _notify();
      unawaited(refreshDiagnostics());
      return true;
    } on FilamentException catch (error) {
      _probeMessage = '${error.code}: ${error.message}';
      _notify();
      return false;
    }
  }

  /// Pide la lectura de pixeles del visor y espera a que la publique.
  Future<void> measurePixels() async {
    if (_disposed || !hasViewer) return;
    _probeMessage = 'Midiendo píxeles…';
    _notify();
    try {
      await _channel.measurePixels();
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (_disposed) return;
      _probeMessage = null;
      await refreshDiagnostics();
    } on FilamentException catch (error) {
      _probeMessage = '${error.code}: ${error.message}';
      _notify();
    }
  }

  /// Aplica una prueba de aislamiento ("culling", "sun" o "ibl").
  Future<void> toggleProbe(String probe) async {
    if (_disposed || !hasViewer) return;
    try {
      await _channel.probeToggle(probe);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (_disposed) return;
      await refreshDiagnostics();
    } on FilamentException catch (error) {
      _probeMessage = '${error.code}: ${error.message}';
      _notify();
    }
  }

  Future<void> setClearColor(Color color) async {
    if (_disposed || !hasViewer) return;
    try {
      await _channel.setClearColor(color.toARGB32());
    } on FilamentException catch (error) {
      _fail(error);
    }
  }

  Future<bool> setBackgroundMode(String mode) async {
    if (_disposed || !hasViewer) return false;
    if (mode != 'transparent' && mode != 'solid') return false;
    try {
      await _channel.setBackgroundMode(mode);
      if (_disposed) return false;
      await refreshDiagnostics();
      _backgroundMode = _diagnostics?.backgroundMode ?? mode;
      return true;
    } on FilamentException catch (error) {
      _fail(error);
      return false;
    }
  }

  Future<bool> setLighting({
    required String preset,
    required double intensityMultiplier,
    required double environmentRotationDegrees,
  }) {
    return _featureAction(
      () => _channel.setLighting(
        preset: preset,
        intensityMultiplier: intensityMultiplier,
        environmentRotationDegrees: environmentRotationDegrees,
      ),
    );
  }

  Future<bool> setQualityPreset(String preset) =>
      _featureAction(() => _channel.setQualityPreset(preset));

  Future<bool> setVisualMode(String mode) =>
      _featureAction(() => _channel.setVisualMode(mode));

  Future<void> cameraTouchDown() => _cameraAction(_channel.cameraTouchDown);

  Future<void> cameraTouchUp() => _cameraAction(_channel.cameraTouchUp);

  /// `zoomFactor > 1` zooms in; native camera distance is divided by it.
  Future<void> cameraGesture({
    required double orbitDx,
    required double orbitDy,
    required double panDx,
    required double panDy,
    required double zoomFactor,
    double? focalX,
    double? focalY,
  }) {
    return _cameraAction(
      () => _channel.cameraGesture(
        orbitDx: orbitDx,
        orbitDy: orbitDy,
        panDx: panDx,
        panDy: panDy,
        zoomFactor: zoomFactor,
        focalX: focalX,
        focalY: focalY,
      ),
    );
  }

  Future<void> cameraFling({required double vx, required double vy}) {
    return _cameraAction(() => _channel.cameraFling(vx: vx, vy: vy));
  }

  Future<void> resetCamera({required bool animated}) {
    return _cameraAction(() => _channel.resetCamera(animated: animated));
  }

  Future<bool> setBoundsVisible(bool visible) =>
      _featureAction(() => _channel.setBoundsVisible(visible));

  Future<bool> setMsaaEnabled(bool enabled) =>
      _featureAction(() => _channel.setMsaaEnabled(enabled));

  Future<bool> setViewPreset(String preset) =>
      _featureAction(() => _channel.setViewPreset(preset));

  Future<bool> refreshPieces() async {
    if (_disposed || !isModelReady) return false;
    final int generation = _loadGeneration;
    if (_pieceSnapshotGeneration == generation) return true;
    if (_loadingPiecesGeneration == generation) return false;
    _loadingPiecesGeneration = generation;
    try {
      final PieceSnapshot snapshot = await _channel.listPieces();
      if (_disposed || generation != _loadGeneration || !isModelReady) {
        return false;
      }
      _pieceSnapshot = snapshot;
      _selectedPiece = null;
      _pieceError = null;
      _pieceSnapshotGeneration = generation;
      _notify();
      return true;
    } on FilamentException catch (error) {
      if (_disposed || generation != _loadGeneration) return false;
      _pieceError = '${error.code}: ${error.message}';
      _notify();
      return false;
    } finally {
      if (_loadingPiecesGeneration == generation) {
        _loadingPiecesGeneration = -1;
      }
    }
  }

  Future<PiecePickResult> pickPieceAt({required int x, required int y}) async {
    if (_disposed || !isModelReady || (_pieceSnapshot?.pieceCount ?? 0) < 2) {
      return const PiecePickResult.stale();
    }
    final int request = ++_pieceRequestGeneration;
    final int generation = _loadGeneration;
    try {
      final String? pieceId = await _channel.pickPiece(x: x, y: y);
      if (_disposed ||
          request != _pieceRequestGeneration ||
          generation != _loadGeneration ||
          !isModelReady) {
        return const PiecePickResult.stale();
      }
      return PiecePickResult(isCurrent: true, pieceId: pieceId);
    } on FilamentException catch (error) {
      if (_disposed || generation != _loadGeneration) {
        return const PiecePickResult.stale();
      }
      _pieceError = '${error.code}: ${error.message}';
      _notify();
      return const PiecePickResult.stale();
    }
  }

  Future<bool> selectPiece(
    String? id, {
    bool reframeIfFocused = false,
  }) async {
    if (_disposed || !isModelReady || _pieceSnapshot == null) return false;
    _pieceRequestGeneration++;
    final int selection = ++_pieceSelectionGeneration;
    final int generation = _loadGeneration;
    final bool shouldReframe =
        id != null &&
        id != _pieceSnapshot!.selectedPieceId &&
        reframeIfFocused &&
        _pieceSnapshot!.cameraFocused;
    try {
      final PieceSnapshot snapshot = await _channel.selectPiece(id);
      if (_disposed ||
          selection != _pieceSelectionGeneration ||
          generation != _loadGeneration ||
          !isModelReady) {
        return false;
      }
      _pieceSnapshot = snapshot;
      _selectedPiece = null;
      _pieceError = null;
      _notify();
      if (id == null) return true;

      final PieceInfo info = await _channel.getPieceInfo(id);
      if (_disposed ||
          selection != _pieceSelectionGeneration ||
          generation != _loadGeneration ||
          !isModelReady) {
        return false;
      }
      _selectedPiece = info;
      _notify();
      if (shouldReframe) return await focusPiece(id);
      return true;
    } on FilamentException catch (error) {
      if (_disposed ||
          selection != _pieceSelectionGeneration ||
          generation != _loadGeneration) {
        return false;
      }
      _pieceError = '${error.code}: ${error.message}';
      _notify();
      return false;
    }
  }

  Future<bool> setPieceVisible(String id, bool visible) =>
      _runPieceAction(
        () => _channel.setPieceVisible(id: id, visible: visible),
      );

  Future<bool> showAllPieces() async {
    final PieceSnapshot? initial = _pieceSnapshot;
    if (_disposed || !isModelReady || initial == null) return false;
    if (initial.isolationActive && !await clearIsolation()) return false;
    final Set<String> pieceIds = initial.pieces
        .map((PieceInfo piece) => piece.id)
        .toSet();
    final List<PieceInfo> roots = initial.pieces
        .where(
          (PieceInfo piece) =>
              piece.parentId == null || !pieceIds.contains(piece.parentId),
        )
        .toList(growable: false);
    for (final PieceInfo root in roots) {
      if (!await setPieceVisible(root.id, true)) return false;
    }
    return true;
  }

  Future<bool> isolatePiece(String id) =>
      _runPieceAction(() => _channel.isolatePiece(id));

  Future<bool> clearIsolation() =>
      _runPieceAction(_channel.clearIsolation);

  Future<bool> focusPiece(String id) =>
      _runPieceAction(() => _channel.focusPiece(id));

  Future<bool> restorePieceCamera() =>
      _runPieceAction(_channel.restoreCamera);

  Future<bool> resetPieces() => _runPieceAction(_channel.resetPieces);

  Future<bool> _runPieceAction(
    Future<PieceSnapshot> Function() action,
  ) async {
    if (_disposed || !isModelReady || _pieceSnapshot == null) return false;
    final int generation = _loadGeneration;
    try {
      final PieceSnapshot snapshot = await action();
      if (_disposed || generation != _loadGeneration || !isModelReady) {
        return false;
      }
      _pieceSnapshot = snapshot;
      final PieceInfo? selected = _selectedPiece;
      if (selected != null) {
        final PieceInfo? updated = snapshot.pieceById(selected.id);
        if (updated != null) {
          _selectedPiece = selected.copyWith(visible: updated.visible);
        }
      }
      _pieceError = null;
      _notify();
      return true;
    } on FilamentException catch (error) {
      if (_disposed || generation != _loadGeneration) return false;
      _pieceError = '${error.code}: ${error.message}';
      _notify();
      return false;
    }
  }

  Future<bool> _featureAction(Future<void> Function() action) async {
    if (_disposed || !hasViewer) return false;
    try {
      await action();
      _probeMessage = null;
      return true;
    } on FilamentException catch (error) {
      _probeMessage = '${error.code}: ${error.message}';
      _notify();
      return false;
    }
  }

  Future<void> _cameraAction(Future<void> Function() action) async {
    if (_disposed || !hasViewer) return;
    try {
      await action();
    } on FilamentException catch (error) {
      _fail(error);
    }
  }

  /// Lee el estado interno del visor para el panel de diagnostico temporal.
  Future<void> refreshDiagnostics() async {
    // Tambien se permite tras un error de carga: el engine sigue vivo.
    if (_disposed || _textureId == null) return;
    final int generation = _loadGeneration;
    try {
      final ViewerDiagnostics snapshot = await _channel.getDiagnostics();
      if (_disposed || generation != _loadGeneration) return;
      _diagnostics = snapshot;
      _backgroundMode = snapshot.backgroundMode;
      diagnosticsListenable.value = snapshot;
    } on FilamentException {
      // El panel es informativo: un fallo al leerlo no debe tapar la vista.
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(_channel.dispose().catchError((Object _) {}));
    diagnosticsListenable.dispose();
    super.dispose();
  }

  void _fail(FilamentException error, {bool dropViewer = false}) {
    if (_disposed) return;
    _errorCode = error.code;
    _errorMessage = error.message;
    _status = ViewerStatus.error;
    if (dropViewer) _textureId = null;
    _notify();
  }

  void _clearError() {
    _errorCode = null;
    _errorMessage = null;
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }
}
