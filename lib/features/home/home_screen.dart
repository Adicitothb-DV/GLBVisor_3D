import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_navigator.dart';
import '../../app/routes.dart';
import '../../core/format/file_size.dart';
import '../../core/format/relative_date.dart';
import '../../core/icons/app_icons.dart';
import '../../core/settings/app_settings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_motion.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_safe_area.dart';
import '../settings/settings_screen.dart';
import '../viewer/data/filament_channel.dart';
import '../viewer/data/picked_file.dart';
import '../viewer/data/viewer_error_messages.dart';
import '../viewer/data/viewer_source.dart';
import 'data/recents_controller.dart';
import 'data/recent_file.dart';
import 'widgets/cube_illustration.dart';

/// Pantalla inicial: presentacion, acciones principales y recientes.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.recentsController});

  final RecentsController? recentsController;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  static const Duration _entranceDuration = AppDurations.slow;

  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: _entranceDuration,
  );
  bool _entranceStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_entranceStarted) return;
    _entranceStarted = true;
    if (MediaQuery.disableAnimationsOf(context) ||
      AppSettings.instance.reduceMotion) {
      _entrance.value = 1;
    } else {
      _entrance.forward();
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  void _openSettings() {
    if (AppSettings.instance.hapticsEnabled) {
      unawaited(HapticFeedback.selectionClick());
    }
    showSettingsSheet(context);
  }

  /// Abre el selector del sistema. Si el usuario cancela no se muestra nada.
  Future<void> _openFile() async {
    try {
      final PickedFile? file = await const FilamentChannel().pickFile();
      if (!mounted || file == null) return;
      openViewer(file.toSource());
    } on FilamentException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(viewerErrorMessage(error.code))),
      );
    }
  }

  void _openExample() {
    openViewer(const AssetSource(AppRoutes.exampleAsset));
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AppPalette palette = AppPalette.of(context);
    final bool isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;

    return Scaffold(
      body: AppSafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool compact = constraints.maxWidth < 360;
            final double gutter = compact ? AppSpacing.xl : AppSpacing.xxl;

            return ListView(
              padding: EdgeInsets.fromLTRB(
                gutter,
                AppSpacing.sm,
                gutter,
                AppSpacing.xxl + AppSpacing.lg,
              ),
              children: <Widget>[
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    tooltip: 'Ajustes',
                    onPressed: _openSettings,
                    icon: AppIcons.icon(
                      AppIconMeaning.settings,
                      size: 20,
                      color: palette.textSecondary,
                    ),
                  ),
                ),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        _Entrance(
                          animation: _entrance,
                          start: 0,
                          child: Text.rich(
                            TextSpan(
                              children: <InlineSpan>[
                                TextSpan(
                                  text: 'GLB',
                                  style: TextStyle(color: palette.accentText),
                                ),
                                const TextSpan(text: 'Visor'),
                              ],
                            ),
                            style: theme.textTheme.headlineLarge?.copyWith(
                              fontSize: compact ? 42 : 50,
                              height: 1.05,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -1.4,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        _Entrance(
                          animation: _entrance,
                          start: 0.08,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 430),
                            child: Text(
                              'Visualiza tus modelos 3D .glb de forma fluida y '
                              'ligera. Sin cuentas, sin internet, sin '
                              'complicaciones.',
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: palette.textSecondary,
                                height: 1.45,
                              ),
                            ),
                          ),
                        ),
                        SizedBox(
                          height: isLandscape ? AppSpacing.lg : AppSpacing.xl,
                        ),
                        _Entrance(
                          animation: _entrance,
                          start: 0.16,
                          child: SizedBox(
                            height: isLandscape ? 132 : 176,
                            child: const Center(
                              child: SizedBox(
                                width: 176,
                                height: 176,
                                child: CubeIllustration(),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(
                          height: isLandscape ? AppSpacing.lg : AppSpacing.xl,
                        ),
                        _Entrance(
                          animation: _entrance,
                          start: 0.24,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 54,
                                ),
                                child: AppButton(
                                  label: 'Abrir archivo',
                                  icon: AppIcons.dataFor(context, AppIconMeaning.openFile),
                                  expand: true,
                                  onPressed: _openFile,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.md),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 54,
                                ),
                                child: AppButton(
                                  label: 'Ver modelo de ejemplo',
                                  icon: AppIcons.dataFor(context, AppIconMeaning.model),
                                  variant: AppButtonVariant.secondary,
                                  expand: true,
                                  onPressed: _openExample,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xxl),
                        _Entrance(
                          animation: _entrance,
                          start: 0.32,
                          child: _RecentSection(
                            controller: widget.recentsController,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Aparicion escalonada: fade mas un deslizamiento vertical corto.
class _Entrance extends StatelessWidget {
  const _Entrance({
    required this.animation,
    required this.start,
    required this.child,
  });

  final Animation<double> animation;
  final double start;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final Animation<double> curved = CurvedAnimation(
      parent: animation,
      curve: Interval(start, 1, curve: AppCurves.easeOutCubic),
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.06),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

/// Seccion "Recientes".
class _RecentSection extends StatelessWidget {
  const _RecentSection({this.controller});

  final RecentsController? controller;

  RecentsController get _controller => controller ?? recentsController;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (BuildContext context, Widget? _) {
        final ThemeData theme = Theme.of(context);
        final bool isDark = theme.brightness == Brightness.dark;
        final AppPalette palette = AppPalette.of(context);
        final List<RecentFile> entries = _controller.entries;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text('Recientes', style: theme.textTheme.titleLarge),
                ),
                if (entries.isNotEmpty)
                  TextButton(
                    onPressed: () => _confirmClear(context),
                    child: const Text('Borrar todo'),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            if (entries.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xl,
                  vertical: AppSpacing.xl,
                ),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: AppRadius.mdAll,
                  border: Border.all(color: palette.border),
                ),
                child: Column(
                  children: <Widget>[
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: palette.accent.withValues(alpha: 0.10),
                        shape: BoxShape.circle,
                      ),
                      child: AppIcons.icon(
                        AppIconMeaning.emptyRecents,
                        size: 24,
                        color: palette.accent,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      'Aún no hay archivos recientes.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Los modelos que abras aparecerán aquí.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              )
            else
              Column(
                children: entries
                    .map(
                      (RecentFile file) =>
                          _RecentCard(file: file, controller: _controller),
                    )
                    .toList(growable: false),
              ),
          ],
        );
      },
    );
  }

  Future<void> _confirmClear(BuildContext context) async {
    final bool? ok = await showModalBottomSheet<bool>(
      context: context,
      builder: (BuildContext ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  '¿Borrar todos los recientes?',
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Se quitarán de la lista. Los archivos no se eliminan.',
                  style: Theme.of(ctx).textTheme.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.lg),
                AppButton(
                  label: 'Borrar todo',
                  icon: AppIcons.dataFor(context, AppIconMeaning.delete),
                  expand: true,
                  onPressed: () => Navigator.of(ctx).pop(true),
                ),
                const SizedBox(height: AppSpacing.sm),
                AppButton(
                  label: 'Cancelar',
                  variant: AppButtonVariant.secondary,
                  expand: true,
                  onPressed: () => Navigator.of(ctx).pop(false),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (ok == true) {
      await _controller.clear();
    }
  }
}

class _RecentCard extends StatelessWidget {
  const _RecentCard({required this.file, this.controller});

  final RecentFile file;
  final RecentsController? controller;

  RecentsController get _controller => controller ?? recentsController;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final AppPalette palette = AppPalette.of(context);
    final bool available = _controller.isAvailable(file);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Dismissible(
          key: ValueKey<String>(file.uri),
          direction: DismissDirection.endToStart,
          background: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            decoration: BoxDecoration(
              color: palette.error.withValues(alpha: 0.12),
              borderRadius: AppRadius.mdAll,
            ),
            child: AppIcons.icon(
              AppIconMeaning.delete,
              color: palette.error,
            ),
          ),
          onDismissed: (_) async {
            await _controller.remove(file, releasePermission: false);
            if (!context.mounted) {
              await _controller.releaseUri(file);
              return;
            }
            final ScaffoldFeatureController<SnackBar, SnackBarClosedReason>
            snackbar = ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const Text('Quitado'),
                action: SnackBarAction(
                  label: 'Deshacer',
                  onPressed: () {
                    unawaited(_controller.add(file.withoutThumbnail()));
                  },
                ),
              ),
            );
            unawaited(
              snackbar.closed.then((SnackBarClosedReason reason) async {
                if (reason != SnackBarClosedReason.action) {
                  await _controller.releaseUri(file);
                }
              }),
            );
          },
          child: Material(
            color: palette.surface,
            borderRadius: AppRadius.mdAll,
            child: InkWell(
              borderRadius: AppRadius.mdAll,
              onTap: () {
                if (!available) {
                  _showUnavailable(context, file);
                  return;
                }
                openViewer(
                  FileSource(
                    uri: file.uri,
                    name: file.name,
                    sizeBytes: file.sizeBytes,
                    persistable: true,
                  ),
                );
              },
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  borderRadius: AppRadius.mdAll,
                  border: Border.all(color: palette.border),
                ),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: palette.accent.withValues(alpha: 0.10),
                        borderRadius: AppRadius.smAll,
                      ),
                      child: ClipRRect(
                        borderRadius: AppRadius.smAll,
                        child: file.thumbnailPath == null
                            ? AppIcons.icon(
                                AppIconMeaning.model,
                                color: palette.accent,
                              )
                            : Image.file(
                                File(file.thumbnailPath!),
                                width: 48,
                                height: 48,
                                fit: BoxFit.cover,
                                gaplessPlayback: true,
                                errorBuilder:
                                    (
                                      BuildContext context,
                                      Object error,
                                      StackTrace? stackTrace,
                                    ) => AppIcons.icon(
                                      AppIconMeaning.model,
                                      color: palette.accent,
                                    ),
                              ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            file.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            file.sizeBytes == null
                                ? formatRelativeDate(file.lastOpenedMs)
                                : '${formatFileSize(file.sizeBytes)} · ${formatRelativeDate(file.lastOpenedMs)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: palette.textSecondary,
                            ),
                          ),
                          if (!available)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                'No disponible',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: palette.error,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'Acciones para ${file.name}',
                      icon: AppIcons.icon(AppIconMeaning.moreOptions),
                      onSelected: (String value) {
                        unawaited(HapticFeedback.selectionClick());
                        if (value == 'remove') {
                          unawaited(_controller.remove(file));
                        }
                      },
                      itemBuilder: (BuildContext ctx) =>
                          const <PopupMenuEntry<String>>[
                        PopupMenuItem<String>(
                          value: 'remove',
                          child: Text('Quitar de recientes'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
      ),
    );
  }

  void _showUnavailable(BuildContext context, RecentFile file) {
    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) {
        return AlertDialog(
          title: const Text('Archivo no disponible'),
          content: const Text(
            'El archivo ya no está accesible. Puede que se haya movido o '
            'eliminado.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cerrar'),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                unawaited(_controller.remove(file));
              },
              child: const Text('Quitar'),
            ),
          ],
        );
      },
    );
  }
}
