import 'package:flutter_test/flutter_test.dart';
import 'package:glbvisor/features/viewer/data/view_preset.dart';

void main() {
  test('button cycles through the seven presets in order and wraps', () {
    ViewerViewState state = const ViewerViewState();
    final List<String> labels = <String>[];
    for (int index = 0; index < ViewerViewPreset.values.length; index++) {
      state = state.advance();
      labels.add(state.label);
    }

    expect(labels, <String>[
      'Frente',
      'Derecha',
      'Atrás',
      'Izquierda',
      'Arriba',
      'Abajo',
      'Isométrica',
    ]);
    expect(state.advance().label, 'Frente');
  });

  test('manual camera movement shows Libre and keeps cycle order', () {
    final ViewerViewState free = const ViewerViewState()
        .select(ViewerViewPreset.right)
        .markFree();

    expect(free.label, 'Libre');
    expect(free.advance().label, 'Atrás');
  });
}
