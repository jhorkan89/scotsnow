import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/hill_forecast.dart';

/// Alert preferences stored locally per hill (triggers on-device background
/// weather alerts in v0.2.0 and binds to FCM topics in Phase 2).
class HillAlertPrefs {
  const HillAlertPrefs({
    this.towOpen = false,
    this.powder10cm = false,
    this.snowGate = false,
  });

  final bool towOpen;
  final bool powder10cm;
  final bool snowGate;

  bool get anyEnabled => towOpen || powder10cm || snowGate;

  HillAlertPrefs copyWith({
    bool? towOpen,
    bool? powder10cm,
    bool? snowGate,
  }) {
    return HillAlertPrefs(
      towOpen: towOpen ?? this.towOpen,
      powder10cm: powder10cm ?? this.powder10cm,
      snowGate: snowGate ?? this.snowGate,
    );
  }
}

/// Persists favourites, home hub, dark mode, alert flags, and offline caches.
class PreferencesService {
  PreferencesService(this._prefs);

  final SharedPreferences _prefs;

  static const String _favKey = 'favourite_hill_ids';
  static const String _hubKey = 'home_hub_name';
  static const String _darkKey = 'dark_mode';
  static const String _cacheBaseKey = 'om_cache_base_v1';
  static const String _cacheSummitKey = 'om_cache_summit_v1';
  static const String _cacheTimeKey = 'om_cache_time_v1';
  static const String _cacheTrendsKey = 'om_cache_trends_v1';
  static const String _rvCacheJsonKey = 'rv_cache_json_v1';
  static const String _rvCacheTimeKey = 'rv_cache_time_v1';
  static const String _offlinePackTimeKey = 'offline_pack_time_v1';
  static const String _offlinePackTilesKey = 'offline_pack_tiles_v1';

  static const List<String> defaultFavourites = [
    'glenshee',
    'cairngorm',
    'weardale',
    'yad_moss',
  ];

  List<String> getFavouriteIds() {
    return _prefs.getStringList(_favKey) ?? List<String>.from(defaultFavourites);
  }

  Future<void> setFavouriteIds(List<String> ids) async {
    await _prefs.setStringList(_favKey, ids);
  }

  String getHomeHubName() => _prefs.getString(_hubKey) ?? 'Newcastle';

  Future<void> setHomeHubName(String name) async {
    await _prefs.setString(_hubKey, name);
  }

  bool getDarkMode() => _prefs.getBool(_darkKey) ?? true;

  Future<void> setDarkMode(bool dark) async {
    await _prefs.setBool(_darkKey, dark);
  }

  HillAlertPrefs getHillAlerts(String hillId) {
    return HillAlertPrefs(
      towOpen: _prefs.getBool('alert_${hillId}_tow') ?? false,
      powder10cm: _prefs.getBool('alert_${hillId}_powder') ?? false,
      snowGate: _prefs.getBool('alert_${hillId}_gate') ?? false,
    );
  }

  Future<void> setHillAlerts(String hillId, HillAlertPrefs prefs) async {
    await _prefs.setBool('alert_${hillId}_tow', prefs.towOpen);
    await _prefs.setBool('alert_${hillId}_powder', prefs.powder10cm);
    await _prefs.setBool('alert_${hillId}_gate', prefs.snowGate);
  }

  ({
    String baseJson,
    String summitJson,
    DateTime fetchedAt,
    Map<String, RecentSnowTrend>? recentTrends,
  })? getCachedForecasts() {
    final base = _prefs.getString(_cacheBaseKey);
    final summit = _prefs.getString(_cacheSummitKey);
    final timeStr = _prefs.getString(_cacheTimeKey);
    if (base == null || summit == null || timeStr == null) return null;
    final fetchedAt = DateTime.tryParse(timeStr);
    if (fetchedAt == null) return null;
    return (
      baseJson: base,
      summitJson: summit,
      fetchedAt: fetchedAt,
      recentTrends: getCachedRecentTrends(),
    );
  }

  Map<String, RecentSnowTrend>? getCachedRecentTrends() {
    final raw = _prefs.getString(_cacheTrendsKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final out = <String, RecentSnowTrend>{};
      for (final entry in decoded.entries) {
        final value = entry.value;
        if (value is Map<String, dynamic>) {
          final parsed = RecentSnowTrend.fromJson(value);
          if (parsed != null) {
            out[entry.key] = parsed;
          }
        }
      }
      return out.isEmpty ? null : out;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveForecastCache({
    required String baseJson,
    required String summitJson,
    required DateTime fetchedAt,
    Map<String, RecentSnowTrend>? recentTrends,
  }) async {
    await _prefs.setString(_cacheBaseKey, baseJson);
    await _prefs.setString(_cacheSummitKey, summitJson);
    await _prefs.setString(_cacheTimeKey, fetchedAt.toIso8601String());
    if (recentTrends != null) {
      final map = <String, dynamic>{
        for (final e in recentTrends.entries) e.key: e.value.toJson(),
      };
      await _prefs.setString(_cacheTrendsKey, jsonEncode(map));
    }
  }

  ({String rawJson, DateTime fetchedAt})? getCachedRadarJson() {
    final raw = _prefs.getString(_rvCacheJsonKey);
    final timeStr = _prefs.getString(_rvCacheTimeKey);
    if (raw == null || timeStr == null) return null;
    final fetchedAt = DateTime.tryParse(timeStr);
    if (fetchedAt == null) return null;
    return (rawJson: raw, fetchedAt: fetchedAt);
  }

  Future<void> saveRadarCache({
    required String rawJson,
    required DateTime fetchedAt,
  }) async {
    await _prefs.setString(_rvCacheJsonKey, rawJson);
    await _prefs.setString(_rvCacheTimeKey, fetchedAt.toIso8601String());
  }

  ({DateTime savedAt, int tileCount})? getOfflinePackStatus() {
    final timeStr = _prefs.getString(_offlinePackTimeKey);
    if (timeStr == null) return null;
    final savedAt = DateTime.tryParse(timeStr);
    if (savedAt == null) return null;
    return (
      savedAt: savedAt,
      tileCount: _prefs.getInt(_offlinePackTilesKey) ?? 0,
    );
  }

  Future<void> saveOfflinePackStatus({
    required DateTime savedAt,
    required int tileCount,
  }) async {
    await _prefs.setString(_offlinePackTimeKey, savedAt.toIso8601String());
    await _prefs.setInt(_offlinePackTilesKey, tileCount);
  }
}
