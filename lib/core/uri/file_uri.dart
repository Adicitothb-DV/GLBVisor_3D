/// Whether [value] is a non-empty content:// or file:// URI.
bool isSupportedFileUri(String value) {
  final String normalized = value.trim().toLowerCase();
  if (!normalized.startsWith('content://') &&
      !normalized.startsWith('file://')) {
    return false;
  }
  final Uri? uri = Uri.tryParse(value.trim());
  return uri != null &&
      (uri.scheme.toLowerCase() == 'content' ||
          uri.scheme.toLowerCase() == 'file');
}
