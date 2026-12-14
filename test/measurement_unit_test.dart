import 'package:flutter_test/flutter_test.dart';
import 'package:glbvisor/features/viewer/data/measurement_unit.dart';

void main() {
  test('converts and formats meters, centimeters and millimeters', () {
    expect(formatMeasurement(1.65, MeasurementUnit.meters), '1.65');
    expect(formatMeasurement(1.65, MeasurementUnit.centimeters), '165.0');
    expect(formatMeasurement(1.65, MeasurementUnit.millimeters), '1650');
    expect(MeasurementUnit.meters.next, MeasurementUnit.centimeters);
    expect(MeasurementUnit.centimeters.next, MeasurementUnit.millimeters);
    expect(MeasurementUnit.millimeters.next, MeasurementUnit.meters);
  });

  test('renders zero, non-finite and missing dimensions as an em dash', () {
    expect(formatMeasurement(0, MeasurementUnit.meters), '—');
    expect(formatMeasurement(double.nan, MeasurementUnit.centimeters), '—');
    expect(
      formatMeasurement(double.infinity, MeasurementUnit.millimeters),
      '—',
    );
    expect(formatMeasurement(null, MeasurementUnit.meters), '—');
    expect(
      formatMeasurement(double.maxFinite, MeasurementUnit.centimeters),
      '—',
    );
  });

  test('restores only known unit labels', () {
    expect(MeasurementUnit.fromStorage('cm'), MeasurementUnit.centimeters);
    expect(MeasurementUnit.fromStorage('unknown'), isNull);
  });
}
