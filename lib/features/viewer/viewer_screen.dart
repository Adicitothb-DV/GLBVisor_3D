import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_navigator.dart';
import '../../features/home/data/recents_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_safe_area.dart';
import '../../core/widgets/glass_panel.dart';
import 'data/filament_channel.dart';
import 'data/viewer_error_messages.dart';
import 'data/viewer_source.dart';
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

  final ViewerController _controller = ViewerController();
  late final Widget _viewerLayer;
  late final AnimationController _menuAnimation;
  late final AnimationController _actionsAnimation;
  late ViewerSource _source;
  bool _loadRequested = false;
  int _lastRecordedGeneration = 0;
  bool _controlsVisible = true;
  bool _showDiagnostics = false;
  bool _menuExpanded = false;
  bool _refreshingDiagnostics = false;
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
    _viewerLayer = FilamentView(
      controller: _controller,
      onCreated: _handleCreated,
      onTap: _toggleControlsVisibility,
      onGestureStart: _closeMenu,
      borderRadius: 0,
    );
    registerActiveViewer(_replaceSource);
    _controller.addListener(_maybeRecordRecent);
  }

  @override
  void dispose() {
    _controller.removeListener(_maybeRecordRecent);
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

  void _replaceSource(ViewerSource next) {
    if (!mounted) return;
    setState(() => _source = next);
    if (_controller.textureId != null) {
      _loadRequested = true;
      unawaited(_controller.loadSource(next));
    }
  }

  void _handleCreated() {
    if (_loadRequested) return;
    _loadRequested = true;
    unawaited(_controller.loadSource(_source));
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
            Positioned.fill(child: _viewerLayer),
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
          opacity: isActive ? 0.88 : 0.72,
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
          left: 0,
          bottom: AppSpacing.sm,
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
    final double start = groups.length < 2
        ? 0
        : 0.18 * index / (groups.length - 1);
    final Interval interval = Interval(
      start,
      1,
      curve: Curves.easeOutCubic,
    );
    return Positioned(
      left: 0,
      bottom: AppSpacing.sm + 56 + index * 56,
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
    final double groupCenter =
        AppSpacing.sm + 56 + groupIndex * 56 + 24;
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
                      opacity: action.isActive == true ? 0.9 : 0.72,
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
      opacity: 0.82,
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
