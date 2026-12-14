import '../../../core/uri/file_uri.dart';
import 'viewer_source.dart';

/// Archivo de datos devuelto por el lado nativo (selector o "Abrir con...").
class PickedFile {
  const PickedFile({
    required this.uri,
    required this.name,
    this.sizeBytes,
    this.persistable = false,
  });

  /// Convierte la respuesta del canal. Devuelve null si falta la URI.
  static PickedFile? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final Object? uri = raw['uri'];
    if (uri is! String || !isSupportedFileUri(uri)) return null;
    final Object? name = raw['name'];
    final Object? size = raw['sizeBytes'];
    return PickedFile(
      uri: uri,
      name: name is String && name.trim().isNotEmpty
          ? name.trim()
          : _fallbackName(uri),
      sizeBytes: size is num ? size.toInt() : null,
      persistable: raw['persistable'] == true,
    );
  }

  final String uri;
  final String name;
  final int? sizeBytes;

  /// El sistema concedio permiso de lectura persistente.
  final bool persistable;

  ViewerSource toSource() =>
      FileSource(uri: uri, name: name, sizeBytes: sizeBytes, persistable: persistable);

  static String _fallbackName(String uri) {
    final Uri parsed = Uri.tryParse(uri) ?? Uri();
    final String last = parsed.pathSegments.isEmpty
        ? ''
        : parsed.pathSegments.last;
    return last.isEmpty ? 'modelo.glb' : last;
  }
}
