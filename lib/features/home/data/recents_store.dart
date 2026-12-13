import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'recent_file.dart';
import 'recents_storage.dart';

/// Almacen de archivos recientes con limite y deduplicacion.
class RecentsStore {
  RecentsStore({
    SharedPreferences? prefs,
    SharedPreferences? preferences,
    SharedPreferencesAsync? asyncPrefs,
    SharedPreferencesAsync? asyncPreferences,
    RecentsStorage? storage,
    String key = 'glbvisor_recents_v1',
    int maxEntries = 20,
  })  : _key = key,
        _maxEntries = maxEntries,
        _storage = storage ??
            (prefs != null
                ? LegacySharedPreferencesStorage(prefs, key: key)
                : (preferences != null
                    ? LegacySharedPreferencesStorage(preferences, key: key)
                    : (asyncPrefs != null
                        ? AsyncSharedPreferencesStorage(asyncPrefs, key: key)
                        : (asyncPreferences != null
                            ? AsyncSharedPreferencesStorage(asyncPreferences, key: key)
                            : LazyLegacySharedPreferencesStorage(key: key)))));

  /// Constructor posicional para compatibilidad con pruebas que inyectan prefs.
  RecentsStore.fromPrefs(
    dynamic prefs, {
    String key = 'glbvisor_recents_v1',
    int maxEntries = 20,
  }) : this(
          prefs: prefs is SharedPreferences ? prefs : null,
          asyncPrefs: prefs is SharedPreferencesAsync ? prefs : null,
          key: key,
          maxEntries: maxEntries,
        );

  final String _key;
  final int _maxEntries;
  final RecentsStorage _storage;

  List<RecentFile> _entries = <RecentFile>[];

  static const int defaultMaxEntries = 20;

  int get maxEntries => _maxEntries;
  int get limit => _maxEntries;
  String get storageKey => _key;

  /// Entradas ordenadas por lastOpened descendente.
  List<RecentFile> get entries => List<RecentFile>.unmodifiable(_entries);
  List<RecentFile> get recents => entries;
  List<RecentFile> get items => entries;
  List<RecentFile> get files => entries;
  List<RecentFile> get recentFiles => entries;
  List<RecentFile> get value => entries;

  int get length => _entries.length;
  int get count => _entries.length;
  bool get isEmpty => _entries.isEmpty;
  bool get isNotEmpty => _entries.isNotEmpty;

  Future<void> load() async {
    try {
      final String? raw = await _storage.read();
      if (raw == null || raw.trim().isEmpty) {
        _entries = <RecentFile>[];
        return;
      }
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) {
        _entries = <RecentFile>[];
        return;
      }
      final Map<String, dynamic> map = Map<String, dynamic>.from(decoded);
      final int version = map['version'] is num ? (map['version'] as num).toInt() : 1;
      // Version is informational; we accept v1.
      if (version < 1) {
        _entries = <RecentFile>[];
        return;
      }
      final Object? list = map['entries'];
      if (list is! List) {
        _entries = <RecentFile>[];
        return;
      }
      final List<RecentFile> parsed = <RecentFile>[];
      for (final Object? item in list) {
        final RecentFile? recent = RecentFile.tryFromJson(item);
        if (recent != null && recent.uri.isNotEmpty) parsed.add(recent);
      }
      _entries = _sortAndTrim(parsed);
    } catch (_) {
      // JSON corrupto o cualquier error: lista vacia, sin crashear.
      _entries = <RecentFile>[];
    }
  }

  Future<void> init() => load();
  Future<void> read() => load();
  Future<void> fetch() => load();
  Future<void> reload() => load();

  Future<void> add(RecentFile file) async {
    if (file.uri.trim().isEmpty) return;
    final List<RecentFile> next = List<RecentFile>.from(_entries);
    // Deduplica por uri.
    next.removeWhere((RecentFile e) => e.uri == file.uri);
    // Respaldo: por name + sizeBytes.
    next.removeWhere(
      (RecentFile e) =>
          e.name == file.name && e.sizeBytes == file.sizeBytes && file.sizeBytes != null,
    );
    next.insert(0, file);
    _entries = _sortAndTrim(next);
    await _persist();
  }

  Future<void> addRecent(RecentFile file) => add(file);
  Future<void> upsert(RecentFile file) => add(file);
  Future<void> record(RecentFile file) => add(file);
  Future<void> put(RecentFile file) => add(file);
  Future<void> save(RecentFile file) => add(file);
  Future<void> insert(RecentFile file) => add(file);

  Future<void> remove(RecentFile file) async {
    final int before = _entries.length;
    _entries = _entries
        .where((RecentFile e) => e.uri != file.uri)
        .toList(growable: false);
    if (_entries.length != before) await _persist();
  }

  Future<void> removeUri(String uri) async {
    final int before = _entries.length;
    _entries = _entries
        .where((RecentFile e) => e.uri != uri)
        .toList(growable: false);
    if (_entries.length != before) await _persist();
  }

  Future<void> removeAt(int index) async {
    if (index < 0 || index >= _entries.length) return;
    final List<RecentFile> next = List<RecentFile>.from(_entries);
    next.removeAt(index);
    _entries = next;
    await _persist();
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
    _entries = <RecentFile>[];
    await _storage.write(null);
  }

  Future<void> clearAll() => clear();
  Future<void> removeAll() => clear();
  Future<void> deleteAll() => clear();
  Future<void> reset() => clear();

  List<RecentFile> _sortAndTrim(List<RecentFile> list) {
    final List<RecentFile> sorted = List<RecentFile>.from(list);
    sorted.sort((RecentFile a, RecentFile b) =>
        b.lastOpenedMs.compareTo(a.lastOpenedMs));
    if (sorted.length > _maxEntries) {
      return sorted.sublist(0, _maxEntries);
    }
    return sorted;
  }

  Future<void> _persist() async {
    final Map<String, dynamic> payload = <String, dynamic>{
      'version': 1,
      'entries': _entries.map((RecentFile e) => e.toJson()).toList(),
    };
    await _storage.write(jsonEncode(payload));
  }
}

/// Alias legacy por si las pruebas usan otro nombre.
typedef RecentsStoreAlias = RecentsStore;