import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme_pack.dart';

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
    _animate =
      !MediaQuery.disableAnimationsOf(context) &&
      !AppSettings.instance.reduceMotion;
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
    final bool animatedVariant =
      AppThemePack.of(context).cubeStyle != AppCubeStyle.pixel;
    final bool shouldRun =
      _animate && animatedVariant && _routeVisible && _appVisible;
    if (shouldRun) {
      if (!_controller.isAnimating) _controller.repeat();
    } else if (_controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = AppPalette.of(context);
    final AppThemePack pack = AppThemePack.of(context);

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (BuildContext context, Widget? _) {
          return CustomPaint(
            painter: _CubePainter(
              angle: _controller.value * 2 * math.pi,
              palette: palette,
              pixelated: pack.cubeStyle == AppCubeStyle.pixel,
              homeDecoration: pack.homeDecoration,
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
  _CubePainter({
    required this.angle,
    required this.palette,
    required this.pixelated,
    required this.homeDecoration,
  });

  final double angle;
  final AppPalette palette;
  final bool pixelated;
  final String? homeDecoration;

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
    if (pixelated) {
      _paintPixelCube(canvas, size);
      return;
    }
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

  void _paintPixelCube(Canvas canvas, Size size) {
    final double cell = size.shortestSide / 17;
    final double width = cell * 13;
    final double height = cell * 11;
    final Offset origin = Offset(
      (size.width - width) / 2,
      (size.height - height) / 2,
    );
    if (homeDecoration == 'pixelGrid') {
      final Paint gridPaint = Paint()
        ..isAntiAlias = false
        ..color = palette.border.withValues(alpha: 0.18);
      final double gridStep = cell * 2;
      for (double x = cell; x < size.width; x += gridStep) {
        for (double y = cell; y < size.height; y += gridStep) {
          canvas.drawRect(Rect.fromLTWH(x, y, cell / 4, cell / 4), gridPaint);
        }
      }
    }

    final List<(List<Offset>, Color)> faces = <(List<Offset>, Color)>[
      (
        <Offset>[
          Offset(6, 0),
          Offset(12, 3),
          Offset(6, 6),
          Offset(0, 3),
        ],
        palette.accent,
      ),
      (
        <Offset>[
          Offset(0, 3),
          Offset(6, 6),
          Offset(6, 11),
          Offset(0, 8),
        ],
        palette.success,
      ),
      (
        <Offset>[
          Offset(6, 6),
          Offset(12, 3),
          Offset(12, 8),
          Offset(6, 11),
        ],
        palette.error,
      ),
    ];
    for (final (List<Offset> points, Color color) in faces) {
      final Path face = Path()
        ..addPolygon(
          points
              .map((Offset point) => origin + point * cell)
              .toList(growable: false),
          true,
        );
      final Paint paint = Paint()
        ..isAntiAlias = false
        ..color = color;
      for (int row = 0; row < 11; row++) {
        for (int column = 0; column < 13; column++) {
          final Offset topLeft = origin + Offset(column * cell, row * cell);
          if (face.contains(topLeft + Offset(cell / 2, cell / 2))) {
            canvas.drawRect(
              Rect.fromLTWH(topLeft.dx, topLeft.dy, cell, cell),
              paint,
            );
          }
        }
      }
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
    return angle != oldDelegate.angle ||
        palette != oldDelegate.palette ||
        pixelated != oldDelegate.pixelated ||
        homeDecoration != oldDelegate.homeDecoration;
  }
}

class _Face {
  const _Face({required this.points, required this.depth});

  final List<Offset> points;
  final double depth;
}
