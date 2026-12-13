/// Mensaje amigable para cada codigo de error nativo.
///
/// El detalle tecnico no se pierde: la pantalla del visor lo muestra aparte.
String viewerErrorMessage(String? code) {
  return switch (code) {
    'not_glb' => 'El archivo no es un modelo GLB válido.',
    'unsupported_version' =>
      'El archivo usa una versión de GLB que esta app no admite.',
    'truncated' => 'El archivo está incompleto o dañado.',
    'too_large' =>
      'El archivo es demasiado grande. El máximo es 300 MB.',
    'unsupported_extension' =>
      'El modelo usa una extensión 3D que esta versión del visor no admite.',
    'out_of_memory' =>
      'No hay memoria suficiente para abrir el modelo.',
    'read_failed' => 'No se pudo leer el archivo seleccionado.',
    'load_failed' => 'No se pudo cargar el modelo.',
    'invalid_args' => 'La orden para abrir el modelo no era válida.',
    'engine_error' => 'El visor 3D no está disponible en este momento.',
    _ => 'No se pudo abrir el modelo.',
  };
}
