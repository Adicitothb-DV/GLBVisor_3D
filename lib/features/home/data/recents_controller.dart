import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/uri/file_uri.dart';
import '../../viewer/data/filament_channel.dart';
import 'recent_file.dart';
import 'recents_store.dart';

/// Controlador simple (ChangeNotifier) compartido por Home y el visor.
class RecentsController extends ChangeNotifier {
  RecentsController({
    RecentsStore? store,
    FilamentChannel? channel,
    int concurrency = 4,
  }) : _store = store ?? RecentsStore(),
       _channel = channel ?? const FilamentChannel(),
       _concurrency = concurrency > 0
           ? concurrency
           : throw ArgumentError.value(
               concurrency,
               'concurrency',
               'must be greater than zero',
             ) {
    // Carga inicial perezosa: no bloquea la UI.
    unawaited(load());
  }

  final RecentsStore _store;
  final FilamentChannel _channel;
  final int _concurrency;

  bool _disposed = false;
  bool _loading = false;
  Future<void>? _loadFuture;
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
  Map<String, bool> get availability =>
      Map<String, bool>.unmodifiable(_availability);

  Future<void> load() {
    if (_disposed) return Future<void>.value();
    final Future<void>? activeLoad = _loadFuture;
    if (activeLoad != null) return activeLoad;
    final Future<void> loadFuture = _performLoad();
    late final Future<void> trackedLoad;
    trackedLoad = loadFuture.whenComplete(() {
      if (identical(_loadFuture, trackedLoad)) _loadFuture = null;
    });
    _loadFuture = trackedLoad;
    return trackedLoad;
  }

  Future<void> _performLoad() async {
    _loading = true;
    _notify();
    try {
      await _store.load();
      await _releaseDiscardedUris();
    } finally {
      _loading = false;
      _notify();
    }
    unawaited(_checkAvailability());
  }

  Future<void> init() => load();
  Future<void> refresh() => load();
  Future<void> reload() => load();

  /// Registra una apertura exitosa, si procede (persistente o file://).
  Future<void> recordOpen({
    required String uri,
    required String name,
    int? sizeBytes,
    required bool persistable,
  }) async {
    final String resolvedUri = uri.trim();
    if (!isSupportedFileUri(resolvedUri) ||
        !shouldAddToRecents(persistable: persistable, uri: resolvedUri)) {
      return;
    }
    RecentFile? previous;
    for (final RecentFile item in _store.entries) {
      if (item.uri == resolvedUri) {
        previous = item;
        break;
      }
    }
    final List<RecentFile> before = List<RecentFile>.from(_store.entries);
    final RecentFile entry = RecentFile(
      uri: resolvedUri,
      name: name.trim().isEmpty ? 'modelo.glb' : name.trim(),
      sizeBytes: sizeBytes,
      lastOpenedMs: DateTime.now().millisecondsSinceEpoch,
      thumbnailPath: previous?.thumbnailPath,
    );
    await _store.add(entry);
    await _deleteDiscardedThumbnails(before);
    await _releaseDiscardedUris();
    _notify();
  }

  bool shouldAdd({required bool persistable, required String uri}) =>
      shouldAddToRecents(persistable: persistable, uri: uri);

  bool canAddToRecents({required bool persistable, required String uri}) =>
      shouldAdd(persistable: persistable, uri: uri);

  bool isPersistableRecent({required bool persistable, required String uri}) =>
      shouldAdd(persistable: persistable, uri: uri);

  Future<void> add(RecentFile file) async {
    final List<RecentFile> before = List<RecentFile>.from(_store.entries);
    final RecentFile? existing = _entryForUri(file.uri);
    final RecentFile toStore = file.thumbnailPath == null &&
            existing?.thumbnailPath != null
        ? file.copyWith(thumbnailPath: existing!.thumbnailPath)
        : file;
    await _store.add(toStore);
    await _deleteDiscardedThumbnails(before);
    await _releaseDiscardedUris();
    _notify();
    unawaited(_checkAvailability());
  }

  Future<void> setThumbnailPath(String uri, String path) async {
    final RecentFile? existing = _entryForUri(uri);
    if (existing == null) {
      await _deleteThumbnail(uri);
      return;
    }
    if (existing.thumbnailPath == path) return;
    final List<RecentFile> before = List<RecentFile>.from(_store.entries);
    await _store.add(existing.copyWith(thumbnailPath: path));
    await _deleteDiscardedThumbnails(before);
    await _releaseDiscardedUris();
    _notify();
  }

  Future<void> clearThumbnailPath(String uri) async {
    final RecentFile? existing = _entryForUri(uri);
    if (existing == null || existing.thumbnailPath == null) return;
    final List<RecentFile> before = List<RecentFile>.from(_store.entries);
    await _store.add(existing.withoutThumbnail());
    await _deleteDiscardedThumbnails(before);
    await _releaseDiscardedUris();
    _notify();
  }

