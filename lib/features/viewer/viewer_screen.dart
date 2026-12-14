import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/app_navigator.dart';
import '../../features/home/data/recents_controller.dart';
import '../../core/format/file_size.dart';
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
///
/// El panel de diagnostico temporal sigue aqui hasta el paso en que se
/// reorganicen las herramientas de prueba.
class ViewerScreen extends StatefulWidget {
  const ViewerScreen({super.key, required this.source});

  /// Origen del modelo: asset (el Duck de prueba) o archivo por URI.
  final ViewerSource source;

  @override
  State<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends State<ViewerScreen> {
  static const Color _magenta = Color(0xFFFF00FF);
  static const Duration _diagnosticsInterval = Duration(milliseconds: 800);

  final ViewerController _controller = ViewerController();
  late ViewerSource _source;
  bool _loadRequested = false;
  int _lastRecordedGeneration = 0;
  bool _showDiagnostics = false;
  Timer? _diagnosticsTimer;

  @override
  void initState() {
    super.initState();
    _source = widget.source;
    registerActiveViewer(_replaceSource);
    _diagnosticsTimer = Timer.periodic(_diagnosticsInterval, (Timer _) {
      unawaited(_controller.refreshDiagnostics());
    });
    _controller.addListener(_maybeRecordRecent);
  }

  @override
  void dispose() {
    _controller.removeListener(_maybeRecordRecent);
    unregisterActiveViewer(_replaceSource);
    _diagnosticsTimer?.cancel();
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
    Navigator.of(context).maybePop();
  }

  void _setAutoRotate(bool enabled) {
    unawaited(_controller.setAutoRotate(enabled));
  }

  void _toggleDiagnostics() {
    setState(() => _showDiagnostics = !_showDiagnostics);
    if (_showDiagnostics) {
      unawaited(_controller.refreshDiagnostics());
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
    unawaited(_controller.measurePixels());
  }

  void _toggleProbe(String probe) {
    unawaited(_controller.toggleProbe(probe));
  }

  void _switchTexture() {
    final String current = _controller.diagnostics?.surfaceSource ?? '';
    final String next = current == 'surfaceTexture'
        ? 'producer'
        : 'surfaceTexture';
    unawaited(_controller.switchTextureSource(next));
  }

  static Color _themeBackground(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return (isDark ? AppColors.dark : AppColors.light).background;
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final AppPalette palette = isDark ? AppColors.dark : AppColors.light;
    final int? sizeBytes = switch (_source) {
      FileSource(:final sizeBytes) => sizeBytes,
      _ => null,
    };

    return Scaffold(
      appBar: AppBar(
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              _source.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if (sizeBytes != null)
              Text(
                formatFileSize(sizeBytes),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: palette.textSecondary,
                ),
              ),
          ],
        ),
      ),
      body: ListenableBuilder(
        listenable: _controller,
        builder: (BuildContext context, Widget? _) {
          final bool busy =
              _controller.status == ViewerStatus.creating ||
              _controller.status == ViewerStatus.loading;
          final bool canRotate = _controller.status == ViewerStatus.ready;
          final bool canProbe = _controller.hasViewer;

          return Stack(
            children: <Widget>[
              Positioned.fill(
                child: FilamentView(
                  controller: _controller,
                  onCreated: _handleCreated,
                  borderRadius: 0,
                ),
              ),
              // Los controles flotantes evitan las barras del sistema. El borde
              // superior ya lo consume el AppBar.
              Positioned.fill(
                child: AppSafeArea(
                  top: false,
                  child: Stack(
                    children: <Widget>[
                      if (busy)
                        Positioned.fill(
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.lg,
                              ),
                              child: GlassPanel(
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
                      Positioned(
                        top: AppSpacing.sm,
                        right: AppSpacing.md,
                        bottom: 84,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: <Widget>[
                            if (_showDiagnostics) ...<Widget>[
                              Flexible(
                                child: _DiagnosticsPanel(
                                  diagnostics: _controller.diagnostics,
                                  probeMessage: _controller.probeMessage,
                                  palette: palette,
                                  canProbe: canProbe,
                                  onMagenta: canProbe ? _paintMagenta : null,
                                  onThemeColor: canProbe ? _paintTheme : null,
                                  onReload: canProbe ? _reloadModel : null,
                                  onSwitchTexture: canProbe
                                      ? _switchTexture
                                      : null,
                                  onMeasure: canProbe ? _measurePixels : null,
                                  onBackgroundToggle: canProbe
                                      ? _toggleBackgroundMode
                                      : null,
                                  onResetCamera: canProbe ? _resetCamera : null,
                                  onCulling: canProbe
                                      ? () => _toggleProbe('culling')
                                      : null,
                                  onSun: canProbe
                                      ? () => _toggleProbe('sun')
                                      : null,
                                  onIbl: canProbe
                                      ? () => _toggleProbe('ibl')
                                      : null,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                            ],
                            GlassPanel(
                              padding: EdgeInsets.zero,
                              borderRadius: AppRadius.pill,
                              child: IconButton(
                                tooltip: 'Diagnóstico',
                                onPressed: _toggleDiagnostics,
                                iconSize: 20,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints.tightFor(
                                  width: 40,
                                  height: 40,
                                ),
                                icon: Icon(
                                  _showDiagnostics
                                      ? Icons.keyboard_arrow_down_rounded
                                      : Icons.monitor_heart_outlined,
                                  color: palette.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        left: AppSpacing.lg,
                        right: AppSpacing.lg,
                        bottom: AppSpacing.lg,
                        child: GlassPanel(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.lg,
                            vertical: AppSpacing.sm,
                          ),
                          child: Row(
                            children: <Widget>[
                              Icon(
                                Icons.autorenew_rounded,
                                size: 20,
                                color: palette.textSecondary,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  'Auto-giro',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.bodyMedium,
                                ),
                              ),
                              Switch(
                                value: _controller.autoRotate,
                                onChanged: canRotate ? _setAutoRotate : null,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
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

/// Panel temporal de diagnostico: estado del render, escena, camara, luces y
/// botones de aislamiento.
class _DiagnosticsPanel extends StatelessWidget {
  const _DiagnosticsPanel({
    required this.diagnostics,
    required this.probeMessage,
    required this.palette,
    required this.canProbe,
    required this.onMagenta,
    required this.onThemeColor,
    required this.onReload,
    required this.onSwitchTexture,
    required this.onMeasure,
    required this.onBackgroundToggle,
    required this.onResetCamera,
    required this.onCulling,
    required this.onSun,
    required this.onIbl,
  });

  final ViewerDiagnostics? diagnostics;
  final String? probeMessage;
  final AppPalette palette;
  final bool canProbe;
  final VoidCallback? onMagenta;
  final VoidCallback? onThemeColor;
  final VoidCallback? onReload;
  final VoidCallback? onSwitchTexture;
  final VoidCallback? onMeasure;
  final VoidCallback? onBackgroundToggle;
  final VoidCallback? onResetCamera;
  final VoidCallback? onCulling;
  final VoidCallback? onSun;
  final VoidCallback? onIbl;

  @override
  Widget build(BuildContext context) {
    final ViewerDiagnostics? data = diagnostics;
    final String backgroundMode = data?.backgroundMode ?? 'transparent';
    final TextStyle labelStyle = TextStyle(
      fontFamily: 'Inter',
      fontSize: 10,
      color: palette.textSecondary,
    );
    final TextStyle valueStyle = TextStyle(
      fontFamily: 'Inter',
      fontSize: 10,
      fontWeight: FontWeight.w600,
      color: palette.textPrimary,
    );

    Widget row(String label, String value, {Color? color}) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(width: 78, child: Text(label, style: labelStyle)),
            Expanded(
              child: Text(value, style: valueStyle.copyWith(color: color)),
            ),
          ],
        ),
      );
    }

    Widget button(String label, VoidCallback? action) {
      return Padding(
        padding: const EdgeInsets.only(right: 4, bottom: 4),
        child: OutlinedButton(
          onPressed: action,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 26),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
            textStyle: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
          child: Text(label),
        ),
      );
    }

    return GlassPanel(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 250, maxHeight: 470),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                'Diagnóstico',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              if (data == null)
                Text('Sin datos todavía.', style: labelStyle)
              else ...<Widget>[
                row('Filament', data.filamentVersion),
                row('Backend', data.backend),
                row('GPU', data.gpu),
                row('Surface', data.surfaceSource),
                row('Textura', '${data.widthPx}×${data.heightPx} px'),
                row('Viewport', data.viewport),
                row('MSAA', data.msaa ? 'sí' : 'no'),
                row('Modelo', data.modelLoaded ? 'sí' : 'no'),
                row(
                  'IBL',
                  data.iblLoaded
                      ? '${data.iblMode} · ${data.iblIntensity.round()}'
                      : 'no',
                  color: data.iblLoaded ? null : palette.error,
                ),
                row('Color', data.clearColorHex),
                row(
                  'Fondo:',
                  'pedido ${data.requestedBackgroundHex} / leído '
                      '${data.backgroundReadAlpha < 0 ? '—' : '${data.backgroundReadHex} α${data.backgroundReadAlpha}'}',
                ),
                row(
                  'Modo fondo',
                  data.backgroundMode == 'transparent'
                      ? 'transparente'
                      : 'sólido',
                ),
                if (data.backgroundFallbackReason != null)
                  row(
                    'Fallo fondo',
                    data.backgroundFallbackReason!,
                    color: palette.error,
                  ),
                row(
                  'Entrada de cámara (eventos/s)',
                  '${data.cameraInputEventsPerSecond}',
                ),
                row(
                  'Frames durante gestos (fps)',
                  '${data.gestureFramesPerSecond}',
                ),
                row(
                  'Frames',
                  '${data.frames} · true ${data.beginFrameTrue} / false ${data.beginFrameFalse}',
                ),
                row(
                  'Escena',
                  '${data.entities} ent · ${data.renderables} rend · '
                      '${data.sceneEntities} esc',
                ),
                row('Renderable', data.renderableDetail ?? '—'),
                row('Materiales', '${data.materialCount}'),
                row(
                  'Culling',
                  data.cullingDisabled ? 'apagado' : 'activo',
                  color: data.cullingDisabled ? palette.accent : null,
                ),
                row(
                  'Píxeles',
                  data.pixelMeasured
                      ? '${data.pixelDifferent} de ${data.pixelTotal} ≠ fondo'
                      : 'sin medir',
                  color: data.pixelMeasured && data.pixelDifferent > 0
                      ? palette.accent
                      : null,
                ),
                row(
                  'Centro',
                  '${data.pixelCenterHex} · fondo ${data.pixelBackgroundHex}',
                ),
                row('Media', data.pixelAverageHex),
                if (data.pixelError != null)
                  row('Fallo píxel', data.pixelError!, color: palette.error),
                row('Caja antes', data.boxBefore ?? '—'),
                row('Caja ahora', data.boxAfter ?? '—'),
                row('Encuadre', data.transformApplied ? 'aplicado' : 'no'),
                row('Carga', '${(data.loadProgress * 100).round()} %'),
                row('Cámara', data.camera),
                row(
                  'Proyección',
                  'd ${data.cameraDistance.toStringAsFixed(2)} · '
                      'n ${data.nearPlane.toStringAsFixed(2)} · '
                      'f ${data.farPlane.toStringAsFixed(2)}',
                ),
                row(
                  'Campo',
                  'fov ${data.fovDegrees.toStringAsFixed(1)}° · '
                      'aspect ${data.aspect.toStringAsFixed(2)}',
                ),
                row(
                  'Luces',
                  '${data.lightCount} · sol ${data.sunIntensity.round()} · '
                      'ibl ${data.iblEnabled ? data.iblIntensity.round() : 0}',
                ),
                if (data.iblError != null)
                  row('Fallo IBL', data.iblError!, color: palette.error),
                if (data.lastError != null)
                  row('Error', data.lastError!, color: palette.error),
              ],
              if (probeMessage != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Text(
                    probeMessage!,
                    style: valueStyle.copyWith(color: palette.accent),
                  ),
                ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                children: <Widget>[
                  button('Fondo magenta', onMagenta),
                  button('Fondo tema', onThemeColor),
                  button('Recargar modelo', onReload),
                  button('Textura B', onSwitchTexture),
                  button('Medir píxeles', onMeasure),
                  button(
                    backgroundMode == 'transparent'
                        ? 'Fondo: sólido'
                        : 'Fondo: transparente',
                    onBackgroundToggle,
                  ),
                  button('Reiniciar cámara', onResetCamera),
                  button('Sin culling', onCulling),
                  button('Luz x4', onSun),
                  button('Sin IBL', onIbl),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
