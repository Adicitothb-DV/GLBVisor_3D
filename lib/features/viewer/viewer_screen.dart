import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/app_navigator.dart';
import '../../features/home/data/recents_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_safe_area.dart';
import '../../core/widgets/glass_panel.dart';
import 'data/filament_channel.dart';
import 'data/measurement_unit.dart';
import 'data/scene_settings.dart';
import 'data/viewer_error_messages.dart';
import 'data/viewer_source.dart';
import 'data/view_preset.dart';
import 'viewer_controller.dart';
import 'widgets/filament_view.dart';

/// Visor 3D. Muestra un asset de la app o un archivo del telefono.
class ViewerScreen extends StatefulWidget {
  const ViewerScreen({super.key, required this.source});

  /// Origen del modelo: asset (el Duck de prueba) o archivo por URI.
  final ViewerSource source;

  @override
  State<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends State<ViewerScreen>
    with TickerProviderStateMixin {
  static const Color _magenta = Color(0xFFFF00FF);
  static const Duration _diagnosticsInterval = Duration(milliseconds: 800);
  static const Duration _controlsFadeDuration = Duration(milliseconds: 200);
  static const Duration _menuAnimationDuration = Duration(milliseconds: 220);
  static const String _measurementUnitKey = 'glbvisor_measure_unit_v1';

  final ViewerController _controller = ViewerController();
  late final AnimationController _menuAnimation;
  late final AnimationController _actionsAnimation;
  late final Future<void> _sceneSettingsReady;
  late ViewerSource _source;
  bool _loadRequested = false;
  int _lastRecordedGeneration = 0;
  bool _controlsVisible = true;
  bool _showDiagnostics = false;
  bool _menuExpanded = false;
  bool _refreshingDiagnostics = false;
  bool _boundsEnabled = false;
  bool _measurementUnitTouched = false;
  bool _sceneSettingsLoaded = false;
  bool _sceneSettingsTouched = false;
  MeasurementUnit _measurementUnit = MeasurementUnit.meters;
  ViewerSceneSettings _sceneSettings = const ViewerSceneSettings();
  ViewerVisualizationMode _visualizationMode = ViewerVisualizationMode.normal;
  ViewerViewState _viewState = const ViewerViewState();
  String? _lastBoundsError;
  String? _activeMenuGroup;
  Timer? _diagnosticsTimer;

  @override
  void initState() {
    super.initState();
    _source = widget.source;
    _menuAnimation = AnimationController(
      vsync: this,
      duration: _menuAnimationDuration,
      reverseDuration: const Duration(milliseconds: 180),
    );
    _actionsAnimation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
      reverseDuration: const Duration(milliseconds: 320),
    );
    _sceneSettingsReady = _restoreSceneSettings();
    registerActiveViewer(_replaceSource);
    _controller.addListener(_handleControllerChanged);
    unawaited(_restoreMeasurementUnit());
  }

  @override
  void dispose() {
    _controller.removeListener(_handleControllerChanged);
    unregisterActiveViewer(_replaceSource);
    _diagnosticsTimer?.cancel();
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
    unawaited(
      recentsController.recordOpen(
        uri: source.uri,
        name: source.name,
        sizeBytes: source.sizeBytes,
        persistable: source.persistable,
      ),
    );
  }

