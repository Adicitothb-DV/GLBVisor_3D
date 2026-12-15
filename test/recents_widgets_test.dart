import 'package:flutter_test/flutter_test.dart';
import 'package:glbvisor/core/theme/app_theme.dart';
import 'package:glbvisor/features/home/data/recent_file.dart';
import 'package:glbvisor/features/home/data/recents_controller.dart';
import 'package:glbvisor/features/home/data/recents_storage.dart';
import 'package:glbvisor/features/home/data/recents_store.dart';
import 'package:glbvisor/features/home/home_screen.dart';
import 'package:glbvisor/features/viewer/data/filament_channel.dart';
import 'package:material_ui/material_ui.dart';

class _FakeChannel extends FilamentChannel {
  _FakeChannel({this.available = true});

  final bool available;
  final List<String> releasedUris = <String>[];
  final List<String> deletedThumbnailUris = <String>[];

  @override
  Future<bool> checkUri(String uri) async => available;

  @override
  Future<void> releaseUri(String uri) async {
    releasedUris.add(uri);
  }

  @override
  Future<void> deleteThumbnail(String uri) async {
    deletedThumbnailUris.add(uri);
  }
}

Future<RecentsController> _controller({
  bool available = true,
  bool withFile = false,
  int? sizeBytes = 1234,
}) async {
  final RecentsStore store = RecentsStore(storage: InMemoryRecentsStorage());
  if (withFile) {
    await store.add(
      RecentFile(
        uri: 'content://docs/model',
        name: 'model.glb',
        sizeBytes: sizeBytes,
        lastOpenedMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }
  return RecentsController(
    store: store,
    channel: _FakeChannel(available: available),
  );
}

Future<void> _pumpHome(
  WidgetTester tester, {
  required Size size,
  double textScale = 1,
  required RecentsController controller,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 48, bottom: 48);
  tester.view.viewPadding = const FakeViewPadding(top: 48, bottom: 48);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: HomeScreen(recentsController: controller),
    ),
  );
  await tester.pump(const Duration(milliseconds: 900));
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  test('quitar una entrada o borrar todo elimina sus miniaturas', () async {
    final RecentsStore store = RecentsStore(storage: InMemoryRecentsStorage());
    final RecentFile first = RecentFile(
      uri: 'content://docs/first',
      name: 'first.glb',
      sizeBytes: 123,
      lastOpenedMs: 1,
      thumbnailPath: '/private/thumbs/first.png',
    );
    final RecentFile second = RecentFile(
      uri: 'content://docs/second',
      name: 'second.glb',
      sizeBytes: 456,
      lastOpenedMs: 2,
      thumbnailPath: '/private/thumbs/second.png',
    );
    await store.add(first);
    await store.add(second);
    final _FakeChannel channel = _FakeChannel();
    final RecentsController controller = RecentsController(
      store: store,
      channel: channel,
    );

    await controller.remove(first);
    expect(channel.deletedThumbnailUris, <String>[first.uri]);
    await controller.clear();
    expect(channel.deletedThumbnailUris, <String>[first.uri, second.uri]);
  });

  testWidgets('muestra el estado vacío de Recientes', (
    WidgetTester tester,
  ) async {
    final RecentsController controller = await _controller();
    await _pumpHome(tester, size: const Size(412, 915), controller: controller);

    await tester.ensureVisible(find.text('Recientes'));
    expect(find.text('Aún no hay archivos recientes.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('muestra la tarjeta y solo la fecha si no conoce el tamaño', (
    WidgetTester tester,
  ) async {
    final RecentsController controller = await _controller(
      withFile: true,
      sizeBytes: null,
    );
    await _pumpHome(tester, size: const Size(412, 915), controller: controller);

    await tester.ensureVisible(find.text('model.glb'));
    expect(find.text('model.glb'), findsOneWidget);
    expect(find.text('ahora'), findsOneWidget);
    expect(find.textContaining('—'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('deslizar quita y Deshacer restaura sin liberar permiso', (
    WidgetTester tester,
  ) async {
    final RecentsStore store = RecentsStore(storage: InMemoryRecentsStorage());
    await store.add(
      RecentFile(
        uri: 'content://docs/model',
        name: 'model.glb',
        sizeBytes: 1234,
        lastOpenedMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    final _FakeChannel channel = _FakeChannel();
    final RecentsController controller = RecentsController(
      store: store,
      channel: channel,
    );
    await _pumpHome(tester, size: const Size(412, 915), controller: controller);

    await tester.ensureVisible(find.byType(Dismissible));
    await tester.pump();
    final Rect cardRect = tester.getRect(find.byType(Dismissible));
    await tester.flingFrom(cardRect.center, const Offset(-1000, 0), 2000);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(controller.entries, isEmpty);
    expect(find.text('Quitado'), findsOneWidget);
    expect(channel.releasedUris, isEmpty);

    expect(find.text('Deshacer'), findsOneWidget);
    tester.widget<SnackBarAction>(find.byType(SnackBarAction)).onPressed.call();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(controller.entries, hasLength(1));
    expect(channel.releasedUris, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('entrada no disponible informa y permite quitarla', (
    WidgetTester tester,
  ) async {
    final RecentsController controller = await _controller(
      available: false,
      withFile: true,
    );
    await _pumpHome(tester, size: const Size(412, 915), controller: controller);

    await tester.ensureVisible(find.text('model.glb'));
    expect(find.text('No disponible'), findsOneWidget);
    await tester.tap(find.text('model.glb'));
    await tester.pump();
    expect(find.text('Archivo no disponible'), findsOneWidget);
    expect(find.textContaining('ya no está accesible'), findsOneWidget);

    await tester.tap(find.text('Quitar'));
    await tester.pump();
    expect(controller.entries, isEmpty);
    expect(tester.takeException(), isNull);
  });

  for (final Size size in <Size>[const Size(320, 568), const Size(915, 412)]) {
    testWidgets('Recientes sin overflow a $size con escala 1.3', (
      WidgetTester tester,
    ) async {
      final RecentsController controller = await _controller(withFile: true);
      await _pumpHome(
        tester,
        size: size,
        textScale: 1.3,
        controller: controller,
      );

      await tester.ensureVisible(find.text('model.glb'));
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(ListView), const Offset(0, -900));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
    });
  }
}
