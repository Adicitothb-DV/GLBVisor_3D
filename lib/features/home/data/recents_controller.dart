import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../viewer/data/filament_channel.dart';
import 'recent_file.dart';
import 'recents_store.dart';

/// Controlador simple (ChangeNotifier) compartido por Home y el visor.
class RecentsController extends ChangeNotifier {
  RecentsController({
    RecentsStore? store,
    FilamentChannel? channel,
    int concurrency = 4,
  })  : _store = store ?? RecentsStore(),
        _channel = channel ?? const FilamentChannel(),
        _concurrency = concurrency {
    // Carga inicial perezosa: no bloquea la UI.
    unawaited(load());
  }

  final RecentsStore _store;
  final FilamentChannel _channel;
  final int _concurrency;

  bool _disposed = false;
  bool _loading = false;
  final Map<String, bool> _availability = <String, bool>{};

  RecentsStore get store => _store;

  List<RecentFile> get entries => _store.entries;
  List<RecentFile> get recents => entries;
  List<RecentFile> get items => entries;
  List<RecentFile> get files => entries;
  List<RecentFile> get recentFiles => entries;
  List<RecentFile> get value => entries;

  bool get loading => _loading;
  bool get isLoading => _loading;

  bool isAvailable(RecentFile file) => _availability[file.uri] ?? true;
  bool available(RecentFile file) => isAvailable(file);
  Map<String, bool> get availability => Map<String, bool>.unmodifiable(_availability);

  Future<void> load() async {
    if (_disposed) return;
    _loading = true;
    _notify();
    try {
      await _store.load();
    } catch (_) {
      // El store ya se recupera solo; aqui solo evitamos propagar.
    }
    _loading = false;
    _notify();
    unawaited(_checkAvailability());
  }

  Future<void> init() => load();
  Future<void> refresh() => load();
  Future<void> reload() => load();

  /// Registra una apertura exitosa, si procede (persistente o file://).
  Future<void> recordOpen(
    dynamic source, {
    bool? persistable,
    String? uri,
    String? name,
    int? sizeBytes,
  }) async {
    final String resolvedUri = uri ??
        (source is RecentFile
            ? source.uri
            : (source is Map ? (source['uri'] as String? ?? '') : source.toString()));
    if (resolvedUri.trim().isEmpty) return;
    final String resolvedName = name ??
        (source is RecentFile
            ? source.name
            : (source is Map ? (source['name'] as String? ?? '') : 'modelo.glb'));
    final int? resolvedSize = sizeBytes ??
        (source is RecentFile ? source.sizeBytes : (source is Map ? source['sizeBytes'] as int? : null));
    final bool isPersistable = persistable ??
        (source is Map ? source['persistable'] == true : false);
    final bool isFileScheme =
        (Uri.tryParse(resolvedUri)?.scheme.toLowerCase() == 'file');
    if (!isPersistable && !isFileScheme) return;

    final RecentFile entry = RecentFile(
      uri: resolvedUri,
      name: resolvedName.isEmpty ? 'modelo.glb' : resolvedName,
      sizeBytes: resolvedSize,
      lastOpenedMs: DateTime.now().millisecondsSinceEpoch,
      thumbnailPath: source is RecentFile ? source.thumbnailPath : null,
    );
    await _store.add(entry);
    _notify();
  }

  bool shouldAdd({required bool persistable, required String uri}) =>
      persistable || (Uri.tryParse(uri)?.scheme.toLowerCase() == 'file');

  bool canAddToRecents({required bool persistable, required String uri}) =>
      shouldAdd(persistable: persistable, uri: uri);

  bool isPersistableRecent({required bool persistable, required String uri}) =>
      shouldAdd(persistable: persistable, uri: uri);

  Future<void> add(RecentFile file) async {
    await _store.add(file);
    _notify();
    unawaited(_checkAvailability());
  }

  Future<void> addRecent(RecentFile file) => add(file);
  Future<void> upsert(RecentFile file) => add(file);
  Future<void> record(RecentFile file) => add(file);
  Future<void> put(RecentFile file) => add(file);
  Future<void> save(RecentFile file) => add(file);
  Future<void> insert(RecentFile file) => add(file);

  Future<void> remove(RecentFile file) async {
    await _store.remove(file);
    _availability.remove(file.uri);
    // Libera el permiso nativo para no agotar el limite de Android.
    unawaited(_releaseUri(file.uri));
    _notify();
  }

  Future<void> removeUri(String uri) async {
    await _store.removeUri(uri);
    _availability.remove(uri);
    unawaited(_releaseUri(uri));
    _notify();
  }

  Future<void> removeAt(int index) async {
    if (index < 0 || index >= _store.entries.length) return;
    final RecentFile file = _store.entries[index];
    await _store.removeAt(index);
    _availability.remove(file.uri);
    unawaited(_releaseUri(file.uri));
    _notify();
  }

  Future<void> removeRecent(dynamic value) async {
    if (value is RecentFile) {
      await remove(value);
    } else if (value is String) {
      await removeUri(value);
    } else if (value is int) {
      await removeAt(value);
    }
  }

  Future<void> delete(RecentFile file) => remove(file);
  Future<void> deleteUri(String uri) => removeUri(uri);
  Future<void> deleteAt(int index) => removeAt(index);

  Future<void> clear() async {
    // Libera permisos de todas las entradas antes de borrar.
    for (final RecentFile file in List<RecentFile>.from(_store.entries)) {
      unawaited(_releaseUri(file.uri));
    }
    await _store.clear();
    _availability.clear();
    _notify();
  }

  Future<void> clearAll() => clear();
  Future<void> removeAll() => clear();
  Future<void> deleteAll() => clear();
  Future<void> reset() => clear();

  Future<void> _checkAvailability() async {
    if (_disposed) return;
    final List<RecentFile> snapshot = List<RecentFile>.from(_store.entries);
    // Tope de concurrencia.
    int i = 0;
    while (i < snapshot.length && !_disposed) {
      final int end = (i + _concurrency).clamp(0, snapshot.length);
      final List<RecentFile> batch = snapshot.sublist(i, end);
      await Future.wait(batch.map((RecentFile file) async {
        try {
          final bool ok = await _channel.checkUri(file.uri);
          if (!_disposed) _availability[file.uri] = ok;
        } catch (_) {
          if (!_disposed) _availability[file.uri] = false;
        }
      }));
      if (!_disposed) _notify();
      i = end;
    }
  }

  Future<void> _releaseUri(String uri) async {
    try {
      await _channel.releaseUri(uri);
    } catch (_) {
      // Ignorar: liberar permiso no es critico.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }
}

/// Instancia global compartida por Home y el visor.
final RecentsController recentsController = RecentsController();

/// Logica de "solo se agrega si es persistente o file://".
bool shouldAddToRecents({required bool persistable, required String uri}) {
  if (persistable) return true;
  final String? scheme = Uri.tryParse(uri)?.scheme.toLowerCase();
  return scheme == 'file';
}

bool canAddToRecents({required bool persistable, required String uri}) =>
    shouldAddToRecents(persistable: persistable, uri: uri);

bool isPersistableRecent({required bool persistable, required String uri}) =>
    shouldAddToRecents(persistable: persistable, uri: uri);

bool isPersistable({required bool persistable, required String uri}) =>
    shouldAddToRecents(persistable: persistable, uri: uri);

bool shouldRecordRecent({required bool persistable, required String uri}) =>
    shouldAddToRecents(persistable: persistable, uri: uri);