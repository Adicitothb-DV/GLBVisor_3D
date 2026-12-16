import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../viewer_controller.dart';
import 'camera_gesture_detector.dart';

/// Muestra la textura nativa de Filament y le envia el tamano en pixeles fisicos.
class FilamentView extends StatefulWidget {
  const FilamentView({
    super.key,
    required this.controller,
    this.onCreated,
    this.onTap,
    this.onGestureStart,
    this.onCameraMoved,
    this.onCameraReset,
    this.borderRadius = AppRadius.md,
    this.msaaEnabled = true,
    this.invertZoom = false,
    this.invertVerticalRotation = false,
    this.rotationSensitivity = 1,
    this.zoomToFocalPoint = true,
    required this.clearColor,
    this.backgroundColor,
  });

  final ViewerController controller;

  /// Se llama una sola vez, cuando la textura nativa ya existe.
  final VoidCallback? onCreated;

  final ValueChanged<Offset>? onTap;
  final VoidCallback? onGestureStart;
  final VoidCallback? onCameraMoved;
  final VoidCallback? onCameraReset;

  final double borderRadius;

  /// Desactiva el MSAA 4x si una GPU concreta da problemas.
  final bool msaaEnabled;
  final bool invertZoom;
  final bool invertVerticalRotation;
  final double rotationSensitivity;
  final bool zoomToFocalPoint;
  final Color clearColor;
  final Color? backgroundColor;

  @override
  State<FilamentView> createState() => _FilamentViewState();
}

class _FilamentViewState extends State<FilamentView> {
  static const Duration _resizeDebounce = Duration(milliseconds: 150);

  Timer? _resizeTimer;
  int? _lastWidth;
  int? _lastHeight;
  Color? _lastClearColor;
  bool _created = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateClearColor(widget.clearColor);
  }

  @override
  void didUpdateWidget(covariant FilamentView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.clearColor != widget.clearColor) {
      _updateClearColor(widget.clearColor);
    }
  }

  @override
  void dispose() {
    _resizeTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double pixelRatio = MediaQuery.devicePixelRatioOf(context);
    final BorderRadius radius = BorderRadius.circular(widget.borderRadius);
    final AppPalette palette = AppPalette.of(context);

    return ClipRRect(
      borderRadius: radius,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: widget.backgroundColor,
          gradient: widget.backgroundColor == null
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: palette.canvasGradient,
                )
              : null,
        ),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final int width = math.max(
              1,
              (constraints.maxWidth * pixelRatio).round(),
            );
            final int height = math.max(
              1,
              (constraints.maxHeight * pixelRatio).round(),
            );
            _scheduleSize(width, height);

            return ListenableBuilder(
              listenable: widget.controller,
              builder: (BuildContext context, Widget? _) {
                final int? textureId = widget.controller.textureId;
                if (textureId == null) {
                  return const SizedBox.expand();
                }
                return SizedBox.expand(
                  child: CameraGestureDetector(
                    controller: widget.controller,
                    invertZoom: widget.invertZoom,
                    invertVerticalRotation: widget.invertVerticalRotation,
                    rotationSensitivity: widget.rotationSensitivity,
                    zoomToFocalPoint: widget.zoomToFocalPoint,
                    onTap: (Offset position) {
                      final int x = (position.dx * pixelRatio)
                          .floor()
                          .clamp(0, width - 1)
                          .toInt();
                      final int y = (position.dy * pixelRatio)
                          .floor()
                          .clamp(0, height - 1)
                          .toInt();
                      widget.onTap?.call(Offset(x.toDouble(), y.toDouble()));
                    },
                    onGestureStart: widget.onGestureStart,
                    onCameraMoved: widget.onCameraMoved,
                    onCameraReset: widget.onCameraReset,
                    child: Texture(
                      textureId: textureId,
                      filterQuality: FilterQuality.low,
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  void _scheduleSize(int width, int height) {
    if (!_created) {
      _created = true;
      _lastWidth = width;
      _lastHeight = height;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _create(width, height),
      );
      return;
    }
    if (width == _lastWidth && height == _lastHeight) return;
    _lastWidth = width;
    _lastHeight = height;
    _resizeTimer?.cancel();
    _resizeTimer = Timer(_resizeDebounce, () {
      if (!mounted) return;
      unawaited(widget.controller.resize(widthPx: width, heightPx: height));
    });
  }

  Future<void> _create(int width, int height) async {
    await widget.controller.initialize(
      widthPx: width,
      heightPx: height,
      clearColor: _lastClearColor ?? widget.clearColor,
      backgroundMode: widget.controller.backgroundMode,
      msaa: widget.msaaEnabled,
    );
    if (!mounted) return;
    if (widget.controller.textureId != null) {
      widget.onCreated?.call();
    }
  }

  void _updateClearColor(Color color) {
    if (_lastClearColor == color) return;
    _lastClearColor = color;
    if (_created) unawaited(widget.controller.setClearColor(color));
  }
}
