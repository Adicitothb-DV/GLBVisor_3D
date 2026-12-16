import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../viewer_controller.dart';

/// Converts pointer gestures to physical-pixel camera commands, batched by frame.
class CameraGestureDetector extends StatefulWidget {
  const CameraGestureDetector({
    super.key,
    required this.controller,
    required this.child,
    this.onTap,
    this.onGestureStart,
    this.onCameraMoved,
    this.onCameraReset,
    this.invertZoom = false,
    this.invertVerticalRotation = false,
    this.rotationSensitivity = 1,
    this.zoomToFocalPoint = true,
  });

  final ViewerController controller;
  final Widget child;
  final ValueChanged<Offset>? onTap;
  final VoidCallback? onGestureStart;
  final VoidCallback? onCameraMoved;
  final VoidCallback? onCameraReset;
  final bool invertZoom;
  final bool invertVerticalRotation;
  final double rotationSensitivity;
  final bool zoomToFocalPoint;

  @override
  State<CameraGestureDetector> createState() => _CameraGestureDetectorState();
}

class _CameraGestureDetectorState extends State<CameraGestureDetector>
    with SingleTickerProviderStateMixin {
  static const Duration _focalPointerFadeDuration = Duration(milliseconds: 150);

  final Map<int, Offset> _pointers = <int, Offset>{};
  final ValueNotifier<Offset?> _focalPointerPosition = ValueNotifier<Offset?>(
    null,
  );
  Offset _orbitDelta = Offset.zero;
  Offset _panDelta = Offset.zero;
  double _zoomFactor = 1;
  Offset? _tapStart;
  Offset? _tapLocalPosition;
  VelocityTracker? _velocityTracker;
  int? _primaryPointer;
  int? _frameCallbackId;
  bool _frameScheduled = false;
  bool _blockedBySystemInset = false;
  bool _cancelled = false;
  bool _gestureEnded = false;
  bool _hadMultiplePointers = false;
  bool _tapEligible = false;
  bool _tapEventAllowed = false;
  VoidCallback? _pendingEndAction;
  late final AnimationController _focalPointerFade;

  @override
  void initState() {
    super.initState();
    _focalPointerFade = AnimationController(
      vsync: this,
      duration: _focalPointerFadeDuration,
    )..addStatusListener(_onFocalPointerFadeStatus);
  }

  @override
  void dispose() {
    final int? callbackId = _frameCallbackId;
    if (callbackId != null) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(callbackId);
    }
    _focalPointerFade.dispose();
    _focalPointerPosition.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Color accent = AppPalette.of(context).accent;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _onPointerUp,
      onPointerCancel: _onPointerCancel,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              final Offset? position = _tapLocalPosition;
              if (_tapEventAllowed && position != null) {
                widget.onTap?.call(position);
              }
            },
            onDoubleTap: () {
              if (!_blockedBySystemInset) {
                widget.onCameraReset?.call();
                unawaited(widget.controller.resetCamera(animated: true));
              }
            },
            child: widget.child,
          ),
          ListenableBuilder(
            listenable: _focalPointerPosition,
            builder: (BuildContext context, Widget? _) {
              final Offset? position = _focalPointerPosition.value;
              if (position == null) return const SizedBox.expand();
              return IgnorePointer(
                child: CustomPaint(
                  key: const ValueKey<String>('camera-focal-pointer'),
                  painter: _FocalPointerPainter(
                    position: _focalPointerPosition,
                    fade: _focalPointerFade,
                    color: accent,
                  ),
                  child: const SizedBox.expand(),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_pointers.isEmpty) {
      widget.onGestureStart?.call();
      final EdgeInsets insets = MediaQuery.systemGestureInsetsOf(context);
      _blockedBySystemInset =
          event.position.dx < insets.left ||
          event.position.dx > MediaQuery.sizeOf(context).width - insets.right ||
          event.position.dy < insets.top ||
          event.position.dy > MediaQuery.sizeOf(context).height - insets.bottom;
      _tapEventAllowed = !_blockedBySystemInset;
      _cancelled = false;
      _gestureEnded = false;
      _hadMultiplePointers = false;
      _tapEligible = true;
      _tapStart = event.position;
      _tapLocalPosition = event.localPosition;
      _primaryPointer = event.pointer;
      _hideFocalPointerImmediately();
      _velocityTracker = VelocityTracker.withKind(event.kind)
        ..addPosition(event.timeStamp, event.position);
      _resetPendingDeltas();
      if (!_blockedBySystemInset) {
        unawaited(widget.controller.cameraTouchDown());
      }
    } else {
      _hadMultiplePointers = true;
      _tapEligible = false;
      _tapEventAllowed = false;
    }
    _pointers[event.pointer] = event.localPosition;
    _updateFocalPointer();
  }

  void _onPointerMove(PointerMoveEvent event) {
    final Offset? previous = _pointers[event.pointer];
    if (previous == null) return;
    if ((event.position - (_tapStart ?? previous)).distance > kTouchSlop) {
      _tapEligible = false;
      _tapEventAllowed = false;
    }
    if (_blockedBySystemInset || _cancelled) {
      _pointers[event.pointer] = event.localPosition;
      _updateFocalPointer();
      return;
    }

    final double pixelRatio = MediaQuery.devicePixelRatioOf(context);
    if (_pointers.length == 1) {
      _orbitDelta += (event.localPosition - previous) * pixelRatio;
    } else {
      final List<Offset> before = _pointers.values.toList(growable: false);
      final Map<int, Offset> afterPointers = Map<int, Offset>.of(_pointers)
        ..[event.pointer] = event.localPosition;
      final List<Offset> after = afterPointers.values.toList(growable: false);
      _panDelta += (_centroid(after) - _centroid(before)) * pixelRatio;
      final double oldSpan = _span(before);
      final double newSpan = _span(after);
      if (oldSpan > 0 && newSpan > 0) {
        _zoomFactor = (_zoomFactor * newSpan / oldSpan)
            .clamp(0.01, 100.0)
            .toDouble();
      }
    }
    if (event.pointer == _primaryPointer) {
      _velocityTracker?.addPosition(event.timeStamp, event.position);
    }
    _pointers[event.pointer] = event.localPosition;
    _updateFocalPointer();
    _scheduleFlush();
  }

  void _onPointerUp(PointerUpEvent event) {
    _finishPointer(event.pointer, cancelled: false);
  }

  void _onPointerCancel(PointerCancelEvent event) {
    _finishPointer(event.pointer, cancelled: true);
  }

  void _finishPointer(int pointer, {required bool cancelled}) {
    _pointers.remove(pointer);
    _cancelled = _cancelled || cancelled;
    _updateFocalPointer();
    if (_pointers.isNotEmpty) return;

    if (_blockedBySystemInset) {
      _clearGesture();
      return;
    }
    if (_cancelled || _hadMultiplePointers) {
      _finishWithoutFling();
    } else if (_tapEligible) {
      _finishWithFling(Offset.zero);
    } else {
      final Offset velocity =
          _velocityTracker?.getVelocity().pixelsPerSecond ?? Offset.zero;
      final double pixelRatio = MediaQuery.devicePixelRatioOf(context);
      _finishWithFling(velocity * pixelRatio);
    }
  }

  void _scheduleFlush({VoidCallback? after}) {
    if (_frameScheduled) {
      _pendingEndAction = after ?? _pendingEndAction;
      return;
    }
    _frameScheduled = true;
    _pendingEndAction = after;
    _frameCallbackId = SchedulerBinding.instance.scheduleFrameCallback((_) {
      _frameScheduled = false;
      _frameCallbackId = null;
      final Offset orbit = _orbitDelta;
      final Offset pan = _panDelta;
      final double zoom = _zoomFactor;
      final Offset? focal = _pointers.length >= 2 && !_cancelled
          ? _centroid(_pointers.values.toList(growable: false))
          : _focalPointerPosition.value;
      _resetPendingDeltas();
      if (orbit != Offset.zero || pan != Offset.zero || zoom != 1) {
        widget.onCameraMoved?.call();
        final double pixelRatio = MediaQuery.devicePixelRatioOf(context);
        unawaited(
          widget.controller.cameraGesture(
            orbitDx: orbit.dx * widget.rotationSensitivity,
            orbitDy:
              orbit.dy *
              widget.rotationSensitivity *
              (widget.invertVerticalRotation ? -1 : 1),
            panDx: pan.dx,
            panDy: pan.dy,
            zoomFactor: widget.invertZoom ? 1 / zoom : zoom,
            focalX: !widget.zoomToFocalPoint || focal == null
              ? null
              : focal.dx * pixelRatio,
            focalY: !widget.zoomToFocalPoint || focal == null
              ? null
              : focal.dy * pixelRatio,
          ),
        );
      }
      final VoidCallback? endAction = _pendingEndAction;
      _pendingEndAction = null;
      endAction?.call();
    });
  }

  void _finishWithFling(Offset velocity) {
    if (_gestureEnded) return;
    _gestureEnded = true;
    _finishAfterPendingGesture(() {
      unawaited(
        widget.controller.cameraFling(
          vx: velocity.dx * widget.rotationSensitivity,
          vy:
              velocity.dy *
              widget.rotationSensitivity *
              (widget.invertVerticalRotation ? -1 : 1),
        ),
      );
      _clearGesture();
    });
  }

  void _finishWithoutFling() {
    if (_gestureEnded) return;
    _gestureEnded = true;
    _finishAfterPendingGesture(() {
      unawaited(widget.controller.cameraTouchUp());
      _clearGesture();
    });
  }

  void _finishAfterPendingGesture(VoidCallback endAction) {
    if (_orbitDelta == Offset.zero &&
        _panDelta == Offset.zero &&
        _zoomFactor == 1) {
      endAction();
      return;
    }
    _scheduleFlush(after: endAction);
  }

  void _resetPendingDeltas() {
    _orbitDelta = Offset.zero;
    _panDelta = Offset.zero;
    _zoomFactor = 1;
  }

  void _clearGesture() {
    _pointers.clear();
    _tapStart = null;
    _velocityTracker = null;
    _primaryPointer = null;
    _cancelled = false;
    _blockedBySystemInset = false;
    _tapEligible = false;
    _hadMultiplePointers = false;
    _resetPendingDeltas();
  }

  void _updateFocalPointer() {
    if (_pointers.length >= 2 && !_cancelled && !_blockedBySystemInset) {
      _focalPointerPosition.value = _centroid(
        _pointers.values.toList(growable: false),
      );
      _focalPointerFade.forward();
    } else {
      _focalPointerFade.reverse();
    }
  }

  void _hideFocalPointerImmediately() {
    _focalPointerFade
      ..stop()
      ..value = 0;
    _focalPointerPosition.value = null;
  }

  void _onFocalPointerFadeStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed &&
        (_pointers.length < 2 || _cancelled)) {
      _focalPointerPosition.value = null;
    }
  }

  static Offset _centroid(List<Offset> points) {
    final Offset total = points.fold<Offset>(
      Offset.zero,
      (Offset sum, Offset point) => sum + point,
    );
    return total / points.length.toDouble();
  }

  static double _span(List<Offset> points) {
    final Offset center = _centroid(points);
    final double squared = points.fold<double>(
      0.0,
      (double sum, Offset point) => sum + (point - center).distanceSquared,
    );
    return math.sqrt(squared / points.length.toDouble());
  }
}

class _FocalPointerPainter extends CustomPainter {
  _FocalPointerPainter({
    required this.position,
    required this.fade,
    required this.color,
  }) : super(repaint: Listenable.merge(<Listenable>[position, fade]));

  final ValueListenable<Offset?> position;
  final Animation<double> fade;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset? center = position.value;
    final double opacity = fade.value;
    if (center == null || opacity <= 0) return;

    canvas
      ..drawCircle(
        center,
        11,
        Paint()
          ..color = color.withValues(alpha: 0.62 * opacity)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      )
      ..drawCircle(
        center,
        2,
        Paint()..color = color.withValues(alpha: 0.82 * opacity),
      );
  }

  @override
  bool shouldRepaint(_FocalPointerPainter oldDelegate) =>
      oldDelegate.position != position ||
      oldDelegate.fade != fade ||
      oldDelegate.color != color;
}
