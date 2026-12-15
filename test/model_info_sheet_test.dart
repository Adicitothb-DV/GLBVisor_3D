import 'package:flutter_test/flutter_test.dart';
import 'package:glbvisor/core/theme/app_theme.dart';
import 'package:glbvisor/features/viewer/data/measurement_unit.dart';
import 'package:glbvisor/features/viewer/data/model_info.dart';
import 'package:glbvisor/features/viewer/widgets/model_info_sheet.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('model info sheet scrolls without overflowing a small screen', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.35;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    const ModelInfo info = ModelInfo(
      name: 'a_very_long_model_name_that_must_wrap_without_overflow.glb',
      fileSizeBytes: 123456789,
      triangles: 1234567,
      vertices: 2345678,
      meshes: 1234,
      primitives: 3456,
      materials: 789,
      textures: 15,
      imageResolutions: <String>['2048×1024', '512×512'],
      animations: 12,
      nodes: 2345,
      extensionsUsed: <String>[
        'KHR_materials_transmission',
        'KHR_materials_volume',
        'EXT_meshopt_compression',
      ],
      extensionsRequired: <String>['KHR_mesh_quantization'],
      estimatedTextureBytes: 123456789,
      unknownImageSizes: 2,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) => TextButton(
              onPressed: () {
                showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  builder: (BuildContext _) => const ModelInfoSheet(
                    info: info,
                    unit: MeasurementUnit.centimeters,
                    dimensionsMeters: <double?>[1.25, 2.5, 0.75],
                  ),
                );
              },
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    expect(find.text('Datos del modelo'), findsOneWidget);
    expect(find.text('125.0 × 250.0 × 75.0 cm'), findsOneWidget);
    expect(find.text('1.234.567'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -350));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
