import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/scheduler.dart' show TickerCanceled;
import 'package:material_ui/material_ui.dart';

import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/glass_panel.dart';
import '../data/measurement_unit.dart';
import '../data/piece_info.dart';

typedef PieceIdAction = Future<void> Function(String id);

class PieceResetChip extends StatelessWidget {
  const PieceResetChip({
    super.key,
    required this.snapshot,
    required this.onPressed,
  });

  final PieceSnapshot snapshot;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    if (!snapshot.isModified) return const SizedBox.shrink();
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color accent = (isDark ? AppColors.dark : AppColors.light).accent;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: GlassPanel(
          blur: false,
          opacity: 0.96,
          borderRadius: AppRadius.pill,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AppIcons.icon(AppIconMeaning.reset, size: 20, color: accent),
              const SizedBox(width: 3),
              Flexible(
                child: Text(
                  'Vista modificada · Restablecer',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PieceInfoCard extends StatelessWidget {
  const PieceInfoCard({
    super.key,
    required this.piece,
    required this.unit,
    required this.isolationActive,
    required this.cameraFocused,
    required this.onClose,
    required this.onToggleVisibility,
    required this.onToggleIsolation,
    required this.onToggleFocus,
  });

  final PieceInfo piece;
  final MeasurementUnit unit;
  final bool isolationActive;
  final bool cameraFocused;
  final VoidCallback onClose;
  final VoidCallback onToggleVisibility;
  final VoidCallback onToggleIsolation;
  final VoidCallback onToggleFocus;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final AppPalette palette = isDark ? AppColors.dark : AppColors.light;
    final Color accentText = palette.accentText;
    final String dimensions = <double?>[
      piece.widthMeters,
      piece.heightMeters,
      piece.depthMeters,
    ].map((double? value) => formatMeasurement(value, unit)).join(' × ');

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: GlassPanel(
        blur: false,
        opacity: 0.96,
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    piece.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Cerrar selección',
                  constraints: const BoxConstraints.tightFor(
                    width: 48,
                    height: 48,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: onClose,
                  icon: AppIcons.icon(AppIconMeaning.close),
                ),
              ],
            ),
            Text(
              '$dimensions ${unit.label}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: <Widget>[
                Expanded(
                  child: _PieceActionButton(
                    label: piece.visible ? 'Ocultar' : 'Mostrar',
                    icon: piece.visible
                        ? AppIcons.data(AppIconMeaning.hidden)
                        : AppIcons.data(AppIconMeaning.visible),
                    accent: accentText,
                    onPressed: onToggleVisibility,
                  ),
                ),
                Expanded(
                  child: _PieceActionButton(
                    label: isolationActive ? 'Quitar aislamiento' : 'Aislar',
                    icon: isolationActive
                        ? AppIcons.data(AppIconMeaning.clearIsolation)
                        : AppIcons.data(AppIconMeaning.isolate),
                    accent: accentText,
                    onPressed: onToggleIsolation,
                  ),
                ),
                Expanded(
                  child: _PieceActionButton(
                    label: cameraFocused ? 'Alejar' : 'Acercar',
                    icon: cameraFocused
                        ? AppIcons.data(AppIconMeaning.zoomOut)
                        : AppIcons.data(AppIconMeaning.zoomIn),
                    accent: accentText,
                    onPressed: onToggleFocus,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PieceActionButton extends StatefulWidget {
  const _PieceActionButton({
    required this.label,
    required this.icon,
    required this.accent,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final Color accent;
  final VoidCallback onPressed;

  @override
  State<_PieceActionButton> createState() => _PieceActionButtonState();
}

class _PieceActionButtonState extends State<_PieceActionButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: AppDurations.fast,
    reverseDuration: AppDurations.fast,
  );

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  void _activate() {
    unawaited(_animatePress());
    widget.onPressed();
  }

  Future<void> _animatePress() async {
    try {
      await _press.forward(from: 0);
      if (mounted) await _press.reverse();
    } on TickerCanceled {
      // Disposing the card may cancel its brief press animation.
    }
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(
    scale: Tween<double>(begin: 1, end: 0.94).animate(
      CurvedAnimation(parent: _press, curve: AppCurves.easeOutCubic),
    ),
    child: TextButton(
      onPressed: _activate,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
        foregroundColor: widget.accent,
        minimumSize: const Size(48, 48),
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(widget.icon, size: 20),
          const SizedBox(height: 2),
          Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
    ),
  );
}

class PiecesPanel extends StatefulWidget {
  const PiecesPanel({
    super.key,
    required this.snapshot,
    required this.modelName,
    required this.onClose,
    required this.onShowAll,
    required this.onSelectPiece,
    required this.onToggleVisibility,
    required this.onIsolatePiece,
    required this.onClearIsolation,
    required this.onFocusPiece,
    required this.onRestoreCamera,
    required this.onCopyName,
    required this.onResize,
  });

  final PieceSnapshot snapshot;
  final String modelName;
  final VoidCallback onClose;
  final VoidCallback onShowAll;
  final PieceIdAction onSelectPiece;
  final PieceIdAction onToggleVisibility;
  final PieceIdAction onIsolatePiece;
  final VoidCallback onClearIsolation;
  final PieceIdAction onFocusPiece;
  final VoidCallback onRestoreCamera;
  final PieceIdAction onCopyName;
  final ValueChanged<double> onResize;

  @override
  State<PiecesPanel> createState() => _PiecesPanelState();
}

class _PiecesPanelState extends State<PiecesPanel> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _collapsed = <String>{};
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final AppPalette palette = isDark ? AppColors.dark : AppColors.light;
    final PieceInfo? isolated = !widget.snapshot.isolationActive ||
            widget.snapshot.isolatedPieceId == null
        ? null
        : widget.snapshot.pieceById(widget.snapshot.isolatedPieceId!);
    final List<_PieceTreeRow> rows = _visibleRows(widget.snapshot.pieces);
    final double keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final bool compact = MediaQuery.sizeOf(context).height < 400;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: Material(
        color: palette.surface,
        elevation: 10,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.lg),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: <Widget>[
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragUpdate: (DragUpdateDetails details) =>
                  widget.onResize(details.delta.dy),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: palette.border,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text('Piezas', style: theme.textTheme.titleMedium),
                        if (!compact)
                          Text(
                            widget.modelName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: palette.textSecondary,
                            ),
                          ),
                        Text(
                          '${widget.snapshot.pieceCount} piezas · '
                          '${widget.snapshot.visibleCount} visibles',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: widget.snapshot.visibleCount ==
                            widget.snapshot.pieceCount
                        ? null
                        : widget.onShowAll,
                    child: const Text('Mostrar todo'),
                  ),
                  IconButton(
                    tooltip: 'Cerrar panel de piezas',
                    constraints: const BoxConstraints.tightFor(
                      width: 48,
                      height: 48,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: widget.onClose,
                    icon: AppIcons.icon(AppIconMeaning.close),
                  ),
                ],
              ),
            ),
            if (widget.snapshot.pieceCount > 12)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  0,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: (String value) =>
                      setState(() => _query = value.trim().toLowerCase()),
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: AppIcons.icon(AppIconMeaning.search),
                    hintText: 'Buscar pieza',
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Limpiar búsqueda',
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                            icon: AppIcons.icon(AppIconMeaning.close),
                          ),
                  ),
                ),
              ),
            if (isolated != null && !compact)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  0,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'Aislamiento: ${isolated.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    TextButton(
                      onPressed: widget.onClearIsolation,
                      child: const Text('Quitar'),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: rows.isEmpty
                  ? const Center(child: Text('No se encontraron piezas.'))
                  : ListView.builder(
                      key: const PageStorageKey<String>('piece-tree'),
                      itemCount: rows.length,
                      itemBuilder: (BuildContext context, int index) {
                        final _PieceTreeRow row = rows[index];
                        return _PieceRow(
                          key: ValueKey<String>(row.piece.id),
                          row: row,
                          selected:
                              widget.snapshot.selectedPieceId == row.piece.id,
                          isolated: widget.snapshot.isolationActive &&
                              widget.snapshot.isolatedPieceId == row.piece.id,
                          focused: widget.snapshot.cameraFocused,
                          palette: palette,
                          onSelect: () =>
                              widget.onSelectPiece(row.piece.id),
                          onToggleExpanded: () {
                            unawaited(HapticFeedback.selectionClick());
                            setState(() {
                              if (!_collapsed.add(row.piece.id)) {
                                _collapsed.remove(row.piece.id);
                              }
                            });
                          },
                          onToggleVisibility: () =>
                              widget.onToggleVisibility(row.piece.id),
                          onIsolate: () =>
                              widget.onIsolatePiece(row.piece.id),
                          onClearIsolation: widget.onClearIsolation,
                          onFocus: () =>
                              widget.onFocusPiece(row.piece.id),
                          onRestoreCamera: widget.onRestoreCamera,
                          onCopyName: () =>
                              widget.onCopyName(row.piece.id),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  List<_PieceTreeRow> _visibleRows(List<PieceInfo> pieces) {
    final Map<String, PieceInfo> byId = <String, PieceInfo>{
      for (final PieceInfo piece in pieces) piece.id: piece,
    };
    final Map<String?, List<PieceInfo>> children =
        <String?, List<PieceInfo>>{};
    for (final PieceInfo piece in pieces) {
      children.putIfAbsent(piece.parentId, () => <PieceInfo>[]).add(piece);
    }

    final Set<String> matches = <String>{};
    if (_query.isNotEmpty) {
      for (final PieceInfo piece in pieces) {
        if (piece.name.toLowerCase().contains(_query)) {
          String? id = piece.id;
          while (id != null && matches.add(id)) {
            id = byId[id]?.parentId;
          }
        }
      }
    }

    final List<_PieceTreeRow> result = <_PieceTreeRow>[];
    void visit(PieceInfo piece) {
      if (_query.isNotEmpty && !matches.contains(piece.id)) return;
      final List<PieceInfo> childPieces =
          children[piece.id] ?? const <PieceInfo>[];
      final bool expanded = _query.isNotEmpty || !_collapsed.contains(piece.id);
      result.add(
        _PieceTreeRow(
          piece: piece,
          depth: piece.depth,
          hasChildren: childPieces.isNotEmpty,
          expanded: expanded,
        ),
      );
      if (expanded) {
        for (final PieceInfo child in childPieces) {
          visit(child);
        }
      }
    }

    for (final PieceInfo root in pieces) {
      if (root.parentId == null || !byId.containsKey(root.parentId)) {
        visit(root);
      }
    }
    return result;
  }
}

class _PieceTreeRow {
  const _PieceTreeRow({
    required this.piece,
    required this.depth,
    required this.hasChildren,
    required this.expanded,
  });

  final PieceInfo piece;
  final int depth;
  final bool hasChildren;
  final bool expanded;
}

class _PieceRow extends StatelessWidget {
  const _PieceRow({
    super.key,
    required this.row,
    required this.selected,
    required this.isolated,
    required this.focused,
    required this.palette,
    required this.onSelect,
    required this.onToggleExpanded,
    required this.onToggleVisibility,
    required this.onIsolate,
    required this.onClearIsolation,
    required this.onFocus,
    required this.onRestoreCamera,
    required this.onCopyName,
  });

  final _PieceTreeRow row;
  final bool selected;
  final bool isolated;
  final bool focused;
  final AppPalette palette;
  final VoidCallback onSelect;
  final VoidCallback onToggleExpanded;
  final VoidCallback onToggleVisibility;
  final VoidCallback onIsolate;
  final VoidCallback onClearIsolation;
  final VoidCallback onFocus;
  final VoidCallback onRestoreCamera;
  final VoidCallback onCopyName;

  @override
  Widget build(BuildContext context) {
    final PieceInfo piece = row.piece;
    return Material(
      color: selected ? palette.accent.withValues(alpha: 0.12) : Colors.transparent,
      child: InkWell(
        onTap: onSelect,
        child: Padding(
          padding: EdgeInsets.only(
            left: (AppSpacing.md + math.min(row.depth, 6) * 12).toDouble(),
            right: AppSpacing.sm,
          ),
          child: SizedBox(
            height: 48,
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 48,
                  child: row.hasChildren
                      ? IconButton(
                          constraints: const BoxConstraints.tightFor(
                            width: 48,
                            height: 48,
                          ),
                          padding: EdgeInsets.zero,
                          tooltip: row.expanded ? 'Contraer' : 'Expandir',
                          onPressed: onToggleExpanded,
                          icon: AppIcons.icon(
                            row.expanded
                                ? AppIconMeaning.expand
                                : AppIconMeaning.collapse,
                          ),
                        )
                      : null,
                ),
                Expanded(
                  child: Text(
                    piece.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                IconButton(
                  tooltip: piece.visible ? 'Ocultar pieza' : 'Mostrar pieza',
                  onPressed: onToggleVisibility,
                  icon: AppIcons.icon(
                    piece.visible
                        ? AppIconMeaning.visible
                        : AppIconMeaning.hidden,
                    color: piece.visible
                        ? palette.textSecondary
                        : palette.accent,
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Acciones para ${piece.name}',
                  onSelected: (String value) {
                    unawaited(HapticFeedback.selectionClick());
                    switch (value) {
                      case 'isolate':
                        onIsolate();
                        break;
                      case 'clear-isolation':
                        onClearIsolation();
                        break;
                      case 'focus':
                        onFocus();
                        break;
                      case 'restore-camera':
                        onRestoreCamera();
                        break;
                      case 'copy':
                        onCopyName();
                        break;
                    }
                  },
                  itemBuilder: (BuildContext context) =>
                      <PopupMenuEntry<String>>[
                        PopupMenuItem<String>(
                          value: isolated ? 'clear-isolation' : 'isolate',
                          child: Text(
                            isolated ? 'Quitar aislamiento' : 'Aislar',
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: focused ? 'restore-camera' : 'focus',
                          child: Text(focused ? 'Alejar' : 'Acercar'),
                        ),
                        const PopupMenuItem<String>(
                          value: 'copy',
                          child: Text('Copiar nombre'),
                        ),
                      ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
