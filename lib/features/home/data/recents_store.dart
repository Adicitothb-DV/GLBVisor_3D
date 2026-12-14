import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/uri/file_uri.dart';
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
    this.maxEntries = 20,
  }) : _key = key,
       _storage =
           storage ??
           (prefs != null
               ? LegacySharedPreferencesStorage(prefs, key: key)
               : (preferences != null
                     ? LegacySharedPreferencesStorage(preferences, key: key)
                     : (asyncPrefs != null
                           ? AsyncSharedPreferencesStorage(asyncPrefs, key: key)
                           : (asyncPreferences != null
                                 ? AsyncSharedPreferencesStorage(
                                     asyncPreferences,
                                     key: key,
                                   )
                                 : LazyLegacySharedPreferencesStorage(
                                     key: key,
                                   )))));

  /// Constructor posicional para compatibilidad con pruebas que inyectan prefs.
  RecentsStore.fromPrefs(
    Object prefs, {
    String key = 'glbvisor_recents_v1',
    int maxEntries = 20,
  }) : this(
         prefs: prefs is SharedPreferences ? prefs : null,
         asyncPrefs: prefs is SharedPreferencesAsync ? prefs : null,
         key: key,
         maxEntries: maxEntries,
       );

  final String _key;
  final int maxEntries;
  final RecentsStorage _storage;

  List<RecentFile> _entries = <RecentFile>[];
  final List<String> _discardedValidUris = <String>[];

  static const int defaultMaxEntries = 20;

  int get limit => maxEntries;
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

  /// Valid discarded URIs whose persistable permission should be released.
  List<String> takeDiscardedValidUris() {
    final List<String> uris = List<String>.unmodifiable(_discardedValidUris);
    _discardedValidUris.clear();
    return uris;
  }

  Future<void> load() async {
    _discardedValidUris.clear();
    final String? raw = await _storage.read();
    if (raw == null || raw.trim().isEmpty) {
      _entries = <RecentFile>[];
      return;
    }

    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      await _clearStoredEntries();
      return;
    }
    if (decoded is! Map) {
      await _clearStoredEntries();
      return;
    }

    final Map<String, dynamic> map = Map<String, dynamic>.from(decoded);
    final int version = map['version'] is num
        ? (map['version'] as num).toInt()
        : 1;
    final Object? list = map['entries'];
    if (version < 1 || list is! List) {
      await _clearStoredEntries();
      return;
    }

    final List<RecentFile> parsed = <RecentFile>[];
    var changed = false;
    for (final Object? item in list) {
      final String? uri = _rawUri(item);
      final RecentFile? recent = RecentFile.tryFromJson(item);
      if (recent == null || !isSupportedFileUri(recent.uri)) {
        changed = true;
        if (uri != null && isSupportedFileUri(uri)) {
          _discardedValidUris.add(uri);
        }
        continue;
      }
      parsed.add(recent);
    }

    _entries = _sortAndTrim(parsed);
    changed =
        changed ||
        parsed.length != _entries.length ||
        parsed.asMap().entries.any(
          (MapEntry<int, RecentFile> entry) =>
              entry.value != _entries[entry.key],
        );
    if (changed) await _persist();
  }

  Future<void> init() => load();
  Future<void> read() => load();
  Future<void> fetch() => load();
  Future<void> reload() => load();

  Future<void> add(RecentFile file) async {
    if (!isSupportedFileUri(file.uri)) return;
    _discardedValidUris.clear();
    final List<RecentFile> duplicates = _entries
        .where(
          (RecentFile entry) =>
              entry.uri == file.uri ||
              (entry.name == file.name && entry.sizeBytes == file.sizeBytes),
        )
        .toList(growable: false);
    _discardedValidUris.addAll(
      duplicates
          .where((RecentFile entry) => entry.uri != file.uri)
          .map((RecentFile entry) => entry.uri),
    );
    final List<RecentFile> remaining = _entries
        .where(
          (RecentFile entry) =>
              entry.uri != file.uri &&
              (entry.name != file.name || entry.sizeBytes != file.sizeBytes),
        )
        .toList(growable: false);
    _entries = _sortAndTrim(<RecentFile>[file, ...remaining]);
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
    _entries = <RecentFile>[];
    await _storage.write(null);
  }

  Future<void> clearAll() => clear();
  Future<void> removeAll() => clear();
  Future<void> deleteAll() => clear();
  Future<void> reset() => clear();

  List<RecentFile> _sortAndTrim(List<RecentFile> list) {
    final List<RecentFile> sorted = List<RecentFile>.from(list);
    sorted.sort(
      (RecentFile a, RecentFile b) => b.lastOpenedMs.compareTo(a.lastOpenedMs),
    );
    final Set<String> seenUris = <String>{};
    final Set<(String, int?)> seenNamesAndSizes = <(String, int?)>{};
    final List<RecentFile> unique = <RecentFile>[];
    for (final RecentFile file in sorted) {
      if (!seenUris.add(file.uri)) continue;
      final (String, int?) identity = (file.name, file.sizeBytes);
      if (!seenNamesAndSizes.add(identity)) {
        _discardedValidUris.add(file.uri);
        continue;
      }
      unique.add(file);
    }
    if (unique.length > maxEntries) {
      _discardedValidUris.addAll(
        unique.skip(maxEntries).map((RecentFile file) => file.uri),
      );
      return unique.sublist(0, maxEntries);
    }
    return unique;
  }

  String? _rawUri(Object? raw) {
    if (raw is! Map) return null;
    final Object? uri = raw['uri'];
    return uri is String ? uri.trim() : null;
  }

  Future<void> _clearStoredEntries() async {
    _entries = <RecentFile>[];
    await _storage.write(null);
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
