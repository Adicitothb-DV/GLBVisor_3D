import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/app_navigator.dart';
import '../../app/routes.dart';
import '../../features/home/data/recent_file.dart';
import '../../features/home/data/recents_controller.dart';
import '../../core/icons/app_icons.dart';
import '../../core/settings/app_settings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_theme_pack.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_safe_area.dart';
import '../../core/widgets/glass_panel.dart';
import 'data/filament_channel.dart';
import 'data/capture_helpers.dart';
import 'data/measurement_unit.dart';
import 'data/model_info.dart';
import 'data/piece_info.dart';
import 'data/scene_settings.dart';
import 'data/viewer_error_messages.dart';
import 'data/viewer_animation.dart';
import 'data/viewer_source.dart';
import 'data/view_preset.dart';
import 'data/quality_preset.dart';
import 'viewer_controller.dart';
import 'widgets/filament_view.dart';
import 'widgets/arcade_loader.dart';
import 'widgets/model_info_sheet.dart';
import 'widgets/pieces_panel.dart';

Duration _motionDuration(Duration base, AppSettings settings) {
  if (settings.reduceMotion) return Duration.zero;
  return Duration(
    milliseconds:
        (base.inMilliseconds * settings.themePack.motion.durationMultiplier)
            .round(),
  );
}

/// Visor 3D. Muestra un asset de la app o un archivo del telefono.
class ViewerScreen extends StatefulWidget {
  const ViewerScreen({super.key, required this.source});

  /// Origen del modelo: asset (el Duck de prueba) o archivo por URI.
  final ViewerSource source;

  @override
  State<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends State<ViewerScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver, RouteAware {
  static const Duration _diagnosticsInterval = Duration(milliseconds: 800);
  static const Duration _animationInfoInterval = Duration(milliseconds: 50);
  static const Duration _controlsFadeDuration = Duration(milliseconds: 200);
  static const Duration _menuAnimationDuration = Duration(milliseconds: 220);
  static const double _animationPanelHeight = 120;
  static const String _measurementUnitKey = 'glbvisor_measure_unit_v1';

  final ViewerController _controller = ViewerController();
  final GlobalKey _captureBoundaryKey = GlobalKey();
  late final AnimationController _menuAnimation;
  late final AnimationController _actionsAnimation;
  late final Future<void> _sceneSettingsReady;
  late final Future<void> _qualityPresetReady;
  late ViewerSource _source;
  ViewerQualityPreset _qualityPreset = ViewerQualityPreset.auto;
  bool _loadRequested = false;
  int _lastRecordedGeneration = 0;
  bool _routeVisible = true;
  bool _appResumed = true;
  bool _screenVisible = true;
  bool _controlsVisible = true;
  bool _showDiagnostics = false;
  bool _menuExpanded = false;
  bool _refreshingDiagnostics = false;
  bool _refreshingAnimationInfo = false;
  bool _captureFlash = false;
  bool _captureInProgress = false;
  bool _captureSaving = false;
  bool _thumbnailGenerating = false;
  bool _boundsEnabled = false;
  bool _measurementUnitTouched = false;
  bool _sceneSettingsLoaded = false;
  bool _sceneSettingsTouched = false;
  bool _lastMsaaSetting = true;
  int _lastSettingsResetRevision = 0;
  bool _piecesPanelOpen = false;
  double _piecesPanelHeightFraction = 0.48;
  MeasurementUnit _measurementUnit = MeasurementUnit.meters;
  ViewerSceneSettings _sceneSettings = const ViewerSceneSettings();
  ViewerVisualizationMode _visualizationMode = ViewerVisualizationMode.normal;
  ViewerViewState _viewState = const ViewerViewState();
  String? _lastBoundsError;
  String? _activeMenuGroup;
  Timer? _diagnosticsTimer;
  Timer? _animationInfoTimer;
  Timer? _captureFlashTimer;
  Timer? _captureSavingTimer;
  Future<void>? _recentRecordFuture;
  int _thumbnailGeneration = -1;
  int _thumbnailAttempts = 0;
  int _thumbnailGeneratedCount = 0;
  int _thumbnailFailedCount = 0;
  String? _thumbnailLastError;
  int _captureFrameWaitMs = 0;
  int _captureReadToImageMs = 0;
  int _captureEncodeMs = 0;
  int _captureSaveMs = 0;
  int _captureTotalMs = 0;
  int _lastAnimationLoadGeneration = -1;
  int _requestedAnimationLoadGeneration = -1;
  int _requestedPieceLoadGeneration = -1;
  String? _lastPieceError;
  String? _lastSelectedPieceId;
  String? _lastLoadWarning;
  ModalRoute<dynamic>? _observedRoute;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _appResumed =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _screenVisible = _routeVisible && _appResumed;
    _source = widget.source;
    _menuAnimation = AnimationController(
      vsync: this,
      duration: _motionDuration(_menuAnimationDuration, AppSettings.instance),
      reverseDuration: _motionDuration(
        const Duration(milliseconds: 180),
        AppSettings.instance,
      ),
    );
    _actionsAnimation = AnimationController(
      vsync: this,
      duration: _motionDuration(AppDurations.medium, AppSettings.instance),
      reverseDuration: _motionDuration(AppDurations.fast, AppSettings.instance),
    );
    _sceneSettingsReady = _restoreSceneSettings();
    _qualityPresetReady = _restoreQualityPreset();
    _lastSettingsResetRevision = AppSettings.instance.resetRevision;
    AppSettings.instance.addListener(_handleAppSettingsChanged);
    registerActiveViewer(_replaceSource);
    _controller.addListener(_handleControllerChanged);
    _controller.diagnosticsListenable.addListener(_handleDiagnosticsChanged);
    unawaited(_restoreMeasurementUnit());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ModalRoute<dynamic>? route = ModalRoute.of(context);
    if (_observedRoute != route) {
      if (_observedRoute != null) appRouteObserver.unsubscribe(this);
      _observedRoute = route;
      if (route != null) appRouteObserver.subscribe(this, route);
    }
    _routeVisible = route?.isCurrent ?? true;
    _syncScreenVisibility();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appResumed = state == AppLifecycleState.resumed;
    _syncScreenVisibility();
  }

  @override
  void didPush() => _setRouteVisible(true);

  @override
  void didPushNext() => _setRouteVisible(false);

  @override
  void didPopNext() => _setRouteVisible(true);

  @override
  void didPop() => _setRouteVisible(false);

  void _setRouteVisible(bool visible) {
    _routeVisible = visible;
    _syncScreenVisibility();
  }

  void _syncScreenVisibility() {
    final bool visible = _routeVisible && _appResumed;
    if (_screenVisible == visible) return;
    _screenVisible = visible;
    if (!visible) {
      _diagnosticsTimer?.cancel();
      _diagnosticsTimer = null;
      _animationInfoTimer?.cancel();
      _animationInfoTimer = null;
      _captureFlashTimer?.cancel();
      _captureFlashTimer = null;
      _captureSavingTimer?.cancel();
      _captureSavingTimer = null;
      _captureFlash = false;
      _menuAnimation.stop();
      _actionsAnimation.stop();
      _menuAnimation.value = 0;
      _actionsAnimation.value = 0;
      _menuExpanded = false;
      _activeMenuGroup = null;
    }
    if (mounted) setState(() {});
    if (!visible) return;
    if (_showDiagnostics) _startDiagnosticsPolling();
    _syncAnimationInfo();
    _maybeGenerateThumbnail();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_observedRoute != null) appRouteObserver.unsubscribe(this);
    AppSettings.instance.removeListener(_handleAppSettingsChanged);
    _controller.removeListener(_handleControllerChanged);
    _controller.diagnosticsListenable.removeListener(_handleDiagnosticsChanged);
    unregisterActiveViewer(_replaceSource);
    _diagnosticsTimer?.cancel();
    _animationInfoTimer?.cancel();
    _captureFlashTimer?.cancel();
    _captureSavingTimer?.cancel();
    _menuAnimation.dispose();
    _actionsAnimation.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _maybeRecordRecent() {
    if (!mounted) return;
    if (_controller.status != ViewerStatus.ready) return;
    if (_controller.loadGeneration == _lastRecordedGeneration) return;
    final ViewerSource source = _source;
    if (source is! FileSource) return;
    _lastRecordedGeneration = _controller.loadGeneration;
    final Future<void> record = recentsController.recordOpen(
      uri: source.uri,
      name: source.name,
      sizeBytes: source.sizeBytes,
      persistable: source.persistable,
    );
    _recentRecordFuture = record;
    unawaited(record);
  }

  void _maybeGenerateThumbnail() {
    final int generation = _controller.loadGeneration;
    if (_thumbnailGeneration != generation) {
      _thumbnailAttempts = 0;
      _thumbnailGenerating = false;
    }
    if (!mounted ||
        !_screenVisible ||
        !_controller.isModelReady ||
        _source is! FileSource ||
        _thumbnailGeneration == generation ||
        _thumbnailGenerating) {
      return;
    }
    final FileSource source = _source as FileSource;
    if (!recentsController.shouldAdd(
      persistable: source.persistable,
      uri: source.uri,
    )) {
      return;
    }

    RecentFile? recent;
    for (final RecentFile entry in recentsController.entries) {
      if (entry.uri == source.uri) {
        recent = entry;
        break;
      }
    }
    final String? thumbnailPath = recent?.thumbnailPath;
    if (thumbnailPath != null && File(thumbnailPath).existsSync()) {
      _thumbnailGeneration = generation;
      return;
    }
    if (thumbnailPath != null) {
      unawaited(recentsController.clearThumbnailPath(source.uri));
    }

    if (!shouldGenerateThumbnail(
      modelReady: _controller.isModelReady,
      hasThumbnail: false,
      alreadyGenerating: _thumbnailGenerating,
    )) {
      return;
    }

    _thumbnailGeneration = generation;
    _thumbnailGenerating = true;
    unawaited(_createThumbnail(source, generation));
  }

  Future<void> _createThumbnail(FileSource source, int generation) async {
    try {
      await _recentRecordFuture;
      if (!mounted ||
          generation != _controller.loadGeneration ||
          !_controller.isModelReady) {
        return;
      }
      RecentFile? existing;
      for (final RecentFile entry in recentsController.entries) {
        if (entry.uri == source.uri) {
          existing = entry;
          break;
        }
      }
      if (existing == null) return;

      final Uint8List png = await _capturePng(thumbnailSize: 256);
      if (!mounted || generation != _controller.loadGeneration) return;
      final String path = await _controller.saveThumbnail(
        png: png,
        uri: source.uri,
      );
      await recentsController.setThumbnailPath(source.uri, path);
      _thumbnailGeneratedCount++;
      _thumbnailAttempts = 0;
    } catch (error) {
      _thumbnailAttempts++;
      _thumbnailFailedCount++;
      _thumbnailLastError = '$error';
      if (_thumbnailAttempts < 2 &&
          mounted &&
          generation == _controller.loadGeneration &&
          _controller.isModelReady) {
        await Future<void>.delayed(Duration.zero);
        unawaited(_createThumbnail(source, generation));
        return;
      }
    } finally {
      if (generation == _controller.loadGeneration &&
          _thumbnailAttempts >= 2) {
        _thumbnailGeneration = generation;
      }
      if (generation == _controller.loadGeneration) {
        _thumbnailGenerating = false;
      }
    }
  }

  void _handleControllerChanged() {
    final String? selectedPieceId = _controller.selectedPiece?.id;
    if (mounted && selectedPieceId != _lastSelectedPieceId) {
      _lastSelectedPieceId = selectedPieceId;
      setState(() {});
    }
    _maybeRecordRecent();
    _maybeGenerateThumbnail();
    _syncAnimationInfo();
    if (_piecesPanelOpen && !_controller.isModelReady && mounted) {
      setState(() => _piecesPanelOpen = false);
    }
    if (_controller.isModelReady &&
        _requestedPieceLoadGeneration != _controller.loadGeneration) {
      _requestedPieceLoadGeneration = _controller.loadGeneration;
      unawaited(_controller.refreshPieces().then<void>((bool _) {}));
    }
    final String? pieceError = _controller.pieceError;
    if (pieceError == null) {
      _lastPieceError = null;
    } else if (pieceError != _lastPieceError) {
      _lastPieceError = pieceError;
      _showProbeMessage('Piezas: $pieceError');
    }
    final String? loadWarning = AppSettings.instance.heavyModelWarningEnabled
      ? _controller.loadWarning
      : null;
    if (loadWarning == null) {
      _lastLoadWarning = null;
    } else if (loadWarning != _lastLoadWarning) {
      _lastLoadWarning = loadWarning;
      _showProbeMessage(loadWarning);
    }
  }

  void _handleDiagnosticsChanged() {
    final String? error = _controller.diagnostics?.boundsError;
    if (error == null) {
      _lastBoundsError = null;
    } else if (error != _lastBoundsError) {
      _lastBoundsError = error;
      if (_screenVisible) _showProbeMessage('Caja: $error');
    }
  }

  Future<void> _restoreMeasurementUnit() async {
    try {
      final SharedPreferences preferences =
          await SharedPreferences.getInstance();
      final MeasurementUnit? restored = MeasurementUnit.fromStorage(
        preferences.getString(_measurementUnitKey),
      );
      if (!mounted || _measurementUnitTouched || restored == null) return;
      setState(() => _measurementUnit = restored);
    } on Exception catch (error) {
      if (mounted) _showProbeMessage('No se pudo leer la unidad: $error');
    }
  }

