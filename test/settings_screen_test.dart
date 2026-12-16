import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glbvisor/core/settings/app_settings.dart';
import 'package:glbvisor/core/theme/app_theme.dart';
import 'package:glbvisor/features/settings/settings_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const MethodChannel _channel = MethodChannel('glbvisor/viewer');

Future<void> _pumpSettings(
  WidgetTester tester, {
  required Size size,
  required double textScale,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  final TestDefaultBinaryMessenger messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(_channel, (MethodCall call) async {
    if (call.method == 'getAppInfo') {
      return <String, Object>{'versionName': '0.1.0', 'buildNumber': 1};
    }
    if (call.method == 'getThumbnailStats') {
      return <String, int>{'count': 0, 'bytes': 0};
    }
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));

  await tester.pumpWidget(
    MaterialApp(theme: AppTheme.light(), home: const SettingsScreen()),
  );
  await tester.pump();
}

void main() {
  for (final (String label, Size size, double scale) in <(String, Size, double)>[
    ('320x568 escala 1.3', const Size(320, 568), 1.3),
    ('apaisado', const Size(915, 412), 1),
  ]) {
    testWidgets('Ajustes y galería sin overflow: $label', (
      WidgetTester tester,
    ) async {
      await _pumpSettings(tester, size: size, textScale: scale);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Apariencia'));
      await tester.pumpAndSettle();
      expect(find.byType(ThemePreviewCard), findsNWidgets(8));
      expect(tester.takeException(), isNull);

      await tester.drag(find.byType(ListView).last, const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  for (final String category in <String>[
    'Visor',
    'Rendimiento',
    'Datos',
    'Acerca de',
  ]) {
    testWidgets('la categoría $category no desborda a escala 1.3', (
      WidgetTester tester,
    ) async {
      await _pumpSettings(
        tester,
        size: const Size(320, 568),
        textScale: 1.3,
      );
      await tester.tap(find.text(category));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('habilita Desarrollador al séptimo toque de versión', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await AppSettings.instance.setDeveloperToolsEnabled(false);
    await _pumpSettings(
      tester,
      size: const Size(412, 915),
      textScale: 1,
    );
    expect(find.text('Desarrollador'), findsNothing);

    await tester.tap(find.text('Acerca de'));
    await tester.pumpAndSettle();
    final Finder version = find.byKey(const ValueKey<String>('about-version'));
    for (int tap = 0; tap < 7; tap++) {
      await tester.tap(version);
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(AppSettings.instance.developerToolsEnabled, isTrue);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.text('Desarrollador'), findsOneWidget);
  });
}