import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show Color, ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/app_theme_pack.dart';

class AppSettings extends ChangeNotifier {
  AppSettings({SharedPreferences? preferences})
    : this._internal(preferences);

  AppSettings._internal(this._preferences);

  static final AppSettings instance = AppSettings();

  static const String themePackKey = 'glbvisor_theme_pack_v1';
  static const String themeModeKey = 'glbvisor_theme_mode_v1';
  static const String accentColorKey = 'glbvisor_accent_color_v1';
  static const String reduceMotionKey = 'glbvisor_reduce_motion_v1';
  static const String hapticsKey = 'glbvisor_haptics_v1';
  static const String autoRotateKey = 'glbvisor_auto_rotate_on_open_v1';
  static const String boundsKey = 'glbvisor_bounds_on_open_v1';
  static const String measurementUnitKey = 'glbvisor_measure_unit_v1';
  static const String invertZoomKey = 'glbvisor_invert_zoom_v1';
  static const String invertVerticalRotationKey =
      'glbvisor_invert_vertical_rotation_v1';
  static const String rotationSensitivityKey =
      'glbvisor_rotation_sensitivity_v1';
  static const String focalZoomKey = 'glbvisor_focal_zoom_v1';
  static const String msaaKey = 'glbvisor_msaa_v1';
  static const String qualityKey = 'glbvisor_quality_preset_v1';
  static const String heavyModelWarningKey =
      'glbvisor_heavy_model_warning_v1';
  static const String viewerBackgroundKey = 'glbvisor_scene_background_v1';
  static const String developerToolsKey = 'glbvisor_developer_tools_v1';

  static const List<Color> accentChoices = <Color>[
    Color(0xFFE95420),
    Color(0xFF176B87),
    Color(0xFF3D782E),
    Color(0xFF8A315D),
    Color(0xFF6B4E9B),
    Color(0xFFB05D18),
    Color(0xFF202020),
    Color(0xFFEF5678),
  ];

  SharedPreferences? _preferences;
  bool _loaded = false;
  int _resetRevision = 0;
  String _themePackId = 'original';
  ThemeMode _themeMode = ThemeMode.system;
  int? _accentArgb;
  bool _reduceMotion = false;
  bool _hapticsEnabled = true;
  bool _autoRotateOnOpen = false;
  bool _showBoundsOnOpen = false;
  String _measurementUnit = 'm';
  bool _invertZoom = false;
  bool _invertVerticalRotation = false;
  double _rotationSensitivity = 1;
  bool _zoomToFocalPoint = true;
  bool _msaaEnabled = true;
  String _qualityPreset = 'auto';
  bool _heavyModelWarningEnabled = true;
  String _viewerBackground = 'theme';
  bool _developerToolsEnabled = false;

  bool get isLoaded => _loaded;
  int get resetRevision => _resetRevision;
  AppThemePack get themePack => AppThemePack.byId(_themePackId);
  String get themePackId => _themePackId;
  ThemeMode get themeMode => themePack.darkOnly ? ThemeMode.dark : _themeMode;
  Color? get accentColor => _accentArgb == null ? null : Color(_accentArgb!);
  bool get reduceMotion => _reduceMotion;
  bool get hapticsEnabled => _hapticsEnabled;
  bool get autoRotateOnOpen => _autoRotateOnOpen;
  bool get showBoundsOnOpen => _showBoundsOnOpen;
  String get measurementUnit => _measurementUnit;
  bool get invertZoom => _invertZoom;
  bool get invertVerticalRotation => _invertVerticalRotation;
  double get rotationSensitivity => _rotationSensitivity;
  bool get zoomToFocalPoint => _zoomToFocalPoint;
  bool get msaaEnabled => _msaaEnabled;
  String get qualityPreset => _qualityPreset;
  bool get heavyModelWarningEnabled => _heavyModelWarningEnabled;
  String get viewerBackground => _viewerBackground;
  bool get developerToolsEnabled => _developerToolsEnabled;

