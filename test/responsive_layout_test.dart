import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glbvisor/app/routes.dart';
import 'package:glbvisor/core/theme/app_theme.dart';
import 'package:glbvisor/features/home/home_screen.dart';
import 'package:glbvisor/main.dart';
import 'package:material_ui/material_ui.dart';

/// Simula un telefono con barra de estado (48) y barra de navegacion (48).
const FakeViewPadding _bars = FakeViewPadding(top: 48, bottom: 48);

Future<void> _pumpHome(
  WidgetTester tester, {
  required Size size,
  required double textScale,
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = _bars;
  tester.view.viewPadding = _bars;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: brightness == Brightness.dark
          ? ThemeMode.dark
          : ThemeMode.light,
      initialRoute: AppRoutes.home,
      onGenerateRoute: AppRoutes.onGenerateRoute,
    ),
  );
  // Deja terminar la entrada escalonada.
  await tester.pump(const Duration(milliseconds: 900));
}

void main() {
  const Map<String, Size> sizes = <String, Size>{
    '320x568': Size(320, 568),
    '360x800': Size(360, 800),
    '412x915': Size(412, 915),
    'apaisado 915x412': Size(915, 412),
  };
  const List<double> scales = <double>[1.0, 1.3];

  for (final MapEntry<String, Size> entry in sizes.entries) {
    for (final double scale in scales) {
      testWidgets('Inicio sin desbordes en ${entry.key} a escala $scale', (
        WidgetTester tester,
      ) async {
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await _pumpHome(tester, size: entry.value, textScale: scale);
        expect(tester.takeException(), isNull);

        // El contenido arranca debajo de la barra de estado.
        expect(
          tester.getTopLeft(find.byTooltip('Ajustes')).dy,
          greaterThanOrEqualTo(48),
        );

        // El contenido se puede desplazar hasta el final sin desbordarse.
        await tester.drag(find.byType(ListView), const Offset(0, -1200));
        await tester.pump();
        expect(tester.takeException(), isNull);

        // La barra inferior del sistema sigue libre.
        final double screenHeight = entry.value.height;
        final double bottom = tester.getBottomLeft(find.byType(ListView)).dy;
        expect(bottom, lessThanOrEqualTo(screenHeight - 48 + 0.5));
      });
    }
  }

  testWidgets('Inicio sin desbordes en tema oscuro y escala 1.3', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await _pumpHome(
      tester,
      size: const Size(412, 915),
      textScale: 1.3,
      brightness: Brightness.dark,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('"Abrir archivo" no muestra error si el usuario cancela', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.reset);
    const MethodChannel channel = MethodChannel('glbvisor/viewer');
    final List<String> calls = <String>[];
    final TestDefaultBinaryMessenger messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call.method);
      return null; // El selector se cerro sin elegir archivo.
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await _pumpHome(tester, size: const Size(412, 915), textScale: 1);
    await tester.tap(find.text('Abrir archivo'));
    // La ilustracion del inicio anima sin parar: no se puede usar
    // pumpAndSettle aqui.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(calls, contains('pickFile'));
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('GLBVisor', findRichText: true), findsOneWidget);
  });

  testWidgets('el icono de ajustes abre la pantalla de Ajustes', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.reset);
    await _pumpHome(tester, size: const Size(412, 915), textScale: 1);

    await tester.tap(find.byTooltip('Ajustes'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Apariencia'), findsOneWidget);
    expect(find.text('Rendimiento'), findsOneWidget);
    expect(find.text('Ajustes (próximamente)'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la app abre en Inicio, no en Design Preview', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const GlbVisorApp());
    await tester.pump(const Duration(milliseconds: 900));

    expect(find.text('GLBVisor', findRichText: true), findsOneWidget);
    expect(find.text('Recientes'), findsOneWidget);
    expect(find.text('Design Preview'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
