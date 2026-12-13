/// De que se va a cargar el modelo: un asset de la app o un archivo del
/// telefono.
sealed class ViewerSource {
  const ViewerSource();

  /// Nombre que se muestra en la barra de titulo.
  String get title;
}

/// GLB de prueba empaquetado en la app.
final class AssetSource extends ViewerSource {
  const AssetSource(this.assetPath);

  final String assetPath;

  @override
  String get title => assetPath.split('/').last;
}

/// GLB elegido en el telefono (content:// o file://).
final class FileSource extends ViewerSource {
  const FileSource({
    required this.uri,
    required this.name,
    this.sizeBytes,
    this.persistable = false,
  });

  final String uri;
  final String name;
  final int? sizeBytes;

  /// El sistema concedio permiso de lectura persistente.
  final bool persistable;

  @override
  String get title => name;
}
