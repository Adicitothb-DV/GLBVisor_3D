class PieceInfo {
  const PieceInfo({
    required this.id,
    required this.name,
    required this.parentId,
    required this.depth,
    required this.hasGeometry,
    required this.visible,
    this.widthMeters,
    this.heightMeters,
    this.depthMeters,
  });

  factory PieceInfo.fromMap(Map<Object?, Object?> map) {
    final Object? id = map['id'];
    final Object? name = map['name'];
    final Object? parentId = map['parentId'];
    final Object? depth = map['depth'];
    final Object? hasGeometry = map['hasGeometry'];
    final Object? visible = map['visible'];
    if (id is! String ||
        name is! String ||
        (parentId != null && parentId is! String) ||
        depth is! num ||
        hasGeometry is! bool ||
        visible is! bool) {
      throw const FormatException('Respuesta de pieza inválida.');
    }
    final String? parentIdText = parentId is String ? parentId : null;
    return PieceInfo(
      id: id,
      name: name,
      parentId: parentIdText,
      depth: depth.toInt(),
      hasGeometry: hasGeometry,
      visible: visible,
      widthMeters: _optionalDouble(map['width']),
      heightMeters: _optionalDouble(map['height']),
      depthMeters: _optionalDouble(map['depthMeters']),
    );
  }

  final String id;
  final String name;
  final String? parentId;
  final int depth;
  final bool hasGeometry;
  final bool visible;
  final double? widthMeters;
  final double? heightMeters;
  final double? depthMeters;

  PieceInfo copyWith({bool? visible}) => PieceInfo(
    id: id,
    name: name,
    parentId: parentId,
    depth: depth,
    hasGeometry: hasGeometry,
    visible: visible ?? this.visible,
    widthMeters: widthMeters,
    heightMeters: heightMeters,
    depthMeters: depthMeters,
  );

  static double? _optionalDouble(Object? value) =>
      value is num ? value.toDouble() : null;
}

class PieceSnapshot {
  const PieceSnapshot({
    required this.pieces,
    required this.pieceCount,
    required this.visibleCount,
    required this.isolationActive,
    required this.cameraFocused,
    required this.selectedPieceId,
    required this.isolatedPieceId,
  });

  factory PieceSnapshot.fromMap(Map<Object?, Object?> map) {
    final Object? rawPieces = map['pieces'];
    final Object? pieceCount = map['pieceCount'];
    final Object? visibleCount = map['visibleCount'];
    final Object? isolationActive = map['isolationActive'];
    final Object? cameraFocused = map['cameraFocused'];
    final Object? selectedPieceId = map['selectedPieceId'];
    final Object? isolatedPieceId = map['isolatedPieceId'];
    if (rawPieces is! List<Object?> ||
        pieceCount is! num ||
        visibleCount is! num ||
        isolationActive is! bool ||
        cameraFocused is! bool ||
        (selectedPieceId != null && selectedPieceId is! String) ||
        (isolatedPieceId != null && isolatedPieceId is! String)) {
      throw const FormatException('Respuesta de árbol de piezas inválida.');
    }
    final String? selectedId =
        selectedPieceId is String ? selectedPieceId : null;
    final String? isolatedId = isolatedPieceId is String ? isolatedPieceId : null;
    return PieceSnapshot(
      pieces: rawPieces.map((Object? item) {
        if (item is! Map<Object?, Object?>) {
          throw const FormatException('Fila de pieza inválida.');
        }
        return PieceInfo.fromMap(item);
      }).toList(growable: false),
      pieceCount: pieceCount.toInt(),
      visibleCount: visibleCount.toInt(),
      isolationActive: isolationActive,
      cameraFocused: cameraFocused,
      selectedPieceId: selectedId,
      isolatedPieceId: isolatedId,
    );
  }

  final List<PieceInfo> pieces;
  final int pieceCount;
  final int visibleCount;
  final bool isolationActive;
  final bool cameraFocused;
  final String? selectedPieceId;
  final String? isolatedPieceId;

  bool get hasHiddenPieces => visibleCount < pieceCount;
  bool get isModified => hasHiddenPieces || isolationActive || cameraFocused;

  PieceInfo? pieceById(String id) {
    for (final PieceInfo piece in pieces) {
      if (piece.id == id) return piece;
    }
    return null;
  }
}

class PiecePickResult {
  const PiecePickResult({required this.isCurrent, this.pieceId});

  const PiecePickResult.stale() : isCurrent = false, pieceId = null;

  final bool isCurrent;
  final String? pieceId;
}