  Future<void> clearThumbnails() async {
    await load();
    final List<RecentFile> entries = List<RecentFile>.from(_store.entries);
    await _channel.clearThumbnails();
    for (final RecentFile file in entries) {
      if (file.thumbnailPath != null) {
        await _store.add(file.withoutThumbnail());
      }
    }
    _notify();
  }

  Future<void> addRecent(RecentFile file) => add(file);
  Future<void> upsert(RecentFile file) => add(file);
  Future<void> record(RecentFile file) => add(file);
  Future<void> put(RecentFile file) => add(file);
  Future<void> save(RecentFile file) => add(file);
  Future<void> insert(RecentFile file) => add(file);

  Future<void> remove(RecentFile file, {bool releasePermission = true}) async {
    final List<RecentFile> before = List<RecentFile>.from(_store.entries);
    final bool existed = _store.entries.any(
      (RecentFile entry) => entry.uri == file.uri,
    );
    await _store.remove(file);
    await _deleteDiscardedThumbnails(before);
    _availability.remove(file.uri);
    if (existed && releasePermission) await _releaseUri(file.uri);
    _notify();
  }

  Future<void> removeUri(String uri) async {
    final List<RecentFile> before = List<RecentFile>.from(_store.entries);
    final bool existed = _store.entries.any(
      (RecentFile entry) => entry.uri == uri,
    );
    await _store.removeUri(uri);
    await _deleteDiscardedThumbnails(before);
    _availability.remove(uri);
    if (existed) await _releaseUri(uri);
    _notify();
  }

  Future<void> removeAt(int index) async {
    if (index < 0 || index >= _store.entries.length) return;
    final List<RecentFile> before = List<RecentFile>.from(_store.entries);
    final RecentFile file = _store.entries[index];
    await _store.removeAt(index);
    await _deleteDiscardedThumbnails(before);
    _availability.remove(file.uri);
    await _releaseUri(file.uri);
    _notify();
  }

  Future<void> removeRecent(Object value) async {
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
    final List<RecentFile> before = List<RecentFile>.from(_store.entries);
    final List<String> uris = _store.entries
        .map((RecentFile file) => file.uri)
        .where(isSupportedFileUri)
        .toList(growable: false);
    await _store.clear();
    await _deleteDiscardedThumbnails(before);
    for (final String uri in uris) {
      await _releaseUri(uri);
    }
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
      await Future.wait(
        batch.map((RecentFile file) async {
          try {
            final bool ok = await _channel.checkUri(file.uri);
            if (!_disposed) _availability[file.uri] = ok;
          } on FilamentException {
            if (!_disposed) _availability[file.uri] = false;
          }
        }),
      );
      if (!_disposed) _notify();
      i = end;
    }
  }

  Future<void> _releaseUri(String uri) async {
    if (!isSupportedFileUri(uri)) return;
    try {
      await _channel.releaseUri(uri);
    } on FilamentException catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'recientes',
          context: ErrorDescription('al liberar permiso de $uri'),
        ),
      );
    }
  }

  RecentFile? _entryForUri(String uri) {
    for (final RecentFile entry in _store.entries) {
      if (entry.uri == uri) return entry;
    }
    return null;
  }

  Future<void> _deleteDiscardedThumbnails(List<RecentFile> before) async {
    final Set<String> retainedUris = _store.entries
        .map((RecentFile entry) => entry.uri)
        .toSet();
    for (final RecentFile entry in before) {
      if (entry.thumbnailPath != null && !retainedUris.contains(entry.uri)) {
        await _deleteThumbnail(entry.uri);
      }
    }
  }

  Future<void> _deleteThumbnail(String uri) async {
    try {
      await _channel.deleteThumbnail(uri);
    } on FilamentException catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'recientes',
          context: ErrorDescription('al borrar la miniatura de un modelo'),
        ),
      );
    }
  }

  Future<void> releaseUri(RecentFile file) => _releaseUri(file.uri);

  Future<void> _releaseDiscardedUris() async {
    for (final String uri in _store.takeDiscardedValidUris()) {
      await _releaseUri(uri);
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
  return isSupportedFileUri(uri) &&
      (persistable || uri.trim().toLowerCase().startsWith('file://'));
}

bool canAddToRecents({required bool persistable, required String uri}) =>
    shouldAddToRecents(persistable: persistable, uri: uri);

bool isPersistableRecent({required bool persistable, required String uri}) =>
    shouldAddToRecents(persistable: persistable, uri: uri);

bool isPersistable({required bool persistable, required String uri}) =>
    shouldAddToRecents(persistable: persistable, uri: uri);

bool shouldRecordRecent({required bool persistable, required String uri}) =>
    shouldAddToRecents(persistable: persistable, uri: uri);
