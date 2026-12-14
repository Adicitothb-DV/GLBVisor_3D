import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:glbvisor/core/format/relative_date.dart';
import 'package:glbvisor/features/home/data/recent_file.dart';
import 'package:glbvisor/features/home/data/recents_controller.dart';
import 'package:glbvisor/features/home/data/recents_storage.dart';
import 'package:glbvisor/features/home/data/recents_store.dart';
import 'package:glbvisor/features/viewer/data/filament_channel.dart';

class _FakeChannel extends FilamentChannel {
  final List<String> releasedUris = <String>[];

  @override
  Future<void> releaseUri(String uri) async {
    releasedUris.add(uri);
  }

  @override
  Future<bool> checkUri(String uri) async => true;
}

RecentFile _file(
  String uri, {
  String? name,
  int? sizeBytes,
  required int opened,
}) {
  return RecentFile(
    uri: uri,
    name: name ?? '$opened.glb',
    sizeBytes: sizeBytes,
    lastOpenedMs: opened,
  );
}

void main() {
  group('RecentsStore', () {
    test(
      'ordena, limita a 20 y deduplica por URI y por nombre/tamaño',
      () async {
        final InMemoryRecentsStorage storage = InMemoryRecentsStorage();
        final RecentsStore store = RecentsStore(storage: storage);

        for (int i = 1; i <= 22; i++) {
          await store.add(_file('file:///model-$i.glb', opened: i));
        }

        expect(store.entries, hasLength(20));
        expect(store.entries.first.uri, 'file:///model-22.glb');
        expect(store.entries.last.uri, 'file:///model-3.glb');

        await store.add(
          _file(
            'content://docs/a',
            name: 'same.glb',
            sizeBytes: 123,
            opened: 30,
          ),
        );
        await store.add(
          _file(
            'content://docs/a',
            name: 'renamed.glb',
            sizeBytes: 456,
            opened: 31,
          ),
        );
        expect(store.entries.first.uri, 'content://docs/a');
        expect(store.entries.first.name, 'renamed.glb');
        expect(
          store.entries.where(
            (RecentFile file) => file.uri == 'content://docs/a',
          ),
          hasLength(1),
        );

        await store.add(
          _file(
            'content://docs/b',
            name: 'same.glb',
            sizeBytes: 123,
            opened: 32,
          ),
        );
        expect(
          store.entries.where((RecentFile file) => file.name == 'same.glb'),
          hasLength(1),
        );
        expect(store.entries.first.uri, 'content://docs/b');
      },
    );

    test('elimina una entrada y borra todo', () async {
      final InMemoryRecentsStorage storage = InMemoryRecentsStorage();
      final RecentsStore store = RecentsStore(storage: storage);
      final RecentFile first = _file('file:///a.glb', opened: 2);
      final RecentFile second = _file('file:///b.glb', opened: 1);
      await store.add(first);
      await store.add(second);

      await store.remove(first);
      expect(store.entries, <RecentFile>[second]);

      await store.clear();
      expect(store.entries, isEmpty);
      expect(await storage.read(), isNull);
    });

    test('recupera JSON corrupto y elimina su valor persistido', () async {
      final InMemoryRecentsStorage storage = InMemoryRecentsStorage();
      await storage.write('{not json');
      final RecentsStore store = RecentsStore(storage: storage);

      await store.load();

      expect(store.entries, isEmpty);
      expect(await storage.read(), isNull);
    });

    test('descarta y persiste fuera URI no válidas', () async {
      final InMemoryRecentsStorage storage = InMemoryRecentsStorage();
      await storage.write(
        jsonEncode(<String, Object>{
          'version': 1,
          'entries': <Object>[
            <String, Object?>{
              'uri': "Instance of 'FileSource'",
              'name': 'modelo.glb',
              'sizeBytes': null,
              'lastOpenedMs': 10,
            },
            <String, Object?>{
              'uri': 'content://docs/ok',
              'name': 'ok.glb',
              'sizeBytes': 123,
              'lastOpenedMs': 9,
            },
          ],
        }),
      );
      final RecentsStore store = RecentsStore(storage: storage);

      await store.load();

      expect(store.entries, hasLength(1));
      expect(store.entries.single.uri, 'content://docs/ok');
      final Map<String, dynamic> saved =
          jsonDecode((await storage.read())!) as Map<String, dynamic>;
      expect((saved['entries'] as List<dynamic>), hasLength(1));
      expect(store.takeDiscardedValidUris(), isEmpty);
    });

    test('libera URI válida asociada a un registro descartado', () async {
      final InMemoryRecentsStorage storage = InMemoryRecentsStorage();
      await storage.write(
        jsonEncode(<String, Object>{
          'version': 1,
          'entries': <Object>[
            <String, Object?>{
              'uri': 'content://docs/bad-metadata',
              'name': 7,
              'lastOpenedMs': 10,
            },
          ],
        }),
      );
      final _FakeChannel channel = _FakeChannel();
      final RecentsController controller = RecentsController(
        store: RecentsStore(storage: storage),
        channel: channel,
      );

      await controller.load();

      expect(channel.releasedUris, <String>['content://docs/bad-metadata']);
      expect(controller.entries, isEmpty);
    });
  });

  group('registro de recientes', () {
    test(
      'guarda los campos exactos y registra URI distintas por separado',
      () async {
        final InMemoryRecentsStorage storage = InMemoryRecentsStorage();
        final RecentsStore store = RecentsStore(storage: storage);
        final RecentsController controller = RecentsController(
          store: store,
          channel: _FakeChannel(),
        );
        await controller.load();

        await controller.recordOpen(
          uri: 'content://x/1',
          name: 'a.glb',
          sizeBytes: 1234,
          persistable: true,
        );
        final Map<String, dynamic> persisted =
            jsonDecode((await storage.read())!) as Map<String, dynamic>;
        final Map<String, dynamic> persistedFile =
            (persisted['entries'] as List<dynamic>).single
                as Map<String, dynamic>;
        expect(persistedFile['uri'], 'content://x/1');
        expect(persistedFile['name'], 'a.glb');
        expect(persistedFile['sizeBytes'], 1234);

        await controller.recordOpen(
          uri: 'content://x/2',
          name: 'b.glb',
          sizeBytes: 4321,
          persistable: true,
        );

        expect(controller.entries, hasLength(2));
        final RecentFile recordedFile = controller.entries.firstWhere(
          (RecentFile file) => file.uri == 'content://x/1',
        );
        expect(recordedFile.name, 'a.glb');
        expect(recordedFile.sizeBytes, 1234);
      },
    );

    test('rechaza texto que no es URI y contenido no persistente', () async {
      final RecentsStore store = RecentsStore(
        storage: InMemoryRecentsStorage(),
      );
      final RecentsController controller = RecentsController(
        store: store,
        channel: _FakeChannel(),
      );
      await controller.load();

      await controller.recordOpen(
        uri: "Instance of 'FileSource'",
        name: 'modelo.glb',
        persistable: true,
      );
      await controller.recordOpen(
        uri: 'content://x/1',
        name: 'temporary.glb',
        persistable: false,
      );
      await controller.recordOpen(
        uri: 'file:///x/model.glb',
        name: 'model.glb',
        persistable: false,
      );

      expect(controller.entries, hasLength(1));
      expect(controller.entries.single.uri, 'file:///x/model.glb');
      expect(
        shouldAddToRecents(persistable: true, uri: 'https://x/model.glb'),
        isFalse,
      );
      expect(
        shouldAddToRecents(persistable: false, uri: 'file:///x/model.glb'),
        isTrue,
      );
      expect(
        shouldAddToRecents(persistable: true, uri: 'content://x/model.glb'),
        isTrue,
      );
    });

    test('libera permisos al expulsar y quitar entradas', () async {
      final InMemoryRecentsStorage storage = InMemoryRecentsStorage();
      final RecentsStore store = RecentsStore(storage: storage, maxEntries: 1);
      final _FakeChannel channel = _FakeChannel();
      final RecentsController controller = RecentsController(
        store: store,
        channel: channel,
      );
      await controller.load();

      final RecentFile first = _file('content://docs/first', opened: 1);
      final RecentFile second = _file('content://docs/second', opened: 2);
      await controller.add(first);
      await controller.add(second);

      expect(channel.releasedUris, <String>['content://docs/first']);
      await controller.remove(second);
      expect(channel.releasedUris, <String>[
        'content://docs/first',
        'content://docs/second',
      ]);
    });
  });

  test('formatea fecha relativa en español', () {
    final DateTime now = DateTime(2026, 12, 14, 12);

    expect(
      formatRelativeDate(
        DateTime(2026, 12, 14, 11, 55).millisecondsSinceEpoch,
        now: now,
      ),
      'hace 5 min',
    );
    expect(
      formatRelativeDate(
        DateTime(2026, 12, 14, 10).millisecondsSinceEpoch,
        now: now,
      ),
      'hace 2 h',
    );
    expect(
      formatRelativeDate(
        DateTime(2026, 12, 13, 23).millisecondsSinceEpoch,
        now: now,
      ),
      'ayer',
    );
    expect(
      formatRelativeDate(
        DateTime(2026, 12, 12).millisecondsSinceEpoch,
        now: now,
      ),
      '12 dic',
    );
    expect(formatRelativeDate(now.millisecondsSinceEpoch, now: now), 'ahora');
  });
}
