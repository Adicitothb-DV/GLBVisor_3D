import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/theme/app_colors.dart';

/// Cubo 3D minimalista con giro lento y continuo.
///
/// Es muy barato: solo 8 vertices y 6 caras por frame. Se detiene cuando el
/// sistema pide menos animaciones o cuando la pantalla no esta visible (otra
/// ruta encima o app en segundo plano).
class CubeIllustration extends StatefulWidget {
  const CubeIllustration({super.key});

  @override
  State<CubeIllustration> createState() => _CubeIllustrationState();
}

class _CubeIllustrationState extends State<CubeIllustration>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver, RouteAware {
  static const Duration _cycle = Duration(seconds: 14);

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _cycle,
  )..value = 0.08;

  bool _animate = true;
  bool _routeVisible = true;
  bool _appVisible = true;
  bool _subscribed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animate = !MediaQuery.disableAnimationsOf(context);
    if (!_subscribed) {
      final ModalRoute<dynamic>? route = ModalRoute.of(context);
      if (route != null) {
        appRouteObserver.subscribe(this, route);
        _subscribed = true;
      }
    }
    _sync();
  }

  @override
  void dispose() {
    if (_subscribed) appRouteObserver.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appVisible = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void didPush() {
    _routeVisible = true;
    _sync();
  }

  @override
  void didPopNext() {
    _routeVisible = true;
    _sync();
  }

  @override
  void didPushNext() {
    _routeVisible = false;
    _sync();
  }

  @override
  void didPop() {
    _routeVisible = false;
    _sync();
  }

  void _sync() {
    if (!mounted) return;
    final bool shouldRun = _animate && _routeVisible && _appVisible;
    if (shouldRun) {
      if (!_controller.isAnimating) _controller.repeat();
    } else if (_controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final AppPalette palette = isDark ? AppColors.dark : AppColors.light;

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (BuildContext context, Widget? _) {
          return CustomPaint(
            painter: _CubePainter(
              angle: _controller.value * 2 * math.pi,
              palette: palette,
            ),
            child: const SizedBox.expand(),
          );
        },
      ),
    );
  }
}

class _Vec3 {
  const _Vec3(this.x, this.y, this.z);

  final double x;
  final double y;
  final double z;
}

class _CubePainter extends CustomPainter {
  _CubePainter({required this.angle, required this.palette});

  final double angle;
  final AppPalette palette;

  static const List<_Vec3> _vertices = <_Vec3>[
    _Vec3(-1, -1, -1),
    _Vec3(1, -1, -1),
    _Vec3(1, 1, -1),
    _Vec3(-1, 1, -1),
    _Vec3(-1, -1, 1),
    _Vec3(1, -1, 1),
    _Vec3(1, 1, 1),
    _Vec3(-1, 1, 1),
  ];

  static const List<List<int>> _faces = <List<int>>[
    <int>[0, 1, 2, 3],
    <int>[4, 5, 6, 7],
    <int>[0, 1, 5, 4],
    <int>[3, 2, 6, 7],
    <int>[0, 3, 7, 4],
    <int>[1, 2, 6, 5],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = size.center(Offset.zero);
    final double radius = size.shortestSide * 0.28;
    final List<_Vec3> rotated = <_Vec3>[
      for (final _Vec3 vertex in _vertices) _rotate(vertex),
    ];

    final List<_Face> faces = <_Face>[];
    for (final List<int> indices in _faces) {
      final List<Offset> points = <Offset>[
        for (final int index in indices)
          _project(rotated[index], center, radius),
      ];
      double depth = 0;
      for (final int index in indices) {
        depth += rotated[index].z;
      }
      faces.add(_Face(points: points, depth: depth / indices.length));
    }
    // Algoritmo del pintor: primero lo lejano.
    faces.sort((_Face a, _Face b) => a.depth.compareTo(b.depth));

    final Paint edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeJoin = StrokeJoin.round
      ..color = palette.textSecondary.withValues(alpha: 0.45);

    for (final _Face face in faces) {
      final double t = ((face.depth + 1) / 2).clamp(0.0, 1.0);
      final Path path = Path()..addPolygon(face.points, true);
      canvas.drawPath(
        path,
        Paint()
          ..color = Color.lerp(
            palette.surface,
            palette.accent,
            0.05 + 0.13 * t,
          )!,
      );
      canvas.drawPath(path, edge);
    }
  }

  _Vec3 _rotate(_Vec3 v) {
    // Giro sobre el eje Y mas una inclinacion fija para dar volumen.
    final double cosY = math.cos(angle);
    final double sinY = math.sin(angle);
    final double x = v.x * cosY - v.z * sinY;
    final double z1 = v.x * sinY + v.z * cosY;

    const double tilt = 0.42;
    final double cosX = math.cos(tilt);
    final double sinX = math.sin(tilt);
    final double y = v.y * cosX - z1 * sinX;
    final double z = v.y * sinX + z1 * cosX;
    return _Vec3(x, y, z);
  }

  Offset _project(_Vec3 v, Offset center, double radius) {
    const double camera = 4.6;
    final double factor = camera / (camera - v.z);
    return center + Offset(v.x, v.y) * (radius * factor);
  }

  @override
  bool shouldRepaint(_CubePainter oldDelegate) {
    return angle != oldDelegate.angle || palette != oldDelegate.palette;
  }
}

class _Face {
  const _Face({required this.points, required this.depth});

  final List<Offset> points;
  final double depth;
}