  Future<void> load() async {
    if (_loaded) return;
    try {
      _preferences ??= await SharedPreferences.getInstance();
      final SharedPreferences preferences = _preferences!;
      final String? storedPack = _string(preferences, themePackKey);
      if (AppThemePack.values.any((AppThemePack pack) => pack.id == storedPack)) {
        _themePackId = storedPack!;
      }
      _themeMode = switch (_string(preferences, themeModeKey)) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
      final int? accentArgb = _int(preferences, accentColorKey);
      _accentArgb = accentArgb != null &&
              accentArgb >= 0 &&
              accentArgb <= 0xFFFFFFFF
          ? accentArgb
          : null;
      _reduceMotion = _bool(preferences, reduceMotionKey) ?? false;
      _hapticsEnabled = _bool(preferences, hapticsKey) ?? true;
      _autoRotateOnOpen = _bool(preferences, autoRotateKey) ?? false;
      _showBoundsOnOpen = _bool(preferences, boundsKey) ?? false;
      final String? unit = _string(preferences, measurementUnitKey);
      _measurementUnit = const <String>{'m', 'cm', 'mm'}.contains(unit)
          ? unit!
          : 'm';
      _invertZoom = _bool(preferences, invertZoomKey) ?? false;
      _invertVerticalRotation =
          _bool(preferences, invertVerticalRotationKey) ?? false;
      final double? sensitivity = _double(preferences, rotationSensitivityKey);
      _rotationSensitivity = sensitivity != null &&
              sensitivity.isFinite &&
              sensitivity >= 0.25 &&
              sensitivity <= 2
          ? sensitivity
          : 1;
      _zoomToFocalPoint = _bool(preferences, focalZoomKey) ?? true;
      _msaaEnabled = _bool(preferences, msaaKey) ?? true;
      final String? quality = _string(preferences, qualityKey);
      _qualityPreset = const <String>{'auto', 'high', 'saving'}.contains(quality)
          ? quality!
          : 'auto';
      _heavyModelWarningEnabled =
          _bool(preferences, heavyModelWarningKey) ?? true;
      final String? background = _string(preferences, viewerBackgroundKey);
      _viewerBackground = const <String>{
        'theme',
        'white',
        'light_gray',
        'dark_gray',
        'soft_black',
        'blue_gray',
        'sand',
      }.contains(background)
          ? background!
          : 'theme';
      _developerToolsEnabled = _bool(preferences, developerToolsKey) ?? false;
    } catch (_) {
      _resetToDefaults();
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> setThemePack(String id) async {
    final AppThemePack pack = AppThemePack.byId(id);
    if (_themePackId == pack.id) return;
    _themePackId = pack.id;
    notifyListeners();
    await _save(themePackKey, _themePackId);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (themePack.darkOnly || _themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
    await _save(themeModeKey, switch (mode) {
      ThemeMode.system => 'system',
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
    });
  }

  Future<void> setAccentColor(Color? color) async {
    if (_accentArgb == color?.toARGB32()) return;
    _accentArgb = color?.toARGB32();
    notifyListeners();
    await _save(accentColorKey, _accentArgb);
  }

  Future<void> setReduceMotion(bool value) =>
      _setBool(reduceMotionKey, value, (bool next) => _reduceMotion = next);

  Future<void> setHapticsEnabled(bool value) =>
      _setBool(hapticsKey, value, (bool next) => _hapticsEnabled = next);

  Future<void> setAutoRotateOnOpen(bool value) => _setBool(
    autoRotateKey,
    value,
    (bool next) => _autoRotateOnOpen = next,
  );

  Future<void> setShowBoundsOnOpen(bool value) =>
      _setBool(boundsKey, value, (bool next) => _showBoundsOnOpen = next);

  Future<void> setMeasurementUnit(String value) async {
    if (!const <String>{'m', 'cm', 'mm'}.contains(value) ||
        _measurementUnit == value) {
      return;
    }
    _measurementUnit = value;
    notifyListeners();
    await _save(measurementUnitKey, value);
  }

  Future<void> setInvertZoom(bool value) =>
      _setBool(invertZoomKey, value, (bool next) => _invertZoom = next);

  Future<void> setInvertVerticalRotation(bool value) => _setBool(
    invertVerticalRotationKey,
    value,
    (bool next) => _invertVerticalRotation = next,
  );

  Future<void> setRotationSensitivity(double value) async {
    if (!value.isFinite || value < 0.25 || value > 2 ||
        _rotationSensitivity == value) {
      return;
    }
    _rotationSensitivity = value;
    notifyListeners();
    await _save(rotationSensitivityKey, value);
  }

  Future<void> setZoomToFocalPoint(bool value) =>
      _setBool(focalZoomKey, value, (bool next) => _zoomToFocalPoint = next);

  Future<void> setMsaaEnabled(bool value) =>
      _setBool(msaaKey, value, (bool next) => _msaaEnabled = next);

  Future<void> setQualityPreset(String value) async {
    if (!const <String>{'auto', 'high', 'saving'}.contains(value) ||
        _qualityPreset == value) {
      return;
    }
    _qualityPreset = value;
    notifyListeners();
    await _save(qualityKey, value);
  }

  Future<void> setHeavyModelWarningEnabled(bool value) => _setBool(
    heavyModelWarningKey,
    value,
    (bool next) => _heavyModelWarningEnabled = next,
  );

  Future<void> setViewerBackground(String value) async {
    if (!const <String>{
          'theme',
          'white',
          'light_gray',
          'dark_gray',
          'soft_black',
          'blue_gray',
          'sand',
        }.contains(value) ||
        _viewerBackground == value) {
      return;
    }
    _viewerBackground = value;
    notifyListeners();
    await _save(viewerBackgroundKey, value);
  }

  Future<void> setDeveloperToolsEnabled(bool value) => _setBool(
    developerToolsKey,
    value,
    (bool next) => _developerToolsEnabled = next,
  );

  Future<void> reset() async {
    _resetToDefaults();
    final SharedPreferences preferences = await _prefs();
    for (final String key in <String>[
      themePackKey,
      themeModeKey,
      accentColorKey,
      reduceMotionKey,
      hapticsKey,
      autoRotateKey,
      boundsKey,
      invertZoomKey,
      invertVerticalRotationKey,
      rotationSensitivityKey,
      focalZoomKey,
      msaaKey,
      qualityKey,
      heavyModelWarningKey,
      viewerBackgroundKey,
      developerToolsKey,
      'glbvisor_scene_light_preset_v1',
      'glbvisor_scene_light_intensity_v1',
      'glbvisor_scene_light_rotation_v1',
    ]) {
      await preferences.remove(key);
    }
    await preferences.setString(measurementUnitKey, 'm');
    _resetRevision++;
    notifyListeners();
  }

  Future<void> _setBool(
    String key,
    bool value,
    void Function(bool) assign,
  ) async {
    assign(value);
    notifyListeners();
    await _save(key, value);
  }

  Future<SharedPreferences> _prefs() async {
    _preferences ??= await SharedPreferences.getInstance();
    return _preferences!;
  }

  Future<void> _save(String key, Object? value) async {
    try {
      final SharedPreferences preferences = await _prefs();
      if (value == null) {
        await preferences.remove(key);
      } else if (value is String) {
        await preferences.setString(key, value);
      } else if (value is bool) {
        await preferences.setBool(key, value);
      } else if (value is int) {
        await preferences.setInt(key, value);
      } else if (value is double) {
        await preferences.setDouble(key, value);
      }
    } catch (_) {
      // Preferences are best-effort; the in-memory setting remains active.
    }
  }

  void _resetToDefaults() {
    _themePackId = 'original';
    _themeMode = ThemeMode.system;
    _accentArgb = null;
    _reduceMotion = false;
    _hapticsEnabled = true;
    _autoRotateOnOpen = false;
    _showBoundsOnOpen = false;
    _measurementUnit = 'm';
    _invertZoom = false;
    _invertVerticalRotation = false;
    _rotationSensitivity = 1;
    _zoomToFocalPoint = true;
    _msaaEnabled = true;
    _qualityPreset = 'auto';
    _heavyModelWarningEnabled = true;
    _viewerBackground = 'theme';
    _developerToolsEnabled = false;
  }

  static Object? _read(SharedPreferences preferences, String key) {
    try {
      return preferences.get(key);
    } catch (_) {
      return null;
    }
  }

  static String? _string(SharedPreferences preferences, String key) {
    final Object? value = _read(preferences, key);
    return value is String ? value : null;
  }

  static bool? _bool(SharedPreferences preferences, String key) {
    final Object? value = _read(preferences, key);
    return value is bool ? value : null;
  }

  static int? _int(SharedPreferences preferences, String key) {
    final Object? value = _read(preferences, key);
    return value is int ? value : null;
  }

  static double? _double(SharedPreferences preferences, String key) {
    final Object? value = _read(preferences, key);
    if (value is double) return value;
    if (value is int) return value.toDouble();
    return null;
  }
}