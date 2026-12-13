import 'package:material_ui/material_ui.dart';

import '../../app/app_navigator.dart';
import '../../app/routes.dart';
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
import 'widgets/cube_illustration.dart';

/// Pantalla inicial: presentacion, acciones principales y recientes.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  static const Duration _entranceDuration = Duration(milliseconds: 700);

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
    if (MediaQuery.disableAnimationsOf(context)) {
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
    final AppPalette palette = theme.brightness == Brightness.dark
        ? AppColors.dark
        : AppColors.light;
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
                    icon: Icon(
                      Icons.tune_rounded,
                      size: 22,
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
                                  style: TextStyle(color: palette.accent),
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
                                  icon: Icons.folder_open_rounded,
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
                                  icon: Icons.view_in_ar_rounded,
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
                          child: const _RecentSection(),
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
///
/// Estructura lista para el historial: cuando exista, la lista de tarjetas
/// (nombre, tamano, fecha y miniatura) reemplaza al estado vacio.
class _RecentSection extends StatelessWidget {
  const _RecentSection();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final AppPalette palette = isDark ? AppColors.dark : AppColors.light;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text('Recientes', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.md),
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
                child: Icon(
                  Icons.inventory_2_outlined,
                  size: 26,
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
        ),
      ],
    );
  }
}
