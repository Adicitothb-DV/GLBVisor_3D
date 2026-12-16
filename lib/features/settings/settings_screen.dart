import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../core/format/file_size.dart';
import '../../core/settings/app_settings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_theme_pack.dart';
import '../home/data/recents_controller.dart';
import '../viewer/data/filament_channel.dart';
import '../viewer/data/scene_settings.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final AppSettings settings = AppSettings.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: settings,
          builder: (BuildContext context, Widget? _) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.md,
                AppSpacing.xl,
                AppSpacing.xxl,
              ),
              children: <Widget>[
                Text('Ajustes', style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Personaliza GLBVisor a tu manera.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppPalette.of(context).textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                for (final _SettingsCategory category in _categories)
                  if (category != _SettingsCategory.developer ||
                      settings.developerToolsEnabled)
                    _CategoryCard(category: category),
              ],
            );
          },
        ),
      ),
    );
  }
}

Future<void> showSettingsSheet(BuildContext context) async {
  await Navigator.of(context).pushNamed(AppRoutes.settings);
}

enum _SettingsCategory { appearance, viewer, performance, data, about, developer }

extension on _SettingsCategory {
  String get title => switch (this) {
    _SettingsCategory.appearance => 'Apariencia',
    _SettingsCategory.viewer => 'Visor',
    _SettingsCategory.performance => 'Rendimiento',
    _SettingsCategory.data => 'Datos',
    _SettingsCategory.about => 'Acerca de',
    _SettingsCategory.developer => 'Desarrollador',
  };

  String get subtitle => switch (this) {
    _SettingsCategory.appearance => 'Temas, color y animaciones',
    _SettingsCategory.viewer => 'Controles y valores iniciales',
    _SettingsCategory.performance => 'Calidad y modelos pesados',
    _SettingsCategory.data => 'Recientes y miniaturas',
    _SettingsCategory.about => 'Versión, créditos y licencias',
    _SettingsCategory.developer => 'Diagnóstico y herramientas internas',
  };

  IconData get icon => switch (this) {
    _SettingsCategory.appearance => Icons.palette_outlined,
    _SettingsCategory.viewer => Icons.view_in_ar_outlined,
    _SettingsCategory.performance => Icons.speed_outlined,
    _SettingsCategory.data => Icons.storage_outlined,
    _SettingsCategory.about => Icons.info_outline,
    _SettingsCategory.developer => Icons.developer_mode_outlined,
  };
}

const List<_SettingsCategory> _categories = <_SettingsCategory>[
  _SettingsCategory.appearance,
  _SettingsCategory.viewer,
  _SettingsCategory.performance,
  _SettingsCategory.data,
  _SettingsCategory.about,
  _SettingsCategory.developer,
];

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.category});

  final _SettingsCategory category;

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = AppPalette.of(context);
    final AppThemePack pack = AppThemePack.of(context);
    final double radius = pack.shape.borderStyle == AppBorderStyle.pixelated
        ? 0
        : pack.shape.smallRadius;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Material(
        color: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: palette.border, width: pack.shape.borderWidth),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          minVerticalPadding: AppSpacing.md,
          leading: Icon(category.icon, color: palette.accent),
          title: Text(category.title),
          subtitle: Text(category.subtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => _CategoryScreen(category: category),
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoryScreen extends StatelessWidget {
  const _CategoryScreen({required this.category});

  final _SettingsCategory category;

  @override
  Widget build(BuildContext context) {
    final Widget content = switch (category) {
      _SettingsCategory.appearance => const _AppearanceSettings(),
      _SettingsCategory.viewer => const _ViewerSettings(),
      _SettingsCategory.performance => const _PerformanceSettings(),
      _SettingsCategory.data => const _DataSettings(),
      _SettingsCategory.about => const _AboutSettings(),
      _SettingsCategory.developer => const _DeveloperSettings(),
    };
    return Scaffold(
      appBar: AppBar(title: Text(category.title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.md,
            AppSpacing.xl,
            AppSpacing.xxl,
          ),
          children: <Widget>[content],
        ),
      ),
    );
  }
}

