import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import '../../domain/models/trail_models.dart';
import 'preferences_service.dart';
import 'web_proxy_helper.dart';

/// Batched multi-model (UKMO, ECMWF, GFS) Open-Meteo client for UK trails,
/// reusing ScotSnow's `WebProxyHelper` and storing compact parsed briefings
/// in `PreferencesService` (data-only offline cache; never bulk-caches map tiles).
class TrailWeatherService {
  TrailWeatherService({
    http.Client? client,
    this.preferencesService,
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final PreferencesService? preferencesService;

  static const String _hourlyVars =
      'temperature_2m,dew_point_2m,apparent_temperature,precipitation,rain,snowfall,wind_speed_10m,wind_gusts_10m,wind_direction_10m,freezing_level_height,weather_code';
  static const String _dailyVars = 'sunrise,sunset';
  static const String _models = 'ukmo_seamless,ecmwf_ifs025,gfs_seamless';

  /// Samples 8–10 evenly-spaced anchor coordinates along [points] (always
  /// including Start, High Point, and End).
  static List<TrailTrackPoint> sampleAnchors(
    TrailRoute route,
    List<TrailTrackPoint> points, {
    int targetCount = 9,
  }) {
    if (points.isEmpty) {
      return [
        TrailTrackPoint(
          lat: route.startPoint.lat,
          lon: route.startPoint.lon,
          eleM: route.stops.isNotEmpty ? route.stops.first.eleM.toDouble() : 50.0,
          cumulativeKm: 0.0,
        ),
        TrailTrackPoint(
          lat: route.endPoint.lat,
          lon: route.endPoint.lon,
          eleM: route.stops.isNotEmpty ? route.stops.last.eleM.toDouble() : 50.0,
          cumulativeKm: route.distanceKm,
        ),
      ];
    }
    if (points.length <= targetCount) {
      return points;
    }

    var highIdx = 0;
    for (var i = 1; i < points.length; i++) {
      if (points[i].eleM > points[highIdx].eleM) {
        highIdx = i;
      }
    }

    final indices = <int>{0, highIdx, points.length - 1};
    final step = (points.length - 1) / (targetCount - 1);
    for (var k = 1; k < targetCount - 1; k++) {
      indices.add((k * step).round().clamp(0, points.length - 1));
    }
    final sorted = indices.toList()..sort();
    return sorted.map((i) => points[i]).toList();
  }

  /// Builds a single batched Open-Meteo URI for [anchors].
  static Uri buildBatchUri(List<({double lat, double lon, int eleM})> anchors) {
    final lats = anchors.map((a) => a.lat.toStringAsFixed(4)).join(',');
    final lons = anchors.map((a) => a.lon.toStringAsFixed(4)).join(',');
    final elevs = anchors.map((a) => a.eleM.toString()).join(',');

    final raw = 'https://api.open-meteo.com/v1/forecast'
        '?latitude=$lats'
        '&longitude=$lons'
        '&elevation=$elevs'
        '&hourly=$_hourlyVars'
        '&daily=$_dailyVars'
        '&models=$_models'
        '&past_days=3'
        '&forecast_days=7'
        '&wind_speed_unit=mph'
        '&timezone=Europe%2FLondon';
    return Uri.parse(WebProxyHelper.resolveUrl(raw));
  }

  /// Fetches lightweight 2-anchor overview briefings for all [routes] in a single
  /// batched HTTP call for Tabs 1 & 2.
  Future<Map<String, TrailForecastBriefing>> fetchOverviewBatch(
    List<TrailRoute> routes, {
    DateTime? now,
  }) async {
    if (routes.isEmpty) return const {};

    final anchors = <({double lat, double lon, int eleM})>[];
    final meta = <({String trailId, double km, int eleM})>[];

    for (final r in routes) {
      final midLat = (r.startPoint.lat + r.endPoint.lat) * 0.5;
      final midLon = (r.startPoint.lon + r.endPoint.lon) * 0.5;
      final highStop = r.stops.isNotEmpty
          ? r.stops.reduce((a, b) => a.eleM >= b.eleM ? a : b)
          : null;
      final highLat = highStop?.lat ?? midLat;
      final highLon = highStop?.lon ?? midLon;

      anchors.add((lat: midLat, lon: midLon, eleM: (r.highPointM * 0.35).round()));
      meta.add((trailId: r.id, km: r.distanceKm * 0.5, eleM: (r.highPointM * 0.35).round()));

      anchors.add((lat: highLat, lon: highLon, eleM: r.highPointM));
      meta.add((trailId: r.id, km: highStop?.km ?? r.distanceKm * 0.5, eleM: r.highPointM));
    }

    final uri = buildBatchUri(anchors);
    final response = await _client.get(uri).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw Exception('Open-Meteo trails overview failed (${response.statusCode})');
    }

    final fetchedAt = now ?? DateTime.now();
    final list = decodeOpenMeteoPayload(response.body);
    final result = <String, TrailForecastBriefing>{};

    var cursor = 0;
    for (final r in routes) {
      if (cursor + 2 > list.length) break;
      final midSnap = parseAnchorJson(
        list[cursor],
        km: meta[cursor].km,
        lat: anchors[cursor].lat,
        lon: anchors[cursor].lon,
        eleM: meta[cursor].eleM,
        now: fetchedAt,
      );
      final highSnap = parseAnchorJson(
        list[cursor + 1],
        km: meta[cursor + 1].km,
        lat: anchors[cursor + 1].lat,
        lon: anchors[cursor + 1].lon,
        eleM: meta[cursor + 1].eleM,
        now: fetchedAt,
      );
      cursor += 2;
      final briefing = TrailForecastBriefing(
        trailId: r.id,
        fetchedAt: fetchedAt,
        anchors: [midSnap, highSnap],
        isOverviewOnly: true,
      );
      result[r.id] = briefing;
    }
    return result;
  }

  /// Fetches full 8–10 anchor briefing for a single [route] in one batched
  /// HTTP call and persists the compact summary offline.
  Future<TrailForecastBriefing> fetchRouteBriefing(
    TrailRoute route,
    List<TrailTrackPoint> points, {
    DateTime? now,
  }) async {
    final sampled = sampleAnchors(route, points, targetCount: 9);
    final coords = sampled
        .map((p) => (lat: p.lat, lon: p.lon, eleM: p.eleM.round()))
        .toList();

    final uri = buildBatchUri(coords);
    final response = await _client.get(uri).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw Exception('Open-Meteo route briefing failed (${response.statusCode})');
    }

    final fetchedAt = now ?? DateTime.now();
    final list = decodeOpenMeteoPayload(response.body);
    final anchors = <TrailAnchorSnapshot>[];
    final count = math.min(sampled.length, list.length);
    for (var i = 0; i < count; i++) {
      anchors.add(
        parseAnchorJson(
          list[i],
          km: sampled[i].cumulativeKm,
          lat: sampled[i].lat,
          lon: sampled[i].lon,
          eleM: sampled[i].eleM.round(),
          now: fetchedAt,
        ),
      );
    }

    final briefing = TrailForecastBriefing(
      trailId: route.id,
      fetchedAt: fetchedAt,
      anchors: anchors,
      isOverviewOnly: false,
    );
    await saveCachedBriefing(briefing);
    return briefing;
  }

