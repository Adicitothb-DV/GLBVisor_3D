import 'package:flutter_test/flutter_test.dart';
import 'package:glbvisor/features/viewer/data/viewer_error_messages.dart';

void main() {
  test('cada codigo estable tiene un mensaje propio', () {
    const List<String> codes = <String>[
      'not_glb',
      'unsupported_version',
      'truncated',
      'too_large',
      'unsupported_extension',
      'out_of_memory',
      'read_failed',
      'load_failed',
      'invalid_args',
      'engine_error',
    ];

    final Set<String> messages = <String>{};
    for (final String code in codes) {
      final String message = viewerErrorMessage(code);
      expect(message, isNotEmpty, reason: 'falta el mensaje de $code');
      expect(message, isNot(contains('_')), reason: '$code muestra su codigo');
      messages.add(message);
    }
    // Ningun codigo comparte mensaje con otro.
    expect(messages.length, codes.length);
  });

  test('un codigo desconocido o nulo tiene un mensaje generico', () {
    expect(viewerErrorMessage(null), 'No se pudo abrir el modelo.');
    expect(viewerErrorMessage('codigo_raro'), 'No se pudo abrir el modelo.');
  });

  test('el aviso de tamano menciona el limite', () {
    expect(viewerErrorMessage('too_large'), contains('300 MB'));
  });

  test('el aviso de archivo ajeno dice que no es GLB', () {
    expect(viewerErrorMessage('not_glb'), contains('GLB'));
  });
}
