class ViewerAnimationClip {
  const ViewerAnimationClip({
    required this.index,
    required this.name,
    required this.duration,
  });

  factory ViewerAnimationClip.fromMap(Map<Object?, Object?> map) {
    final int? index = _nonNegativeInteger(map['index']);
    final Object? rawName = map['name'];
    final String? name = rawName is String ? rawName.trim() : null;
    final double? duration = _nonNegativeFiniteNumber(map['duration']);
    if (index == null || name == null || name.isEmpty || duration == null) {
      throw const FormatException('Metadatos de animación no válidos.');
    }
    return ViewerAnimationClip(index: index, name: name, duration: duration);
  }

  final int index;
  final String name;
  final double duration;
}

class ViewerAnimationInfo {
  const ViewerAnimationInfo({
    required this.animations,
    required this.selectedIndex,
    required this.currentTime,
    required this.isPlaying,
    required this.speed,
    required this.loop,
  });

  factory ViewerAnimationInfo.fromMap(Map<Object?, Object?> map) {
    final Object? rawAnimations = map['animations'];
    if (rawAnimations is! List<Object?>) {
      throw const FormatException('La lista de animaciones no es válida.');
    }
    final List<ViewerAnimationClip> animations = <ViewerAnimationClip>[];
    for (final Object? raw in rawAnimations) {
      if (raw is! Map<Object?, Object?>) {
        throw const FormatException('Los metadatos de animación no son válidos.');
      }
      animations.add(ViewerAnimationClip.fromMap(raw));
    }
    if (_nonNegativeInteger(map['count']) != animations.length) {
      throw const FormatException('La cantidad de animaciones no coincide.');
    }

    final int? selectedIndex = map['selectedIndex'] == null
        ? null
        : _nonNegativeInteger(map['selectedIndex']);
    if (map['selectedIndex'] != null &&
        (selectedIndex == null ||
            !animations.any(
              (ViewerAnimationClip animation) =>
                  animation.index == selectedIndex,
            ))) {
      throw const FormatException('La animación seleccionada no es válida.');
    }
    if (animations.isNotEmpty && selectedIndex == null) {
      throw const FormatException('No hay una animación seleccionada.');
    }

    final double? rawTime = _nonNegativeFiniteNumber(map['currentTime']);
    final Object? rawPlaying = map['playing'];
    final double? speed = _nonNegativeFiniteNumber(map['speed']);
    final Object? rawLoop = map['loop'];
    if (rawTime == null ||
        rawPlaying is! bool ||
        speed == null ||
        (speed != 0.5 && speed != 1 && speed != 2) ||
        rawLoop is! bool) {
      throw const FormatException('El estado de reproducción no es válido.');
    }

    final ViewerAnimationClip? selected = selectedIndex == null
        ? null
        : animations.firstWhere(
            (ViewerAnimationClip animation) =>
                animation.index == selectedIndex,
          );
    final double currentTime = selected == null
        ? 0
        : rawTime.clamp(0.0, selected.duration).toDouble();
    return ViewerAnimationInfo(
      animations: List<ViewerAnimationClip>.unmodifiable(animations),
      selectedIndex: selectedIndex,
      currentTime: currentTime,
      isPlaying: rawPlaying,
      speed: speed,
      loop: rawLoop,
    );
  }

  final List<ViewerAnimationClip> animations;
  final int? selectedIndex;
  final double currentTime;
  final bool isPlaying;
  final double speed;
  final bool loop;

  bool get hasAnimations => animations.isNotEmpty;

  ViewerAnimationClip? get selectedAnimation {
    final int? index = selectedIndex;
    if (index == null) return null;
    for (final ViewerAnimationClip animation in animations) {
      if (animation.index == index) return animation;
    }
    return null;
  }
}

int? _nonNegativeInteger(Object? value) {
  if (value is! num || !value.isFinite || value < 0 || value != value.truncate()) {
    return null;
  }
  if (value > 0x7fffffff) return null;
  return value.toInt();
}

double? _nonNegativeFiniteNumber(Object? value) {
  if (value is! num || !value.isFinite || value < 0) return null;
  return value.toDouble();
}
