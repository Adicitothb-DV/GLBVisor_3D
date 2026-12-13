import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// Panel translucido para controles flotantes sobre el visor.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.borderRadius = AppRadius.md,
    this.blur = true,
    this.blurSigma = 18,
    this.opacity,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  /// Desactiva el desenfoque por rendimiento (deja solo el tinte y el borde).
  final bool blur;
  final double blurSigma;
  final double? opacity;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final AppPalette palette = isDark ? AppColors.dark : AppColors.light;
    final BorderRadius radius = BorderRadius.circular(borderRadius);
    final double tintOpacity = opacity ?? (isDark ? 0.55 : 0.6);

    final Widget panel = DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface.withValues(alpha: tintOpacity),
        borderRadius: radius,
        border: Border.all(color: palette.border),
      ),
      child: Padding(padding: padding, child: child),
    );

    if (!blur) {
      return panel;
    }

    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: panel,
      ),
    );
  }
}
