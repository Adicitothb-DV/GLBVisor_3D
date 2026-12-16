import 'package:material_ui/material_ui.dart';

import '../settings/app_settings.dart';
import '../theme/app_colors.dart';
import '../theme/app_motion.dart';
import '../theme/app_theme_pack.dart';

/// Boton de icono circular, 48x48, con escala animada al presionar.
class AppIconButton extends StatefulWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;

  @override
  State<AppIconButton> createState() => _AppIconButtonState();
}

class _AppIconButtonState extends State<AppIconButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final AppPalette palette = AppPalette.of(context);
    final AppThemePack pack = AppThemePack.of(context);
    final bool reduceMotion =
        AppSettings.instance.reduceMotion || MediaQuery.disableAnimationsOf(context);
    final ShapeBorder shape = pack.shape.borderStyle == AppBorderStyle.pixelated
        ? RoundedRectangleBorder(
            borderRadius: BorderRadius.zero,
            side: BorderSide(color: palette.border),
          )
        : CircleBorder(side: BorderSide(color: palette.border));
    final bool enabled = widget.onPressed != null;

    final Widget button = AnimatedScale(
      scale: _pressed ? 0.92 : 1,
      duration: reduceMotion
          ? Duration.zero
          : Duration(
              milliseconds:
                  (AppDurations.fast.inMilliseconds *
                          pack.motion.durationMultiplier)
                      .round(),
            ),
      curve: pack.motion.curveFamily == AppCurveFamily.stepped
          ? AppCurves.stepped
          : AppCurves.easeOutCubic,
      child: Material(
        color: palette.surface.withValues(alpha: isDark ? 0.7 : 0.9),
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: shape,
          onTap: widget.onPressed,
          onHighlightChanged: (bool value) {
            setState(() => _pressed = value);
          },
          child: SizedBox(
            width: 48,
            height: 48,
            child: Icon(
              widget.icon,
              size: 22,
              color: enabled ? palette.textPrimary : palette.textSecondary,
            ),
          ),
        ),
      ),
    );

    if (widget.tooltip == null) {
      return button;
    }

    return Tooltip(message: widget.tooltip!, child: button);
  }
}
