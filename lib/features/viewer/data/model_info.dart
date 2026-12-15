/// Estadísticas del contenedor GLB devueltas por el parser nativo.
class ModelInfo {
  const ModelInfo({
    required this.name,
    required this.fileSizeBytes,
    required this.triangles,
    required this.vertices,
    required this.meshes,
    required this.primitives,
    required this.materials,
    required this.textures,
    required this.imageResolutions,
    required this.animations,
    required this.nodes,
    required this.extensionsUsed,
    required this.extensionsRequired,
    required this.estimatedTextureBytes,
    required this.unknownImageSizes,
  });

  final String name;
  final int fileSizeBytes;
  final int triangles;
  final int vertices;
  final int meshes;
  final int primitives;
  final int materials;
  final int textures;
  final List<String> imageResolutions;
  final int animations;
  final int nodes;
  final List<String> extensionsUsed;
  final List<String> extensionsRequired;
  final int estimatedTextureBytes;
  final int unknownImageSizes;

  factory ModelInfo.fromMap(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('La información del modelo no es un mapa.');
    }
    final Map<Object?, Object?> map = Map<Object?, Object?>.from(raw);
    String requiredText(String key) {
      final Object? value = map[key];
      if (value is! String || value.trim().isEmpty) {
        throw FormatException('Falta el campo de texto "$key".');
      }
      return value.trim();
    }

    int requiredInt(String key) {
      final Object? value = map[key];
      if (value is! num ||
          !value.isFinite ||
          value < 0 ||
          value > 0x7FFFFFFFFFFFFFFF ||
          value % 1 != 0) {
        throw FormatException('El campo "$key" no es un entero válido.');
      }
      return value.toInt();
    }

    List<String> stringList(String key) {
      final Object? value = map[key];
      if (value is! List || value.any((Object? item) => item is! String)) {
        throw FormatException('El campo "$key" no es una lista de texto.');
      }
      return value.cast<String>().where((String item) => item.isNotEmpty).toList();
    }

    return ModelInfo(
      name: requiredText('name'),
      fileSizeBytes: requiredInt('fileSizeBytes'),
      triangles: requiredInt('triangles'),
      vertices: requiredInt('vertices'),
      meshes: requiredInt('meshes'),
      primitives: requiredInt('primitives'),
      materials: requiredInt('materials'),
      textures: requiredInt('textures'),
      imageResolutions: stringList('imageResolutions'),
      animations: requiredInt('animations'),
      nodes: requiredInt('nodes'),
      extensionsUsed: stringList('extensionsUsed'),
      extensionsRequired: stringList('extensionsRequired'),
      estimatedTextureBytes: requiredInt('estimatedTextureBytes'),
      unknownImageSizes: requiredInt('unknownImageSizes'),
    );
  }
}