  Future<void> saveCachedBriefing(TrailForecastBriefing briefing) async {
    final prefs = preferencesService;
    if (prefs == null) return;
    await prefs.saveTrailBriefingJson(
      briefing.trailId,
      jsonEncode(briefing.toJson()),
    );
  }

  TrailForecastBriefing? loadCachedBriefing(String trailId) {
    final raw = preferencesService?.getTrailBriefingJson(trailId);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return TrailForecastBriefing.fromJson(decoded);
      }
    } catch (_) {}
    return null;
  }

  /// Safely normalizes Open-Meteo's single-object `{...}` or multi-coordinate
  /// array `[{...}, {...}]` JSON payload.
  static List<Map<String, dynamic>> decodeOpenMeteoPayload(String body) {
    final decoded = jsonDecode(body);
    if (decoded is List) {
      return decoded.whereType<Map<String, dynamic>>().toList();
    }
    if (decoded is Map<String, dynamic>) {
      return [decoded];
    }
    throw const FormatException('Unexpected Open-Meteo JSON payload');
  }

  static TrailAnchorSnapshot parseAnchorJson(
    Map<String, dynamic> map, {
    required double km,
    required double lat,
    required double lon,
    required int eleM,
    required DateTime now,
  }) {
    final hourly = map['hourly'] as Map<String, dynamic>? ?? const {};
    final daily = map['daily'] as Map<String, dynamic>? ?? const {};
    final times = (hourly['time'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList();
    final parsedTimes = times.map(DateTime.tryParse).toList();

    final currentFloor = DateTime(now.year, now.month, now.day, now.hour);
    var currentIdx = 0;
    for (var i = 0; i < parsedTimes.length; i++) {
      final t = parsedTimes[i];
      if (t != null && !t.isBefore(currentFloor)) {
        currentIdx = i;
        break;
      }
    }

    double? pickModel(String varName, int idx) {
      return _numAt(hourly['${varName}_ukmo_seamless'], idx) ??
          _numAt(hourly['${varName}_ecmwf_ifs025'], idx) ??
          _numAt(hourly['${varName}_gfs_seamless'], idx);
    }

    final currentTemp = pickModel('temperature_2m', currentIdx) ?? 8.0;
    final currentDew = pickModel('dew_point_2m', currentIdx) ?? (currentTemp - 3.0);
    final currentFeels = pickModel('apparent_temperature', currentIdx) ?? currentTemp;
    final currentWind = pickModel('wind_speed_10m', currentIdx) ?? 10.0;
    final currentGust = pickModel('wind_gusts_10m', currentIdx) ?? currentWind * 1.4;
    final currentDir = pickModel('wind_direction_10m', currentIdx) ?? 235.0;
    final currentFreeze =
        _numAt(hourly['freezing_level_height_ukmo_seamless'], currentIdx) ??
            _numAt(hourly['freezing_level_height_gfs_seamless'], currentIdx);

    // Past 72h prior rain (`past_days=3`)
    var past72Rain = 0.0;
    final pastCutoff = currentFloor.subtract(const Duration(hours: 72));
    for (var i = 0; i < parsedTimes.length; i++) {
      final t = parsedTimes[i];
      if (t == null) continue;
      if (!t.isBefore(pastCutoff) && t.isBefore(currentFloor)) {
        past72Rain += _rainAt(hourly, 'ukmo_seamless', i) ??
            _rainAt(hourly, 'ecmwf_ifs025', i) ??
            _rainAt(hourly, 'gfs_seamless', i) ??
            0.0;
      }
    }

    // 24h / 72h / 7d rain totals per model + 72h snow
    double sumRain(String modelSuffix, int horizonHours) {
      var sum = 0.0;
      for (var i = 0; i < parsedTimes.length; i++) {
        final t = parsedTimes[i];
        if (t == null || t.isBefore(currentFloor)) continue;
        final diff = t.difference(currentFloor).inHours;
        if (diff >= 0 && diff < horizonHours) {
          sum += _rainAt(hourly, modelSuffix, i) ?? 0.0;
        }
      }
      return sum;
    }

    var snow72Cm = 0.0;
    for (var i = 0; i < parsedTimes.length; i++) {
      final t = parsedTimes[i];
      if (t == null || t.isBefore(currentFloor)) continue;
      if (t.difference(currentFloor).inHours < 72) {
        snow72Cm += pickModel('snowfall', i) ?? 0.0;
      }
    }

    // Build 7-day compact daily summaries
    final dailyTimes = (daily['time'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList();
    final sunrises = _extractDailyIsoList(daily, 'sunrise');
    final sunsets = _extractDailyIsoList(daily, 'sunset');

    final todayDate = DateTime(now.year, now.month, now.day);
    final dailyList = <TrailAnchorDayData>[];

    for (var dayOffset = 0; dayOffset < 7; dayOffset++) {
      final d = DateTime(todayDate.year, todayDate.month, todayDate.day + dayOffset);
      final iso =
          '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

      final dailyIdx = dailyTimes.indexOf(iso);
      final srIso = dailyIdx >= 0 && dailyIdx < sunrises.length ? sunrises[dailyIdx] : null;
      final ssIso = dailyIdx >= 0 && dailyIdx < sunsets.length ? sunsets[dailyIdx] : null;

      double? maxT;
      double? minT;
      double? c2T;
      double? c2F;
      double? c2W;
      double? c2G;
      double? c2D;
      var maxGust = 0.0;
      var windSum = 0.0;
      var windCount = 0;
      var dirSum = 0.0;
      var dirCount = 0;
      var dewSum = 0.0;
      var dewCount = 0;
      double? minFreeze;
      var ukmoR = 0.0;
      var ecmwfR = 0.0;
      var gfsR = 0.0;
      var snowC = 0.0;
      int? middayCode;

      for (var i = 0; i < parsedTimes.length; i++) {
        final t = parsedTimes[i];
        if (t == null || t.year != d.year || t.month != d.month || t.day != d.day) {
          continue;
        }
        final temp = pickModel('temperature_2m', i);
        if (temp != null) {
          if (maxT == null || temp > maxT) maxT = temp;
          if (minT == null || temp < minT) minT = temp;
        }
        ukmoR += _rainAt(hourly, 'ukmo_seamless', i) ?? 0.0;
        ecmwfR += _rainAt(hourly, 'ecmwf_ifs025', i) ?? 0.0;
        gfsR += _rainAt(hourly, 'gfs_seamless', i) ?? 0.0;
        snowC += pickModel('snowfall', i) ?? 0.0;

        if (t.hour == 2 || (c2T == null && t.hour >= 1 && t.hour <= 4)) {
          c2T = temp ?? c2T;
          c2F = pickModel('apparent_temperature', i) ?? c2F;
          c2W = pickModel('wind_speed_10m', i) ?? c2W;
          c2G = pickModel('wind_gusts_10m', i) ?? c2G;
          c2D = pickModel('dew_point_2m', i) ?? c2D;
        }

        if (t.hour >= 8 && t.hour <= 18) {
          final g = pickModel('wind_gusts_10m', i);
          if (g != null && g > maxGust) maxGust = g;
          final w = pickModel('wind_speed_10m', i);
          if (w != null) {
            windSum += w;
            windCount++;
          }
          final wd = pickModel('wind_direction_10m', i);
          if (wd != null) {
            dirSum += wd;
            dirCount++;
          }
          final dp = pickModel('dew_point_2m', i);
          if (dp != null) {
            dewSum += dp;
            dewCount++;
          }
          final fz = _numAt(hourly['freezing_level_height_ukmo_seamless'], i) ??
              _numAt(hourly['freezing_level_height_gfs_seamless'], i);
          if (fz != null && (minFreeze == null || fz < minFreeze)) {
            minFreeze = fz;
          }
          if (t.hour == 12 || middayCode == null) {
            middayCode = pickModel('weather_code', i)?.round();
          }
        }
      }

      dailyList.add(
        TrailAnchorDayData(
          dateIso: iso,
          sunriseIso: srIso,
          sunsetIso: ssIso,
          maxTempC: maxT ?? currentTemp,
          minTempC: minT ?? (currentTemp - 4.0),
          camp02TempC: c2T ?? minT ?? (currentTemp - 4.0),
          camp02FeelsLikeC: c2F ?? c2T ?? (currentTemp - 6.0),
          camp02WindMph: c2W ?? currentWind * 0.85,
          camp02GustMph: c2G ?? currentGust * 0.85,
          camp02DewPointC: c2D ?? currentDew,
          dayMaxGustMph: maxGust > 0 ? maxGust : currentGust,
          dayAvgWindMph: windCount > 0 ? windSum / windCount : currentWind,
          dayWindDirDeg: dirCount > 0 ? dirSum / dirCount : currentDir,
          dayDewPointC: dewCount > 0 ? dewSum / dewCount : currentDew,
          minFreezingLevelM: minFreeze ?? currentFreeze,
          ukmoRainMm: ukmoR,
          ecmwfRainMm: ecmwfR,
          gfsRainMm: gfsR,
          snowCm: snowC,
          weatherCode: middayCode,
        ),
      );
    }

    return TrailAnchorSnapshot(
      km: km,
      lat: lat,
      lon: lon,
      eleM: eleM,
      currentTempC: currentTemp,
      currentDewPointC: currentDew,
      currentFeelsLikeC: currentFeels,
      currentWindMph: currentWind,
      currentGustMph: currentGust,
      currentWindDirDeg: currentDir,
      currentFreezingLevelM: currentFreeze,
      past72hRainMm: past72Rain,
      rain24hUkmo: sumRain('ukmo_seamless', 24),
      rain24hEcmwf: sumRain('ecmwf_ifs025', 24),
      rain24hGfs: sumRain('gfs_seamless', 24),
      rain72hUkmo: sumRain('ukmo_seamless', 72),
      rain72hEcmwf: sumRain('ecmwf_ifs025', 72),
      rain72hGfs: sumRain('gfs_seamless', 72),
      rain7dUkmo: sumRain('ukmo_seamless', 168),
      rain7dEcmwf: sumRain('ecmwf_ifs025', 168),
      rain7dGfs: sumRain('gfs_seamless', 168),
      snow72hCm: snow72Cm,
      daily: dailyList,
    );
  }

  static List<String> _extractDailyIsoList(
    Map<String, dynamic> daily,
    String baseKey,
  ) {
    final direct = daily[baseKey];
    if (direct is List) return direct.map((e) => e.toString()).toList();
    for (final suffix in const [
      '_ukmo_seamless',
      '_ecmwf_ifs025',
      '_gfs_seamless',
    ]) {
      final candidate = daily['$baseKey$suffix'];
      if (candidate is List) {
        return candidate.map((e) => e.toString()).toList();
      }
    }
    return const [];
  }

  static double? _rainAt(
    Map<String, dynamic> hourly,
    String modelSuffix,
    int idx,
  ) {
    return _numAt(hourly['precipitation_$modelSuffix'], idx) ??
        _numAt(hourly['rain_$modelSuffix'], idx);
  }

  static double? _numAt(dynamic list, int idx) {
    if (list is! List || idx < 0 || idx >= list.length) return null;
    final val = list[idx];
    return val is num ? val.toDouble() : null;
  }
}
