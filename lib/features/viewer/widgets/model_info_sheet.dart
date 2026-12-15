import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/file_size.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../data/measurement_unit.dart';
import '../data/model_info.dart';

class ModelInfoSheet extends StatelessWidget {
  const ModelInfoSheet({
    super.key,
    required this.info,
    required this.unit,
    required this.dimensionsMeters,
    this.isLoading = false,
    this.errorMessage,
    this.onRetry,
  });

  final ModelInfo? info;
  final MeasurementUnit unit;
  final List<double?> dimensionsMeters;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AppPalette palette = theme.brightness == Brightness.dark
        ? AppColors.dark
        : AppColors.light;
    final double maxHeight = MediaQuery.sizeOf(context).height * 0.9;
    final ModelInfo? model = info;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Material(
          color: palette.surface,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.md,
              AppSpacing.xl,
              AppSpacing.xl,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: palette.border,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'Datos del modelo',
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    if (model != null)
                      IconButton(
                        tooltip: 'Copiar',
                        constraints: const BoxConstraints.tightFor(
                          width: 48,
                          height: 48,
                        ),
                        padding: EdgeInsets.zero,
                        onPressed: () => _copy(context, model),
                        icon: AppIcons.icon(AppIconMeaning.copy),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                if (isLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (errorMessage != null)
                  _ErrorMessage(
                    message: errorMessage!,
                    onRetry: onRetry,
                    palette: palette,
                  )
                else if (model != null)
                  _details(model, theme, palette)
                else
                  const Text('No hay información del modelo disponible.'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _details(ModelInfo model, ThemeData theme, AppPalette palette) {
    final String dimensions = dimensionsMeters.length >= 3
        ? '${formatMeasurement(dimensionsMeters[0], unit)} × '
              '${formatMeasurement(dimensionsMeters[1], unit)} × '
              '${formatMeasurement(dimensionsMeters[2], unit)} ${unit.label}'
        : '—';
    final String resolutions = model.imageResolutions.isEmpty
        ? (model.textures == 0 ? '—' : 'No disponible')
        : model.imageResolutions.join(', ');
    final String textureEstimate = model.unknownImageSizes == 0
        ? formatFileSize(model.estimatedTextureBytes)
        : '${formatFileSize(model.estimatedTextureBytes)} '
              '(+ ${groupThousands(model.unknownImageSizes)} sin resolución)';

    final List<(String, String)> rows = <(String, String)>[
      ('Nombre', model.name),
      ('Tamaño de archivo', formatFileSize(model.fileSizeBytes)),
      ('Dimensiones', dimensions),
      ('Triángulos', groupThousands(model.triangles)),
      ('Vértices', groupThousands(model.vertices)),
      ('Mallas', groupThousands(model.meshes)),
      ('Primitivas', groupThousands(model.primitives)),
      ('Materiales', groupThousands(model.materials)),
      ('Texturas', '${groupThousands(model.textures)} · $resolutions'),
      ('Memoria de texturas', textureEstimate),
      ('Animaciones', groupThousands(model.animations)),
      ('Nodos', groupThousands(model.nodes)),
      ('Extensiones usadas', model.extensionsUsed.isEmpty ? '—' : model.extensionsUsed.join(', ')),
      ('Extensiones requeridas', model.extensionsRequired.isEmpty ? '—' : model.extensionsRequired.join(', ')),
    ];

    return Table(
      columnWidths: const <int, TableColumnWidth>{
        0: FlexColumnWidth(0.9),
        1: FlexColumnWidth(1.1),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: rows.map((row) {
        return TableRow(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: palette.border)),
          ),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Text(
                row.$1,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: palette.textSecondary,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Text(
                row.$2,
                textAlign: TextAlign.end,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontFeatures: const <ui.FontFeature>[
                    ui.FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
          ],
        );
      }).toList(growable: false),
    );
  }

  Future<void> _copy(BuildContext context, ModelInfo model) async {
    final List<String> dimensions = dimensionsMeters.length >= 3
        ? dimensionsMeters
              .take(3)
              .map((double? value) => formatMeasurement(value, unit))
              .toList()
        : <String>['—', '—', '—'];
    final String text = <String>[
      'Nombre: ${model.name}',
      'Tamaño de archivo: ${formatFileSize(model.fileSizeBytes)}',
      'Dimensiones: ${dimensions.join(' × ')} ${unit.label}',
      'Triángulos: ${groupThousands(model.triangles)}',
      'Vértices: ${groupThousands(model.vertices)}',
      'Mallas: ${groupThousands(model.meshes)}',
      'Primitivas: ${groupThousands(model.primitives)}',
      'Materiales: ${groupThousands(model.materials)}',
      'Texturas: ${groupThousands(model.textures)} '
          '${model.imageResolutions.isEmpty ? '' : '· ${model.imageResolutions.join(', ')}'}',
      'Memoria estimada de texturas (RGBA8): '
          '${formatFileSize(model.estimatedTextureBytes)}',
      'Animaciones: ${groupThousands(model.animations)}',
      'Nodos: ${groupThousands(model.nodes)}',
      'Extensiones usadas: ${model.extensionsUsed.isEmpty ? '—' : model.extensionsUsed.join(', ')}',
      'Extensiones requeridas: ${model.extensionsRequired.isEmpty ? '—' : model.extensionsRequired.join(', ')}',
    ].join('\n');

    try {
      await Clipboard.setData(ClipboardData(text: text));
    } on PlatformException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo copiar: ${error.message ?? error.code}')),
      );
      return;
    } on MissingPluginException {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo copiar: portapapeles no disponible.')),
      );
      return;
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Datos copiados')),
    );
  }
}

class _ErrorMessage extends StatelessWidget {
  const _ErrorMessage({
    required this.message,
    required this.palette,
    this.onRetry,
  });

  final String message;
  final AppPalette palette;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(message, style: TextStyle(color: palette.error)),
        if (onRetry != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          TextButton.icon(
            onPressed: onRetry,
            icon: AppIcons.icon(AppIconMeaning.reload),
            label: const Text('Reintentar'),
          ),
        ],
      ],
    );
  }
}

String groupThousands(int value) {
  return value.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (Match match) => '.',
  );
}
