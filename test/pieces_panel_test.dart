import 'package:flutter_test/flutter_test.dart';
import 'package:glbvisor/features/viewer/data/measurement_unit.dart';
import 'package:glbvisor/features/viewer/data/piece_info.dart';
import 'package:glbvisor/features/viewer/widgets/pieces_panel.dart';
import 'package:material_ui/material_ui.dart';

PieceInfo _piece(
  String id,
  String name, {
  String? parentId,
  int depth = 0,
  bool visible = true,
}) => PieceInfo(
  id: id,
  name: name,
  parentId: parentId,
  depth: depth,
  hasGeometry: true,
  visible: visible,
  widthMeters: 0.5,
  heightMeters: 0.25,
  depthMeters: 0.1,
);

PieceSnapshot _snapshot(
  List<PieceInfo> pieces, {
  int? visibleCount,
  bool isolationActive = false,
  bool cameraFocused = false,
  String? isolatedPieceId,
  String? selectedPieceId,
}) => PieceSnapshot(
  pieces: pieces,
  pieceCount: pieces.where((PieceInfo piece) => piece.hasGeometry).length,
  visibleCount:
      visibleCount ??
      pieces.where((PieceInfo piece) => piece.hasGeometry && piece.visible).length,
  isolationActive: isolationActive,
  cameraFocused: cameraFocused,
  selectedPieceId: selectedPieceId,
  isolatedPieceId: isolatedPieceId,
);

PiecesPanel _panel(PieceSnapshot snapshot) => PiecesPanel(
  snapshot: snapshot,
  modelName: 'assembly.glb',
  onClose: () {},
  onShowAll: () {},
  onSelectPiece: (_) async {},
  onToggleVisibility: (_) async {},
  onIsolatePiece: (_) async {},
  onClearIsolation: () {},
  onFocusPiece: (_) async {},
  onRestoreCamera: () {},
  onCopyName: (_) async {},
  onResize: (_) {},
);

void main() {
  testWidgets('las etiquetas de acciones reflejan los estados reversibles', (
    WidgetTester tester,
  ) async {
    final PieceInfo visible = _piece('one', 'Pieza');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PieceInfoCard(
            piece: visible,
            unit: MeasurementUnit.meters,
            isolationActive: false,
            cameraFocused: false,
            onClose: () {},
            onToggleVisibility: () {},
            onToggleIsolation: () {},
            onToggleFocus: () {},
          ),
        ),
      ),
    );
    expect(find.text('Ocultar'), findsOneWidget);
    expect(find.text('Aislar'), findsOneWidget);
    expect(find.text('Acercar'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PieceInfoCard(
            piece: visible.copyWith(visible: false),
            unit: MeasurementUnit.meters,
            isolationActive: true,
            cameraFocused: true,
            onClose: () {},
            onToggleVisibility: () {},
            onToggleIsolation: () {},
            onToggleFocus: () {},
          ),
        ),
      ),
    );
    expect(find.text('Mostrar'), findsOneWidget);
    expect(find.text('Quitar aislamiento'), findsOneWidget);
    expect(find.text('Alejar'), findsOneWidget);
  });

  testWidgets('el chip Restablecer aparece solo con una vista modificada', (
    WidgetTester tester,
  ) async {
    final List<PieceInfo> pieces = <PieceInfo>[
      _piece('one', 'Una'),
      _piece('two', 'Dos'),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PieceResetChip(
            snapshot: _snapshot(pieces),
            onPressed: () {},
          ),
        ),
      ),
    );
    expect(find.text('Vista modificada · Restablecer'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PieceResetChip(
            snapshot: _snapshot(pieces, visibleCount: 1),
            onPressed: () {},
          ),
        ),
      ),
    );
    expect(find.text('Vista modificada · Restablecer'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PieceResetChip(
            snapshot: _snapshot(pieces),
            onPressed: () {},
          ),
        ),
      ),
    );
    expect(find.text('Vista modificada · Restablecer'), findsNothing);
  });

  testWidgets('la búsqueda mantiene el ancestro y filtra otras ramas', (
    WidgetTester tester,
  ) async {
    final List<PieceInfo> pieces = <PieceInfo>[
      _piece('root-a', 'Conjunto A'),
      _piece('target', 'Soporte objetivo', parentId: 'root-a', depth: 1),
      _piece('other', 'Soporte lateral', parentId: 'root-a', depth: 1),
      ...List<PieceInfo>.generate(
        10,
        (int index) => _piece('extra-$index', 'Extra $index'),
      ),
    ];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: _panel(_snapshot(pieces)))));

    await tester.enterText(find.byType(TextField), 'objetivo');
    await tester.pump();

    expect(find.text('Soporte objetivo'), findsOneWidget);
    expect(find.text('Conjunto A'), findsOneWidget);
    expect(find.text('Soporte lateral'), findsNothing);
  });

  testWidgets('el panel filtra modelos con más de cien piezas sin desbordarse', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.reset);
    const Size size = Size(320, 568);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    final PieceSnapshot snapshot = _snapshot(
      List<PieceInfo>.generate(
        120,
        (int index) => _piece('piece-$index', 'Pieza $index'),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(1.3),
          ),
          child: Scaffold(
            body: SizedBox(height: size.height, child: _panel(snapshot)),
          ),
        ),
      ),
    );

    expect(find.byType(TextField), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.enterText(find.byType(TextField), '119');
    await tester.pump();
    expect(find.text('Pieza 119'), findsOneWidget);
    expect(find.text('Pieza 118'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('el árbol contrae y expande los descendientes', (
    WidgetTester tester,
  ) async {
    final PieceSnapshot snapshot = _snapshot(<PieceInfo>[
      _piece('root', 'Conjunto'),
      _piece('child', 'Pieza hija', parentId: 'root', depth: 1),
    ]);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: _panel(snapshot))));
    expect(find.text('Pieza hija'), findsOneWidget);

    await tester.tap(find.byTooltip('Contraer'));
    await tester.pump();
    expect(find.text('Pieza hija'), findsNothing);

    await tester.tap(find.byTooltip('Expandir'));
    await tester.pump();
    expect(find.text('Pieza hija'), findsOneWidget);
  });

  testWidgets('panel y tarjeta no desbordan en móvil, apaisado y texto grande', (
    WidgetTester tester,
  ) async {
    addTearDown(tester.view.reset);
    final PieceSnapshot snapshot = _snapshot(<PieceInfo>[
      _piece('root', 'Conjunto de piezas con nombre largo'),
      _piece(
        'child',
        'Pieza hija con un nombre que debería truncarse correctamente',
        parentId: 'root',
        depth: 1,
      ),
    ]);
    for (final Size size in <Size>[
      const Size(320, 568),
      const Size(568, 320),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: const TextScaler.linear(1.3),
            ),
            child: Scaffold(
              body: Stack(
                children: <Widget>[
                  const SizedBox.expand(),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: SizedBox(
                      height: size.height * 0.7,
                      child: _panel(snapshot),
                    ),
                  ),
                  Align(
                    alignment: Alignment.topCenter,
                    child: PieceInfoCard(
                      piece: snapshot.pieces.first,
                      unit: MeasurementUnit.centimeters,
                      isolationActive: true,
                      cameraFocused: true,
                      onClose: () {},
                      onToggleVisibility: () {},
                      onToggleIsolation: () {},
                      onToggleFocus: () {},
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
  });
}
