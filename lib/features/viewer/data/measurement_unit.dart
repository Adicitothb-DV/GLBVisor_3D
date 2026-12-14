enum MeasurementUnit {
  meters('m', 1, 2),
  centimeters('cm', 100, 1),
  millimeters('mm', 1000, 0);

  const MeasurementUnit(this.label, this.multiplier, this.decimals);

  final String label;
  final int multiplier;
  final int decimals;

  MeasurementUnit get next => switch (this) {
    meters => centimeters,
    centimeters => millimeters,
    millimeters => meters,
  };

  static MeasurementUnit? fromStorage(String? value) {
    for (final MeasurementUnit unit in values) {
      if (unit.label == value) return unit;
    }
    return null;
  }
}

String formatMeasurement(double? meters, MeasurementUnit unit) {
  if (meters == null || !meters.isFinite || meters <= 0) return '—';
  final double converted = meters * unit.multiplier;
  if (!converted.isFinite) return '—';
  return converted.toStringAsFixed(unit.decimals);
}
