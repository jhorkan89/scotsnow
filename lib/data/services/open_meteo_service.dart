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
      'temperature_2m,apparent_temperature,snowfall,snow_depth,wind_speed_10m,wind_gusts_10m,freezing_level_height,weather_code';
  static const String _summitHourlyVars =
      '$_baseHourlyVars,visibility,cloud_cover_low,cloud_cover';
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
      '&forecast_days=7'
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

    final currentIndex = _findCurrentHourIndex(times, fetchedAt);

    final baseSnapshot = _snapshotAt(baseHourly, currentIndex);
    final summitSnapshot =
        _snapshotAt(summitHourly, currentIndex, includeVisibility: true);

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
      startIndex: currentIndex,
    );
    final ecmwfTotals = _computeModelTotals(
      modelId: 'ecmwf',
      modelLabel: 'ECMWF',
      snowSeries: summitHourly['snowfall_ecmwf_ifs025'] as List<dynamic>?,
      startIndex: currentIndex,
    );
    final gfsTotals = _computeModelTotals(
      modelId: 'gfs',
      modelLabel: 'NOAA GFS',
      snowSeries: summitHourly['snowfall_gfs_seamless'] as List<dynamic>?,
      startIndex: currentIndex,
    );

    final daily = _computeDailySummaries(
      times: times,
      summitHourly: summitHourly,
      ukmoDaily: ukmoTotals.dailyCm,
      ecmwfDaily: ecmwfTotals.dailyCm,
      gfsDaily: gfsTotals.dailyCm,
      fallbackDate: fetchedAt,
    );

    result[hillId] = HillForecast(
      hillId: hillId,
      fetchedAt: fetchedAt,
      baseCurrent: baseSnapshot,
      summitCurrent: summitSnapshot,
      currentFreezingLevelM: freezingNow,
      modelSnowDepthCm: snowDepthM != null ? snowDepthM * 100.0 : null,
      models: [ukmoTotals, ecmwfTotals, gfsTotals],
      daily: daily,
    );
  }

  return result;
}

int _findCurrentHourIndex(List<String> times, DateTime reference) {
  if (times.isEmpty) return 0;
  for (var i = 0; i < times.length; i++) {
    final parsed = DateTime.tryParse(times[i]);
    if (parsed != null && !parsed.isBefore(reference.subtract(const Duration(minutes: 59)))) {
      return i;
    }
  }
  return 0;
}

ElevationWeatherSnapshot _snapshotAt(
  Map<String, dynamic> hourly,
  int idx, {
  bool includeVisibility = false,
}) {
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

  double? visibilityM;
  double? cloudCoverLowPct;
  double? cloudCoverPct;
  var visibilityTier = SummitVisibility.unknown;

  if (includeVisibility) {
    // Verified live: visibility_ecmwf_ifs025 is 100% null; fall back UKMO -> GFS.
    visibilityM = _doubleAt(hourly['visibility_ukmo_seamless'], idx) ??
        _doubleAt(hourly['visibility_gfs_seamless'], idx);
    cloudCoverLowPct =
        _doubleAt(hourly['cloud_cover_low_ukmo_seamless'], idx) ??
            _doubleAt(hourly['cloud_cover_low_ecmwf_ifs025'], idx) ??
            _doubleAt(hourly['cloud_cover_low_gfs_seamless'], idx);
    cloudCoverPct = _doubleAt(hourly['cloud_cover_ukmo_seamless'], idx) ??
        _doubleAt(hourly['cloud_cover_ecmwf_ifs025'], idx) ??
        _doubleAt(hourly['cloud_cover_gfs_seamless'], idx);
    visibilityTier = SummitVisibility.classify(
      visibilityM: visibilityM,
      cloudCoverLowPct: cloudCoverLowPct,
    );
  }

  return ElevationWeatherSnapshot(
    tempC: temp,
    feelsLikeC: feels,
    windMph: wind,
    gustMph: gust,
    weatherCode: code,
    visibilityM: visibilityM,
    cloudCoverLowPct: cloudCoverLowPct,
    cloudCoverPct: cloudCoverPct,
    visibilityTier: visibilityTier,
  );
}

