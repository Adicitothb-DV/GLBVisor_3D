/// Tamano de archivo legible: B, KB, MB o GB.
///
/// Un tamano desconocido (null o negativo) se muestra como raya. En KB y
/// superiores se usa un decimal con coma, como en espanol.
String formatFileSize(int? bytes) {
  if (bytes == null || bytes < 0) return '—';
  if (bytes < 1024) return '$bytes B';
  final double kilobytes = bytes / 1024;
  if (kilobytes < 1024) return '${_oneDecimal(kilobytes)} KB';
  final double megabytes = kilobytes / 1024;
  if (megabytes < 1024) return '${_oneDecimal(megabytes)} MB';
  return '${_oneDecimal(megabytes / 1024)} GB';
}

String _oneDecimal(double value) =>
    value.toStringAsFixed(1).replaceAll('.', ',');