class _AppearanceSettings extends StatelessWidget {
  const _AppearanceSettings();

  @override
  Widget build(BuildContext context) {
    final AppSettings settings = AppSettings.instance;
    return ListenableBuilder(
      listenable: settings,
      builder: (BuildContext context, Widget? _) {
        final AppThemePack selectedPack = settings.themePack;
        final Brightness previewBrightness = selectedPack.darkOnly
            ? Brightness.dark
            : settings.themeMode == ThemeMode.light
            ? Brightness.light
            : settings.themeMode == ThemeMode.dark
            ? Brightness.dark
            : Theme.of(context).brightness;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const _SettingsSectionTitle('Temas'),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: AppThemePack.values.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: AppSpacing.sm,
                mainAxisSpacing: AppSpacing.sm,
                childAspectRatio: 0.72,
              ),
              itemBuilder: (BuildContext context, int index) {
                final AppThemePack pack = AppThemePack.values[index];
                return ThemePreviewCard(
                  pack: pack,
                  brightness: pack.darkOnly ? Brightness.dark : previewBrightness,
                  selected: pack.id == selectedPack.id,
                  accent: settings.accentColor,
                  onTap: () => settings.setThemePack(pack.id),
                );
              },
            ),
            const SizedBox(height: AppSpacing.xl),
            const _SettingsSectionTitle('Modo'),
            SegmentedButton<ThemeMode>(
              segments: const <ButtonSegment<ThemeMode>>[
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.system,
                  label: Text('Sistema'),
                  icon: Icon(Icons.brightness_auto_outlined),
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.light,
                  label: Text('Claro'),
                  icon: Icon(Icons.light_mode_outlined),
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.dark,
                  label: Text('Oscuro'),
                  icon: Icon(Icons.dark_mode_outlined),
                ),
              ],
              selected: <ThemeMode>{settings.themeMode},
              onSelectionChanged: selectedPack.darkOnly
                  ? null
                  : (Set<ThemeMode> values) =>
                        settings.setThemeMode(values.first),
            ),
            if (selectedPack.darkOnly)
              const Padding(
                padding: EdgeInsets.only(top: AppSpacing.xs),
                child: Text('Este tema solo está disponible en modo oscuro.'),
              ),
            const SizedBox(height: AppSpacing.xl),
            const _SettingsSectionTitle('Color de acento'),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: <Widget>[
                _AccentSwatch(
                  color: null,
                  selected: settings.accentColor == null,
                  onTap: () => settings.setAccentColor(null),
                ),
                for (final Color color in AppSettings.accentChoices)
                  _AccentSwatch(
                    color: color,
                    selected: settings.accentColor == color,
                    onTap: () => settings.setAccentColor(color),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xl),
            const _SettingsSectionTitle('Fondo del visor'),
            Wrap(
              spacing: AppSpacing.xs,
              children: <Widget>[
                for (final ViewerBackgroundChoice choice
                    in ViewerBackgroundChoice.values)
                  ChoiceChip(
                    label: Text(choice.label),
                    selected: settings.viewerBackground == choice.id,
                    onSelected: (_) =>
                        settings.setViewerBackground(choice.id),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            _PreferenceSwitch(
              title: 'Reducir animaciones',
              value: settings.reduceMotion,
              onChanged: settings.setReduceMotion,
            ),
            _PreferenceSwitch(
              title: 'Vibración háptica',
              value: settings.hapticsEnabled,
              onChanged: settings.setHapticsEnabled,
            ),
          ],
        );
      },
    );
  }
}

class ThemePreviewCard extends StatelessWidget {
  const ThemePreviewCard({
    super.key,
    required this.pack,
    required this.brightness,
    required this.selected,
    required this.onTap,
    this.accent,
  });