  Future<void> _restoreSceneSettings({bool force = false}) async {
    try {
      final SharedPreferences preferences =
          await SharedPreferences.getInstance();
      if (!mounted) return;
      final ViewerSceneSettings restored =
          ViewerSceneSettings.restore(preferences);
      if (force || !_sceneSettingsTouched) {
        setState(() {
          _sceneSettings = restored;
          _sceneSettingsTouched = false;
          _sceneSettingsLoaded = true;
        });
        if (force && _controller.hasViewer) {
          await _applyLightingSettings();
          if (!mounted) return;
          await _controller.setClearColor(_clearColorForScene(context));
        }
      } else {
        setState(() => _sceneSettingsLoaded = true);
      }
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() => _sceneSettingsLoaded = true);
      _showProbeMessage('No se pudieron leer las preferencias de escena: $error');
    }
  }

  Future<void> _restoreQualityPreset() async {
    try {
      final SharedPreferences preferences =
          await SharedPreferences.getInstance();
      _qualityPreset = ViewerQualityPreset.restore(preferences);
    } on Exception catch (error) {
      if (mounted) {
        _showProbeMessage('No se pudo leer la calidad preferida: $error');
      }
    }
  }

  void _handleAppSettingsChanged() {
    if (!mounted) return;
    final AppSettings settings = AppSettings.instance;
    _menuAnimation.duration = _motionDuration(
      _menuAnimationDuration,
      settings,
    );
    _menuAnimation.reverseDuration = _motionDuration(
      const Duration(milliseconds: 180),
      settings,
    );
    _actionsAnimation.duration = _motionDuration(
      AppDurations.medium,
      settings,
    );
    _actionsAnimation.reverseDuration = _motionDuration(
      AppDurations.fast,
      settings,
    );
    if (settings.reduceMotion) {
      _menuAnimation.stop();
      _menuAnimation.value = _menuExpanded ? 1 : 0;
      _actionsAnimation.stop();
      _actionsAnimation.value = _controlsVisible ? 1 : 0;
    }
    final ViewerBackgroundChoice? background =
        ViewerBackgroundChoice.fromStorage(settings.viewerBackground);
    final MeasurementUnit? unit =
        MeasurementUnit.fromStorage(settings.measurementUnit);
    final ViewerQualityPreset quality =
        ViewerQualityPreset.fromStorage(settings.qualityPreset);
    final bool msaaChanged = settings.msaaEnabled != _lastMsaaSetting;
    final bool sceneChanged =
        _sceneSettingsLoaded &&
        background != null &&
        background != _sceneSettings.background;
    final bool qualityChanged = quality != _qualityPreset;
    void updateSettingsState() {
      if (sceneChanged) {
        _sceneSettings = _sceneSettings.copyWith(background: background);
      }
      if (unit != null) _measurementUnit = unit;
      _qualityPreset = quality;
      _lastMsaaSetting = settings.msaaEnabled;
    }
    if (_screenVisible) {
      setState(updateSettingsState);
    } else {
      updateSettingsState();
    }
    if (sceneChanged && _controller.hasViewer) {
      unawaited(_controller.setClearColor(_clearColorForScene(context)));
    }
    if (qualityChanged && _controller.hasViewer) {
      unawaited(_applyQualityPreference(quality.id));
    }
    if (msaaChanged && _controller.hasViewer) {
      unawaited(_applyMsaaPreference(settings.msaaEnabled));
    }
    final bool settingsWereReset =
        settings.resetRevision != _lastSettingsResetRevision;
    _lastSettingsResetRevision = settings.resetRevision;
    if (settingsWereReset) {
      if (_sceneSettingsLoaded) unawaited(_restoreSceneSettings(force: true));
      if (_controller.autoRotate) unawaited(_controller.setAutoRotate(false));
      if (_boundsEnabled) unawaited(_toggleBounds());
      if (_visualizationMode != ViewerVisualizationMode.normal) {
        unawaited(_setVisualizationMode(ViewerVisualizationMode.normal));
      }
    }
  }

  Future<void> _persistSceneSettings() async {
    try {
      final SharedPreferences preferences =
          await SharedPreferences.getInstance();
      final bool saved = await _sceneSettings.persist(preferences);
      if (!saved && mounted) {
        _showProbeMessage('No se pudieron guardar las preferencias de escena.');
      }
    } on Exception catch (error) {
      if (mounted) {
        _showProbeMessage('No se pudieron guardar las preferencias: $error');
      }
    }
  }

  void _cycleMeasurementUnit() {
    unawaited(_selectionHapticFeedback());
    final MeasurementUnit next = _measurementUnit.next;
    setState(() {
      _measurementUnitTouched = true;
      _measurementUnit = next;
    });
    unawaited(_persistMeasurementUnit(next));
  }

  Future<void> _persistMeasurementUnit(MeasurementUnit unit) async {
    await AppSettings.instance.setMeasurementUnit(unit.label);
  }

  void _markViewFree() {
    if (_viewState.current == null) return;
    setState(() => _viewState = _viewState.markFree());
  }

  void _markViewIsometric() {
    setState(() {
      _viewState = _viewState.select(ViewerViewPreset.isometric);
    });
  }

  Future<void> _selectViewPreset(ViewerViewPreset preset) async {
    final bool changed = await _controller.setViewPreset(preset.channelId);
    if (!mounted) return;
    if (changed) {
      setState(() => _viewState = _viewState.select(preset));
    } else {
      _showProbeMessage(
        _controller.probeMessage ?? 'No se pudo cambiar la vista.',
      );
    }
  }

  Future<void> _advanceView() {
    unawaited(_selectionHapticFeedback());
    return _selectViewPreset(_viewState.advance().lastPreset);
  }

  Future<void> _toggleBounds() async {
    final bool next = !_boundsEnabled;
    final bool changed = await _controller.setBoundsVisible(next);
    if (!mounted) return;
    if (!changed) {
      _showProbeMessage(
        _controller.probeMessage ?? 'No se pudo cambiar la caja envolvente.',
      );
      return;
    }
    setState(() {
      _boundsEnabled = next;
      _lastBoundsError = null;
    });
    if (next) await _controller.refreshDiagnostics();
  }

  void _replaceSource(ViewerSource next) {
    if (!mounted) return;
    setState(() {
      _source = next;
      _piecesPanelOpen = false;
    });
    if (_controller.textureId != null && _sceneSettingsLoaded) {
      _loadRequested = true;
      unawaited(_loadSourceAndApplyOpenSettings(next));
    }
  }

  Future<void> _loadSourceAndApplyOpenSettings(ViewerSource source) async {
    await _controller.loadSource(source);
    if (mounted && _controller.isModelReady) await _applyOpenSettings();
  }

  void _handleCreated() {
    if (_loadRequested) return;
    _loadRequested = true;
    unawaited(_startViewerWithSceneSettings());
  }

  Future<void> _startViewerWithSceneSettings() async {
    await Future.wait<void>(<Future<void>>[
      _sceneSettingsReady,
      _qualityPresetReady,
    ]);
    if (!mounted) return;
    await _applySceneSettingsToViewer();
    if (!mounted) return;
    await _controller.loadSource(_source);
    if (mounted && _controller.isModelReady) await _applyOpenSettings();
  }

  Future<void> _applyOpenSettings() async {
    final AppSettings settings = AppSettings.instance;
    if (settings.autoRotateOnOpen) {
      final bool applied = await _controller.setAutoRotate(true);
      if (!applied && mounted) {
        _showProbeMessage(
          _controller.probeMessage ?? 'No se pudo activar el auto-giro.',
        );
      }
    }
    if (settings.showBoundsOnOpen && !_boundsEnabled) {
      final bool applied = await _controller.setBoundsVisible(true);
      if (!mounted) return;
      if (applied) {
        setState(() => _boundsEnabled = true);
      } else {
        _showProbeMessage(
          _controller.probeMessage ?? 'No se pudo mostrar la caja envolvente.',
        );
      }
    }
  }

  Future<void> _applySceneSettingsToViewer() async {
    final Color clearColor = _clearColorForScene(context);
    final bool qualityApplied = await _controller.setQualityPreset(
      _qualityPreset.id,
    );
    if (!qualityApplied && mounted) {
      _showProbeMessage(
        _controller.probeMessage ?? 'No se pudo aplicar la calidad.',
      );
    }
    final bool msaaApplied = await _controller.setMsaaEnabled(
      AppSettings.instance.msaaEnabled,
    );
    if (!msaaApplied && mounted) {
      _showProbeMessage(
        _controller.probeMessage ?? 'No se pudo cambiar el suavizado.',
      );
    }
    final bool lightingApplied = await _controller.setLighting(
      preset: _sceneSettings.lightPreset.id,
      intensityMultiplier: _sceneSettings.intensityMultiplier,
      environmentRotationDegrees: _sceneSettings.environmentRotationDegrees,
    );
    if (!lightingApplied && mounted) {
      _showProbeMessage(
        _controller.probeMessage ?? 'No se pudo aplicar la iluminación.',
      );
    }
    await _controller.setClearColor(clearColor);
  }

  Future<void> _applyQualityPreference(String preset) async {
    final bool applied = await _controller.setQualityPreset(preset);
    if (!applied && mounted) {
      _showProbeMessage(
        _controller.probeMessage ?? 'No se pudo cambiar la calidad.',
      );
    }
  }

  Future<void> _applyMsaaPreference(bool enabled) async {
    final bool applied = await _controller.setMsaaEnabled(enabled);
    if (!applied && mounted) {
      _showProbeMessage(
        _controller.probeMessage ?? 'No se pudo cambiar el suavizado.',
      );
    }
  }

  Color _clearColorForScene(BuildContext context) =>
      _sceneSettings.background.color ?? _themeBackground(context);

  void _updateSceneSettings(
    ViewerSceneSettings next, {
    bool persist = true,
  }) {
    final ViewerSceneSettings previous = _sceneSettings;
    final bool lightingChanged =
        previous.lightPreset != next.lightPreset ||
        previous.intensityMultiplier != next.intensityMultiplier ||
        previous.environmentRotationDegrees !=
            next.environmentRotationDegrees;
    setState(() {
      _sceneSettingsTouched = true;
      _sceneSettings = next;
    });
    if (lightingChanged && _controller.hasViewer) {
      unawaited(_applyLightingSettings());
    }
    if (persist) unawaited(_persistSceneSettings());
    if (previous.background != next.background) {
      unawaited(AppSettings.instance.setViewerBackground(next.background.id));
    }
  }

  Future<void> _applyLightingSettings() async {
    final bool applied = await _controller.setLighting(
      preset: _sceneSettings.lightPreset.id,
      intensityMultiplier: _sceneSettings.intensityMultiplier,
      environmentRotationDegrees: _sceneSettings.environmentRotationDegrees,
    );
    if (!applied && mounted) {
      _showProbeMessage(
        _controller.probeMessage ?? 'No se pudo aplicar la iluminación.',
      );
    }
  }

  Future<bool> _setVisualizationMode(ViewerVisualizationMode mode) async {
    if (mode == _visualizationMode) return true;
    final ViewerVisualizationMode previous = _visualizationMode;
    setState(() => _visualizationMode = mode);
    final bool applied = await _controller.setVisualMode(mode.id);
    if (!mounted) return false;
    if (!applied) {
      setState(() => _visualizationMode = previous);
      _showProbeMessage(
        _controller.probeMessage ?? 'No se pudo cambiar la visualización.',
      );
    }
    return applied;
  }

  void _showLightingSheet() {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (BuildContext context) => _LightingSheet(
          settings: _sceneSettings,
          onSelectionFeedback: () =>
              unawaited(_selectionHapticFeedback()),
          onChanged: (
            ViewerSceneSettings settings, {
            required bool persist,
          }) {
            _updateSceneSettings(settings, persist: persist);
          },
        ),
      ),
    );
  }

  void _showBackgroundSheet() {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (BuildContext context) => _BackgroundSheet(
          selected: _sceneSettings.background,
          onSelectionFeedback: () =>
              unawaited(_selectionHapticFeedback()),
          onSelected: (ViewerBackgroundChoice choice) {
            _updateSceneSettings(
              _sceneSettings.copyWith(background: choice),
            );
          },
        ),
      ),
    );
  }

  void _showVisualizationSheet() {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (BuildContext context) => _VisualizationSheet(
          selected: _visualizationMode,
          onSelectionFeedback: () =>
              unawaited(_selectionHapticFeedback()),
          onSelected: _setVisualizationMode,
        ),
      ),
    );
  }

  void _retry() {
    unawaited(_controller.reload());
  }

  void _back() {
    _handleBack();
  }

  void _setAutoRotate(bool enabled) {
    unawaited(_controller.setAutoRotate(enabled));
  }

  void _syncAnimationInfo() {
    final int generation = _controller.loadGeneration;
    if (_lastAnimationLoadGeneration != generation) {
      _lastAnimationLoadGeneration = generation;
      _requestedAnimationLoadGeneration = -1;
      _animationInfoTimer?.cancel();
      _animationInfoTimer = null;
    }
    if (!_controller.isModelReady) {
      _animationInfoTimer?.cancel();
      _animationInfoTimer = null;
      return;
    }
    if (_requestedAnimationLoadGeneration != generation) {
      _requestedAnimationLoadGeneration = generation;
      unawaited(_refreshAnimationInfo());
    }
    _syncAnimationPolling();
  }

  void _syncAnimationPolling() {
    final bool shouldPoll =
        mounted &&
        _screenVisible &&
        _controlsVisible &&
        _controller.isModelReady &&
        (_controller.animationInfo?.hasAnimations ?? false);
    if (!shouldPoll) {
      _animationInfoTimer?.cancel();
      _animationInfoTimer = null;
      return;
    }
    if (_animationInfoTimer != null) return;
    _animationInfoTimer = Timer.periodic(_animationInfoInterval, (Timer _) {
      unawaited(_refreshAnimationInfo());
    });
  }

  Future<void> _refreshAnimationInfo() async {
    if (_refreshingAnimationInfo) return;
    _refreshingAnimationInfo = true;
    final int generation = _controller.loadGeneration;
    try {
      final bool refreshed = await _controller.refreshAnimationInfo();
      if (!refreshed &&
          mounted &&
          generation == _controller.loadGeneration &&
          _controller.probeMessage != null) {
        _animationInfoTimer?.cancel();
        _animationInfoTimer = null;
        _showProbeMessage(_controller.probeMessage!);
      }
    } finally {
      _refreshingAnimationInfo = false;
      _syncAnimationPolling();
    }
  }

  Future<void> _toggleAnimationPlayback() async {
    final ViewerAnimationInfo? info = _controller.animationInfo;
    if (info == null) return;
    final int? index = info.selectedIndex;
    if (info.isPlaying) {
      final bool paused = await _controller.pauseAnimation();
      if (!paused && mounted) {
        _showProbeMessage(
          _controller.probeMessage ?? 'No se pudo pausar la animación.',
        );
      }
    } else if (index != null) {
      await _playAnimation(index);
    }
  }

  Future<void> _playAnimation(int index) async {
    final bool played = await _controller.playAnimation(index);
    if (!played && mounted) {
      _showProbeMessage(
        _controller.probeMessage ?? 'No se pudo reproducir la animación.',
      );
    }
  }

  Future<void> _restartAnimation() async {
    final int? index = _controller.animationInfo?.selectedIndex;
    if (index == null) return;
    final bool seeked = await _controller.seekAnimation(0);
    if (!seeked) {
      if (mounted) {
        _showProbeMessage(
          _controller.probeMessage ?? 'No se pudo reiniciar la animación.',
        );
      }
      return;
    }
    await _playAnimation(index);
  }

  Future<void> _seekAnimation(double time) async {
    final bool seeked = await _controller.seekAnimation(time);
    if (!seeked && mounted) {
      _showProbeMessage(
        _controller.probeMessage ?? 'No se pudo cambiar el tiempo.',
      );
    }
  }

  Future<void> _setAnimationSpeed(double speed) async {
    final bool changed = await _controller.setAnimationSpeed(speed);
    if (!changed && mounted) {
      _showProbeMessage(
        _controller.probeMessage ?? 'No se pudo cambiar la velocidad.',
      );
    }
  }

  Future<void> _setAnimationLoop(bool enabled) async {
    final bool changed = await _controller.setAnimationLoop(enabled);
    if (!changed && mounted) {
      _showProbeMessage(
        _controller.probeMessage ?? 'No se pudo cambiar el bucle.',
      );
    }
  }

  void _toggleDiagnostics() {
    unawaited(_selectionHapticFeedback());
    _closeMenu();
    if (_showDiagnostics) {
      _closeDiagnostics();
      return;
    }
    setState(() => _showDiagnostics = true);
    unawaited(_refreshDiagnostics());
    _startDiagnosticsPolling();
  }

  void _startDiagnosticsPolling() {
    if (!_screenVisible || !_showDiagnostics || _diagnosticsTimer != null) {
      return;
    }
    _diagnosticsTimer = Timer.periodic(_diagnosticsInterval, (Timer _) {
      if (_screenVisible && _showDiagnostics) {
        unawaited(_refreshDiagnostics());
      }
    });
  }

  Future<void> _refreshDiagnostics() async {
    if (_refreshingDiagnostics) return;
    _refreshingDiagnostics = true;
    try {
      await _controller.refreshDiagnostics();
    } finally {
      _refreshingDiagnostics = false;
    }
  }

  void _closeDiagnostics() {
    _diagnosticsTimer?.cancel();
    _diagnosticsTimer = null;
    if (_showDiagnostics) {
      setState(() => _showDiagnostics = false);
    }
  }

  void _toggleControlsVisibility() {
    final bool show = !_controlsVisible;
    if (!show) {
      _diagnosticsTimer?.cancel();
      _diagnosticsTimer = null;
      _menuAnimation.reverse();
      _actionsAnimation.reverse();
    }
    setState(() {
      _controlsVisible = show;
      if (!show) {
        _showDiagnostics = false;
        _menuExpanded = false;
        _activeMenuGroup = null;
        _piecesPanelOpen = false;
      }
    });
    _syncAnimationPolling();
  }

  Future<void> _handleModelTap(Offset position) async {
    final PieceSnapshot? snapshot = _controller.pieceSnapshot;
    if ((snapshot?.pieceCount ?? 0) < 2) {
      _toggleControlsVisibility();
      return;
    }
    final PiecePickResult result = await _controller.pickPieceAt(
      x: position.dx.round(),
      y: position.dy.round(),
    );
    if (!mounted || !result.isCurrent) return;
    final String? pieceId = result.pieceId;
    if (pieceId == null) {
      if (_controller.pieceSnapshot?.selectedPieceId != null) {
        await _clearSelectedPiece();
      } else {
        _toggleControlsVisibility();
      }
      return;
    }
    final bool selected = await _performPieceAction(
      () => _controller.selectPiece(pieceId, reframeIfFocused: true),
    );
    if (selected && mounted && !_controlsVisible) {
      setState(() => _controlsVisible = true);
      _syncAnimationPolling();
    }
  }

  void _openPiecesPanel() {
    if (_menuExpanded) _closeMenu();
    setState(() => _piecesPanelOpen = true);
  }

  void _closePiecesPanel() {
    if (!_piecesPanelOpen) return;
    setState(() => _piecesPanelOpen = false);
  }

  Future<void> _clearSelectedPiece() async {
    await _performPieceAction(() => _controller.selectPiece(null));
  }

  Future<bool> _performPieceAction(Future<bool> Function() action) async {
    unawaited(_selectionHapticFeedback());
    final bool applied = await action();
    if (!applied &&
        mounted &&
        _controller.pieceError == null) {
      _showProbeMessage('No se pudo aplicar la acción a la pieza.');
    }
    return applied;
  }

  Future<void> _selectionHapticFeedback() async {
    if (!AppSettings.instance.hapticsEnabled) return;
    try {
      await HapticFeedback.selectionClick();
    } on PlatformException catch (error) {
      if (mounted) _showProbeMessage('Vibración no disponible: ${error.code}');
    } on MissingPluginException {
      if (mounted) _showProbeMessage('La vibración no está disponible.');
    }
  }

  Future<void> _copyPieceName(String id) async {
    final PieceInfo? piece = _controller.pieceSnapshot?.pieceById(id);
    if (piece == null) return;
    try {
      await Clipboard.setData(ClipboardData(text: piece.name));
    } on PlatformException catch (error) {
      if (mounted) {
        _showProbeMessage(
          'No se pudo copiar el nombre: ${error.message ?? error.code}',
        );
      }
      return;
    } on MissingPluginException {
      if (mounted) _showProbeMessage('El portapapeles no está disponible.');
      return;
    }
    if (mounted) _showProbeMessage('Nombre de pieza copiado.');
  }

  Future<void> _resetPieces() async {
    if (await _performPieceAction(_controller.resetPieces) && mounted) {
      _markViewFree();
    }
  }

  Future<void> _toggleSelectedVisibility() async {
    final PieceInfo? piece = _controller.selectedPiece;
    if (piece == null) return;
    await _performPieceAction(
      () => _controller.setPieceVisible(piece.id, !piece.visible),
    );
  }

  Future<void> _toggleSelectedIsolation() async {
    final PieceSnapshot? snapshot = _controller.pieceSnapshot;
    final PieceInfo? piece = _controller.selectedPiece;
    if (snapshot == null || piece == null) return;
    await _performPieceAction(
      snapshot.isolationActive && snapshot.isolatedPieceId == piece.id
          ? _controller.clearIsolation
          : () => _controller.isolatePiece(piece.id),
    );
  }

  Future<void> _toggleSelectedFocus() async {
    final PieceSnapshot? snapshot = _controller.pieceSnapshot;
    final PieceInfo? piece = _controller.selectedPiece;
    if (snapshot == null || piece == null) return;
    final bool applied = await _performPieceAction(
      snapshot.cameraFocused
          ? _controller.restorePieceCamera
          : () => _controller.focusPiece(piece.id),
    );
    if (applied && mounted) _markViewFree();
  }

  void _toggleMenu() {
    unawaited(_selectionHapticFeedback());
    final bool expand = !_menuExpanded;
    if (expand) _closeDiagnostics();
    setState(() {
      _menuExpanded = expand;
      if (!expand) _activeMenuGroup = null;
    });
    if (expand) {
      _menuAnimation.forward();
    } else {
      _menuAnimation.reverse();
      _actionsAnimation.reverse();
    }
  }

  void _closeMenu() {
    if (!_menuExpanded && _activeMenuGroup == null) return;
    setState(() {
      _menuExpanded = false;
      _activeMenuGroup = null;
    });
    _menuAnimation.reverse();
    _actionsAnimation.reverse();
  }

  void _selectMenuGroup(String groupId) {
    unawaited(_selectionHapticFeedback());
    final bool close = _activeMenuGroup == groupId;
    setState(() => _activeMenuGroup = close ? null : groupId);
    if (close) {
      _actionsAnimation.reverse();
    } else {
      _actionsAnimation.forward(from: 0);
    }
  }

  void _handleBack() {
    if (_menuExpanded) {
      _closeMenu();
    } else if (_piecesPanelOpen) {
      _closePiecesPanel();
    } else if (_showDiagnostics) {
      _closeDiagnostics();
    } else if (_controller.selectedPiece != null) {
      unawaited(_clearSelectedPiece());
    } else {
      Navigator.of(context).maybePop();
    }
  }

  void _onPopInvoked(bool didPop, Object? _) {
    if (didPop) return;
    if (_menuExpanded) {
      _closeMenu();
    } else if (_piecesPanelOpen) {
      _closePiecesPanel();
    } else if (_showDiagnostics) {
      _closeDiagnostics();
    } else if (_controller.selectedPiece != null) {
      unawaited(_clearSelectedPiece());
    }
  }

  void _resetCamera() {
    _markViewIsometric();
    unawaited(_controller.resetCamera(animated: true));
  }

  void _showProbeMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  static Color _themeBackground(BuildContext context) {
    return AppPalette.of(context).background;
  }

  List<_ViewerMenuGroup> _menuGroups({
    required bool canProbe,
    required bool canRotate,
    required bool canMeasure,
    required bool canPieces,
  }) {
    final ViewerAnimationInfo? animation = _controller.animationInfo;
    return <_ViewerMenuGroup>[
      _ViewerMenuGroup(
        id: 'camera',
        label: 'Cámara',
        icon: AppIcons.dataFor(context, AppIconMeaning.cameraMovement),
        actions: <_ViewerMenuAction>[
          _ViewerMenuAction(
            id: 'reset-camera',
            label: 'Reiniciar cámara',
            icon: AppIcons.dataFor(context, AppIconMeaning.resetCamera),
            enabled: canProbe,
            onTap: _resetCamera,
          ),
          _ViewerMenuAction(
            id: 'auto-rotate',
            label: _controller.autoRotate ? 'Detener auto-giro' : 'Auto-giro',
            icon: AppIcons.dataFor(context,
              _controller.autoRotate
                  ? AppIconMeaning.stopAutoRotate
                  : AppIconMeaning.autoRotate,
            ),
            enabled: canRotate,
            isActive: _controller.autoRotate,
            onTap: () => _setAutoRotate(!_controller.autoRotate),
          ),
        ],
      ),
      if (animation != null && animation.hasAnimations)
        _ViewerMenuGroup(
          id: 'animation',
          label: 'Animación',
          icon: AppIcons.dataFor(context, AppIconMeaning.animation),
          actions: <_ViewerMenuAction>[
            _ViewerMenuAction(
              id: 'animation-play-pause',
              label: animation.isPlaying ? 'Pausar' : 'Reproducir',
              icon: animation.isPlaying
                  ? AppIcons.dataFor(context, AppIconMeaning.pause)
                  : AppIcons.dataFor(context, AppIconMeaning.play),
              enabled: canRotate,
              isActive: animation.isPlaying,
              onTap: _toggleAnimationPlayback,
            ),
            _ViewerMenuAction(
              id: 'animation-restart',
              label: 'Reiniciar',
              icon: AppIcons.dataFor(context, AppIconMeaning.restartAnimation),
              enabled: canRotate,
              onTap: _restartAnimation,
            ),
          ],
        ),
      _ViewerMenuGroup(
        id: 'scene',
        label: 'Escena',
        icon: AppIcons.dataFor(context, AppIconMeaning.sceneControls),
        actions: <_ViewerMenuAction>[
          _ViewerMenuAction(
            id: 'scene-light',
            label: 'Luz',
            icon: AppIcons.dataFor(context, AppIconMeaning.light),
            enabled: canProbe && _sceneSettingsLoaded,
            onTap: _showLightingSheet,
          ),
          _ViewerMenuAction(
            id: 'scene-background',
            label: 'Fondo',
            icon: AppIcons.dataFor(context, AppIconMeaning.background),
            enabled: canProbe && _sceneSettingsLoaded,
            onTap: _showBackgroundSheet,
          ),
          _ViewerMenuAction(
            id: 'scene-visualization',
            label: 'Visualización',
            icon: AppIcons.dataFor(context, AppIconMeaning.visualization),
            enabled: canRotate && _sceneSettingsLoaded,
            onTap: _showVisualizationSheet,
          ),
        ],
      ),
      _ViewerMenuGroup(
        id: 'measure',
        label: 'Medir',
        icon: AppIcons.dataFor(context, AppIconMeaning.measurement),
        actions: <_ViewerMenuAction>[
          _ViewerMenuAction(
            id: 'bounds',
            label: _boundsEnabled ? 'Ocultar caja' : 'Mostrar caja',
            icon: AppIcons.dataFor(context,
              _boundsEnabled
                  ? AppIconMeaning.hidden
                  : AppIconMeaning.bounds,
            ),
            enabled: canMeasure,
            isActive: _boundsEnabled,
            onTap: _toggleBounds,
          ),
        ],
      ),
      if (canPieces)
        _ViewerMenuGroup(
          id: 'pieces',
          label: 'Piezas',
          icon: AppIcons.dataFor(context, AppIconMeaning.pieces),
          actions: <_ViewerMenuAction>[
            _ViewerMenuAction(
              id: 'open-pieces',
              label: 'Abrir piezas',
              icon: AppIcons.dataFor(context, AppIconMeaning.hierarchy),
              enabled: canRotate,
              onTap: _openPiecesPanel,
            ),
          ],
        ),
      _ViewerMenuGroup(
        id: 'info',
        label: 'Información',
        icon: AppIcons.dataFor(context, AppIconMeaning.info),
        actions: <_ViewerMenuAction>[
          _ViewerMenuAction(
            id: 'model-info',
            label: 'Datos del modelo',
            icon: AppIcons.dataFor(context, AppIconMeaning.modelDetails),
            enabled: canRotate,
            onTap: _showModelInfo,
          ),
        ],
      ),
      _ViewerMenuGroup(
        id: 'capture',
        label: 'Captura',
        icon: AppIcons.dataFor(context, AppIconMeaning.capture),
        actions: <_ViewerMenuAction>[
          _ViewerMenuAction(
            id: 'capture-model',
            label: 'Captura',
            icon: AppIcons.dataFor(context, AppIconMeaning.screenshot),
            enabled: canRotate,
            onTap: _captureScreenshot,
          ),
        ],
      ),
      if (AppSettings.instance.developerToolsEnabled)
        _ViewerMenuGroup(
          id: 'developer',
          label: 'Desarrollador',
          icon: AppIcons.dataFor(context, AppIconMeaning.developer),
          actions: <_ViewerMenuAction>[
            _ViewerMenuAction(
              id: 'developer-diagnostics',
              label: 'Diagnóstico de rendimiento',
              icon: AppIcons.dataFor(context, AppIconMeaning.diagnostics),
              enabled: canProbe,
              onTap: _toggleDiagnostics,
            ),
          ],
        ),
    ];
  }

  void _showModelInfo() {
    unawaited(_openModelInfo());
  }

  Future<void> _openModelInfo() async {
    if (!_controller.isModelReady) return;
    await _controller.refreshDiagnostics();
    if (!mounted || !_controller.isModelReady) return;
    final Future<ModelInfo> future = _controller.loadModelInfo();
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (BuildContext sheetContext) {
          final ViewerDiagnostics? diagnostics = _controller.diagnostics;
          final List<double?> dimensionsMeters = <double?>[
            diagnostics?.dimensionX,
            diagnostics?.dimensionY,
            diagnostics?.dimensionZ,
          ];
          return FutureBuilder<ModelInfo>(
            future: future,
            builder: (BuildContext context, AsyncSnapshot<ModelInfo> snapshot) {
              final Object? error = snapshot.error;
              final String? errorMessage = error == null
                  ? null
                  : error is FilamentException
                  ? '${error.code}: ${error.message}'
                  : 'No se pudieron leer los datos: $error';
              return ModelInfoSheet(
                info: snapshot.data,
                unit: _measurementUnit,
                dimensionsMeters: dimensionsMeters,
                isLoading: snapshot.connectionState != ConnectionState.done,
                errorMessage: errorMessage,
                onRetry: error == null
                    ? null
                    : () {
                        Navigator.of(sheetContext).pop();
                        _showModelInfo();
                      },
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _captureScreenshot() async {
    if (!_controller.isModelReady || _captureInProgress) return;
    _captureInProgress = true;
    final Stopwatch total = Stopwatch()..start();
    setState(() => _captureFlash = true);
    unawaited(HapticFeedback.mediumImpact());
    _captureFlashTimer?.cancel();
    _captureFlashTimer = Timer(const Duration(milliseconds: 180), () {
      if (mounted) setState(() => _captureFlash = false);
    });
    _captureSavingTimer?.cancel();
    _captureSavingTimer = Timer(const Duration(seconds: 1), () {
      if (!mounted) return;
      setState(() => _captureSaving = true);
    });
    try {
      final Uint8List png = await _capturePng();
      if (!mounted) return;
      final String fileName = captureFileName(
        _source.title,
        DateTime.now(),
      );
      final Stopwatch saving = Stopwatch()..start();
      final ScreenshotReceipt receipt = await _controller.saveScreenshot(
        png: png,
        fileName: fileName,
      );
      saving.stop();
      _captureSaveMs = saving.elapsedMilliseconds;
      total.stop();
      _captureTotalMs = total.elapsedMilliseconds;
      if (!mounted) return;
      _captureSavingTimer?.cancel();
      ScaffoldMessenger.of(context)
        ..removeCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 8),
            content: Row(
              children: <Widget>[
                Expanded(
                  child: const Text('Captura guardada'),
                ),
                TextButton(
                  onPressed: () => unawaited(_showCapturePreview(png)),
                  child: const Text('Ver'),
                ),
                TextButton(
                  onPressed: () => unawaited(
                    _shareScreenshot(receipt.shareToken),
                  ),
                  child: const Text('Compartir'),
                ),
              ],
            ),
          ),
        );
    } on FilamentException catch (error) {
      total.stop();
      _captureTotalMs = total.elapsedMilliseconds;
      _showProbeMessage('Error al crear la captura: ${error.code}: ${error.message}');
    } catch (error) {
      total.stop();
      _captureTotalMs = total.elapsedMilliseconds;
      _showProbeMessage('Error al crear la captura: $error');
    } finally {
      _captureInProgress = false;
      _captureSavingTimer?.cancel();
      _captureSavingTimer = null;
      if (mounted && _captureSaving) {
        setState(() => _captureSaving = false);
      }
    }
  }

  Future<void> _shareScreenshot(String shareToken) async {
    try {
      await _controller.shareScreenshot(shareToken);
    } on FilamentException catch (error) {
      _showProbeMessage('${error.code}: ${error.message}');
    }
  }

  Future<void> _showCapturePreview(Uint8List png) async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) => Dialog.fullscreen(
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Captura'),
            actions: <Widget>[
              IconButton(
                tooltip: 'Cerrar',
                onPressed: () => Navigator.of(context).pop(),
                icon: AppIcons.icon(AppIconMeaning.close),
              ),
            ],
          ),
          body: Center(
            child: InteractiveViewer(
              minScale: 0.5,
              maxScale: 4,
              child: Image.memory(png, fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    );
  }

  Future<Uint8List> _capturePng({
    int? thumbnailSize,
  }) async {
    final ui.Image image = await _captureRenderedImage(
      maxPixelDimension: thumbnailSize == null ? null : thumbnailSize * 2,
    );
    final Stopwatch encoding = Stopwatch()..start();
    try {
      if (thumbnailSize != null) {
        return await _encodeThumbnail(image, thumbnailSize);
      }
      final ByteData? data = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      if (data == null) throw StateError('Flutter no pudo codificar el PNG.');
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      encoding.stop();
      if (thumbnailSize == null) {
        _captureEncodeMs = encoding.elapsedMilliseconds;
      }
      image.dispose();
    }
  }

  Future<ui.Image> _captureRenderedImage({
    int? maxPixelDimension,
  }) async {
    final double devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
    final Stopwatch frameWait = Stopwatch()..start();
    CapturedFrame? nativeFrame;
    Exception? nativeCaptureError;
    try {
      nativeFrame = await _controller.capturePixels();
    } on Exception catch (error) {
      nativeCaptureError = error;
    }
    frameWait.stop();
    _captureFrameWaitMs = frameWait.elapsedMilliseconds;
    if (nativeFrame == null) {
      final String detail = nativeCaptureError?.toString() ??
          'El canal no devolvió píxeles del framebuffer.';
      throw FilamentException(
        ViewerErrorCodes.captureFailed,
        'No se pudo leer el framebuffer: $detail',
      );
    }
    if (nativeFrame.modelPixelCount == 0) {
      throw const FilamentException(
        ViewerErrorCodes.captureFailed,
        'La captura nativa no contiene píxeles visibles del modelo.',
      );
    }
    final Stopwatch readAndImage = Stopwatch()..start();
    final BuildContext? boundaryContext = _captureBoundaryKey.currentContext;
    final RenderObject? renderObject = boundaryContext?.findRenderObject();
    if (renderObject is! RenderRepaintBoundary ||
        !renderObject.hasSize ||
        renderObject.size.isEmpty) {
      readAndImage.stop();
      throw StateError('El área del visor todavía no está lista para capturar.');
    }

    final double pixelRatio = capturePixelRatio(
      devicePixelRatio: devicePixelRatio,
      logicalWidth: renderObject.size.width,
      logicalHeight: renderObject.size.height,
      maxPixelDimension: maxPixelDimension,
    );
    final ui.Image image = await renderObject.toImage(
      pixelRatio: pixelRatio,
    );
    readAndImage.stop();
    _captureReadToImageMs = readAndImage.elapsedMilliseconds;
    var imageDisposed = false;
    try {
      final ByteData? rgbaData = await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (rgbaData == null) {
        throw StateError('No se pudo verificar el contenido de la captura.');
      }
      final Uint8List rgba = rgbaData.buffer.asUint8List(
        rgbaData.offsetInBytes,
        rgbaData.lengthInBytes,
      );
      final bool containsTexture = captureContainsModelPixels(
        flutterRgba: rgba,
        flutterWidth: image.width,
        flutterHeight: image.height,
        nativeFrame: nativeFrame,
      );
      if (containsTexture) return image;

      final int width = image.width;
      final int height = image.height;
      final Uint8List composed = compositeNativePixels(
        backgroundRgba: rgba,
        width: width,
        height: height,
        nativeFrame: nativeFrame,
      );
      image.dispose();
      imageDisposed = true;
      final Completer<ui.Image> decoded = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        composed,
        width,
        height,
        ui.PixelFormat.rgba8888,
        decoded.complete,
      );
      return await decoded.future;
    } catch (_) {
      if (!imageDisposed) image.dispose();
      rethrow;
    }
  }

  Future<Uint8List> _encodeThumbnail(ui.Image image, int size) async {
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final ui.Canvas canvas = ui.Canvas(
      recorder,
      Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
    );
    canvas.drawColor(_themeBackground(context), ui.BlendMode.src);
    final Size sourceSize = Size(image.width.toDouble(), image.height.toDouble());
    final Size targetSize = Size.square(size.toDouble());
    final FittedSizes fit = applyBoxFit(BoxFit.cover, sourceSize, targetSize);
    final Rect sourceRect = Alignment.center.inscribe(fit.source, Offset.zero & sourceSize);
    final Rect destinationRect = Alignment.center.inscribe(
      fit.destination,
      Offset.zero & targetSize,
    );
    canvas.drawImageRect(
      image,
      sourceRect,
      destinationRect,
      Paint()..filterQuality = FilterQuality.medium,
    );
    final ui.Image thumbnail = await recorder.endRecording().toImage(size, size);
    try {
      final ByteData? data = await thumbnail.toByteData(
        format: ui.ImageByteFormat.png,
      );
      if (data == null) throw StateError('No se pudo codificar la miniatura.');
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      thumbnail.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop:
          !_menuExpanded &&
          !_showDiagnostics &&
          !_piecesPanelOpen &&
          _controller.selectedPiece == null,
      onPopInvokedWithResult: _onPopInvoked,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: TickerMode(
          enabled: _screenVisible,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
            Positioned.fill(
              child: RepaintBoundary(
                key: _captureBoundaryKey,
                child: FilamentView(
                  controller: _controller,
                  onCreated: _handleCreated,
                  onTap: _handleModelTap,
                  onGestureStart: _closeMenu,
                  onCameraMoved: _markViewFree,
                  onCameraReset: _markViewIsometric,
                  borderRadius: 0,
                    msaaEnabled: AppSettings.instance.msaaEnabled,
                    invertZoom: AppSettings.instance.invertZoom,
                    invertVerticalRotation:
                      AppSettings.instance.invertVerticalRotation,
                    rotationSensitivity:
                      AppSettings.instance.rotationSensitivity,
                    zoomToFocalPoint:
                      AppSettings.instance.zoomToFocalPoint,
                  clearColor: _clearColorForScene(context),
                  backgroundColor: _sceneSettings.background.color,
                ),
              ),
            ),
            Positioned.fill(
              child: ListenableBuilder(
                listenable: _controller,
                builder: (BuildContext context, Widget? _) {
                  final bool busy =
                      _controller.status == ViewerStatus.creating ||
                      _controller.status == ViewerStatus.loading;
                  final bool canRotate =
                      _controller.status == ViewerStatus.ready;
                  final bool canProbe = _controller.hasViewer;
                  final AppPalette palette = AppPalette.of(context);
                  final AppThemePack activeThemePack =
                      AppThemePack.of(context);
                  final ViewerAnimationInfo? animation =
                      _controller.animationInfo;
                  final bool showAnimationBar =
                      _controlsVisible &&
                      !_piecesPanelOpen &&
                      canRotate &&
                      (animation?.hasAnimations ?? false);
                  final bool showMeasurementPanel =
                      _boundsEnabled && canRotate && !_piecesPanelOpen;
                  final double animationBottomReserve = showAnimationBar
                      ? _animationPanelHeight + AppSpacing.md
                      : 0;
                  final double measurementBottomReserve =
                      showMeasurementPanel ? AppSpacing.sm * 2 + 48 : 0;
                  final double menuBottomOffset =
                      animationBottomReserve + measurementBottomReserve;
                  final List<_ViewerMenuGroup> groups = _menuGroups(
                    canProbe: canProbe,
                    canRotate: canRotate,
                    canMeasure: canRotate,
                    canPieces: (_controller.pieceSnapshot?.pieceCount ?? 0) >= 2,
                  );
                  final PieceInfo? selectedPiece = _controller.selectedPiece;
                  final PieceSnapshot? pieceSnapshot =
                      _controller.pieceSnapshot;

                  return Stack(
                    children: <Widget>[
                      if (busy)
                        Positioned.fill(
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.lg,
                              ),
                              child: GlassPanel(

                                opacity: ViewerControlContrast.panelOpacity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.lg,
                                  vertical: AppSpacing.md,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    if (activeThemePack.loadingStyle ==
                                        'arcadeDots')
                                      ArcadeLoader(
                                        reduceMotion:
                                            AppSettings.instance.reduceMotion,
                                      )
                                    else
                                      const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                    const SizedBox(width: AppSpacing.md),
                                    Flexible(
                                      child: Text(
                                        _controller.status ==
                                                ViewerStatus.creating
                                            ? 'Iniciando motor 3D…'
                                            : 'Cargando ${_source.title}…',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(
                                          context,
                                        ).textTheme.bodyMedium,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (_controller.status == ViewerStatus.error)
                        Positioned.fill(
                          child: Center(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(AppSpacing.xl),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 400,
                                ),
                                child: _ErrorCard(
                                  palette: palette,
                                  message: viewerErrorMessage(
                                    _controller.errorCode,
                                  ),
                                  code: _controller.errorCode,
                                  detail: _controller.errorMessage,
                                  onRetry: _retry,
                                  onBack: _back,
                                ),
                              ),
                            ),
                          ),
                        ),
                      Positioned.fill(
                        child: AnimatedOpacity(
                          opacity: _controlsVisible ? 1 : 0,
                          duration: MediaQuery.of(context).disableAnimations
                              ? Duration.zero
                              : _controlsFadeDuration,
                          curve: AppCurves.easeInOutCubic,
                          child: IgnorePointer(
                            ignoring: !_controlsVisible,
                            child: AppSafeArea(
                              child: LayoutBuilder(
                                builder:
                                    (
                                      BuildContext context,
                                      BoxConstraints constraints,
                                    ) {
                                      final double panelWidth = math
                                          .min(
                                            280.0,
                                            math.max(
                                              0.0,
                                              constraints.maxWidth - 80,
                                            ),
                                          )
                                          .toDouble();
                                      final double groupTop = math.min(
                                        AppSpacing.sm,
                                        math.max(
                                          0.0,
                                          constraints.maxHeight - 56,
                                        ),
                                      ).toDouble();
                                      final double groupBottom = math.min(
                                        menuBottomOffset + AppSpacing.lg + 56,
                                        math.max(
                                          0.0,
                                          constraints.maxHeight -
                                              groupTop -
                                              56,
                                        ),
                                      ).toDouble();
                                      final double menuControlBottomOffset =
                                          math.min(
                                            AppSpacing.lg + menuBottomOffset,
                                            math.max(
                                              0.0,
                                              groupBottom -
                                                  AppSpacing.sm -
                                                  48,
                                            ),
                                          ).toDouble();
                                      return Stack(
                                        children: <Widget>[
                                          if (_menuExpanded)
                                            Positioned.fill(
                                              child: GestureDetector(
                                                behavior: HitTestBehavior
                                                    .translucent,
                                                onTap: _closeMenu,
                                                child: const SizedBox.expand(),
                                              ),
                                            ),
                                          Positioned(
                                            top: AppSpacing.sm,
                                            left: AppSpacing.sm,
                                            right: 64,
                                            child: Row(
                                              children: <Widget>[
                                                _CircleControl(
                                                  tooltip: 'Atrás',
                                                  icon: AppIcons.dataFor(context,
                                                    AppIconMeaning.back,
                                                  ),
                                                  palette: palette,
                                                  onPressed: _handleBack,
                                                ),
                                                const SizedBox(
                                                  width: AppSpacing.sm,
                                                ),
                                                Expanded(
                                                  child: Row(
                                                    children: <Widget>[
                                                      Expanded(
                                                        child: GestureDetector(
                                                          behavior:
                                                              HitTestBehavior
                                                                  .opaque,
                                                          onTap: _closeMenu,
                                                          child: GlassPanel(

                                                            opacity:
                                                                ViewerControlContrast
                                                                    .panelOpacity,
                                                            borderRadius:
                                                                AppRadius.pill,
                                                            padding:
                                                                const EdgeInsets
                                                                    .symmetric(
                                                              horizontal:
                                                                  AppSpacing.md,
                                                              vertical:
                                                                  AppSpacing.sm,
                                                            ),
                                                            child: Text(
                                                              _source.title,
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: Theme.of(
                                                                context,
                                                              ).textTheme.bodyMedium?.copyWith(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                      if (pieceSnapshot != null)
                                                        Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .only(
                                                            left: AppSpacing.xs,
                                                          ),
                                                          child: ConstrainedBox(
                                                            constraints:
                                                                BoxConstraints(
                                                              maxWidth: math
                                                                  .min(
                                                                    170.0,
                                                                    constraints
                                                                            .maxWidth *
                                                                        0.52,
                                                                  )
                                                                  .toDouble(),
                                                            ),
                                                            child:
                                                                PieceResetChip(
                                                              snapshot:
                                                                  pieceSnapshot,
                                                              onPressed: () =>
                                                                  unawaited(
                                                                    _resetPieces(),
                                                                  ),
                                                            ),
                                                          ),
                                                        ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          if (selectedPiece != null)
                                            Positioned(
                                              top: 62,
                                              left: AppSpacing.sm,
                                              right: AppSpacing.sm,
                                              child: Align(
                                                alignment: Alignment.topCenter,
                                                child: PieceInfoCard(
                                                  piece: selectedPiece,
                                                  unit: _measurementUnit,
                                                  isolationActive:
                                                      pieceSnapshot
                                                              ?.isolationActive ==
                                                          true &&
                                                      pieceSnapshot
                                                              ?.isolatedPieceId ==
                                                          selectedPiece.id,
                                                  cameraFocused:
                                                      pieceSnapshot
                                                              ?.cameraFocused ??
                                                          false,
                                                  onClose: () async {
                                                    await _clearSelectedPiece();
                                                  },
                                                  onToggleVisibility:
                                                      _toggleSelectedVisibility,
                                                  onToggleIsolation:
                                                      _toggleSelectedIsolation,
                                                  onToggleFocus:
                                                      _toggleSelectedFocus,
                                                ),
                                              ),
                                            ),
                                          if (_piecesPanelOpen &&
                                              pieceSnapshot != null)
                                            Positioned(
                                              left: 0,
                                              right: 0,
                                              bottom: 0,
                                              height: constraints.maxHeight *
                                                  _piecesPanelHeightFraction,
                                              child: PiecesPanel(
                                                snapshot: pieceSnapshot,
                                                modelName: _source.title,
                                                onClose: _closePiecesPanel,
                                                onShowAll: () async {
                                                  await _performPieceAction(
                                                    _controller.showAllPieces,
                                                  );
                                                },
                                                onSelectPiece: (String id) async {
                                                  await _performPieceAction(
                                                      () => _controller
                                                          .selectPiece(
                                                            id,
                                                            reframeIfFocused:
                                                                true,
                                                          ),
                                                  );
                                                },
                                                onToggleVisibility:
                                                    (String id) async {
                                                      final PieceInfo? piece =
                                                          _controller
                                                              .pieceSnapshot
                                                              ?.pieceById(id);
                                                      if (piece == null) return;
                                                      await _performPieceAction(
                                                        () => _controller
                                                            .setPieceVisible(
                                                              id,
                                                              !piece.visible,
                                                            ),
                                                      );
                                                    },
                                                onIsolatePiece: (String id) async {
                                                  await _performPieceAction(
                                                      () {
                                                        final PieceSnapshot?
                                                            current =
                                                            _controller
                                                                .pieceSnapshot;
                                                        return current
                                                                    ?.isolationActive ==
                                                                true &&
                                                            current
                                                                    ?.isolatedPieceId ==
                                                                id
                                                            ? _controller
                                                                .clearIsolation()
                                                            : _controller
                                                                .isolatePiece(
                                                                  id,
                                                                );
                                                      },
                                                  );
                                                },
                                                onClearIsolation: () async {
                                                  await _performPieceAction(
                                                    _controller.clearIsolation,
                                                  );
                                                },
                                                onFocusPiece: (String id) async {
                                                  await _performPieceAction(
                                                      () {
                                                        final PieceSnapshot?
                                                            current =
                                                            _controller
                                                                .pieceSnapshot;
                                                        return current
                                                                    ?.cameraFocused ==
                                                                true
                                                            ? _controller
                                                                .restorePieceCamera()
                                                            : _controller
                                                                .focusPiece(
                                                                  id,
                                                                );
                                                      },
                                                  );
                                                },
                                                onRestoreCamera: () async {
                                                  await _performPieceAction(
                                                    _controller.restorePieceCamera,
                                                  );
                                                },
                                                onCopyName: _copyPieceName,
                                                onResize: (double delta) {
                                                  setState(() {
                                                    _piecesPanelHeightFraction =
                                                        (_piecesPanelHeightFraction -
                                                                delta /
                                                                    constraints
                                                                        .maxHeight)
                                                            .clamp(0.35, 0.70)
                                                            .toDouble();
                                                  });
                                                },
                                              ),
                                            ),
                                          Positioned(
                                            top: AppSpacing.sm,
                                            right: AppSpacing.sm,
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.end,
                                              children: <Widget>[
                                                _CircleControl(
                                                  tooltip: _showDiagnostics
                                                      ? 'Cerrar diagnóstico'
                                                      : 'Diagnóstico',
                                                  icon: _showDiagnostics
                                                      ? AppIcons.dataFor(context,
                                                          AppIconMeaning
                                                              .diagnosticsClose,
                                                        )
                                                      : AppIcons.dataFor(context,
                                                          AppIconMeaning
                                                              .diagnostics,
                                                        ),
                                                  palette: palette,
                                                  onPressed:
                                                      _toggleDiagnostics,
                                                  semanticValue:
                                                      _showDiagnostics
                                                      ? 'Abierto'
                                                      : 'Cerrado',
                                                ),
                                                if (_showDiagnostics) ...<Widget>[
                                                  const SizedBox(
                                                    height: AppSpacing.sm,
                                                  ),
                                                  SizedBox(
                                                    width: panelWidth,
                                                    child: ValueListenableBuilder<
                                                      ViewerDiagnostics?
                                                    >(
                                                      valueListenable: _controller
                                                          .diagnosticsListenable,
                                                      builder:
                                                          (
                                                            BuildContext context,
                                                            ViewerDiagnostics?
                                                            diagnostics,
                                                            Widget? child,
                                                          ) => _DiagnosticsPanel(
                                                            diagnostics:
                                                                diagnostics,
                                                            probeMessage:
                                                                _controller
                                                                    .probeMessage,
                                                            thumbnailGenerated:
                                                                _thumbnailGeneratedCount,
                                                            thumbnailFailed:
                                                                _thumbnailFailedCount,
                                                            thumbnailLastError:
                                                                _thumbnailLastError,
                                                            captureFrameWaitMs:
                                                                _captureFrameWaitMs,
                                                            captureReadToImageMs:
                                                                _captureReadToImageMs,
                                                            captureEncodeMs:
                                                                _captureEncodeMs,
                                                            captureSaveMs:
                                                                _captureSaveMs,
                                                            captureTotalMs:
                                                                _captureTotalMs,
                                                            includePerformance:
                                                              AppSettings
                                                                .instance
                                                                .developerToolsEnabled,
                                                            palette: palette,
                                                            maxHeight:
                                                                constraints
                                                                    .maxHeight *
                                                                0.45,
                                                            onCopy:
                                                                _copyDiagnostics,
                                                          ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          if (showMeasurementPanel)
                                            Positioned(
                                              left: AppSpacing.sm,
                                              right: AppSpacing.sm,
                                              bottom:
                                                  animationBottomReserve +
                                                  AppSpacing.sm,
                                              child: ValueListenableBuilder<
                                                ViewerDiagnostics?
                                              >(
                                                valueListenable: _controller
                                                    .diagnosticsListenable,
                                                builder:
                                                    (
                                                      BuildContext context,
                                                      ViewerDiagnostics?
                                                      diagnostics,
                                                      Widget? child,
                                                    ) => _MeasurementPanel(
                                                      diagnostics: diagnostics,
                                                      unit: _measurementUnit,
                                                      onCycleUnit:
                                                          _cycleMeasurementUnit,
                                                    ),
                                              ),
                                            ),
                                          if (showAnimationBar)
                                            Positioned(
                                              left: AppSpacing.sm,
                                              right: AppSpacing.sm,
                                              bottom: AppSpacing.sm,
                                              child: _AnimationBar(
                                                info: animation!,
                                                palette: palette,
                                                onSelectionFeedback: () =>
                                                    unawaited(
                                                      _selectionHapticFeedback(),
                                                    ),
                                                onPlayPause:
                                                    _toggleAnimationPlayback,
                                                onSelectAnimation:
                                                    _playAnimation,
                                                onSeek: _seekAnimation,
                                                onSpeedChanged:
                                                    _setAnimationSpeed,
                                                onLoopChanged:
                                                    _setAnimationLoop,
                                              ),
                                            ),
                                          if (canProbe && !_piecesPanelOpen)
                                            Positioned(
                                              right: AppSpacing.sm,
                                              bottom: menuControlBottomOffset,
                                              child: _ViewCycleButton(
                                                label: _viewState.label,
                                                enabled: canRotate,
                                                onPressed: _advanceView,
                                              ),
                                            ),
                                          if (!_piecesPanelOpen)
                                            Positioned.fill(
                                              child: _SpeedDial(
                                                groups: groups,
                                                expanded: _menuExpanded,
                                                activeGroup: _activeMenuGroup,
                                                menuAnimation: _menuAnimation,
                                                actionsAnimation:
                                                    _actionsAnimation,
                                                onToggle: _toggleMenu,
                                                onSelectGroup:
                                                    _selectMenuGroup,
                                                onAction:
                                                    (_ViewerMenuAction action) {
                                                      unawaited(
                                                        _selectionHapticFeedback(),
                                                      );
                                                      action.onTap();
                                                      _closeMenu();
                                                    },
                                                availableHeight: math.max(
                                                  0,
                                                  constraints.maxHeight -
                                                      menuBottomOffset,
                                                ).toDouble(),
                                                bottomOffset: menuBottomOffset,
                                                controlBottomOffset:
                                                    menuControlBottomOffset,
                                                palette: palette,
                                              ),
                                            ),
                                        ],
                                      );
                                    },
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: _captureFlash ? 0.62 : 0,
                  duration: const Duration(milliseconds: 80),
                  child: const ColoredBox(color: Colors.white),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: Center(
                  child: AnimatedSwitcher(
                    duration: MediaQuery.of(context).disableAnimations
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    switchInCurve: AppCurves.easeOutCubic,
                    switchOutCurve: AppCurves.easeInOutCubic,
                    child: _captureSaving
                        ? GlassPanel(
                            key: const ValueKey<String>('capture-saving'),

                            opacity: 0.88,
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.lg,
                              vertical: AppSpacing.md,
                            ),
                            child: SizedBox(
                              width: 240,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    'Guardando captura…',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                  const SizedBox(height: AppSpacing.md),
                                  const LinearProgressIndicator(minHeight: 3),
                                ],
                              ),
                            ),
                          )
                        : const SizedBox.shrink(
                            key: ValueKey<String>('capture-idle'),
                          ),
                  ),
                ),
              ),
            ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _copyDiagnostics() async {
    final String text = _formatDiagnostics(
      _controller.diagnostics,
      includePerformance: AppSettings.instance.developerToolsEnabled,
      probeMessage: _controller.probeMessage,
      thumbnailGenerated: _thumbnailGeneratedCount,
      thumbnailFailed: _thumbnailFailedCount,
      thumbnailLastError: _thumbnailLastError,
      captureFrameWaitMs: _captureFrameWaitMs,
      captureReadToImageMs: _captureReadToImageMs,
      captureEncodeMs: _captureEncodeMs,
      captureSaveMs: _captureSaveMs,
      captureTotalMs: _captureTotalMs,
    );
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } on PlatformException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'No se pudo copiar el diagnóstico: ${error.message ?? error.code}',
          ),
        ),
      );
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Diagnóstico copiado')),
    );
  }
}

/// Tarjeta de error: mensaje amigable, detalle tecnico y dos salidas.
class _ErrorCard extends StatelessWidget {
  const _ErrorCard({
    required this.palette,
    required this.message,
    required this.code,
    required this.detail,
    required this.onRetry,
    required this.onBack,
  });

  final AppPalette palette;
  final String message;
  final String? code;
  final String? detail;
  final VoidCallback onRetry;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return GlassPanel(

      opacity: ViewerControlContrast.panelOpacity,
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AppIcons.icon(
            AppIconMeaning.error,
            size: 24,
            color: palette.error,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'No se pudo abrir el modelo',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: palette.textSecondary,
            ),
          ),
          if (detail != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Text(
              code == null ? detail! : 'Código: $code · $detail',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          AppButton(
            label: 'Reintentar',
            icon: AppIcons.dataFor(context, AppIconMeaning.reload),
            expand: true,
            onPressed: onRetry,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppButton(
            label: 'Volver',
            icon: AppIcons.dataFor(context, AppIconMeaning.back),
            variant: AppButtonVariant.secondary,
            expand: true,
            onPressed: onBack,
          ),
        ],
      ),
    );
  }
}

class _CircleControl extends StatelessWidget {
  const _CircleControl({
    required this.tooltip,
    required this.icon,
    required this.palette,
    required this.onPressed,
    this.isActive = false,
    this.semanticValue,
  });

  final String tooltip;
  final IconData icon;
  final AppPalette palette;
  final VoidCallback? onPressed;
  final bool isActive;
  final String? semanticValue;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: tooltip,
      value: semanticValue,
      onTap: onPressed,
      child: ExcludeSemantics(
        child: GlassPanel(

          opacity: ViewerControlContrast.panelOpacity,
          padding: EdgeInsets.zero,
          borderRadius: AppRadius.pill,
          child: IconButton(
            tooltip: tooltip,
            onPressed: onPressed,
            iconSize: 20,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 48, height: 48),
            color: isActive ? palette.accent : palette.textPrimary,
            icon: Icon(icon),
          ),
        ),
      ),
    );
  }
}

class _AnimationBar extends StatefulWidget {
  const _AnimationBar({
    required this.info,
    required this.palette,
    required this.onSelectionFeedback,
    required this.onPlayPause,
    required this.onSelectAnimation,
    required this.onSeek,
    required this.onSpeedChanged,
    required this.onLoopChanged,
  });

  final ViewerAnimationInfo info;
  final AppPalette palette;
  final VoidCallback onSelectionFeedback;
  final VoidCallback onPlayPause;
  final ValueChanged<int> onSelectAnimation;
  final ValueChanged<double> onSeek;
  final ValueChanged<double> onSpeedChanged;
  final ValueChanged<bool> onLoopChanged;

  @override
  State<_AnimationBar> createState() => _AnimationBarState();
}

class _AnimationBarState extends State<_AnimationBar> {
  double? _seekValue;

  @override
  void didUpdateWidget(covariant _AnimationBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.info.selectedIndex != widget.info.selectedIndex ||
        oldWidget.info.selectedAnimation?.duration !=
            widget.info.selectedAnimation?.duration) {
      _seekValue = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ViewerAnimationClip? selected = widget.info.selectedAnimation;
    if (selected == null) return const SizedBox.shrink();
    final double duration = selected.duration;
    final double sliderMaximum = duration > 0 ? duration : 1;
    final double sliderValue = (_seekValue ?? widget.info.currentTime)
        .clamp(0.0, duration)
        .toDouble();
    final String speedLabel = widget.info.speed == 0.5
        ? '0.5×'
        : '${widget.info.speed.toInt()}×';
    final TextStyle timeStyle =
        (Theme.of(context).textTheme.labelSmall ?? const TextStyle()).copyWith(
          color: widget.palette.textSecondary,
          fontFeatures: const <ui.FontFeature>[ui.FontFeature.tabularFigures()],
        );

    return GlassPanel(

      opacity: ViewerControlContrast.panelOpacity,
      borderRadius: AppRadius.md,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              IconButton(
                tooltip: widget.info.isPlaying
                    ? 'Pausar animación'
                    : 'Reproducir animación',
                onPressed: () {
                  widget.onSelectionFeedback();
                  widget.onPlayPause();
                },
                icon: Icon(
                  widget.info.isPlaying
                      ? AppIcons.dataFor(context, AppIconMeaning.pause)
                      : AppIcons.dataFor(context, AppIconMeaning.play),
                ),
                color: widget.palette.textPrimary,
                constraints: const BoxConstraints.tightFor(
                  width: 48,
                  height: 48,
                ),
                padding: EdgeInsets.zero,
              ),
              const SizedBox(width: AppSpacing.xs),
              if (widget.info.animations.length > 1)
                Expanded(
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      value:
                          widget.info.selectedIndex ??
                          widget.info.animations.first.index,
                      isExpanded: true,
                      items: <DropdownMenuItem<int>>[
                        for (final ViewerAnimationClip animation
                            in widget.info.animations)
                          DropdownMenuItem<int>(
                            value: animation.index,
                            child: Text(
                              animation.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (int? index) {
                        if (index != null) {
                          widget.onSelectionFeedback();
                          widget.onSelectAnimation(index);
                        }
                      },
                    ),
                  ),
                )
              else
                Expanded(
                  child: Text(
                    selected.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                '${_formatAnimationTime(sliderValue)} / '
                '${_formatAnimationTime(duration)}',
                maxLines: 1,
                style: timeStyle,
              ),
            ],
          ),
          Row(
            children: <Widget>[
              Expanded(
                child: Slider(
                  min: 0,
                  max: sliderMaximum,
                  value: sliderValue,
                  onChanged: duration <= 0
                      ? null
                      : (double value) {
                          setState(() => _seekValue = value);
                          widget.onSeek(value);
                        },
                  onChangeEnd: (_) => setState(() => _seekValue = null),
                ),
              ),
              PopupMenuButton<double>(
                tooltip: 'Velocidad',
                onSelected: (double speed) {
                  widget.onSelectionFeedback();
                  widget.onSpeedChanged(speed);
                },
                itemBuilder: (BuildContext context) => <PopupMenuEntry<double>>[
                  for (final double speed in <double>[0.5, 1, 2])
                    PopupMenuItem<double>(
                      value: speed,
                      child: Text(
                        speed == 0.5 ? '0.5×' : '${speed.toInt()}×',
                      ),
                    ),
                ],
                child: SizedBox(
                  width: 56,
                  height: 48,
                  child: Center(
                    child: Text(
                      speedLabel,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: widget.info.loop ? 'Desactivar bucle' : 'Activar bucle',
                onPressed: () {
                  widget.onSelectionFeedback();
                  widget.onLoopChanged(!widget.info.loop);
                },
                icon: Icon(
                  AppIcons.dataFor(context,
                    widget.info.loop
                        ? AppIconMeaning.loop
                        : AppIconMeaning.loopOnce,
                  ),
                  color: widget.info.loop
                      ? widget.palette.accent
                      : widget.palette.textSecondary,
                ),
                constraints: const BoxConstraints.tightFor(
                  width: 48,
                  height: 48,
                ),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _formatAnimationTime(double seconds) {
  final int wholeSeconds = seconds.floor();
  final int minutes = wholeSeconds ~/ 60;
  final int remainingSeconds = wholeSeconds % 60;
  final int tenths =
      ((seconds - wholeSeconds) * 10).floor().clamp(0, 9).toInt();
  return '${minutes.toString().padLeft(2, '0')}:'
      '${remainingSeconds.toString().padLeft(2, '0')}.$tenths';
}

class _MeasurementPanel extends StatelessWidget {
  const _MeasurementPanel({
    required this.diagnostics,
    required this.unit,
    required this.onCycleUnit,
  });

  final ViewerDiagnostics? diagnostics;
  final MeasurementUnit unit;
  final VoidCallback onCycleUnit;

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = AppPalette.of(context);
    final List<Color> axisColors = <Color>[
      palette.error,
      palette.success,
      palette.accent,
    ];
    final TextStyle measurementStyle = AppType.numericFor(context).copyWith(
      color: palette.textPrimary,
    );
    return Semantics(
      label: 'Dimensiones del modelo en ${unit.label}',
      child: GlassPanel(

        opacity: ViewerControlContrast.panelOpacity,
        borderRadius: AppRadius.md,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text.rich(
                  TextSpan(
                    style: measurementStyle,
                    children: <InlineSpan>[
                      TextSpan(
                        text: formatMeasurement(
                          diagnostics?.dimensionX,
                          unit,
                        ),
                        style: TextStyle(color: axisColors[0]),
                      ),
                      const TextSpan(text: ' × '),
                      TextSpan(
                        text: formatMeasurement(
                          diagnostics?.dimensionY,
                          unit,
                        ),
                        style: TextStyle(color: axisColors[1]),
                      ),
                      const TextSpan(text: ' × '),
                      TextSpan(
                        text: formatMeasurement(
                          diagnostics?.dimensionZ,
                          unit,
                        ),
                        style: TextStyle(color: axisColors[2]),
                      ),
                      TextSpan(text: ' ${unit.label}'),
                    ],
                  ),
                  maxLines: 1,
                  softWrap: false,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            ActionChip(
              label: Text(unit.label),
              onPressed: onCycleUnit,
              visualDensity: VisualDensity.standard,
              materialTapTargetSize: MaterialTapTargetSize.padded,
              labelStyle: TextStyle(color: palette.textPrimary),
              tooltip: 'Cambiar unidad',
            ),
          ],
        ),
      ),
    );
  }
}

class _ViewCycleButton extends StatelessWidget {
  const _ViewCycleButton({
    required this.label,
    required this.enabled,
    required this.onPressed,
  });

  final String label;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = AppPalette.of(context);
    return Semantics(
      button: true,
      enabled: enabled,
      label: 'Vista actual: $label',
      onTap: enabled ? onPressed : null,
      child: ExcludeSemantics(
        child: GlassPanel(

          opacity: ViewerControlContrast.panelOpacity,
          borderRadius: AppRadius.pill,
          padding: EdgeInsets.zero,
          child: TextButton.icon(
            onPressed: enabled ? onPressed : null,
            icon: AppIcons.icon(AppIconMeaning.views),
            label: Text(label),
            style: TextButton.styleFrom(
              foregroundColor: palette.textPrimary,
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
              ),
              tapTargetSize: MaterialTapTargetSize.padded,
            ),
          ),
        ),
      ),
    );
  }
}

class _ViewerMenuAction {
  const _ViewerMenuAction({
    required this.id,
    required this.label,
    required this.icon,
    required this.onTap,
    this.enabled = true,
    this.isActive,
  });

  final String id;
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool enabled;
  final bool? isActive;
}

class _ViewerMenuGroup {
  const _ViewerMenuGroup({
    required this.id,
    required this.label,
    required this.icon,
    required this.actions,
  });

  final String id;
  final String label;
  final IconData icon;
  final List<_ViewerMenuAction> actions;
}

class _SpeedDial extends StatefulWidget {
  const _SpeedDial({
    required this.groups,
    required this.expanded,
    required this.activeGroup,
    required this.menuAnimation,
    required this.actionsAnimation,
    required this.onToggle,
    required this.onSelectGroup,
    required this.onAction,
    required this.availableHeight,
    required this.bottomOffset,
    required this.controlBottomOffset,
    required this.palette,
  });

  final List<_ViewerMenuGroup> groups;
  final bool expanded;
  final String? activeGroup;
  final Animation<double> menuAnimation;
  final Animation<double> actionsAnimation;
  final VoidCallback onToggle;
  final ValueChanged<String> onSelectGroup;
  final ValueChanged<_ViewerMenuAction> onAction;
  final double availableHeight;
  final double bottomOffset;
  final double controlBottomOffset;
  final AppPalette palette;

  @override
  State<_SpeedDial> createState() => _SpeedDialState();
}

class _SpeedDialState extends State<_SpeedDial> {
  final ScrollController _groupScrollController = ScrollController();
  final GlobalKey _groupViewportKey = GlobalKey();
  final GlobalKey _stackKey = GlobalKey();
  final Map<String, GlobalKey> _groupTargetKeys = <String, GlobalKey>{};
  final Map<String, LayerLink> _groupLinks = <String, LayerLink>{};
  double _actionPanelHeight = 0;
  double _actionTop = 0;
  double _actionBottom = 0;
  double _actionVerticalOffset = 0;
  bool _positionUpdateScheduled = false;

  @override
  void initState() {
    super.initState();
    _groupScrollController.addListener(_scheduleActionPositionUpdate);
  }

  @override
  void didUpdateWidget(covariant _SpeedDial oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeGroup != widget.activeGroup) {
      _actionVerticalOffset = 0;
      _scheduleActionPositionUpdate();
    } else if (oldWidget.bottomOffset != widget.bottomOffset ||
        oldWidget.availableHeight != widget.availableHeight) {
      _scheduleActionPositionUpdate();
    }
  }

  @override
  void dispose() {
    _groupScrollController.removeListener(_scheduleActionPositionUpdate);
    _groupScrollController.dispose();
    super.dispose();
  }

  LayerLink _linkFor(_ViewerMenuGroup group) =>
      _groupLinks.putIfAbsent(group.id, () => LayerLink());

  GlobalKey _targetKeyFor(_ViewerMenuGroup group) =>
      _groupTargetKeys.putIfAbsent(group.id, () => GlobalKey());

  void _selectGroup(String groupId) {
    final bool closing = widget.activeGroup == groupId;
    if (!closing) _actionVerticalOffset = 0;
    widget.onSelectGroup(groupId);
  }

  void _scheduleActionPositionUpdate() {
    if (_positionUpdateScheduled || widget.activeGroup == null) return;
    _positionUpdateScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _positionUpdateScheduled = false;
      if (!mounted || widget.activeGroup == null) return;
      final BuildContext? targetContext =
          _groupTargetKeys[widget.activeGroup]?.currentContext;
      final BuildContext? stackContext = _stackKey.currentContext;
      if (targetContext == null || stackContext == null) return;
      final RenderObject? targetObject = targetContext.findRenderObject();
      final RenderObject? stackObject = stackContext.findRenderObject();
      if (targetObject is! RenderBox ||
          stackObject is! RenderBox ||
          !targetObject.hasSize ||
          !stackObject.hasSize) {
        return;
      }
      final Offset targetCenter = targetObject.localToGlobal(
        targetObject.size.center(Offset.zero),
      );
      final double localCenterY = stackObject.globalToLocal(targetCenter).dy;
      final double minCenter = _actionTop + _actionPanelHeight / 2;
      final double maxCenter = _actionBottom - _actionPanelHeight / 2;
      final double boundedCenter = localCenterY
          .clamp(minCenter, math.max(minCenter, maxCenter))
          .toDouble();
      final double nextOffset = boundedCenter - localCenterY;
      if ((_actionVerticalOffset - nextOffset).abs() > 0.1) {
        setState(() => _actionVerticalOffset = nextOffset);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        _actionTop = math
            .min(AppSpacing.sm, constraints.maxHeight)
            .toDouble();
        _actionBottom = math.max(
          _actionTop,
          constraints.maxHeight - widget.bottomOffset - AppSpacing.sm,
        ).toDouble();
        final double groupTop = math.min(
          AppSpacing.sm,
          math.max(0.0, constraints.maxHeight - 56),
        ).toDouble();
        final double groupBottom = math.min(
          widget.bottomOffset + AppSpacing.lg + 56,
          math.max(0.0, constraints.maxHeight - groupTop - 56),
        ).toDouble();
        return Stack(
          key: _stackKey,
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: <Widget>[
            Positioned(
              left: AppSpacing.sm,
              top: groupTop,
              bottom: groupBottom,
              width: 48,
              child: IgnorePointer(
                ignoring: !widget.expanded,
                child: KeyedSubtree(
                  key: _groupViewportKey,
                  child: ListView.builder(
                    key: const ValueKey<String>('viewer-menu-groups'),
                    controller: _groupScrollController,
                    reverse: true,
                    primary: false,
                    padding: EdgeInsets.zero,
                    physics: widget.expanded
                        ? const ClampingScrollPhysics()
                        : const NeverScrollableScrollPhysics(),
                    itemCount: widget.groups.length,
                    itemExtent: 56,
                    itemBuilder: (BuildContext context, int index) {
                      final _ViewerMenuGroup group = widget.groups[index];
                      return _buildGroup(
                        group,
                        index,
                        _linkFor(group),
                        _targetKeyFor(group),
                      );
                    },
                  ),
                ),
              ),
            ),
            for (final _ViewerMenuGroup group in widget.groups)
              if (widget.activeGroup == group.id)
                _buildActions(
                  group,
                  _linkFor(group),
                  constraints.maxWidth,
                  constraints.maxHeight,
                ),
            Positioned(
              left: AppSpacing.sm,
              bottom: widget.controlBottomOffset,
              child: _CircleControl(
                tooltip: widget.expanded
                    ? 'Cerrar herramientas'
                    : 'Herramientas',
                icon: AppIcons.dataFor(context,
                  widget.expanded ? AppIconMeaning.close : AppIconMeaning.add,
                ),
                palette: widget.palette,
                onPressed: widget.onToggle,
                isActive: widget.expanded,
                semanticValue: widget.expanded ? 'Abierto' : 'Cerrado',
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildGroup(
    _ViewerMenuGroup group,
    int index,
    LayerLink link,
    GlobalKey targetKey,
  ) {
    final double start = widget.groups.length < 2
        ? 0
        : 0.18 * index / (widget.groups.length - 1);
    final Interval interval = Interval(
      start,
      1,
      curve: AppCurves.easeOutCubic,
    );
    return AnimatedBuilder(
      key: ValueKey<String>(group.id),
      animation: widget.menuAnimation,
      builder: (BuildContext context, Widget? _) {
        final double value = interval.transform(widget.menuAnimation.value);
        return Visibility(
          visible: value > 0.001,
          maintainAnimation: true,
          maintainState: true,
          child: Opacity(
            opacity: value,
            child: Transform.translate(
              offset: Offset(0, (1 - value) * 12),
              child: Transform.scale(
                scale: 0.8 + (0.2 * value),
                child: Center(
                  child: CompositedTransformTarget(
                    key: targetKey,
                    link: link,
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: _CircleControl(
                        tooltip: group.label,
                        icon: group.icon,
                        palette: widget.palette,
                        isActive: widget.activeGroup == group.id,
                        semanticValue: widget.activeGroup == group.id
                            ? 'Abierto'
                            : 'Cerrado',
                        onPressed: () => _selectGroup(group.id),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildActions(
    _ViewerMenuGroup group,
    LayerLink link,
    double maxWidth,
    double maxHeight,
  ) {
    if (group.actions.isEmpty) return const SizedBox.shrink();
    final double availableWidth =
        math.max(0.0, maxWidth - AppSpacing.sm * 3 - 48).toDouble();
    final int availableColumns = math.max(
      1,
      ((availableWidth + AppSpacing.sm) / (48 + AppSpacing.sm)).floor(),
    ).toInt();
    final int columns = math.min(
      group.actions.length,
      math.min(3, availableColumns),
    ).toInt();
    final int rows = (group.actions.length / columns).ceil();
    final double gridWidth = columns * 48 + (columns - 1) * AppSpacing.sm;
    final double gridHeight = rows * 48 + (rows - 1) * AppSpacing.sm;
    final double availableActionHeight =
        math.max(0.0, _actionBottom - _actionTop).toDouble();
    final double visibleGridHeight =
        math.min(gridHeight, availableActionHeight).toDouble();
    _actionPanelHeight = maxHeight <= 0 ? 0 : visibleGridHeight;
    _scheduleActionPositionUpdate();

    return Positioned.fill(
      child: IgnorePointer(
        ignoring: !widget.expanded,
        child: Align(
          alignment: Alignment.topLeft,
          child: CompositedTransformFollower(
            link: link,
            showWhenUnlinked: false,
            targetAnchor: Alignment.centerRight,
            followerAnchor: Alignment.centerLeft,
            offset: Offset(AppSpacing.sm, _actionVerticalOffset),
            child: SizedBox(
              width: gridWidth,
              height: visibleGridHeight,
              child: GridView.count(
                padding: EdgeInsets.zero,
                primary: false,
                physics: gridHeight > visibleGridHeight
                    ? const ClampingScrollPhysics()
                    : const NeverScrollableScrollPhysics(),
                crossAxisCount: columns,
                crossAxisSpacing: AppSpacing.sm,
                mainAxisSpacing: AppSpacing.sm,
                children: <Widget>[
                  for (int index = 0; index < group.actions.length; index++)
                    _buildAction(
                      group.actions[index],
                      index,
                      group.actions.length,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAction(_ViewerMenuAction action, int index, int actionCount) {
    final double start = actionCount <= 1
        ? 0
        : 0.5 * index / (actionCount - 1);
    final Interval interval = Interval(
      start,
      start + 0.5,
      curve: AppCurves.easeOutCubic,
    );
    return AnimatedBuilder(
      key: ValueKey<String>(action.id),
      animation: widget.actionsAnimation,
      builder: (BuildContext context, Widget? _) {
        final double value = interval.transform(
          widget.actionsAnimation.value,
        );
        return Visibility(
          visible: value > 0.001,
          maintainAnimation: true,
          maintainState: true,
          child: IgnorePointer(
            ignoring:
                !widget.expanded || !action.enabled || value < 0.7,
            child: Opacity(
              opacity: value,
              child: Transform.scale(
                scale: 0.8 + (0.2 * value),
                child: Semantics(
                  button: true,
                  enabled: action.enabled,
                  label: action.label,
                  onTap: action.enabled ? () => widget.onAction(action) : null,
                  value: action.isActive == null
                      ? null
                      : action.isActive!
                      ? 'Activado'
                      : 'Desactivado',
                  child: ExcludeSemantics(
                    child: GlassPanel(

                      opacity: ViewerControlContrast.panelOpacity,
                      padding: EdgeInsets.zero,
                      borderRadius: AppRadius.pill,
                      child: IconButton(
                        tooltip: action.label,
                        onPressed: action.enabled
                            ? () => widget.onAction(action)
                            : null,
                        disabledColor: widget.palette.textSecondary,
                        iconSize: 20,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 48,
                          height: 48,
                        ),
                        color: action.isActive == true
                            ? widget.palette.accent
                            : widget.palette.textPrimary,
                        icon: Icon(action.icon),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DiagnosticRow {
  const _DiagnosticRow(this.label, this.value);

  final String label;
  final String value;
}

class _DiagnosticSection {
  const _DiagnosticSection(this.title, this.rows);

  final String title;
  final List<_DiagnosticRow> rows;
}

List<_DiagnosticSection> _diagnosticSections(
  ViewerDiagnostics? data, {
  bool includePerformance = false,
  String? probeMessage,
  int thumbnailGenerated = 0,
  int thumbnailFailed = 0,
  String? thumbnailLastError,
  int captureFrameWaitMs = 0,
  int captureReadToImageMs = 0,
  int captureEncodeMs = 0,
  int captureSaveMs = 0,
  int captureTotalMs = 0,
}) {
  if (data == null) {
    return <_DiagnosticSection>[
      for (final String title in <String>[
        'Motor',
        'Escena',
        'Cámara',
        if (includePerformance) 'Rendimiento',
      ])
        _DiagnosticSection(title, const <_DiagnosticRow>[]),
    ];
  }

  final String backgroundRead = data.backgroundReadAlpha < 0
      ? '—'
      : '${data.backgroundReadHex} α${data.backgroundReadAlpha}';
  return <_DiagnosticSection>[
    _DiagnosticSection('Motor', <_DiagnosticRow>[
      _DiagnosticRow('Filament', data.filamentVersion),
      _DiagnosticRow('Backend', data.backend),
      _DiagnosticRow('GPU', data.gpu),
      _DiagnosticRow('Surface', data.surfaceSource),
      _DiagnosticRow('Textura', '${data.widthPx}×${data.heightPx} px'),
      _DiagnosticRow('Viewport', data.viewport),
      _DiagnosticRow('MSAA', data.msaa ? 'sí' : 'no'),
      _DiagnosticRow('Color', data.clearColorHex),
      _DiagnosticRow(
        'Fondo',
        'pedido ${data.requestedBackgroundHex} / leído $backgroundRead',
      ),
      _DiagnosticRow(
        'Modo fondo',
        data.backgroundMode == 'transparent' ? 'transparente' : 'sólido',
      ),
      if (data.backgroundFallbackReason != null)
        _DiagnosticRow('Fallo fondo', data.backgroundFallbackReason!),
      if (probeMessage != null) _DiagnosticRow('Aviso', probeMessage),
      if (data.lastError != null) _DiagnosticRow('Error', data.lastError!),
    ]),
    _DiagnosticSection('Escena', <_DiagnosticRow>[
      _DiagnosticRow('Modelo', data.modelLoaded ? 'sí' : 'no'),
      _DiagnosticRow('Carga', '${(data.loadProgress * 100).round()} %'),
      _DiagnosticRow(
        'Entidades',
        '${data.entities} ent · ${data.renderables} rend · '
            '${data.sceneEntities} esc',
      ),
      _DiagnosticRow('Renderable', data.renderableDetail ?? '—'),
      _DiagnosticRow('Materiales', '${data.materialCount}'),
      _DiagnosticRow(
        'IBL',
        '${data.iblLoaded ? data.iblMode : 'no'} · '
            '${data.iblEnabled ? 'activo' : 'apagado'} · '
            '${data.iblIntensity.round()}',
      ),
      _DiagnosticRow(
        'Luces',
        '${data.lightCount} · sol ${data.sunIntensity.round()} · '
            'IBL ${data.iblEnabled ? data.iblIntensity.round() : 0}',
      ),
      if (data.iblError != null) _DiagnosticRow('Fallo IBL', data.iblError!),
      _DiagnosticRow(
        'Culling',
        data.cullingDisabled ? 'apagado' : 'activo',
      ),
      _DiagnosticRow(
        'Píxeles',
        data.pixelMeasured
            ? '${data.pixelDifferent} de ${data.pixelTotal} ≠ fondo'
            : 'sin medir',
      ),
      _DiagnosticRow(
        'Centro',
        '${data.pixelCenterHex} · fondo ${data.pixelBackgroundHex}',
      ),
      _DiagnosticRow('Media', data.pixelAverageHex),
      if (data.pixelError != null)
        _DiagnosticRow('Fallo píxel', data.pixelError!),
      _DiagnosticRow('Caja antes', data.boxBefore ?? '—'),
      _DiagnosticRow('Caja ahora', data.boxAfter ?? '—'),
      _DiagnosticRow('Encuadre', data.transformApplied ? 'aplicado' : 'no'),
    ]),
    _DiagnosticSection('Cámara', <_DiagnosticRow>[
      _DiagnosticRow('Cámara', data.camera),
      _DiagnosticRow(
        'Proyección',
        'd ${data.cameraDistance.toStringAsFixed(2)} · '
            'n ${data.nearPlane.toStringAsFixed(2)} · '
            'f ${data.farPlane.toStringAsFixed(2)}',
      ),
      _DiagnosticRow(
        'Campo',
        'fov ${data.fovDegrees.toStringAsFixed(1)}° · '
            'aspect ${data.aspect.toStringAsFixed(2)}',
      ),
      _DiagnosticRow('Auto-giro', data.autoRotate ? 'activo' : 'apagado'),
    ]),
    if (includePerformance)
      _DiagnosticSection('Rendimiento', <_DiagnosticRow>[
      _DiagnosticRow(
        'Frames',
        '${data.frames} · true ${data.beginFrameTrue} / '
            'false ${data.beginFrameFalse}',
      ),
      _DiagnosticRow(
        'Tiempo medio / p95',
        '${data.frameTimeAverageMs.toStringAsFixed(2)} / '
            '${data.frameTimeP95Ms.toStringAsFixed(2)} ms',
      ),
      _DiagnosticRow(
        'Frames en reposo',
        '${data.idleFrameCallbacks}',
      ),
      _DiagnosticRow(
        'Carga del modelo',
        '${data.modelLoadTimeMs} ms',
      ),
      _DiagnosticRow(
        'Última captura',
        'total $captureTotalMs ms = espera frame $captureFrameWaitMs ms'
            ' / lectura/toImage $captureReadToImageMs ms'
            ' / codificación $captureEncodeMs ms'
            ' / guardado $captureSaveMs ms',
      ),
      _DiagnosticRow(
        'Heap nativo aprox.',
        '${(data.nativeHeapAllocatedBytes / (1024 * 1024)).toStringAsFixed(1)} MiB',
      ),
      _DiagnosticRow(
        'Entrada cámara',
        '${data.cameraInputEventsPerSecond} eventos/s',
      ),
      _DiagnosticRow(
        'Frames en gestos',
        '${data.gestureFramesPerSecond} fps',
      ),
      _DiagnosticRow(
        'Calidad',
        '${data.qualityPreset} · escala ${data.qualityScale.toStringAsFixed(2)}'
            '${data.heavyModel ? ' · modelo pesado' : ''}',
      ),
      _DiagnosticRow(
        'Miniaturas',
        'generadas $thumbnailGenerated · fallidas $thumbnailFailed'
            '${thumbnailLastError == null ? '' : ' · último error: $thumbnailLastError'}',
      ),
      ]),
  ];
}

String _formatDiagnostics(
  ViewerDiagnostics? data, {
  bool includePerformance = false,
  String? probeMessage,
  int thumbnailGenerated = 0,
  int thumbnailFailed = 0,
  String? thumbnailLastError,
  int captureFrameWaitMs = 0,
  int captureReadToImageMs = 0,
  int captureEncodeMs = 0,
  int captureSaveMs = 0,
  int captureTotalMs = 0,
}) {
  final List<_DiagnosticSection> sections = _diagnosticSections(
    data,
    includePerformance: includePerformance,
    probeMessage: probeMessage,
    thumbnailGenerated: thumbnailGenerated,
    thumbnailFailed: thumbnailFailed,
    thumbnailLastError: thumbnailLastError,
    captureFrameWaitMs: captureFrameWaitMs,
    captureReadToImageMs: captureReadToImageMs,
    captureEncodeMs: captureEncodeMs,
    captureSaveMs: captureSaveMs,
    captureTotalMs: captureTotalMs,
  );
  return <String>[
    'Diagnóstico',
    for (final _DiagnosticSection section in sections) ...<String>[
      '',
      section.title,
      if (section.rows.isEmpty)
        'Sin datos todavía.'
      else
        for (final _DiagnosticRow row in section.rows)
          '${row.label}: ${row.value}',
    ],
  ].join('\n');
}

class _DiagnosticsPanel extends StatelessWidget {
  const _DiagnosticsPanel({
    required this.diagnostics,
    required this.probeMessage,
    required this.thumbnailGenerated,
    required this.thumbnailFailed,
    required this.thumbnailLastError,
    required this.captureFrameWaitMs,
    required this.captureReadToImageMs,
    required this.captureEncodeMs,
    required this.captureSaveMs,
    required this.captureTotalMs,
    required this.includePerformance,
    required this.palette,
    required this.maxHeight,
    required this.onCopy,
  });

  final ViewerDiagnostics? diagnostics;
  final String? probeMessage;
  final int thumbnailGenerated;
  final int thumbnailFailed;
  final String? thumbnailLastError;
  final int captureFrameWaitMs;
  final int captureReadToImageMs;
  final int captureEncodeMs;
  final int captureSaveMs;
  final int captureTotalMs;
  final bool includePerformance;
  final AppPalette palette;
  final double maxHeight;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final List<_DiagnosticSection> sections = _diagnosticSections(
      diagnostics,
      includePerformance: includePerformance,
      probeMessage: probeMessage,
      thumbnailGenerated: thumbnailGenerated,
      thumbnailFailed: thumbnailFailed,
      thumbnailLastError: thumbnailLastError,
      captureFrameWaitMs: captureFrameWaitMs,
      captureReadToImageMs: captureReadToImageMs,
      captureEncodeMs: captureEncodeMs,
      captureSaveMs: captureSaveMs,
      captureTotalMs: captureTotalMs,
    );
    final TextStyle labelStyle =
        Theme.of(context).textTheme.bodySmall?.copyWith(
          color: palette.textSecondary,
        ) ??
        TextStyle(color: palette.textSecondary);
    final TextStyle valueStyle =
        Theme.of(context).textTheme.bodySmall?.copyWith(
          color: palette.textPrimary,
          fontWeight: FontWeight.w600,
        ) ??
        TextStyle(color: palette.textPrimary, fontWeight: FontWeight.w600);

    return GlassPanel(

      opacity: ViewerControlContrast.panelOpacity,
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Diagnóstico',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: onCopy,
                  icon: AppIcons.icon(AppIconMeaning.copy),
                  label: const Text('Copiar'),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(48, 48),
                    tapTargetSize: MaterialTapTargetSize.padded,
                  ),
                ),
              ],
            ),
            if (diagnostics == null)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  child: Text('Sin datos todavía.', style: labelStyle),
                ),
              ),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    for (final _DiagnosticSection section in sections)
                      ExpansionTile(
                        key: PageStorageKey<String>(
                          'viewer-diagnostics-${section.title}',
                        ),
                        title: Text(
                          section.title,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: palette.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        tilePadding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                        ),
                        childrenPadding: const EdgeInsets.fromLTRB(
                          AppSpacing.sm,
                          0,
                          AppSpacing.sm,
                          AppSpacing.sm,
                        ),
                        children: <Widget>[
                          if (section.rows.isEmpty)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Sin datos todavía.',
                                style: labelStyle,
                              ),
                            )
                          else
                            for (final _DiagnosticRow row in section.rows)
                              Padding(
                                padding: const EdgeInsets.only(
                                  bottom: AppSpacing.xs,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    SizedBox(
                                      width: 92,
                                      child: Text(
                                        row.label,
                                        style: labelStyle,
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        row.value,
                                        style: valueStyle,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SceneSheetFrame extends StatelessWidget {
  const _SceneSheetFrame({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.xl,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(icon),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Cerrar',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: AppIcons.icon(AppIconMeaning.close),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                child,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LightingSheet extends StatefulWidget {
  const _LightingSheet({
    required this.settings,
    required this.onChanged,
    required this.onSelectionFeedback,
  });

  final ViewerSceneSettings settings;
  final VoidCallback onSelectionFeedback;
  final void Function(
    ViewerSceneSettings settings, {
    required bool persist,
  }) onChanged;

  @override
  State<_LightingSheet> createState() => _LightingSheetState();
}

class _LightingSheetState extends State<_LightingSheet> {
  late ViewerSceneSettings _settings = widget.settings;

  void _update(ViewerSceneSettings next, {bool persist = true}) {
    setState(() => _settings = next);
    widget.onChanged(next, persist: persist);
  }

  @override
  Widget build(BuildContext context) {
    return _SceneSheetFrame(
      title: 'Luz',
      icon: AppIcons.dataFor(context, AppIconMeaning.light),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('Presets', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              for (final ViewerLightPreset preset in ViewerLightPreset.values)
                ChoiceChip(
                  label: Text(preset.label),
                  selected: preset == _settings.lightPreset,
                  onSelected: (bool selected) {
                    if (selected) {
                      widget.onSelectionFeedback();
                      _update(
                        _settings.copyWith(
                          lightPreset: preset,
                          environmentRotationDegrees:
                              preset.defaultRotationDegrees,
                        ),
                      );
                    }
                  },
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Intensidad',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Text(
                '${_settings.intensityMultiplier.toStringAsFixed(1)}×',
                key: const ValueKey<String>('light-intensity-value'),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
          Slider(
            min: 0.2,
            max: 2,
            divisions: 18,
            value: _settings.intensityMultiplier,
            label: '${_settings.intensityMultiplier.toStringAsFixed(1)}×',
            onChanged: (double value) => _update(
              _settings.copyWith(intensityMultiplier: value),
              persist: false,
            ),
            onChangeEnd: (double _) =>
                widget.onChanged(_settings, persist: true),
          ),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Rotación del entorno',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Text(
                '${_settings.environmentRotationDegrees.round()}°',
                key: const ValueKey<String>('environment-rotation-value'),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
          Slider(
            min: 0,
            max: 360,
            divisions: 36,
            value: _settings.environmentRotationDegrees,
            label: '${_settings.environmentRotationDegrees.round()}°',
            onChanged: (double value) => _update(
              _settings.copyWith(environmentRotationDegrees: value),
              persist: false,
            ),
            onChangeEnd: (double _) =>
                widget.onChanged(_settings, persist: true),
          ),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton.icon(
            onPressed: () => _update(
              _settings.copyWith(
                lightPreset: ViewerLightPreset.studio,
                intensityMultiplier: 1,
                environmentRotationDegrees: 0,
              ),
            ),
            icon: AppIcons.icon(AppIconMeaning.reset),
            label: const Text('Restablecer'),
          ),
        ],
      ),
    );
  }
}

class _BackgroundSheet extends StatefulWidget {
  const _BackgroundSheet({
    required this.selected,
    required this.onSelected,
    required this.onSelectionFeedback,
  });

  final ViewerBackgroundChoice selected;
  final ValueChanged<ViewerBackgroundChoice> onSelected;
  final VoidCallback onSelectionFeedback;

  @override
  State<_BackgroundSheet> createState() => _BackgroundSheetState();
}

class _BackgroundSheetState extends State<_BackgroundSheet> {
  late ViewerBackgroundChoice _selected = widget.selected;

  @override
  Widget build(BuildContext context) {
    return _SceneSheetFrame(
      title: 'Fondo',
      icon: AppIcons.dataFor(context, AppIconMeaning.background),
      child: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: <Widget>[
          for (final ViewerBackgroundChoice choice
              in ViewerBackgroundChoice.values)
            ChoiceChip(
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _BackgroundSwatch(choice: choice),
                  const SizedBox(width: AppSpacing.xs),
                  Text(choice.label),
                ],
              ),
              selected: choice == _selected,
              onSelected: (bool selected) {
                if (!selected) return;
                widget.onSelectionFeedback();
                setState(() => _selected = choice);
                widget.onSelected(choice);
              },
            ),
        ],
      ),
    );
  }
}

class _BackgroundSwatch extends StatelessWidget {
  const _BackgroundSwatch({required this.choice});

  final ViewerBackgroundChoice choice;

  @override
  Widget build(BuildContext context) {
    final Color? color = choice.color;
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        gradient: color == null
            ? LinearGradient(
                colors: AppPalette.of(context).canvasGradient,
              )
            : null,
        border: Border.all(
          color: Theme.of(context).colorScheme.outline,
          width: 0.7,
        ),
      ),
    );
  }
}

class _VisualizationSheet extends StatefulWidget {
  const _VisualizationSheet({
    required this.selected,
    required this.onSelected,
    required this.onSelectionFeedback,
  });

  final ViewerVisualizationMode selected;
  final Future<bool> Function(ViewerVisualizationMode mode) onSelected;
  final VoidCallback onSelectionFeedback;

  @override
  State<_VisualizationSheet> createState() => _VisualizationSheetState();
}

class _VisualizationSheetState extends State<_VisualizationSheet> {
  late ViewerVisualizationMode _selected = widget.selected;
  bool _changing = false;

  Future<void> _select(ViewerVisualizationMode mode) async {
    if (_changing || mode == _selected) return;
    widget.onSelectionFeedback();
    setState(() => _changing = true);
    final bool applied = await widget.onSelected(mode);
    if (!mounted) return;
    setState(() {
      _changing = false;
      if (applied) _selected = mode;
    });
  }

  @override
  Widget build(BuildContext context) {
    return _SceneSheetFrame(
      title: 'Visualización',
      icon: AppIcons.dataFor(context, AppIconMeaning.visualization),
      child: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: <Widget>[
          for (final ViewerVisualizationMode mode
              in ViewerVisualizationMode.values)
            ChoiceChip(
              label: Text(mode.label),
              selected: mode == _selected,
              onSelected: _changing ? null : (_) => _select(mode),
            ),
        ],
      ),
    );
  }
}