ModelSnowTotals _computeModelTotals({
  required String modelId,
  required String modelLabel,
  required List<dynamic>? snowSeries,
  required int startIndex,
}) {
  var next24h = 0.0;
  var next72h = 0.0;
  var next7d = 0.0;
  final daily = List<double>.filled(7, 0.0);

  if (snowSeries != null) {
    for (var i = startIndex; i < snowSeries.length; i++) {
      final cm = (snowSeries[i] as num?)?.toDouble() ?? 0.0;
      final offset = i - startIndex;
      if (offset < 24) next24h += cm;
      if (offset < 72) next72h += cm;
      next7d += cm;
    }

    for (var day = 0; day < 7; day++) {
      final dayStart = day * 24;
      final dayEnd = math.min(dayStart + 24, snowSeries.length);
      var sum = 0.0;
      for (var i = dayStart; i < dayEnd; i++) {
        sum += (snowSeries[i] as num?)?.toDouble() ?? 0.0;
      }
      daily[day] = sum;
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
  required List<String> times,
  required Map<String, dynamic> summitHourly,
  required List<double> ukmoDaily,
  required List<double> ecmwfDaily,
  required List<double> gfsDaily,
  required DateTime fallbackDate,
}) {
  final summaries = <DailyMountainSummary>[];
  for (var day = 0; day < 7; day++) {
    final start = day * 24;
    final end = math.min(start + 24, times.length);
    final date = start < times.length
        ? (DateTime.tryParse(times[start]) ?? fallbackDate.add(Duration(days: day)))
        : fallbackDate.add(Duration(days: day));

    double? minTemp;
    double? maxGust;
    double? minFreeze;
    var visSum = 0.0;
    var visCount = 0;
    var lowCloudSum = 0.0;
    var lowCloudCount = 0;

    for (var i = start; i < end; i++) {
      // Filter riding metrics to UK daylight hours (09:00–16:00).
      final hour = DateTime.tryParse(times[i])?.hour;
      if (hour == null || hour < 9 || hour > 16) continue;

      final t = _doubleAt(summitHourly['temperature_2m_ukmo_seamless'], i) ??
          _doubleAt(summitHourly['temperature_2m_ecmwf_ifs025'], i) ??
          _doubleAt(summitHourly['temperature_2m_gfs_seamless'], i);
      if (t != null && (minTemp == null || t < minTemp)) minTemp = t;

      final g = _doubleAt(summitHourly['wind_gusts_10m_ukmo_seamless'], i) ??
          _doubleAt(summitHourly['wind_gusts_10m_ecmwf_ifs025'], i) ??
          _doubleAt(summitHourly['wind_gusts_10m_gfs_seamless'], i);
      if (g != null && (maxGust == null || g > maxGust)) maxGust = g;

      final f =
          _doubleAt(summitHourly['freezing_level_height_ukmo_seamless'], i) ??
              _doubleAt(summitHourly['freezing_level_height_gfs_seamless'], i);
      if (f != null && (minFreeze == null || f < minFreeze)) minFreeze = f;

      final v = _doubleAt(summitHourly['visibility_ukmo_seamless'], i) ??
          _doubleAt(summitHourly['visibility_gfs_seamless'], i);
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
    }

    final daylightVisibility = SummitVisibility.classify(
      visibilityM: visCount > 0 ? visSum / visCount : null,
      cloudCoverLowPct:
          lowCloudCount > 0 ? lowCloudSum / lowCloudCount : null,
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
        visibility: daylightVisibility,
      ),
    );
  }
  return summaries;
}

double? _doubleAt(dynamic list, int index) {
  if (list is! List<dynamic> || index < 0 || index >= list.length) {
    return null;
  }
  final val = list[index];
  return val is num ? val.toDouble() : null;
}