  final AppThemePack pack;
  final Brightness brightness;
  final bool selected;
  final Color? accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData previewTheme = AppTheme.forPack(
      pack,
      brightness,
      accent: accent,
    );
    final AppPalette palette = previewTheme.extension<AppPalette>()!;
    return Semantics(
      button: true,
      selected: selected,
      label: '${pack.name}, ${selected ? 'seleccionado' : 'no seleccionado'}',
      child: Material(
        color: palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(pack.shape.mediumRadius),
          side: BorderSide(
            color: selected ? palette.accent : palette.border,
            width: selected ? 2 : pack.shape.borderWidth,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Theme(
            data: previewTheme,
            child: Builder(
              builder: (BuildContext context) => Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(child: _MiniAppPreview(palette: palette)),
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          pack.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      Icon(
                        selected
                            ? Icons.check_circle
                            : Icons.circle_outlined,
                        size: 20,
                        color: selected ? palette.accent : palette.border,
                      ),
                    ],
                  ),
                  Text(
                    pack.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniAppPreview extends StatelessWidget {
  const _MiniAppPreview({required this.palette});

  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          height: 24,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          color: palette.background,
          child: Row(
            children: <Widget>[
              Icon(Icons.view_in_ar, size: 12, color: palette.accent),
              const SizedBox(width: 4),
              Text('GLBVisor', style: Theme.of(context).textTheme.labelSmall),
            ],
          ),
        ),
        Expanded(
          child: Container(
            color: palette.background,
            padding: const EdgeInsets.all(5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Recientes', style: Theme.of(context).textTheme.labelSmall),
                const SizedBox(height: 4),
                Container(
                  height: 25,
                  decoration: BoxDecoration(
                    color: palette.surfaceElevated,
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(color: palette.border, width: 0.7),
                  ),
                  child: Row(
                    children: <Widget>[
                      const SizedBox(width: 4),
                      Icon(Icons.view_in_ar, size: 13, color: palette.accent),
                      const SizedBox(width: 4),
                      Text('modelo.glb', style: Theme.of(context).textTheme.labelSmall),
                    ],
                  ),
                ),
                const SizedBox(height: 5),
                Expanded(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: palette.canvasGradient),
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(color: palette.border, width: 0.7),
                    ),
                    child: Stack(
                      children: <Widget>[
                        const Center(child: Icon(Icons.view_in_ar, size: 24)),
                        Positioned(
                          right: 3,
                          bottom: 3,
                          child: Icon(Icons.tune, size: 11, color: palette.textPrimary),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  height: 17,
                  width: 45,
                  decoration: BoxDecoration(
                    color: palette.accent,
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Center(
                    child: Text(
                      'Abrir',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: palette.onAccent,
                        fontSize: 8,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _AccentSwatch extends StatelessWidget {
  const _AccentSwatch({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color? color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = AppPalette.of(context);
    return Tooltip(
      message: color == null ? 'Predeterminado del tema' : 'Color de acento',
      child: InkResponse(
        onTap: onTap,
        radius: 25,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color ?? palette.accent,
            border: Border.all(
              color: selected ? palette.textPrimary : palette.border,
              width: selected ? 3 : 1,
            ),
          ),
          child: color == null
              ? Icon(Icons.auto_awesome, size: 17, color: palette.onAccent)
              : selected
              ? Icon(Icons.check, size: 17, color: palette.onAccent)
              : null,
        ),
      ),
    );
  }
}

class _ViewerSettings extends StatelessWidget {
  const _ViewerSettings();

  @override
  Widget build(BuildContext context) {
    final AppSettings settings = AppSettings.instance;
    return ListenableBuilder(
      listenable: settings,
      builder: (BuildContext context, Widget? _) => Column(
        children: <Widget>[
          _PreferenceSwitch(
            title: 'Auto-giro al abrir',
            value: settings.autoRotateOnOpen,
            onChanged: settings.setAutoRotateOnOpen,
          ),
          _PreferenceSwitch(
            title: 'Caja envolvente al abrir',
            value: settings.showBoundsOnOpen,
            onChanged: settings.setShowBoundsOnOpen,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Unidad por defecto'),
            trailing: DropdownButton<String>(
              value: settings.measurementUnit,
              items: const <DropdownMenuItem<String>>[
                DropdownMenuItem<String>(value: 'm', child: Text('m')),
                DropdownMenuItem<String>(value: 'cm', child: Text('cm')),
                DropdownMenuItem<String>(value: 'mm', child: Text('mm')),
              ],
              onChanged: (String? value) {
                if (value != null) settings.setMeasurementUnit(value);
              },
            ),
          ),
          _PreferenceSwitch(
            title: 'Invertir zoom',
            value: settings.invertZoom,
            onChanged: settings.setInvertZoom,
          ),
          _PreferenceSwitch(
            title: 'Invertir giro vertical',
            value: settings.invertVerticalRotation,
            onChanged: settings.setInvertVerticalRotation,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Sensibilidad de giro'),
            subtitle: Slider(
              min: 0.25,
              max: 2,
              divisions: 7,
              value: settings.rotationSensitivity,
              label: '${settings.rotationSensitivity.toStringAsFixed(2)}×',
              onChanged: settings.setRotationSensitivity,
            ),
            trailing: Text('${settings.rotationSensitivity.toStringAsFixed(2)}×'),
          ),
          _PreferenceSwitch(
            title: 'Zoom hacia el punto focal',
            value: settings.zoomToFocalPoint,
            onChanged: settings.setZoomToFocalPoint,
          ),
          _PreferenceSwitch(
            title: 'Suavizado de bordes (MSAA)',
            value: settings.msaaEnabled,
            onChanged: settings.setMsaaEnabled,
          ),
        ],
      ),
    );
  }
}

class _PerformanceSettings extends StatelessWidget {
  const _PerformanceSettings();

  @override
  Widget build(BuildContext context) {
    final AppSettings settings = AppSettings.instance;
    return ListenableBuilder(
      listenable: settings,
      builder: (BuildContext context, Widget? _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const _SettingsSectionTitle('Calidad'),
          SegmentedButton<String>(
            segments: const <ButtonSegment<String>>[
              ButtonSegment<String>(value: 'auto', label: Text('Auto')),
              ButtonSegment<String>(value: 'high', label: Text('Alta')),
              ButtonSegment<String>(value: 'saving', label: Text('Ahorro')),
            ],
            selected: <String>{settings.qualityPreset},
            onSelectionChanged: (Set<String> values) =>
                settings.setQualityPreset(values.first),
          ),
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Auto: ajusta la calidad según el rendimiento.'),
                Text('Alta: prioriza el detalle y el suavizado.'),
                Text('Ahorro: reduce resolución para consumir menos.'),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _PreferenceSwitch(
            title: 'Avisar sobre modelos pesados',
            value: settings.heavyModelWarningEnabled,
            onChanged: settings.setHeavyModelWarningEnabled,
          ),
        ],
      ),
    );
  }
}

class _DataSettings extends StatefulWidget {
  const _DataSettings();

  @override
  State<_DataSettings> createState() => _DataSettingsState();
}

class _DataSettingsState extends State<_DataSettings> {
  late Future<ThumbnailCacheStats> _stats;

  @override
  void initState() {
    super.initState();
    _stats = const FilamentChannel().thumbnailStats();
  }

  Future<void> _clearThumbnails() async {
    try {
      await recentsController.clearThumbnails();
      if (mounted) setState(() => _stats = const FilamentChannel().thumbnailStats());
    } on FilamentException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = AppPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const _SettingsSectionTitle('Almacenamiento'),
        FutureBuilder<ThumbnailCacheStats>(
          future: _stats,
          builder: (BuildContext context, AsyncSnapshot<ThumbnailCacheStats> snapshot) {
            final ThumbnailCacheStats? stats = snapshot.data;
            return ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Miniaturas guardadas'),
              subtitle: Text(snapshot.hasError
                  ? 'Tamaño no disponible'
                  : stats == null
                  ? 'Calculando…'
                  : '${formatFileSize(stats.bytes)} · ${stats.count} miniaturas'),
              trailing: TextButton.icon(
                onPressed: () async {
                  final bool? confirmed = await _confirm(
                    context,
                    title: 'Borrar miniaturas',
                    message: 'Se eliminarán las miniaturas guardadas.',
                  );
                  if (confirmed == true) await _clearThumbnails();
                },
                icon: const Icon(Icons.delete_outline),
                label: const Text('Borrar'),
              ),
            );
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton.icon(
          onPressed: () async {
            final bool? confirmed = await _confirm(
              context,
              title: 'Borrar recientes',
              message: 'Se quitarán los archivos de la lista de recientes.',
            );
            if (confirmed == true) await recentsController.clear();
          },
          icon: const Icon(Icons.history_toggle_off),
          label: const Text('Borrar recientes'),
        ),
        const SizedBox(height: AppSpacing.lg),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: palette.error),
          onPressed: () async {
            final bool? confirmed = await _confirm(
              context,
              title: 'Restablecer ajustes',
              message: 'Se restaurarán las preferencias predeterminadas.',
              confirmLabel: 'Restablecer',
            );
            if (confirmed == true) await AppSettings.instance.reset();
          },
          icon: const Icon(Icons.restart_alt),
          label: const Text('Restablecer ajustes'),
        ),
      ],
    );
  }
}

class _AboutSettings extends StatefulWidget {
  const _AboutSettings();

  @override
  State<_AboutSettings> createState() => _AboutSettingsState();
}

class _AboutSettingsState extends State<_AboutSettings> {
  int _versionTaps = 0;
  late final Future<AppBuildInfo> _appInfo = const FilamentChannel()
      .appBuildInfo();

  Future<void> _openRepository() async {
    try {
      await const FilamentChannel().openRepository();
    } on FilamentException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppSettings settings = AppSettings.instance;
    return ListenableBuilder(
      listenable: settings,
      builder: (BuildContext context, Widget? _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          GestureDetector(
            key: const ValueKey<String>('about-version'),
            onTap: () {
              _versionTaps++;
              if (_versionTaps == 7) {
                settings.setDeveloperToolsEnabled(true);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Herramientas de desarrollador activadas.')),
                );
              }
            },
            child: FutureBuilder<AppBuildInfo>(
              future: _appInfo,
              builder: (BuildContext context, AsyncSnapshot<AppBuildInfo> snapshot) {
                final AppBuildInfo? info = snapshot.data;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('GLBVisor'),
                  subtitle: Text(info == null
                      ? 'Versión no disponible'
                      : 'Versión ${info.versionName} · build ${info.buildNumber}'),
                  trailing: const Icon(Icons.info_outline),
                );
              },
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Repositorio'),
            subtitle: const Text('GitHub · GLBVisor'),
            trailing: const Icon(Icons.open_in_new),
            onTap: _openRepository,
          ),
          const ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Hecho con Flutter y Filament'),
          ),
          OutlinedButton.icon(
            onPressed: () => showLicensePage(
              context: context,
              applicationName: 'GLBVisor',
            ),
            icon: const Icon(Icons.description_outlined),
            label: const Text('Licencias de código abierto'),
          ),
        ],
      ),
    );
  }
}

class _DeveloperSettings extends StatelessWidget {
  const _DeveloperSettings();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        _PreferenceSwitch(
          title: 'Herramientas de desarrollador',
          value: AppSettings.instance.developerToolsEnabled,
          onChanged: AppSettings.instance.setDeveloperToolsEnabled,
        ),
        const ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Diagnóstico del visor'),
          subtitle: Text('Las métricas aparecen en el panel de diagnóstico.'),
        ),
      ],
    );
  }
}

class _SettingsSectionTitle extends StatelessWidget {
  const _SettingsSectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Text(title, style: Theme.of(context).textTheme.titleLarge),
  );
}

class _PreferenceSwitch extends StatelessWidget {
  const _PreferenceSwitch({
    required this.title,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    value: value,
    onChanged: onChanged,
  );
}

Future<bool?> _confirm(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Borrar',
}) {
  return showDialog<bool>(
    context: context,
    builder: (BuildContext context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
}