import 'package:flutter_test/flutter_test.dart';
import 'package:glbvisor/core/format/file_size.dart';

void main() {
  test('tamanos pequenos se muestran en bytes', () {
    expect(formatFileSize(0), '0 B');
    expect(formatFileSize(999), '999 B');
    expect(formatFileSize(1023), '1023 B');
  });

  test('desde 1024 se muestran en KB con un decimal', () {
    expect(formatFileSize(1024), '1,0 KB');
    expect(formatFileSize(1536), '1,5 KB');
    expect(formatFileSize(1024 * 1024 - 1), '1024,0 KB');
  });

  test('desde 1 MB se muestran en MB con un decimal', () {
    expect(formatFileSize(1024 * 1024), '1,0 MB');
    expect(formatFileSize(5 * 1024 * 1024 + 512 * 1024), '5,5 MB');
    expect(formatFileSize(300 * 1024 * 1024), '300,0 MB');
  });

  test('desde 1024 MB se muestran en GB', () {
    expect(formatFileSize(1024 * 1024 * 1024), '1,0 GB');
  });

  test('un tamano desconocido se muestra como raya', () {
    expect(formatFileSize(null), '—');
    expect(formatFileSize(-1), '—');
  });
}
