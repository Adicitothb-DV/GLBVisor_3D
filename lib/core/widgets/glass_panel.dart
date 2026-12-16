import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme_pack.dart';

/// Panel translúcido de bajo costo para controles flotantes sobre el visor.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.borderRadius,
    this.opacity,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double? borderRadius;

  final double? opacity;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final AppPalette palette = AppPalette.of(context);
    final AppThemePack pack = AppThemePack.of(context);
    final bool pixelated = pack.shape.borderStyle == AppBorderStyle.pixelated;
    final double radiusValue = pixelated
        ? 0
        : borderRadius ?? pack.shape.mediumRadius;
    final BorderRadius radius = BorderRadius.circular(radiusValue);
    final double tintOpacity = opacity ?? (isDark ? 0.55 : 0.6);

    final Widget panel = DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface.withValues(alpha: tintOpacity),
        borderRadius: radius,
        border: Border.all(color: palette.border, width: pack.shape.borderWidth),
        boxShadow: switch (pack.shape.shadowStyle) {
          AppShadowStyle.none => null,
          AppShadowStyle.hardOffset => <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.8),
              offset: const Offset(4, 4),
              blurRadius: 0,
            ),
          ],
          AppShadowStyle.glow => <BoxShadow>[
            BoxShadow(
              color: palette.accent.withValues(alpha: 0.2),
              blurRadius: 10,
            ),
          ],
        },
      ),
      child: Padding(padding: padding, child: child),
    );

    return panel;
  }
}
