enum ViewerViewPreset {
  front('front', 'Frente'),
  right('right', 'Derecha'),
  back('back', 'Atrás'),
  left('left', 'Izquierda'),
  above('above', 'Arriba'),
  below('below', 'Abajo'),
  isometric('isometric', 'Isométrica');

  const ViewerViewPreset(this.channelId, this.label);

  final String channelId;
  final String label;

  ViewerViewPreset get next => values[(index + 1) % values.length];
}

class ViewerViewState {
  const ViewerViewState({
    this.current = ViewerViewPreset.isometric,
    this.lastPreset = ViewerViewPreset.isometric,
  });

  final ViewerViewPreset? current;
  final ViewerViewPreset lastPreset;

  String get label => current?.label ?? 'Libre';

  ViewerViewState advance() {
    final ViewerViewPreset preset = lastPreset.next;
    return ViewerViewState(current: preset, lastPreset: preset);
  }

  ViewerViewState markFree() =>
      ViewerViewState(current: null, lastPreset: lastPreset);

  ViewerViewState select(ViewerViewPreset preset) =>
      ViewerViewState(current: preset, lastPreset: preset);
}
