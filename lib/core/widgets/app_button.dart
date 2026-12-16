import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme_pack.dart';

enum AppButtonVariant { primary, secondary }

/// Boton de texto con dos variantes visuales.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.icon,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = AppPalette.of(context);
    final double radius = AppThemePack.of(context).shape.smallRadius;
    final TextTheme text = Theme.of(context).textTheme;

    final Widget content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        if (icon != null) ...<Widget>[
          Icon(icon, size: 18),
          const SizedBox(width: AppSpacing.sm),
        ],
        // Flexible: con texto grande el label se parte en dos lineas en vez
        // de desbordar el boton.
        Flexible(
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );

    final ButtonStyle style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll<Size>(Size(0, 48)),
      padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
        EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      ),
      elevation: const WidgetStatePropertyAll<double>(0),
      shape: WidgetStatePropertyAll<OutlinedBorder>(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
      ),
      textStyle: WidgetStatePropertyAll<TextStyle?>(
        text.labelLarge?.copyWith(fontWeight: FontWeight.w500),
      ),
      overlayColor: WidgetStatePropertyAll<Color>(
        palette.textPrimary.withValues(alpha: 0.06),
      ),
    );

    final Widget button = variant == AppButtonVariant.primary
        ? FilledButton(
            onPressed: onPressed,
            style: style.copyWith(
              backgroundColor: WidgetStateProperty.resolveWith<Color>(
                (Set<WidgetState> states) =>
                    states.contains(WidgetState.disabled)
                    ? palette.background
                    : palette.accent,
              ),
              foregroundColor: WidgetStateProperty.resolveWith<Color>(
                (Set<WidgetState> states) =>
                    states.contains(WidgetState.disabled)
                    ? palette.textSecondary
                    : palette.onAccent,
              ),
            ),
            child: content,
          )
        : OutlinedButton(
            onPressed: onPressed,
            style: style.copyWith(
              backgroundColor: WidgetStatePropertyAll<Color>(palette.surface),
              foregroundColor: WidgetStateProperty.resolveWith<Color>(
                (Set<WidgetState> states) =>
                    states.contains(WidgetState.disabled)
                    ? palette.textSecondary
                    : palette.textPrimary,
              ),
              side: WidgetStatePropertyAll<BorderSide>(
                BorderSide(color: palette.border),
              ),
            ),
            child: content,
          );

    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}
