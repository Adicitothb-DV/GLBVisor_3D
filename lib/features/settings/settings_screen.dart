import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_safe_area.dart';

/// Pantalla de Ajustes de la ruta "/settings". Todavia es un marcador.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: const AppSafeArea(child: Center(child: SettingsPlaceholder())),
    );
  }
}

/// Abre la hoja inferior de Ajustes desde el inicio.
Future<void> showSettingsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    builder: (BuildContext context) => const SettingsPlaceholder(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.sm,
        AppSpacing.xl,
        AppSpacing.xl,
      ),
      showDragHint: false,
    ),
  );
}

/// Contenido temporal de Ajustes, compartido por la hoja y por la ruta.
class SettingsPlaceholder extends StatelessWidget {
  const SettingsPlaceholder({
    super.key,
    this.padding = const EdgeInsets.all(AppSpacing.xl),
    this.showDragHint = true,
  });

  final EdgeInsetsGeometry padding;
  final bool showDragHint;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final AppPalette palette = isDark ? AppColors.dark : AppColors.light;

    return Padding(
      padding: padding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (showDragHint) ...<Widget>[
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: palette.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
          ],
          Text(
            'Ajustes (próximamente)',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Aquí podrás cambiar el tema, los controles del visor y más.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
