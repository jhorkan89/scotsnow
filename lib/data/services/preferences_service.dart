import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/hill_forecast.dart';
import '../../domain/models/travel_origin.dart';
import '../../domain/use_cases/custom_alert_evaluator.dart';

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
  static const String _offlinePackTimeKey = 'offline_pack_time_v1';
  static const String _offlinePackTilesKey = 'offline_pack_tiles_v1';
  static const String _originPostcodeKey = 'origin_postcode';
  static const String _originLatKey = 'origin_postcode_lat';
  static const String _originLonKey = 'origin_postcode_lon';
  static const String _onboardingDoneKey = 'has_completed_onboarding';
  static const String _routeCacheKey = 'route_estimates_cache_v1';
  static const String _quietHoursKey = 'alerts_quiet_hours_enabled';
  static const String _travelModeKey = 'travel_mode_pref';
  static const String _globalAlertsKey = 'alerts_global_enabled';
  static const String _defaultMinSnowKey = 'default_alert_min_snow_cm';
  static const String _defaultMaxGustKey = 'default_alert_max_gust_mph';
  static const String _watchedWeekendsKey = 'watched_weekends_v1';
  static const String _customHillOrderKey = 'custom_hill_order_v1';
  static const String _trailsModeKey = 'trails_mode_enabled';
  static const String _trailsGpxRoutesKey = 'trails_imported_gpx_v1';
  static const String _trailsPlansKey = 'trails_plans_v1';
  static const String _trailsBriefingPrefix = 'trail_briefing_';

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

  bool getHasCompletedOnboarding() => _prefs.getBool(_onboardingDoneKey) ?? false;

  Future<void> setHasCompletedOnboarding(bool value) async {
    await _prefs.setBool(_onboardingDoneKey, value);
  }

  TravelOrigin? getOriginPostcode() {
    final postcode = _prefs.getString(_originPostcodeKey);
    final lat = _prefs.getDouble(_originLatKey);
    final lon = _prefs.getDouble(_originLonKey);
    if (postcode == null || postcode.isEmpty || lat == null || lon == null) {
      return null;
    }
    return TravelOrigin(postcode: postcode, latitude: lat, longitude: lon);
  }

  Future<void> saveOriginPostcode(TravelOrigin? origin) async {
    if (origin == null) {
      await _prefs.remove(_originPostcodeKey);
      await _prefs.remove(_originLatKey);
      await _prefs.remove(_originLonKey);
      return;
    }
    await _prefs.setString(_originPostcodeKey, origin.postcode);
    await _prefs.setDouble(_originLatKey, origin.latitude);
    await _prefs.setDouble(_originLonKey, origin.longitude);
  }

  Map<String, RouteEstimate>? getCachedRoutes(String postcode) {
    final raw = _prefs.getString(_routeCacheKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final entry = decoded[postcode];
      if (entry is! Map<String, dynamic>) return null;
      final out = <String, RouteEstimate>{};
      for (final item in entry.entries) {
        if (item.value is Map<String, dynamic>) {
          final parsed =
              RouteEstimate.fromJson(item.value as Map<String, dynamic>);
          if (parsed != null) {
            out[item.key] = parsed;
          }
        }
      }
      return out.isEmpty ? null : out;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveCachedRoutes(
    String postcode,
    Map<String, RouteEstimate> routes,
  ) async {
    Map<String, dynamic> all = {};
    final raw = _prefs.getString(_routeCacheKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          all = decoded;
        }
      } catch (_) {}
    }
    all[postcode] = {
      for (final e in routes.entries) e.key: e.value.toJson(),
    };
    await _prefs.setString(_routeCacheKey, jsonEncode(all));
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

  bool getQuietHoursEnabled() => _prefs.getBool(_quietHoursKey) ?? true;

  Future<void> setQuietHoursEnabled(bool value) async {
    await _prefs.setBool(_quietHoursKey, value);
  }

  CustomHillAlertRule getCustomAlertRule(String hillId) {
    final raw = _prefs.getString('custom_alert_rule_$hillId');
    if (raw == null || raw.isEmpty) return const CustomHillAlertRule();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return CustomHillAlertRule.fromJson(decoded);
      }
    } catch (_) {}
    return const CustomHillAlertRule();
  }

  Future<void> setCustomAlertRule(
    String hillId,
    CustomHillAlertRule rule,
  ) async {
    await _prefs.setString(
      'custom_alert_rule_$hillId',
      jsonEncode(rule.toJson()),
    );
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

  Future<void> saveOfflinePackStatus({
    required DateTime savedAt,
    required int tileCount,
  }) async {
    await _prefs.setString(_offlinePackTimeKey, savedAt.toIso8601String());
    await _prefs.setInt(_offlinePackTilesKey, tileCount);
  }

  String getTravelMode() => _prefs.getString(_travelModeKey) ?? 'driving';

  Future<void> setTravelMode(String mode) async {
    await _prefs.setString(_travelModeKey, mode);
  }

  bool getGlobalAlertsEnabled() => _prefs.getBool(_globalAlertsKey) ?? true;

  Future<void> setGlobalAlertsEnabled(bool value) async {
    await _prefs.setBool(_globalAlertsKey, value);
  }

  int getDefaultMinSnowCm() => _prefs.getInt(_defaultMinSnowKey) ?? 10;

  Future<void> setDefaultMinSnowCm(int cm) async {
    await _prefs.setInt(_defaultMinSnowKey, cm);
  }

  int getDefaultMaxGustMph() => _prefs.getInt(_defaultMaxGustKey) ?? 40;

  Future<void> setDefaultMaxGustMph(int mph) async {
    await _prefs.setInt(_defaultMaxGustKey, mph);
  }

  String? getWatchedWeekendsJson() => _prefs.getString(_watchedWeekendsKey);

  Future<void> saveWatchedWeekendsJson(String rawJson) async {
    await _prefs.setString(_watchedWeekendsKey, rawJson);
  }

  List<String> getCustomHillOrder() =>
      _prefs.getStringList(_customHillOrderKey) ?? const [];

  Future<void> setCustomHillOrder(List<String> ids) async {
    await _prefs.setStringList(_customHillOrderKey, ids);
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

  // --- Trails Mode (Beta) Persistence ---

  bool getTrailsModeEnabled() => _prefs.getBool(_trailsModeKey) ?? false;

  Future<void> setTrailsModeEnabled(bool enabled) async {
    await _prefs.setBool(_trailsModeKey, enabled);
  }

  String? getImportedGpxRoutesJson() => _prefs.getString(_trailsGpxRoutesKey);

  Future<void> saveImportedGpxRoutesJson(String rawJson) async {
    try {
      await _prefs.setString(_trailsGpxRoutesKey, rawJson);
    } catch (_) {}
  }

  String? getTrailPlansJson() => _prefs.getString(_trailsPlansKey);

  Future<void> saveTrailPlansJson(String rawJson) async {
    try {
      await _prefs.setString(_trailsPlansKey, rawJson);
    } catch (_) {}
  }

  String? getTrailBriefingJson(String trailId) =>
      _prefs.getString('$_trailsBriefingPrefix$trailId');

  Future<void> saveTrailBriefingJson(String trailId, String rawJson) async {
    try {
      await _prefs.setString('$_trailsBriefingPrefix$trailId', rawJson);
    } catch (_) {}
  }
}
