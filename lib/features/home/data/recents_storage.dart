import 'package:shared_preferences/shared_preferences.dart';

/// Almacenamiento minimo para recientes: leer y escribir un JSON string.
abstract class RecentsStorage {
  Future<String?> read();
  Future<void> write(String? value);
}

/// Almacenamiento en memoria, util para pruebas y fallback.
class InMemoryRecentsStorage implements RecentsStorage {
  String? _value;
  @override
  Future<String?> read() async => _value;
  @override
  Future<void> write(String? value) async {
    _value = value;
  }
}

/// Adaptador sobre SharedPreferences (API clasica).
class LegacySharedPreferencesStorage implements RecentsStorage {
  LegacySharedPreferencesStorage(this.prefs, {this.key = 'glbvisor_recents_v1'});

  final SharedPreferences prefs;
  final String key;

  @override
  Future<String?> read() async => prefs.getString(key);

  @override
  Future<void> write(String? value) async {
    if (value == null) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, value);
    }
  }
}

/// Adaptador sobre SharedPreferencesAsync (API nueva).
class AsyncSharedPreferencesStorage implements RecentsStorage {
  AsyncSharedPreferencesStorage(this.prefs, {this.key = 'glbvisor_recents_v1'});

  final SharedPreferencesAsync prefs;
  final String key;

  @override
  Future<String?> read() async => prefs.getString(key);

  @override
  Future<void> write(String? value) async {
    if (value == null) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, value);
    }
  }
}

/// Almacenamiento perezoso sobre SharedPreferences clasicas.
class LazyLegacySharedPreferencesStorage implements RecentsStorage {
  LazyLegacySharedPreferencesStorage({this.key = 'glbvisor_recents_v1'});

  final String key;
  SharedPreferences? _prefs;

  Future<SharedPreferences> _instance() async {
    _prefs ??= await SharedPreferences.getInstance();
    return _prefs!;
  }

  @override
  Future<String?> read() async => (await _instance()).getString(key);

  @override
  Future<void> write(String? value) async {
    final SharedPreferences prefs = await _instance();
    if (value == null) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, value);
    }
  }
}