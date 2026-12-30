import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import '../../domain/models/trail_models.dart';
import 'preferences_service.dart';
import 'web_proxy_helper.dart';

/// Unified Open-Meteo multi-model client for Trails Mode.
/// Quietly blends UKMO, ECMWF, and GFS into a single coherent forecast object
/// per route, surfacing only a subtle `isForecastUncertain` flag when model
/// spread is genuinely high. Stores compact parsed briefings in
/// `PreferencesService` (never raw hourly JSON blobs).
class TrailWeatherService {
  TrailWeatherService({
    http.Client? client,
    this.preferencesService,
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final PreferencesService? preferencesService;

  static const String _hourlyVars =
      'temperature_2m,dew_point_2m,apparent_temperature,precipitation,snowfall,wind_speed_10m,wind_gusts_10m,wind_direction_10m,freezing_level_height,weather_code';
  static const String _dailyVars = 'sunrise,sunset';
  static const String _models = 'ukmo_seamless,ecmwf_ifs025,gfs_seamless';
  static const List<String> _modelSuffixes = [
    'ukmo_seamless',
    'ecmwf_ifs025',
    'gfs_seamless',
  ];

  /// Samples 8–10 evenly-spaced anchor coordinates along [points].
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

  /// Fetches lightweight 2-anchor overview briefings for all [routes] in one
  /// batched HTTP call so Tab 1, Tab 2, and Tab 3 share the same forecast object.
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
      result[r.id] = TrailForecastBriefing(
        trailId: r.id,
        fetchedAt: fetchedAt,
        anchors: [midSnap, highSnap],
        isOverviewOnly: true,
      );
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

    double? blendModel(String varName, int idx) {
      var sum = 0.0;
      var count = 0;
      for (final suffix in _modelSuffixes) {
        final v = _numAt(hourly['${varName}_$suffix'], idx) ??
            (suffix == 'ukmo_seamless' ? _numAt(hourly[varName], idx) : null);
        if (v != null) {
          sum += v;
          count++;
        }
      }
      return count > 0 ? sum / count : null;
    }

    double? firstModel(String varName, int idx) {
      for (final suffix in _modelSuffixes) {
        final v = _numAt(hourly['${varName}_$suffix'], idx);
        if (v != null) return v;
      }
      return _numAt(hourly[varName], idx);
    }

    final currentTemp = blendModel('temperature_2m', currentIdx) ?? 8.0;
    final currentDew = blendModel('dew_point_2m', currentIdx) ?? (currentTemp - 3.0);
    final currentFeels = blendModel('apparent_temperature', currentIdx) ?? currentTemp;
    final currentWind = blendModel('wind_speed_10m', currentIdx) ?? 10.0;
    final currentGust = blendModel('wind_gusts_10m', currentIdx) ?? currentWind * 1.4;
    final currentDir = firstModel('wind_direction_10m', currentIdx) ?? 235.0;
    final currentFreeze =
        _numAt(hourly['freezing_level_height_ukmo_seamless'], currentIdx) ??
            _numAt(hourly['freezing_level_height_gfs_seamless'], currentIdx) ??
            _numAt(hourly['freezing_level_height'], currentIdx);
    final currentPrecip = blendModel('precipitation', currentIdx) ?? 0.0;
    final currentSnow = blendModel('snowfall', currentIdx) ?? 0.0;
    final currentCode = firstModel('weather_code', currentIdx)?.round();

    // Past 72h prior rain (`past_days=3`)
    var past72Rain = 0.0;
    final pastCutoff = currentFloor.subtract(const Duration(hours: 72));
    for (var i = 0; i < parsedTimes.length; i++) {
      final t = parsedTimes[i];
      if (t == null) continue;
      if (!t.isBefore(pastCutoff) && t.isBefore(currentFloor)) {
        past72Rain += blendModel('precipitation', i) ?? 0.0;
      }
    }

    // Blended 24h / 72h rain + per-model 72h spread check for Forecast Uncertain
    var next24Rain = 0.0;
    var next72Rain = 0.0;
    var snow72Cm = 0.0;
    final model72 = [0.0, 0.0, 0.0];
    final model72Count = [0, 0, 0];

    for (var i = 0; i < parsedTimes.length; i++) {
      final t = parsedTimes[i];
      if (t == null || t.isBefore(currentFloor)) continue;
      final diff = t.difference(currentFloor).inHours;
      if (diff >= 0 && diff < 24) {
        next24Rain += blendModel('precipitation', i) ?? 0.0;
      }
      if (diff >= 0 && diff < 72) {
        next72Rain += blendModel('precipitation', i) ?? 0.0;
        snow72Cm += blendModel('snowfall', i) ?? 0.0;
        for (var m = 0; m < _modelSuffixes.length; m++) {
          final v = _numAt(hourly['precipitation_${_modelSuffixes[m]}'], i);
          if (v != null) {
            model72[m] += v;
            model72Count[m]++;
          }
        }
      }
    }

    final activeTotals = <double>[
      for (var m = 0; m < 3; m++)
        if (model72Count[m] > 0) model72[m],
    ];
    final is72hUncertain = activeTotals.length >= 2 &&
        (activeTotals.reduce(math.max) - activeTotals.reduce(math.min)) >= 12.0;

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
      final nextDay = d.add(const Duration(days: 1));

      final dailyIdx = dailyTimes.indexOf(iso);
      final srIso = dailyIdx >= 0 && dailyIdx < sunrises.length ? sunrises[dailyIdx] : null;
      final ssIso = dailyIdx >= 0 && dailyIdx < sunsets.length ? sunsets[dailyIdx] : null;

      // Daytime strictly 09:00..17:00
      double? dayHighT;
      var dayTempSum = 0.0;
      var dayTempCount = 0;
      var maxGust = 0.0;
      var windSum = 0.0;
      var windCount = 0;
      var dirSum = 0.0;
      var dirCount = 0;
      var dewSum = 0.0;
      var dewCount = 0;
      double? minFreeze;
      var totalPrecip = 0.0;
      var maxPrecipRate = 0.0;
      var snowC = 0.0;
      int? middayCode;

      // Overnight camp low strictly 00:00..04:00 of the night following day d
      double? nightMinT;
      double? nightFeels;
      double? nightWind;
      double? nightGust;

      final dayModelRain = [0.0, 0.0, 0.0];
      final dayModelCount = [0, 0, 0];

      for (var i = 0; i < parsedTimes.length; i++) {
        final t = parsedTimes[i];
        if (t == null) continue;

        final isSameDay = t.year == d.year && t.month == d.month && t.day == d.day;
        final isFollowingNight = t.year == nextDay.year &&
            t.month == nextDay.month &&
            t.day == nextDay.day &&
            t.hour >= 0 &&
            t.hour <= 4;

        if (isFollowingNight) {
          final nt = blendModel('temperature_2m', i);
          if (nt != null && (nightMinT == null || nt < nightMinT)) {
            nightMinT = nt;
            nightFeels = blendModel('apparent_temperature', i) ?? nt;
            nightWind = blendModel('wind_speed_10m', i) ?? 8.0;
            nightGust = blendModel('wind_gusts_10m', i) ?? 14.0;
          }
        }

        if (!isSameDay) continue;

        final pr = blendModel('precipitation', i) ?? 0.0;
        totalPrecip += pr;
        if (pr > maxPrecipRate) maxPrecipRate = pr;
        snowC += blendModel('snowfall', i) ?? 0.0;
        for (var m = 0; m < _modelSuffixes.length; m++) {
          final v = _numAt(hourly['precipitation_${_modelSuffixes[m]}'], i);
          if (v != null) {
            dayModelRain[m] += v;
            dayModelCount[m]++;
          }
        }

        if (t.hour >= 9 && t.hour <= 17) {
          final temp = blendModel('temperature_2m', i);
          if (temp != null) {
            if (dayHighT == null || temp > dayHighT) dayHighT = temp;
            dayTempSum += temp;
            dayTempCount++;
          }
          final g = blendModel('wind_gusts_10m', i);
          if (g != null && g > maxGust) maxGust = g;
          final w = blendModel('wind_speed_10m', i);
          if (w != null) {
            windSum += w;
            windCount++;
          }
          final wd = firstModel('wind_direction_10m', i);
          if (wd != null) {
            dirSum += wd;
            dirCount++;
          }
          final dp = blendModel('dew_point_2m', i);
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
            middayCode = firstModel('weather_code', i)?.round();
          }
        }
      }

      final daySpreadList = <double>[
        for (var m = 0; m < 3; m++)
          if (dayModelCount[m] > 0) dayModelRain[m],
      ];
      final dayUncertain = daySpreadList.length >= 2 &&
          (daySpreadList.reduce(math.max) - daySpreadList.reduce(math.min)) >= 8.0;

      final dayMean = dayTempCount > 0 ? dayTempSum / dayTempCount : currentTemp;
      final resolvedNightMin = nightMinT ?? (dayMean - 4.0);

      dailyList.add(
        TrailAnchorDayData(
          dateIso: iso,
          sunriseIso: srIso,
          sunsetIso: ssIso,
          dayHighTempC: dayHighT ?? dayMean,
          dayMeanTempC: dayMean,
          camp02TempC: resolvedNightMin,
          camp02FeelsLikeC: nightFeels ?? (resolvedNightMin - 2.0),
          camp02WindMph: nightWind ?? currentWind * 0.8,
          camp02GustMph: nightGust ?? currentGust * 0.8,
          dayMaxGustMph: maxGust > 0 ? maxGust : currentGust,
          dayAvgWindMph: windCount > 0 ? windSum / windCount : currentWind,
          dayWindDirDeg: dirCount > 0 ? dirSum / dirCount : currentDir,
          dayDewPointC: dewCount > 0 ? dewSum / dewCount : currentDew,
          minFreezingLevelM: minFreeze ?? currentFreeze,
          precipMm: totalPrecip,
          maxPrecipRateMmH: maxPrecipRate,
          snowCm: snowC,
          weatherCode: middayCode ?? currentCode,
          isUncertain: dayUncertain,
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
      currentPrecipMmH: currentPrecip,
      currentSnowCmH: currentSnow,
      currentWeatherCode: currentCode,
      past72hRainMm: past72Rain,
      next24hRainMm: next24Rain,
      next72hRainMm: next72Rain,
      snow72hCm: snow72Cm,
      isForecastUncertain: is72hUncertain,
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

  static double? _numAt(dynamic list, int idx) {
    if (list is! List || idx < 0 || idx >= list.length) return null;
    final val = list[idx];
    return val is num ? val.toDouble() : null;
  }
}
