import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../domain/models/hill_forecast.dart';
import '../../domain/models/ski_hill.dart';

/// Request payload passed to the background isolate parser.
class OpenMeteoParsePayload {
  const OpenMeteoParsePayload({
    required this.baseJson,
    required this.summitJson,
    required this.hillIds,
    required this.fetchedAtIso,
  });

  final String baseJson;
  final String summitJson;
  final List<String> hillIds;
  final String fetchedAtIso;
}

/// Fetches Base & Summit multi-model (UKMO, ECMWF, GFS) 7-day forecasts for all
/// 14 hills in just 2 batched Open-Meteo requests.
class OpenMeteoService {
  OpenMeteoService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const String _baseHourlyVars =
      'temperature_2m,apparent_temperature,snowfall,snow_depth,wind_speed_10m,wind_gusts_10m,wind_direction_10m,freezing_level_height,weather_code,visibility,cloud_cover_low,cloud_cover,direct_radiation,diffuse_radiation,sunshine_duration';
  static const String _summitHourlyVars = '$_baseHourlyVars,rain';
  static const String _models = 'ukmo_seamless,ecmwf_ifs025,gfs_seamless';

  Future<({String baseJson, String summitJson})> fetchRawBatches(
    List<SkiHill> hills,
  ) async {
    final baseUri = _buildBatchUri(hills, useSummit: false);
    final summitUri = _buildBatchUri(hills, useSummit: true);

    final responses = await Future.wait([
      _client.get(baseUri).timeout(const Duration(seconds: 12)),
      _client.get(summitUri).timeout(const Duration(seconds: 12)),
    ]);

    if (responses[0].statusCode != 200) {
      throw Exception(
        'Open-Meteo base forecast failed (${responses[0].statusCode})',
      );
    }
    if (responses[1].statusCode != 200) {
      throw Exception(
        'Open-Meteo summit forecast failed (${responses[1].statusCode})',
      );
    }

    return (
      baseJson: responses[0].body,
      summitJson: responses[1].body,
    );
  }

  Future<Map<String, HillForecast>> parseBatches({
    required String baseJson,
    required String summitJson,
    required List<SkiHill> hills,
    required DateTime fetchedAt,
  }) {
    return compute(
      parseOpenMeteoBatches,
      OpenMeteoParsePayload(
        baseJson: baseJson,
        summitJson: summitJson,
        hillIds: hills.map((h) => h.id).toList(),
        fetchedAtIso: fetchedAt.toIso8601String(),
      ),
    );
  }

  Uri _buildBatchUri(List<SkiHill> hills, {required bool useSummit}) {
    final lats = hills.map((h) => h.latitude.toStringAsFixed(4)).join(',');
    final lons = hills.map((h) => h.longitude.toStringAsFixed(4)).join(',');
    final elevs = hills
        .map((h) => (useSummit ? h.summitElevationM : h.baseElevationM).toString())
        .join(',');

    final hourlyVars = useSummit ? _summitHourlyVars : _baseHourlyVars;

    return Uri.parse(
      'https://api.open-meteo.com/v1/forecast'
      '?latitude=$lats'
      '&longitude=$lons'
      '&elevation=$elevs'
      '&hourly=$hourlyVars'
      '&models=$_models'
      '&past_days=7'
      '&forecast_days=14'
      '&wind_speed_unit=mph'
      '&timezone=Europe%2FLondon',
    );
  }
}

