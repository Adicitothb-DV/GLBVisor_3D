import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

class ArcadeLoader extends StatefulWidget {
  const ArcadeLoader({super.key, required this.reduceMotion});

  final bool reduceMotion;

  @override
  State<ArcadeLoader> createState() => _ArcadeLoaderState();
}

class _ArcadeLoaderState extends State<ArcadeLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant ArcadeLoader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reduceMotion != widget.reduceMotion) _syncAnimation();
  }

  void _syncAnimation() {
    if (widget.reduceMotion || MediaQuery.disableAnimationsOf(context)) {
      _animation.stop();
      _animation.value = 0.5;
    } else if (!_animation.isAnimating) {
      _animation.repeat();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = AppPalette.of(context);
    return Semantics(
      label: 'Cargando modelo',
      child: SizedBox(
        width: 52,
        height: 28,
        child: AnimatedBuilder(
          animation: _animation,
          builder: (BuildContext context, Widget? _) => CustomPaint(
            painter: _ArcadeLoaderPainter(
              progress: _animation.value,
              accent: palette.accent,
              background: palette.surface,
            ),
          ),
        ),
      ),
    );
  }
}

class _ArcadeLoaderPainter extends CustomPainter {
  const _ArcadeLoaderPainter({
    required this.progress,
    required this.accent,
    required this.background,
  });

  final double progress;
  final Color accent;
  final Color background;

  @override
  void paint(Canvas canvas, Size size) {
    final double radius = size.height * 0.38;
    final double centerY = size.height / 2;
    final double centerX = radius + progress * (size.width - radius * 2);
    final Paint dotPaint = Paint()
      ..isAntiAlias = false
      ..color = accent;
    for (int index = 0; index < 5; index++) {
      final double x = size.width - (index + 1) * size.width / 6;
      if (x > centerX + radius) {
        canvas.drawCircle(Offset(x, centerY), radius * 0.12, dotPaint);
      }
    }
    canvas.drawCircle(Offset(centerX, centerY), radius, dotPaint);
    final double mouth = radius *
        (0.22 + 0.18 * math.sin(progress * math.pi * 8).abs());
    final Path opening = Path()
      ..moveTo(centerX, centerY)
      ..lineTo(centerX + radius, centerY - mouth)
      ..lineTo(centerX + radius, centerY + mouth)
      ..close();
    canvas.drawPath(
      opening,
      Paint()
        ..isAntiAlias = false
        ..color = background,
    );
  }

  @override
  bool shouldRepaint(_ArcadeLoaderPainter oldDelegate) =>
      progress != oldDelegate.progress ||
      accent != oldDelegate.accent ||
      background != oldDelegate.background;
}