  void _handleControllerChanged() {
    _maybeRecordRecent();
    final String? error = _controller.diagnostics?.boundsError;
    if (error == null) {
      _lastBoundsError = null;
    } else if (error != _lastBoundsError) {
      _lastBoundsError = error;
      _showProbeMessage('Caja: $error');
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

  Future<void> _restoreSceneSettings() async {
    try {
      final SharedPreferences preferences =
          await SharedPreferences.getInstance();
      if (!mounted) return;
      final ViewerSceneSettings restored =
          ViewerSceneSettings.restore(preferences);
      if (!_sceneSettingsTouched) {
        setState(() {
          _sceneSettings = restored;
          _sceneSettingsLoaded = true;
        });
      } else {
        setState(() => _sceneSettingsLoaded = true);
      }
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() => _sceneSettingsLoaded = true);
      _showProbeMessage('No se pudieron leer las preferencias de escena: $error');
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
    final MeasurementUnit next = _measurementUnit.next;
    setState(() {
      _measurementUnitTouched = true;
      _measurementUnit = next;
    });
    unawaited(_persistMeasurementUnit(next));
  }

  Future<void> _persistMeasurementUnit(MeasurementUnit unit) async {
    try {
      final SharedPreferences preferences =
          await SharedPreferences.getInstance();
      final bool saved = await preferences.setString(
        _measurementUnitKey,
        unit.label,
      );
      if (!saved && mounted) {
        _showProbeMessage('No se pudo guardar la unidad ${unit.label}.');
      }
    } on Exception catch (error) {
      if (mounted) _showProbeMessage('No se pudo guardar la unidad: $error');
    }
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

  Future<void> _advanceView() =>
      _selectViewPreset(_viewState.advance().lastPreset);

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
    setState(() => _source = next);
    if (_controller.textureId != null && _sceneSettingsLoaded) {
      _loadRequested = true;
      unawaited(_controller.loadSource(next));
    }
  }

  void _handleCreated() {
    if (_loadRequested) return;
    _loadRequested = true;
    unawaited(_startViewerWithSceneSettings());
  }

  Future<void> _startViewerWithSceneSettings() async {
    await _sceneSettingsReady;
    if (!mounted) return;
    await _applySceneSettingsToViewer();
    if (!mounted) return;
    await _controller.loadSource(_source);
  }

  Future<void> _applySceneSettingsToViewer() async {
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
    await _controller.setClearColor(_clearColorForScene(context));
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

  void _toggleDiagnostics() {
    _closeMenu();
    if (_showDiagnostics) {
      _closeDiagnostics();
      return;
    }
    setState(() => _showDiagnostics = true);
    unawaited(_refreshDiagnostics());
    _diagnosticsTimer = Timer.periodic(_diagnosticsInterval, (Timer _) {
      if (_showDiagnostics) unawaited(_refreshDiagnostics());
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
      }
    });
  }

  void _toggleMenu() {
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
    } else if (_showDiagnostics) {
      _closeDiagnostics();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  void _onPopInvoked(bool didPop, Object? _) {
    if (didPop) return;
    if (_menuExpanded) {
      _closeMenu();
    } else if (_showDiagnostics) {
      _closeDiagnostics();
    }
  }

  void _paintMagenta() {
    unawaited(_setSolidColor(_magenta));
  }

  void _paintTheme() {
    unawaited(_setSolidColor(_themeBackground(context)));
  }

  Future<void> _setSolidColor(Color color) async {
    if (await _controller.setBackgroundMode('solid')) {
      await _controller.setClearColor(color);
    }
  }

  void _toggleBackgroundMode() {
    final String current =
        _controller.diagnostics?.backgroundMode ?? _controller.backgroundMode;
    unawaited(
      _controller.setBackgroundMode(
        current == 'transparent' ? 'solid' : 'transparent',
      ),
    );
  }

  void _resetCamera() {
    _markViewIsometric();
    unawaited(_controller.resetCamera(animated: true));
  }

  void _reloadModel() {
    unawaited(_controller.reload());
  }

  void _measurePixels() {
    unawaited(_measurePixelsAndReport());
  }

  Future<void> _measurePixelsAndReport() async {
    await _controller.measurePixels();
    final String? message = _controller.probeMessage;
    if (message != null && message != 'Midiendo píxeles…') {
      _showProbeMessage(message);
    }
  }

  void _toggleProbe(String probe) {
    final String? previousMessage = _controller.probeMessage;
    unawaited(_toggleProbeAndReport(probe, previousMessage));
  }

  Future<void> _toggleProbeAndReport(
    String probe,
    String? previousMessage,
  ) async {
    await _controller.toggleProbe(probe);
    final String? message = _controller.probeMessage;
    if (message != null && message != previousMessage) {
      _showProbeMessage(message);
    }
  }

  void _showProbeMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _switchTexture() {
    unawaited(_switchTextureAndReport());
  }

  Future<void> _switchTextureAndReport() async {
    final String current = _controller.diagnostics?.surfaceSource ?? '';
    final String next = current == 'surfaceTexture'
        ? 'producer'
        : 'surfaceTexture';
    final bool switched = await _controller.switchTextureSource(next);
    if (!switched) {
      _showProbeMessage(
        _controller.probeMessage ?? 'No se pudo cambiar el origen de textura.',
      );
    }
  }

  static Color _themeBackground(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return (isDark ? AppColors.dark : AppColors.light).background;
  }

  List<_ViewerMenuGroup> _menuGroups({
    required bool canProbe,
    required bool canRotate,
    required bool canMeasure,
  }) {
    final ViewerDiagnostics? data = _controller.diagnostics;
    final String backgroundMode =
        data?.backgroundMode ?? _controller.backgroundMode;
    return <_ViewerMenuGroup>[
      _ViewerMenuGroup(
        id: 'camera',
        label: 'Cámara',
        icon: Icons.camera_alt_outlined,
        actions: <_ViewerMenuAction>[
          _ViewerMenuAction(
            id: 'reset-camera',
            label: 'Reiniciar cámara',
            icon: Icons.center_focus_strong_rounded,
            enabled: canProbe,
            onTap: _resetCamera,
          ),
          _ViewerMenuAction(
            id: 'auto-rotate',
            label: _controller.autoRotate ? 'Detener auto-giro' : 'Auto-giro',
            icon: Icons.autorenew_rounded,
            enabled: canRotate,
            isActive: _controller.autoRotate,
            onTap: () => _setAutoRotate(!_controller.autoRotate),
          ),
        ],
      ),
      _ViewerMenuGroup(
        id: 'scene',
        label: 'Escena',
        icon: Icons.tune_rounded,
        actions: <_ViewerMenuAction>[
          _ViewerMenuAction(
            id: 'scene-light',
            label: 'Luz',
            icon: Icons.wb_sunny_outlined,
            enabled: canProbe && _sceneSettingsLoaded,
            onTap: _showLightingSheet,
          ),
          _ViewerMenuAction(
            id: 'scene-background',
            label: 'Fondo',
            icon: Icons.palette_outlined,
            enabled: canProbe && _sceneSettingsLoaded,
            onTap: _showBackgroundSheet,
          ),
          _ViewerMenuAction(
            id: 'scene-visualization',
            label: 'Visualización',
            icon: Icons.view_in_ar_outlined,
            enabled: canRotate && _sceneSettingsLoaded,
            onTap: _showVisualizationSheet,
          ),
        ],
      ),
      _ViewerMenuGroup(
        id: 'measure',
        label: 'Medir',
        icon: Icons.straighten_rounded,
        actions: <_ViewerMenuAction>[
          _ViewerMenuAction(
            id: 'bounds',
            label: 'Caja',
            icon: Icons.crop_free_rounded,
            enabled: canMeasure,
            isActive: _boundsEnabled,
            onTap: _toggleBounds,
          ),
        ],
      ),
      _ViewerMenuGroup(
        id: 'view',
        label: 'Vista',
        icon: Icons.view_in_ar_outlined,
        actions: <_ViewerMenuAction>[
          for (final ViewerViewPreset preset in ViewerViewPreset.values)
            _ViewerMenuAction(
              id: 'view-${preset.channelId}',
              label: preset.label,
              icon: switch (preset) {
                ViewerViewPreset.front => Icons.arrow_upward_rounded,
                ViewerViewPreset.right => Icons.arrow_forward_rounded,
                ViewerViewPreset.back => Icons.arrow_downward_rounded,
                ViewerViewPreset.left => Icons.arrow_back_rounded,
                ViewerViewPreset.above => Icons.keyboard_arrow_up_rounded,
                ViewerViewPreset.below => Icons.keyboard_arrow_down_rounded,
                ViewerViewPreset.isometric => Icons.view_in_ar_outlined,
              },
              enabled: canRotate,
              isActive: _viewState.current == preset,
              onTap: () => _selectViewPreset(preset),
            ),
        ],
      ),
      _ViewerMenuGroup(
        id: 'developer',
        label: 'Desarrollador',
        icon: Icons.build_outlined,
        actions: <_ViewerMenuAction>[
          _ViewerMenuAction(
            id: 'background',
            label: 'Fondo transparente/sólido',
            icon: Icons.layers_outlined,
            enabled: canProbe,
            isActive: backgroundMode == 'transparent',
            onTap: _toggleBackgroundMode,
          ),
          _ViewerMenuAction(
            id: 'texture-b',
            label: 'Textura B',
            icon: Icons.image_outlined,
            enabled: canProbe,
            isActive: data == null
                ? null
                : data.surfaceSource == 'surfaceTexture',
            onTap: _switchTexture,
          ),
          _ViewerMenuAction(
            id: 'reload',
            label: 'Recargar modelo',
            icon: Icons.refresh_rounded,
            enabled: canProbe,
            onTap: _reloadModel,
          ),
          _ViewerMenuAction(
            id: 'measure-pixels',
            label: 'Medir píxeles',
            icon: Icons.grid_on_rounded,
            enabled: canProbe,
            onTap: _measurePixels,
          ),
          _ViewerMenuAction(
            id: 'magenta',
            label: 'Fondo magenta',
            icon: Icons.color_lens_outlined,
            enabled: canProbe,
            onTap: _paintMagenta,
          ),
          _ViewerMenuAction(
            id: 'theme-background',
            label: 'Fondo tema',
            icon: Icons.palette_outlined,
            enabled: canProbe,
            onTap: _paintTheme,
          ),
          _ViewerMenuAction(
            id: 'culling',
            label: 'Sin culling',
            icon: Icons.visibility_off_outlined,
            enabled: canProbe,
            isActive: data?.cullingDisabled,
            onTap: () => _toggleProbe('culling'),
          ),
          _ViewerMenuAction(
            id: 'sun',
            label: 'Luz x4',
            icon: Icons.wb_sunny_outlined,
            enabled: canProbe,
            isActive: data == null ? null : data.sunIntensity > 80_000,
            onTap: () => _toggleProbe('sun'),
          ),
          _ViewerMenuAction(
            id: 'ibl',
            label: 'Sin IBL',
            icon: Icons.nights_stay_outlined,
            enabled: canProbe,
            isActive: data == null ? null : !data.iblEnabled,
            onTap: () => _toggleProbe('ibl'),
          ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: !_menuExpanded && !_showDiagnostics,
      onPopInvokedWithResult: _onPopInvoked,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            Positioned.fill(
              child: FilamentView(
                controller: _controller,
                onCreated: _handleCreated,
                onTap: _toggleControlsVisibility,
                onGestureStart: _closeMenu,
                onCameraMoved: _markViewFree,
                onCameraReset: _markViewIsometric,
                borderRadius: 0,
                clearColor: _clearColorForScene(context),
                backgroundColor: _sceneSettings.background.color,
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
                  final bool isDark =
                      Theme.of(context).brightness == Brightness.dark;
                  final AppPalette palette = isDark
                      ? AppColors.dark
                      : AppColors.light;
                  final List<_ViewerMenuGroup> groups = _menuGroups(
                    canProbe: canProbe,
                    canRotate: canRotate,
                    canMeasure: canRotate,
                  );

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
                                blur: false,
                                opacity: ViewerControlContrast.panelOpacity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.lg,
                                  vertical: AppSpacing.md,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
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
                          curve: Curves.easeInOut,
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
                                                  icon: Icons
                                                      .arrow_back_rounded,
                                                  palette: palette,
                                                  onPressed: _handleBack,
                                                ),
                                                const SizedBox(
                                                  width: AppSpacing.sm,
                                                ),
                                                Expanded(
                                                  child: GestureDetector(
                                                    behavior:
                                                        HitTestBehavior.opaque,
                                                    onTap: _closeMenu,
                                                    child: GlassPanel(
                                                      blur: false,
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
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style:
                                                            Theme.of(context)
                                                                .textTheme
                                                                .bodyMedium
                                                                ?.copyWith(
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w600,
                                                                ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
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
                                                      ? Icons
                                                            .keyboard_arrow_up_rounded
                                                      : Icons
                                                            .monitor_heart_outlined,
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
                                                    child: _DiagnosticsPanel(
                                                      diagnostics: _controller
                                                          .diagnostics,
                                                      probeMessage:
                                                          _controller
                                                              .probeMessage,
                                                      palette: palette,
                                                      maxHeight:
                                                          constraints.maxHeight *
                                                          0.45,
                                                      onCopy:
                                                          _copyDiagnostics,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          if (_boundsEnabled && canRotate)
                                            Positioned(
                                              left: AppSpacing.sm,
                                              right: AppSpacing.sm,
                                              bottom: AppSpacing.sm,
                                              child: _MeasurementPanel(
                                                diagnostics:
                                                    _controller.diagnostics,
                                                unit: _measurementUnit,
                                                onCycleUnit:
                                                    _cycleMeasurementUnit,
                                              ),
                                            ),
                                          if (canProbe)
                                            Positioned(
                                              right: AppSpacing.sm,
                                              bottom:
                                                  _boundsEnabled && canRotate
                                                      ? AppSpacing.sm * 2 + 48
                                                      : AppSpacing.sm,
                                              child: _ViewCycleButton(
                                                label: _viewState.label,
                                                enabled: canRotate,
                                                onPressed: _advanceView,
                                              ),
                                            ),
                                          Positioned.fill(
                                            child: _SpeedDial(
                                              groups: groups,
                                              expanded: _menuExpanded,
                                              activeGroup: _activeMenuGroup,
                                              menuAnimation: _menuAnimation,
                                              actionsAnimation:
                                                  _actionsAnimation,
                                              onToggle: _toggleMenu,
                                              onSelectGroup: _selectMenuGroup,
                                              onAction:
                                                  (_ViewerMenuAction action) {
                                                    action.onTap();
                                                    _closeMenu();
                                                  },
                                              availableHeight:
                                                  constraints.maxHeight,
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
          ],
        ),
      ),
    );
  }

  Future<void> _copyDiagnostics() async {
    final String text = _formatDiagnostics(
      _controller.diagnostics,
      probeMessage: _controller.probeMessage,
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
      blur: false,
      opacity: ViewerControlContrast.panelOpacity,
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Icon(Icons.error_outline_rounded, size: 30, color: palette.error),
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
            icon: Icons.refresh_rounded,
            expand: true,
            onPressed: onRetry,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppButton(
            label: 'Volver',
            icon: Icons.arrow_back_rounded,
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
          blur: false,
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

class _MeasurementPanel extends StatelessWidget {
  const _MeasurementPanel({
    required this.diagnostics,
    required this.unit,
    required this.onCycleUnit,
  });

  static const Color _xColor = Color(0xFFFF7777);
  static const Color _yColor = Color(0xFF66D18A);
  static const Color _zColor = Color(0xFF78B7FF);

  final ViewerDiagnostics? diagnostics;
  final MeasurementUnit unit;
  final VoidCallback onCycleUnit;

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = Theme.of(context).brightness == Brightness.dark
        ? AppColors.dark
        : AppColors.light;
    final TextStyle measurementStyle = AppType.numeric.copyWith(
      color: palette.textPrimary,
    );
    return Semantics(
      label: 'Dimensiones del modelo en ${unit.label}',
      child: GlassPanel(
        blur: false,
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
                        style: const TextStyle(color: _xColor),
                      ),
                      const TextSpan(text: ' × '),
                      TextSpan(
                        text: formatMeasurement(
                          diagnostics?.dimensionY,
                          unit,
                        ),
                        style: const TextStyle(color: _yColor),
                      ),
                      const TextSpan(text: ' × '),
                      TextSpan(
                        text: formatMeasurement(
                          diagnostics?.dimensionZ,
                          unit,
                        ),
                        style: const TextStyle(color: _zColor),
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
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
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
    final AppPalette palette = Theme.of(context).brightness == Brightness.dark
        ? AppColors.dark
        : AppColors.light;
    return Semantics(
      button: true,
      enabled: enabled,
      label: 'Vista actual: $label',
      onTap: enabled ? onPressed : null,
      child: ExcludeSemantics(
        child: GlassPanel(
          blur: false,
          opacity: ViewerControlContrast.panelOpacity,
          borderRadius: AppRadius.pill,
          padding: EdgeInsets.zero,
          child: TextButton.icon(
            onPressed: enabled ? onPressed : null,
            icon: const Icon(Icons.view_in_ar_outlined, size: 18),
            label: Text(label),
            style: TextButton.styleFrom(
              foregroundColor: palette.textPrimary,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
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

class _SpeedDial extends StatelessWidget {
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
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: <Widget>[
        for (int index = 0; index < groups.length; index++)
          _buildGroup(groups[index], index),
        for (int index = 0; index < groups.length; index++)
          if (activeGroup == groups[index].id)
            _buildActions(groups[index], index),
        Positioned(
          left: AppSpacing.sm,
          bottom: AppSpacing.lg,
          child: _CircleControl(
            tooltip: expanded ? 'Cerrar herramientas' : 'Herramientas',
            icon: expanded ? Icons.close_rounded : Icons.add_rounded,
            palette: palette,
            onPressed: onToggle,
            isActive: expanded,
            semanticValue: expanded ? 'Abierto' : 'Cerrado',
          ),
        ),
      ],
    );
  }

  Widget _buildGroup(_ViewerMenuGroup group, int index) {
    final double baseBottom = AppSpacing.lg + 56;
    final double groupSpacing = groups.length < 2
        ? 56
        : ((availableHeight - baseBottom - 48) / (groups.length - 1))
              .clamp(24.0, 56.0)
              .toDouble();
    final double start = groups.length < 2
        ? 0
        : 0.18 * index / (groups.length - 1);
    final Interval interval = Interval(
      start,
      1,
      curve: Curves.easeOutCubic,
    );
    return Positioned(
      left: AppSpacing.sm,
      bottom: baseBottom + index * groupSpacing,
      child: AnimatedBuilder(
        key: ValueKey<String>(group.id),
        animation: menuAnimation,
        builder: (BuildContext context, Widget? _) {
          final double value = interval.transform(menuAnimation.value);
          return Visibility(
            visible: value > 0.001,
            maintainAnimation: true,
            maintainState: true,
            child: IgnorePointer(
              ignoring: !expanded,
              child: Opacity(
                opacity: value,
                child: Transform.translate(
                  offset: Offset(0, (1 - value) * 12),
                  child: Transform.scale(
                    scale: 0.8 + (0.2 * value),
                    child: _CircleControl(
                      tooltip: group.label,
                      icon: group.icon,
                      palette: palette,
                      isActive: activeGroup == group.id,
                      semanticValue: activeGroup == group.id
                          ? 'Abierto'
                          : 'Cerrado',
                      onPressed: () => onSelectGroup(group.id),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildActions(_ViewerMenuGroup group, int groupIndex) {
    if (group.actions.isEmpty) return const SizedBox.shrink();
    final int rows = (group.actions.length / 3).ceil();
    final double gridHeight = rows * 48 + (rows - 1) * AppSpacing.sm;
    final double baseBottom = AppSpacing.lg + 56;
    final double groupSpacing = groups.length < 2
        ? 56
        : ((availableHeight - baseBottom - 48) / (groups.length - 1))
              .clamp(24.0, 56.0)
              .toDouble();
    final double groupCenter = baseBottom + groupIndex * groupSpacing + 24;
    final double bottom = (groupCenter - gridHeight / 2)
        .clamp(0, math.max(0, availableHeight - gridHeight))
        .toDouble();

    return Positioned(
      left: AppSpacing.sm + 56,
      bottom: bottom,
      child: SizedBox(
        width: 3 * 48 + 2 * AppSpacing.sm,
        height: gridHeight,
        child: GridView.count(
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 3,
          crossAxisSpacing: AppSpacing.sm,
          mainAxisSpacing: AppSpacing.sm,
          children: <Widget>[
            for (int index = 0; index < group.actions.length; index++)
              _buildAction(group.actions[index], index, group.actions.length),
          ],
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
      curve: Curves.easeOutCubic,
    );
    return AnimatedBuilder(
      key: ValueKey<String>(action.id),
      animation: actionsAnimation,
      builder: (BuildContext context, Widget? _) {
        final double value = interval.transform(actionsAnimation.value);
        return Visibility(
          visible: value > 0.001,
          maintainAnimation: true,
          maintainState: true,
          child: IgnorePointer(
            ignoring: !expanded || !action.enabled || value < 0.7,
            child: Opacity(
              opacity: value,
              child: Transform.scale(
                scale: 0.8 + (0.2 * value),
                child: Semantics(
                  button: true,
                  enabled: action.enabled,
                  label: action.label,
                  onTap: action.enabled ? () => onAction(action) : null,
                  value: action.isActive == null
                      ? null
                      : action.isActive!
                      ? 'Activado'
                      : 'Desactivado',
                  child: ExcludeSemantics(
                    child: GlassPanel(
                      blur: false,
                      opacity: ViewerControlContrast.panelOpacity,
                      padding: EdgeInsets.zero,
                      borderRadius: AppRadius.pill,
                      child: IconButton(
                        tooltip: action.label,
                        onPressed: action.enabled
                            ? () => onAction(action)
                            : null,
                        iconSize: 20,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 48,
                          height: 48,
                        ),
                        color: action.isActive == true
                            ? palette.accent
                            : palette.textPrimary,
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
  String? probeMessage,
}) {
  if (data == null) {
    return <_DiagnosticSection>[
      for (final String title in <String>[
        'Motor',
        'Escena',
        'Cámara',
        'Rendimiento',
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
    _DiagnosticSection('Rendimiento', <_DiagnosticRow>[
      _DiagnosticRow(
        'Frames',
        '${data.frames} · true ${data.beginFrameTrue} / '
            'false ${data.beginFrameFalse}',
      ),
      _DiagnosticRow(
        'Entrada cámara',
        '${data.cameraInputEventsPerSecond} eventos/s',
      ),
      _DiagnosticRow(
        'Frames en gestos',
        '${data.gestureFramesPerSecond} fps',
      ),
    ]),
  ];
}

String _formatDiagnostics(
  ViewerDiagnostics? data, {
  String? probeMessage,
}) {
  final List<_DiagnosticSection> sections = _diagnosticSections(
    data,
    probeMessage: probeMessage,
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
    required this.palette,
    required this.maxHeight,
    required this.onCopy,
  });

  final ViewerDiagnostics? diagnostics;
  final String? probeMessage;
  final AppPalette palette;
  final double maxHeight;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final List<_DiagnosticSection> sections = _diagnosticSections(
      diagnostics,
      probeMessage: probeMessage,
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
      blur: false,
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
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Copiar'),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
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
                      icon: const Icon(Icons.close_rounded),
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
  const _LightingSheet({required this.settings, required this.onChanged});

  final ViewerSceneSettings settings;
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
      icon: Icons.wb_sunny_outlined,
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
            icon: const Icon(Icons.restart_alt_rounded),
            label: const Text('Restablecer'),
          ),
        ],
      ),
    );
  }
}

class _BackgroundSheet extends StatefulWidget {
  const _BackgroundSheet({required this.selected, required this.onSelected});

  final ViewerBackgroundChoice selected;
  final ValueChanged<ViewerBackgroundChoice> onSelected;

  @override
  State<_BackgroundSheet> createState() => _BackgroundSheetState();
}

class _BackgroundSheetState extends State<_BackgroundSheet> {
  late ViewerBackgroundChoice _selected = widget.selected;

  @override
  Widget build(BuildContext context) {
    return _SceneSheetFrame(
      title: 'Fondo',
      icon: Icons.palette_outlined,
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
                colors: (Theme.of(context).brightness == Brightness.dark
                    ? AppColors.dark
                    : AppColors.light).canvasGradient,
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
  });

  final ViewerVisualizationMode selected;
  final Future<bool> Function(ViewerVisualizationMode mode) onSelected;

  @override
  State<_VisualizationSheet> createState() => _VisualizationSheetState();
}

class _VisualizationSheetState extends State<_VisualizationSheet> {
  late ViewerVisualizationMode _selected = widget.selected;
  bool _changing = false;

  Future<void> _select(ViewerVisualizationMode mode) async {
    if (_changing || mode == _selected) return;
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
      icon: Icons.view_in_ar_outlined,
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