/// Top-level isolate function to parse Open-Meteo batched JSON responses.
Map<String, HillForecast> parseOpenMeteoBatches(OpenMeteoParsePayload payload) {
  final dynamic decodedBase = jsonDecode(payload.baseJson);
  final dynamic decodedSummit = jsonDecode(payload.summitJson);
  final List<dynamic> baseList =
      decodedBase is List ? decodedBase : <dynamic>[decodedBase];
  final List<dynamic> summitList =
      decodedSummit is List ? decodedSummit : <dynamic>[decodedSummit];

  final fetchedAt = DateTime.tryParse(payload.fetchedAtIso) ?? DateTime.now();
  final result = <String, HillForecast>{};

  final count = math.min(
    payload.hillIds.length,
    math.min(baseList.length, summitList.length),
  );

  for (var i = 0; i < count; i++) {
    final hillId = payload.hillIds[i];
    final baseMap = baseList[i] as Map<String, dynamic>;
    final summitMap = summitList[i] as Map<String, dynamic>;
    final baseHourly = baseMap['hourly'] as Map<String, dynamic>? ?? const {};
    final summitHourly =
        summitMap['hourly'] as Map<String, dynamic>? ?? const {};

    final times = (summitHourly['time'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList();

    final utcOffsetSeconds = (summitMap['utc_offset_seconds'] as num?)?.toInt();
    final ukNow = _toUkWallClock(fetchedAt, utcOffsetSeconds: utcOffsetSeconds);
    final currentHourFloor = DateTime.utc(
      ukNow.year,
      ukNow.month,
      ukNow.day,
      ukNow.hour,
    );
    final todayUkDate = DateTime.utc(ukNow.year, ukNow.month, ukNow.day);
    final parsedTimes = times
        .map((t) => _parseHourlyToUkWallClock(t, utcOffsetSeconds: utcOffsetSeconds))
        .toList();

    final currentIndex = _findFirstAtOrAfter(parsedTimes, currentHourFloor);

    final baseSnapshot = _snapshotAt(baseHourly, currentIndex);
    final summitSnapshot = _snapshotAt(summitHourly, currentIndex);

    // Verified live: freezing_level_height_ukmo_seamless is populated ~58h,
    // ecmwf is null, gfs is 168h. Fall back from UKMO to GFS; keep null if missing.
    final freezingNow = _doubleAt(
          summitHourly['freezing_level_height_ukmo_seamless'],
          currentIndex,
        ) ??
        _doubleAt(
          summitHourly['freezing_level_height_gfs_seamless'],
          currentIndex,
        );

    // Verified live: snow_depth_ukmo_seamless is 100% null, and snow_depth is
    // returned in METRES (m), whereas snowfall is in CENTIMETRES (cm).
    final snowDepthM = _doubleAt(
          summitHourly['snow_depth_ecmwf_ifs025'],
          currentIndex,
        ) ??
        _doubleAt(
          summitHourly['snow_depth_gfs_seamless'],
          currentIndex,
        );

    final ukmoTotals = _computeModelTotals(
      modelId: 'ukmo',
      modelLabel: 'UK Met Office',
      snowSeries: summitHourly['snowfall_ukmo_seamless'] as List<dynamic>?,
      parsedTimes: parsedTimes,
      currentHourFloor: currentHourFloor,
      todayUkDate: todayUkDate,
      fallbackStartIndex: currentIndex,
    );
    final ecmwfTotals = _computeModelTotals(
      modelId: 'ecmwf',
      modelLabel: 'ECMWF',
      snowSeries: summitHourly['snowfall_ecmwf_ifs025'] as List<dynamic>?,
      parsedTimes: parsedTimes,
      currentHourFloor: currentHourFloor,
      todayUkDate: todayUkDate,
      fallbackStartIndex: currentIndex,
    );
    final gfsTotals = _computeModelTotals(
      modelId: 'gfs',
      modelLabel: 'NOAA GFS',
      snowSeries: summitHourly['snowfall_gfs_seamless'] as List<dynamic>?,
      parsedTimes: parsedTimes,
      currentHourFloor: currentHourFloor,
      todayUkDate: todayUkDate,
      fallbackStartIndex: currentIndex,
    );

    final daily14 = _computeDailySummaries(
      parsedTimes: parsedTimes,
      todayUkDate: todayUkDate,
      summitHourly: summitHourly,
    );
    final daily = daily14.length > 7 ? daily14.sublist(0, 7) : daily14;

    final hasPastWindow =
        parsedTimes.any((t) => t != null && t.isBefore(todayUkDate));
    final recentTrend = hasPastWindow
        ? _computeRecentSnowTrend(
            parsedTimes: parsedTimes,
            currentHourFloor: currentHourFloor,
            todayUkDate: todayUkDate,
            summitHourly: summitHourly,
            currentSummitTempC: summitSnapshot.tempC,
          )
        : null;

    final past48h = hasPastWindow
        ? _computePast48hSummary(
            parsedTimes: parsedTimes,
            currentHourFloor: currentHourFloor,
            summitHourly: summitHourly,
          )
        : null;

    final hasPrecipNext24h = _detectPrecipNext24h(
      parsedTimes: parsedTimes,
      currentHourFloor: currentHourFloor,
      summitHourly: summitHourly,
      baseHourly: baseHourly,
    );

    final next14dHourly = _extractForwardHours(
      parsedTimes: parsedTimes,
      currentHourFloor: currentHourFloor,
      fallbackStartIndex: currentIndex,
      baseHourly: baseHourly,
      summitHourly: summitHourly,
      maxHours: 336,
    );
    final next7dHourly = next14dHourly.length > 168
        ? next14dHourly.sublist(0, 168)
        : next14dHourly;
    final next24Hours = next14dHourly.length > 24
        ? next14dHourly.sublist(0, 24)
        : next14dHourly;
    final past7dHourly = hasPastWindow
        ? _extractPastHours(
            parsedTimes: parsedTimes,
            currentHourFloor: currentHourFloor,
            baseHourly: baseHourly,
            summitHourly: summitHourly,
          )
        : const <HourlyForecastPoint>[];

    result[hillId] = HillForecast(
      hillId: hillId,
      fetchedAt: fetchedAt,
      baseCurrent: baseSnapshot,
      summitCurrent: summitSnapshot,
      currentFreezingLevelM: freezingNow,
      modelSnowDepthCm: snowDepthM != null ? snowDepthM * 100.0 : null,
      models: [ukmoTotals, ecmwfTotals, gfsTotals],
      daily: daily,
      daily14: daily14,
      next24Hours: next24Hours,
      next7dHourly: next7dHourly,
      next14dHourly: next14dHourly,
      past7dHourly: past7dHourly,
      recentSnowTrend: recentTrend,
      past48h: past48h,
      hasPrecipNext24h: hasPrecipNext24h,
    );
  }

  return result;
}

Duration _ukOffsetForUtc(DateTime utc) {
  final year = utc.year;
  // Last Sunday of March at 01:00 UTC
  var marchEnd = DateTime.utc(year, 3, 31, 1);
  while (marchEnd.weekday != DateTime.sunday) {
    marchEnd = marchEnd.subtract(const Duration(days: 1));
  }
  // Last Sunday of October at 01:00 UTC
  var octEnd = DateTime.utc(year, 10, 31, 1);
  while (octEnd.weekday != DateTime.sunday) {
    octEnd = octEnd.subtract(const Duration(days: 1));
  }
  if (!utc.isBefore(marchEnd) && utc.isBefore(octEnd)) {
    return const Duration(hours: 1);
  }
  return Duration.zero;
}

DateTime _toUkWallClock(DateTime dt, {int? utcOffsetSeconds}) {
  final utc = dt.toUtc();
  final offset = utcOffsetSeconds != null
      ? Duration(seconds: utcOffsetSeconds)
      : _ukOffsetForUtc(utc);
  final shifted = utc.add(offset);
  return DateTime.utc(
    shifted.year,
    shifted.month,
    shifted.day,
    shifted.hour,
    shifted.minute,
    shifted.second,
  );
}

DateTime? _parseHourlyToUkWallClock(String raw, {int? utcOffsetSeconds}) {
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return null;
  final hasExplicitZone =
      raw.endsWith('Z') || RegExp(r'[+-]\d{2}:?\d{2}$').hasMatch(raw);
  if (hasExplicitZone) {
    return _toUkWallClock(parsed, utcOffsetSeconds: utcOffsetSeconds);
  }
  // Open-Meteo `timezone=Europe/London` timestamps are already UK local wall-clock.
  return DateTime.utc(
    parsed.year,
    parsed.month,
    parsed.day,
    parsed.hour,
    parsed.minute,
    parsed.second,
  );
}

int _findFirstAtOrAfter(List<DateTime?> parsedTimes, DateTime target) {
  if (parsedTimes.isEmpty) return 0;
  for (var i = 0; i < parsedTimes.length; i++) {
    final t = parsedTimes[i];
    if (t != null && !t.isBefore(target)) {
      return i;
    }
  }
  return parsedTimes.length - 1;
}

ElevationWeatherSnapshot _snapshotAt(
  Map<String, dynamic> hourly,
  int idx,
) {
  final temp = _doubleAt(hourly['temperature_2m_ukmo_seamless'], idx) ??
      _doubleAt(hourly['temperature_2m_ecmwf_ifs025'], idx) ??
      _doubleAt(hourly['temperature_2m_gfs_seamless'], idx);
  final feels = _doubleAt(hourly['apparent_temperature_ukmo_seamless'], idx) ??
      _doubleAt(hourly['apparent_temperature_ecmwf_ifs025'], idx) ??
      _doubleAt(hourly['apparent_temperature_gfs_seamless'], idx);
  final wind = _doubleAt(hourly['wind_speed_10m_ukmo_seamless'], idx) ??
      _doubleAt(hourly['wind_speed_10m_ecmwf_ifs025'], idx) ??
      _doubleAt(hourly['wind_speed_10m_gfs_seamless'], idx);
  final gust = _doubleAt(hourly['wind_gusts_10m_ukmo_seamless'], idx) ??
      _doubleAt(hourly['wind_gusts_10m_ecmwf_ifs025'], idx) ??
      _doubleAt(hourly['wind_gusts_10m_gfs_seamless'], idx);
  final code = (_doubleAt(hourly['weather_code_ukmo_seamless'], idx) ??
          _doubleAt(hourly['weather_code_ecmwf_ifs025'], idx) ??
          _doubleAt(hourly['weather_code_gfs_seamless'], idx))
      ?.round();
  final windDir = _doubleAt(hourly['wind_direction_10m_ukmo_seamless'], idx) ??
      _doubleAt(hourly['wind_direction_10m_ecmwf_ifs025'], idx) ??
      _doubleAt(hourly['wind_direction_10m_gfs_seamless'], idx);

  // Verified live: visibility_ecmwf_ifs025 is 100% null; fall back UKMO -> GFS.
  final visibilityM = _doubleAt(hourly['visibility_ukmo_seamless'], idx) ??
      _doubleAt(hourly['visibility_gfs_seamless'], idx) ??
      _doubleAt(hourly['visibility_ecmwf_ifs025'], idx);
  final cloudCoverLowPct =
      _doubleAt(hourly['cloud_cover_low_ukmo_seamless'], idx) ??
          _doubleAt(hourly['cloud_cover_low_ecmwf_ifs025'], idx) ??
          _doubleAt(hourly['cloud_cover_low_gfs_seamless'], idx);
  final cloudCoverPct = _doubleAt(hourly['cloud_cover_ukmo_seamless'], idx) ??
      _doubleAt(hourly['cloud_cover_ecmwf_ifs025'], idx) ??
      _doubleAt(hourly['cloud_cover_gfs_seamless'], idx);
  final directRad =
      _doubleAt(hourly['direct_radiation_ukmo_seamless'], idx) ??
          _doubleAt(hourly['direct_radiation_ecmwf_ifs025'], idx) ??
          _doubleAt(hourly['direct_radiation_gfs_seamless'], idx);
  final diffuseRad =
      _doubleAt(hourly['diffuse_radiation_ukmo_seamless'], idx) ??
          _doubleAt(hourly['diffuse_radiation_ecmwf_ifs025'], idx) ??
          _doubleAt(hourly['diffuse_radiation_gfs_seamless'], idx);
  final sunshineSec =
      _doubleAt(hourly['sunshine_duration_ukmo_seamless'], idx) ??
          _doubleAt(hourly['sunshine_duration_ecmwf_ifs025'], idx) ??
          _doubleAt(hourly['sunshine_duration_gfs_seamless'], idx);

  final visibilityTier = SummitVisibility.classify(
    visibilityM: visibilityM,
    cloudCoverLowPct: cloudCoverLowPct,
  );
  final lightState = MountainLightState.classify(
    directRadiationWm2: directRad,
    diffuseRadiationWm2: diffuseRad,
    sunshineDurationSec: sunshineSec,
    cloudCoverLowPct: cloudCoverLowPct,
    cloudCoverPct: cloudCoverPct,
    visibilityM: visibilityM,
    weatherCode: code,
  );

  return ElevationWeatherSnapshot(
    tempC: temp,
    feelsLikeC: feels,
    windMph: wind,
    gustMph: gust,
    weatherCode: code,
    windDirectionDeg: windDir,
    visibilityM: visibilityM,
    cloudCoverLowPct: cloudCoverLowPct,
    cloudCoverPct: cloudCoverPct,
    visibilityTier: visibilityTier,
    directRadiationWm2: directRad,
    diffuseRadiationWm2: diffuseRad,
    sunshineDurationSec: sunshineSec,
    lightState: lightState,
  );
}

ModelSnowTotals _computeModelTotals({
  required String modelId,
  required String modelLabel,
  required List<dynamic>? snowSeries,
  required List<DateTime?> parsedTimes,
  required DateTime currentHourFloor,
  required DateTime todayUkDate,
  required int fallbackStartIndex,
}) {
  var next24h = 0.0;
  var next72h = 0.0;
  var next7d = 0.0;
  final daily = List<double>.filled(7, 0.0);

  if (snowSeries != null) {
    final hasValidTimes = parsedTimes.any((t) => t != null);
    if (hasValidTimes) {
      for (var i = 0; i < snowSeries.length && i < parsedTimes.length; i++) {
        final t = parsedTimes[i];
        if (t == null) continue;
        final cm = (snowSeries[i] as num?)?.toDouble() ?? 0.0;

        if (!t.isBefore(currentHourFloor)) {
          final hoursAhead = t.difference(currentHourFloor).inHours;
          if (hoursAhead < 24) next24h += cm;
          if (hoursAhead < 72) next72h += cm;
          if (hoursAhead < 168) next7d += cm;
        }

        if (!t.isBefore(todayUkDate)) {
          final dayIdx =
              DateTime.utc(t.year, t.month, t.day).difference(todayUkDate).inDays;
          if (dayIdx >= 0 && dayIdx < 7) {
            daily[dayIdx] += cm;
          }
        }
      }
    } else {
      for (var i = fallbackStartIndex; i < snowSeries.length; i++) {
        final cm = (snowSeries[i] as num?)?.toDouble() ?? 0.0;
        final offset = i - fallbackStartIndex;
        if (offset < 24) next24h += cm;
        if (offset < 72) next72h += cm;
        if (offset < 168) next7d += cm;
      }
    }
  }

  return ModelSnowTotals(
    modelId: modelId,
    modelLabel: modelLabel,
    next24hCm: next24h,
    next72hCm: next72h,
    next7dCm: next7d,
    dailyCm: daily,
  );
}

List<DailyMountainSummary> _computeDailySummaries({
  required List<DateTime?> parsedTimes,
  required DateTime todayUkDate,
  required Map<String, dynamic> summitHourly,
}) {
  final ukmoSeries = summitHourly['snowfall_ukmo_seamless'] as List<dynamic>?;
  final ecmwfSeries = summitHourly['snowfall_ecmwf_ifs025'] as List<dynamic>?;
  final gfsSeries = summitHourly['snowfall_gfs_seamless'] as List<dynamic>?;

  final ukmoDaily = List<double>.filled(14, 0.0);
  final ecmwfDaily = List<double>.filled(14, 0.0);
  final gfsDaily = List<double>.filled(14, 0.0);

  for (var i = 0; i < parsedTimes.length; i++) {
    final t = parsedTimes[i];
    if (t == null || t.isBefore(todayUkDate)) continue;
    final dayIdx =
        DateTime.utc(t.year, t.month, t.day).difference(todayUkDate).inDays;
    if (dayIdx < 0 || dayIdx >= 14) continue;
    ukmoDaily[dayIdx] += _doubleAt(ukmoSeries, i) ?? 0.0;
    ecmwfDaily[dayIdx] += _doubleAt(ecmwfSeries, i) ?? 0.0;
    gfsDaily[dayIdx] += _doubleAt(gfsSeries, i) ?? 0.0;
  }

  final summaries = <DailyMountainSummary>[];
  for (var day = 0; day < 14; day++) {
    final date = DateTime.utc(
      todayUkDate.year,
      todayUkDate.month,
      todayUkDate.day + day,
    );

    double? minTemp;
    double? maxGust;
    double? amPeakGust;
    double? pmPeakGust;
    double? minFreeze;
    var freezeSum = 0.0;
    var freezeCount = 0;
    var visSum = 0.0;
    var visCount = 0;
    var lowCloudSum = 0.0;
    var lowCloudCount = 0;
    var totalCloudSum = 0.0;
    var totalCloudCount = 0;
    var directRadSum = 0.0;
    var directRadCount = 0;
    var diffuseRadSum = 0.0;
    var diffuseRadCount = 0;
    var sunshineSum = 0.0;
    var sunshineCount = 0;
    int? middayCode;
    int? maxCode;

    for (var i = 0; i < parsedTimes.length; i++) {
      final tStamp = parsedTimes[i];
      if (tStamp == null) continue;
      if (tStamp.year != date.year ||
          tStamp.month != date.month ||
          tStamp.day != date.day) {
        continue;
      }
      // Filter riding metrics to UK daylight hours (09:00–16:00).
      if (tStamp.hour < 9 || tStamp.hour > 16) continue;

      final t = _doubleAt(summitHourly['temperature_2m_ukmo_seamless'], i) ??
          _doubleAt(summitHourly['temperature_2m_ecmwf_ifs025'], i) ??
          _doubleAt(summitHourly['temperature_2m_gfs_seamless'], i);
      if (t != null && (minTemp == null || t < minTemp)) minTemp = t;

      final g = _doubleAt(summitHourly['wind_gusts_10m_ukmo_seamless'], i) ??
          _doubleAt(summitHourly['wind_gusts_10m_ecmwf_ifs025'], i) ??
          _doubleAt(summitHourly['wind_gusts_10m_gfs_seamless'], i);
      if (g != null) {
        if (maxGust == null || g > maxGust) maxGust = g;
        if (tStamp.hour <= 12 && (amPeakGust == null || g > amPeakGust)) {
          amPeakGust = g;
        }
        if (tStamp.hour >= 13 && (pmPeakGust == null || g > pmPeakGust)) {
          pmPeakGust = g;
        }
      }

      final f =
          _doubleAt(summitHourly['freezing_level_height_ukmo_seamless'], i) ??
              _doubleAt(summitHourly['freezing_level_height_gfs_seamless'], i);
      if (f != null) {
        if (minFreeze == null || f < minFreeze) minFreeze = f;
        freezeSum += f;
        freezeCount++;
      }

      final v = _doubleAt(summitHourly['visibility_ukmo_seamless'], i) ??
          _doubleAt(summitHourly['visibility_gfs_seamless'], i) ??
          _doubleAt(summitHourly['visibility_ecmwf_ifs025'], i);
      if (v != null) {
        visSum += v;
        visCount++;
      }

      final lc =
          _doubleAt(summitHourly['cloud_cover_low_ukmo_seamless'], i) ??
              _doubleAt(summitHourly['cloud_cover_low_ecmwf_ifs025'], i) ??
              _doubleAt(summitHourly['cloud_cover_low_gfs_seamless'], i);
      if (lc != null) {
        lowCloudSum += lc;
        lowCloudCount++;
      }

      final tc = _doubleAt(summitHourly['cloud_cover_ukmo_seamless'], i) ??
          _doubleAt(summitHourly['cloud_cover_ecmwf_ifs025'], i) ??
          _doubleAt(summitHourly['cloud_cover_gfs_seamless'], i);
      if (tc != null) {
        totalCloudSum += tc;
        totalCloudCount++;
      }

      final dr =
          _doubleAt(summitHourly['direct_radiation_ukmo_seamless'], i) ??
              _doubleAt(summitHourly['direct_radiation_ecmwf_ifs025'], i) ??
              _doubleAt(summitHourly['direct_radiation_gfs_seamless'], i);
      if (dr != null) {
        directRadSum += dr;
        directRadCount++;
      }

      final dfr =
          _doubleAt(summitHourly['diffuse_radiation_ukmo_seamless'], i) ??
              _doubleAt(summitHourly['diffuse_radiation_ecmwf_ifs025'], i) ??
              _doubleAt(summitHourly['diffuse_radiation_gfs_seamless'], i);
      if (dfr != null) {
        diffuseRadSum += dfr;
        diffuseRadCount++;
      }

      final ss =
          _doubleAt(summitHourly['sunshine_duration_ukmo_seamless'], i) ??
              _doubleAt(summitHourly['sunshine_duration_ecmwf_ifs025'], i) ??
              _doubleAt(summitHourly['sunshine_duration_gfs_seamless'], i);
      if (ss != null) {
        sunshineSum += ss;
        sunshineCount++;
      }

      final wCode =
          (_doubleAt(summitHourly['weather_code_ukmo_seamless'], i) ??
                  _doubleAt(summitHourly['weather_code_ecmwf_ifs025'], i) ??
                  _doubleAt(summitHourly['weather_code_gfs_seamless'], i))
              ?.round();
      if (wCode != null) {
        if (tStamp.hour == 12) middayCode = wCode;
        if (maxCode == null || wCode > maxCode) maxCode = wCode;
      }
    }

    final avgVis = visCount > 0 ? visSum / visCount : null;
    final avgLowCloud = lowCloudCount > 0 ? lowCloudSum / lowCloudCount : null;
    final avgTotalCloud =
        totalCloudCount > 0 ? totalCloudSum / totalCloudCount : null;
    final avgDirectRad =
        directRadCount > 0 ? directRadSum / directRadCount : null;
    final avgDiffuseRad =
        diffuseRadCount > 0 ? diffuseRadSum / diffuseRadCount : null;
    final avgSunshine = sunshineCount > 0 ? sunshineSum / sunshineCount : null;
    final dominantCode = middayCode ?? maxCode;

    final daylightVisibility = SummitVisibility.classify(
      visibilityM: avgVis,
      cloudCoverLowPct: avgLowCloud,
    );
    final daylightLight = MountainLightState.classify(
      directRadiationWm2: avgDirectRad,
      diffuseRadiationWm2: avgDiffuseRad,
      sunshineDurationSec: avgSunshine,
      cloudCoverLowPct: avgLowCloud,
      cloudCoverPct: avgTotalCloud,
      visibilityM: avgVis,
      weatherCode: dominantCode,
    );

    summaries.add(
      DailyMountainSummary(
        date: date,
        ukmoSnowCm: ukmoDaily[day],
        ecmwfSnowCm: ecmwfDaily[day],
        gfsSnowCm: gfsDaily[day],
        minSummitTempC: minTemp,
        maxSummitGustMph: maxGust,
        minFreezingLevelM: minFreeze,
        daylightFreezingLevelM:
            freezeCount > 0 ? freezeSum / freezeCount : null,
        visibility: daylightVisibility,
        lightState: daylightLight,
        dominantWeatherCode: dominantCode,
        amPeakGustMph: amPeakGust,
        pmPeakGustMph: pmPeakGust,
        isExtendedOutlook: day >= 7,
      ),
    );
  }
  return summaries;
}

RecentSnowTrend _computeRecentSnowTrend({
  required List<DateTime?> parsedTimes,
  required DateTime currentHourFloor,
  required DateTime todayUkDate,
  required Map<String, dynamic> summitHourly,
  required double? currentSummitTempC,
}) {
  final pastCutoff = currentHourFloor.subtract(const Duration(hours: 168));
  var snowSum = 0.0;
  var snowSeenCount = 0;
  var thawHours = 0;
  var tempSeenCount = 0;
  final dailySnowByDaysAgo = <int, double>{};

  for (var i = 0; i < parsedTimes.length; i++) {
    final t = parsedTimes[i];
    if (t == null) continue;
    if (t.isBefore(pastCutoff) || !t.isBefore(currentHourFloor)) continue;

    final uSnow = _doubleAt(summitHourly['snowfall_ukmo_seamless'], i);
    final eSnow = _doubleAt(summitHourly['snowfall_ecmwf_ifs025'], i);
    final gSnow = _doubleAt(summitHourly['snowfall_gfs_seamless'], i);
    var modelSum = 0.0;
    var modelCount = 0;
    if (uSnow != null) {
      modelSum += uSnow;
      modelCount++;
    }
    if (eSnow != null) {
      modelSum += eSnow;
      modelCount++;
    }
    if (gSnow != null) {
      modelSum += gSnow;
      modelCount++;
    }
    if (modelCount > 0) {
      final hourSnow = modelSum / modelCount;
      snowSum += hourSnow;
      snowSeenCount++;
      final hourDate = DateTime.utc(t.year, t.month, t.day);
      final daysAgo = todayUkDate.difference(hourDate).inDays;
      if (daysAgo >= 0 && daysAgo <= 6) {
        dailySnowByDaysAgo[daysAgo] =
            (dailySnowByDaysAgo[daysAgo] ?? 0.0) + hourSnow;
      }
    }

    final temp = _doubleAt(summitHourly['temperature_2m_ukmo_seamless'], i) ??
        _doubleAt(summitHourly['temperature_2m_ecmwf_ifs025'], i) ??
        _doubleAt(summitHourly['temperature_2m_gfs_seamless'], i);
    if (temp != null) {
      tempSeenCount++;
      if (temp > 1.0) {
        thawHours++;
      }
    }
  }

  final past7dSnowfallCm = snowSeenCount > 0 ? snowSum : null;
  final past7dThawHours = tempSeenCount > 0 ? thawHours : null;

  int? daysSinceLastSnow;
  if (snowSeenCount > 0) {
    for (var d = 0; d <= 6; d++) {
      if ((dailySnowByDaysAgo[d] ?? 0.0) >= 2.0) {
        daysSinceLastSnow = d;
        break;
      }
    }
  }

  final surfaceHint = RecentSnowTrend.classifySurfaceHint(
    past7dSnowfallCm: past7dSnowfallCm,
    past7dThawHours: past7dThawHours,
    currentTempC: currentSummitTempC,
  );

  return RecentSnowTrend(
    past7dSnowfallCm: past7dSnowfallCm,
    past7dThawHours: past7dThawHours,
    daysSinceLastSnow: daysSinceLastSnow,
    surfaceHint: surfaceHint,
  );
}

bool _detectPrecipNext24h({
  required List<DateTime?> parsedTimes,
  required DateTime currentHourFloor,
  required Map<String, dynamic> summitHourly,
  required Map<String, dynamic> baseHourly,
}) {
  final endWindow = currentHourFloor.add(const Duration(hours: 24));
  for (var i = 0; i < parsedTimes.length; i++) {
    final t = parsedTimes[i];
    if (t == null || t.isBefore(currentHourFloor) || !t.isBefore(endWindow)) {
      continue;
    }
    final summitCode =
        _doubleAt(summitHourly['weather_code_ukmo_seamless'], i) ??
            _doubleAt(summitHourly['weather_code_ecmwf_ifs025'], i) ??
            _doubleAt(summitHourly['weather_code_gfs_seamless'], i);
    if (summitCode != null && summitCode >= 51) return true;

    final baseCode = _doubleAt(baseHourly['weather_code_ukmo_seamless'], i) ??
        _doubleAt(baseHourly['weather_code_ecmwf_ifs025'], i) ??
        _doubleAt(baseHourly['weather_code_gfs_seamless'], i);
    if (baseCode != null && baseCode >= 51) return true;

    final snow = _doubleAt(summitHourly['snowfall_ukmo_seamless'], i) ??
        _doubleAt(summitHourly['snowfall_ecmwf_ifs025'], i) ??
        _doubleAt(summitHourly['snowfall_gfs_seamless'], i);
    if (snow != null && snow > 0) return true;
  }
  return false;
}

double? _doubleAt(dynamic list, int index) {
  if (list is! List<dynamic> || index < 0 || index >= list.length) {
    return null;
  }
  final val = list[index];
  return val is num ? val.toDouble() : null;
}

Past48hSummary _computePast48hSummary({
  required List<DateTime?> parsedTimes,
  required DateTime currentHourFloor,
  required Map<String, dynamic> summitHourly,
}) {
  final pastCutoff = currentHourFloor.subtract(const Duration(hours: 48));
  var snowSum = 0.0;
  var snowSeen = 0;
  var thawHours = 0;
  var tempSeen = 0;
  double? minTemp;
  double? maxTemp;
  var hadRainOrSleet = false;

  for (var i = 0; i < parsedTimes.length; i++) {
    final t = parsedTimes[i];
    if (t == null) continue;
    if (t.isBefore(pastCutoff) || !t.isBefore(currentHourFloor)) continue;

    final uSnow = _doubleAt(summitHourly['snowfall_ukmo_seamless'], i);
    final eSnow = _doubleAt(summitHourly['snowfall_ecmwf_ifs025'], i);
    final gSnow = _doubleAt(summitHourly['snowfall_gfs_seamless'], i);
    var modelSum = 0.0;
    var modelCount = 0;
    if (uSnow != null) {
      modelSum += uSnow;
      modelCount++;
    }
    if (eSnow != null) {
      modelSum += eSnow;
      modelCount++;
    }
    if (gSnow != null) {
      modelSum += gSnow;
      modelCount++;
    }
    if (modelCount > 0) {
      snowSum += modelSum / modelCount;
      snowSeen++;
    }

    final temp = _doubleAt(summitHourly['temperature_2m_ukmo_seamless'], i) ??
        _doubleAt(summitHourly['temperature_2m_ecmwf_ifs025'], i) ??
        _doubleAt(summitHourly['temperature_2m_gfs_seamless'], i);
    if (temp != null) {
      tempSeen++;
      if (temp > 1.0) thawHours++;
      if (minTemp == null || temp < minTemp) minTemp = temp;
      if (maxTemp == null || temp > maxTemp) maxTemp = temp;
    }

    final code = (_doubleAt(summitHourly['weather_code_ukmo_seamless'], i) ??
            _doubleAt(summitHourly['weather_code_ecmwf_ifs025'], i) ??
            _doubleAt(summitHourly['weather_code_gfs_seamless'], i))
        ?.round();
    if (code != null &&
        ((code >= 51 && code <= 67) || (code >= 80 && code <= 82))) {
      hadRainOrSleet = true;
    }
  }

  return Past48hSummary(
    snowfallCm: snowSeen > 0 ? snowSum : null,
    thawHours: tempSeen > 0 ? thawHours : null,
    minSummitTempC: minTemp,
    maxSummitTempC: maxTemp,
    hadRainOrSleet: hadRainOrSleet,
  );
}

List<HourlyForecastPoint> _extractForwardHours({
  required List<DateTime?> parsedTimes,
  required DateTime currentHourFloor,
  required int fallbackStartIndex,
  required Map<String, dynamic> baseHourly,
  required Map<String, dynamic> summitHourly,
  required int maxHours,
}) {
  final out = <HourlyForecastPoint>[];
  final hasValidTimes = parsedTimes.any((t) => t != null);

  if (hasValidTimes) {
    final endWindow = currentHourFloor.add(Duration(hours: maxHours));
    for (var i = 0; i < parsedTimes.length && out.length < maxHours; i++) {
      final t = parsedTimes[i];
      if (t == null || t.isBefore(currentHourFloor) || !t.isBefore(endWindow)) {
        continue;
      }
      out.add(_buildHourlyPoint(t, i, baseHourly, summitHourly));
    }
    return out;
  }

  final maxLen = (summitHourly['temperature_2m_ukmo_seamless'] as List<dynamic>?)
          ?.length ??
      0;
  for (var i = fallbackStartIndex;
      i < maxLen && out.length < maxHours;
      i++) {
    final t = currentHourFloor.add(Duration(hours: i - fallbackStartIndex));
    out.add(_buildHourlyPoint(t, i, baseHourly, summitHourly));
  }
  return out;
}

List<HourlyForecastPoint> _extractPastHours({
  required List<DateTime?> parsedTimes,
  required DateTime currentHourFloor,
  required Map<String, dynamic> baseHourly,
  required Map<String, dynamic> summitHourly,
}) {
  final out = <HourlyForecastPoint>[];
  final startWindow = currentHourFloor.subtract(const Duration(hours: 168));
  for (var i = 0; i < parsedTimes.length; i++) {
    final t = parsedTimes[i];
    if (t == null || t.isBefore(startWindow) || !t.isBefore(currentHourFloor)) {
      continue;
    }
    out.add(_buildHourlyPoint(t, i, baseHourly, summitHourly));
  }
  return out;
}

HourlyForecastPoint _buildHourlyPoint(
  DateTime time,
  int idx,
  Map<String, dynamic> baseHourly,
  Map<String, dynamic> summitHourly,
) {
  final baseTemp = _doubleAt(baseHourly['temperature_2m_ukmo_seamless'], idx) ??
      _doubleAt(baseHourly['temperature_2m_ecmwf_ifs025'], idx) ??
      _doubleAt(baseHourly['temperature_2m_gfs_seamless'], idx);
  final summitTemp =
      _doubleAt(summitHourly['temperature_2m_ukmo_seamless'], idx) ??
          _doubleAt(summitHourly['temperature_2m_ecmwf_ifs025'], idx) ??
          _doubleAt(summitHourly['temperature_2m_gfs_seamless'], idx);
  final freeze =
      _doubleAt(summitHourly['freezing_level_height_ukmo_seamless'], idx) ??
          _doubleAt(summitHourly['freezing_level_height_gfs_seamless'], idx);
  final gust =
      _doubleAt(summitHourly['wind_gusts_10m_ukmo_seamless'], idx) ??
          _doubleAt(summitHourly['wind_gusts_10m_ecmwf_ifs025'], idx) ??
          _doubleAt(summitHourly['wind_gusts_10m_gfs_seamless'], idx);
  final windDir =
      _doubleAt(summitHourly['wind_direction_10m_ukmo_seamless'], idx) ??
          _doubleAt(summitHourly['wind_direction_10m_ecmwf_ifs025'], idx) ??
          _doubleAt(summitHourly['wind_direction_10m_gfs_seamless'], idx);
  final visibilityM = _doubleAt(summitHourly['visibility_ukmo_seamless'], idx) ??
      _doubleAt(summitHourly['visibility_gfs_seamless'], idx) ??
      _doubleAt(summitHourly['visibility_ecmwf_ifs025'], idx);
  final cloudLowPct =
      _doubleAt(summitHourly['cloud_cover_low_ukmo_seamless'], idx) ??
          _doubleAt(summitHourly['cloud_cover_low_ecmwf_ifs025'], idx) ??
          _doubleAt(summitHourly['cloud_cover_low_gfs_seamless'], idx);
  final cloudPct = _doubleAt(summitHourly['cloud_cover_ukmo_seamless'], idx) ??
      _doubleAt(summitHourly['cloud_cover_ecmwf_ifs025'], idx) ??
      _doubleAt(summitHourly['cloud_cover_gfs_seamless'], idx);
  final directRad =
      _doubleAt(summitHourly['direct_radiation_ukmo_seamless'], idx) ??
          _doubleAt(summitHourly['direct_radiation_ecmwf_ifs025'], idx) ??
          _doubleAt(summitHourly['direct_radiation_gfs_seamless'], idx);
  final diffuseRad =
      _doubleAt(summitHourly['diffuse_radiation_ukmo_seamless'], idx) ??
          _doubleAt(summitHourly['diffuse_radiation_ecmwf_ifs025'], idx) ??
          _doubleAt(summitHourly['diffuse_radiation_gfs_seamless'], idx);
  final sunshineSec =
      _doubleAt(summitHourly['sunshine_duration_ukmo_seamless'], idx) ??
          _doubleAt(summitHourly['sunshine_duration_ecmwf_ifs025'], idx) ??
          _doubleAt(summitHourly['sunshine_duration_gfs_seamless'], idx);

  final baseVisibilityM = _doubleAt(baseHourly['visibility_ukmo_seamless'], idx) ??
      _doubleAt(baseHourly['visibility_gfs_seamless'], idx) ??
      _doubleAt(baseHourly['visibility_ecmwf_ifs025'], idx);
  final baseCloudLowPct =
      _doubleAt(baseHourly['cloud_cover_low_ukmo_seamless'], idx) ??
          _doubleAt(baseHourly['cloud_cover_low_ecmwf_ifs025'], idx) ??
          _doubleAt(baseHourly['cloud_cover_low_gfs_seamless'], idx);
  final baseCloudPct = _doubleAt(baseHourly['cloud_cover_ukmo_seamless'], idx) ??
      _doubleAt(baseHourly['cloud_cover_ecmwf_ifs025'], idx) ??
      _doubleAt(baseHourly['cloud_cover_gfs_seamless'], idx);
  final baseDirectRad =
      _doubleAt(baseHourly['direct_radiation_ukmo_seamless'], idx) ??
          _doubleAt(baseHourly['direct_radiation_ecmwf_ifs025'], idx) ??
          _doubleAt(baseHourly['direct_radiation_gfs_seamless'], idx);
  final baseDiffuseRad =
      _doubleAt(baseHourly['diffuse_radiation_ukmo_seamless'], idx) ??
          _doubleAt(baseHourly['diffuse_radiation_ecmwf_ifs025'], idx) ??
          _doubleAt(baseHourly['diffuse_radiation_gfs_seamless'], idx);
  final baseSunshineSec =
      _doubleAt(baseHourly['sunshine_duration_ukmo_seamless'], idx) ??
          _doubleAt(baseHourly['sunshine_duration_ecmwf_ifs025'], idx) ??
          _doubleAt(baseHourly['sunshine_duration_gfs_seamless'], idx);
  final baseCode = (_doubleAt(baseHourly['weather_code_ukmo_seamless'], idx) ??
          _doubleAt(baseHourly['weather_code_ecmwf_ifs025'], idx) ??
          _doubleAt(baseHourly['weather_code_gfs_seamless'], idx))
      ?.round();

  final rainMm = _doubleAt(summitHourly['rain_ukmo_seamless'], idx) ??
      _doubleAt(summitHourly['rain_ecmwf_ifs025'], idx) ??
      _doubleAt(summitHourly['rain_gfs_seamless'], idx);
  final code = (_doubleAt(summitHourly['weather_code_ukmo_seamless'], idx) ??
          _doubleAt(summitHourly['weather_code_ecmwf_ifs025'], idx) ??
          _doubleAt(summitHourly['weather_code_gfs_seamless'], idx) ??
          baseCode)
      ?.round();

  final uSnow = _doubleAt(summitHourly['snowfall_ukmo_seamless'], idx);
  final eSnow = _doubleAt(summitHourly['snowfall_ecmwf_ifs025'], idx);
  final gSnow = _doubleAt(summitHourly['snowfall_gfs_seamless'], idx);
  var snowSum = 0.0;
  var snowCount = 0;
  if (uSnow != null) {
    snowSum += uSnow;
    snowCount++;
  }
  if (eSnow != null) {
    snowSum += eSnow;
    snowCount++;
  }
  if (gSnow != null) {
    snowSum += gSnow;
    snowCount++;
  }

  return HourlyForecastPoint(
    time: time,
    baseTempC: baseTemp,
    summitTempC: summitTemp,
    freezingLevelM: freeze,
    summitGustMph: gust,
    snowfallCm: snowCount > 0 ? snowSum / snowCount : 0.0,
    weatherCode: code,
    windDirectionDeg: windDir,
    ukmoSnowCm: uSnow,
    ecmwfSnowCm: eSnow,
    gfsSnowCm: gSnow,
    visibilityM: visibilityM,
    cloudCoverLowPct: cloudLowPct,
    rainMm: rainMm,
    cloudCoverPct: cloudPct,
    directRadiationWm2: directRad,
    diffuseRadiationWm2: diffuseRad,
    sunshineDurationSec: sunshineSec,
    baseVisibilityM: baseVisibilityM,
    baseCloudCoverLowPct: baseCloudLowPct,
    baseCloudCoverPct: baseCloudPct,
    baseDirectRadiationWm2: baseDirectRad,
    baseDiffuseRadiationWm2: baseDiffuseRad,
    baseSunshineDurationSec: baseSunshineSec,
    baseWeatherCode: baseCode,
  );
}
