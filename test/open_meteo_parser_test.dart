import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:scotsnow/data/services/open_meteo_service.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';

void main() {
  test('parses multi-location Open-Meteo list with null fallbacks and m->cm', () {
    final now = DateTime.utc(2026, 12, 18, 10, 0);
    final times = List<String>.generate(
      72,
      (i) => now.add(Duration(hours: i)).toIso8601String(),
    );

    Map<String, dynamic> buildLocation({
      required double temp,
      required double wind,
      required double gust,
      required double ukmoSnowPerHour,
      required double ecmwfSnowPerHour,
      required double gfsSnowPerHour,
    }) {
      return {
        'hourly': {
          'time': times,
          'temperature_2m_ukmo_seamless': List<double>.filled(72, temp),
          'apparent_temperature_ukmo_seamless': List<double>.filled(72, temp - 3),
          'wind_speed_10m_ukmo_seamless': List<double>.filled(72, wind),
          'wind_gusts_10m_ukmo_seamless': List<double>.filled(72, gust),
          'weather_code_ukmo_seamless': List<int>.filled(72, 73),
          'snowfall_ukmo_seamless': List<double>.filled(72, ukmoSnowPerHour),
          'snowfall_ecmwf_ifs025': List<double>.filled(72, ecmwfSnowPerHour),
          'snowfall_gfs_seamless': List<double>.filled(72, gfsSnowPerHour),
          // Verified live API behaviour: UKMO snow_depth is 100% null; ECMWF is in metres.
          'snow_depth_ukmo_seamless': List<double?>.filled(72, null),
          'snow_depth_ecmwf_ifs025': List<double>.filled(72, 0.42),
          // Verified live API behaviour: UKMO freezing_level_height null -> GFS fallback.
          'freezing_level_height_ukmo_seamless': List<double?>.filled(72, null),
          'freezing_level_height_gfs_seamless': List<double>.filled(72, 580.0),
        },
      };
    }

    final baseJson = jsonEncode([
      buildLocation(
        temp: 1.5,
        wind: 15,
        gust: 25,
        ukmoSnowPerHour: 0.1,
        ecmwfSnowPerHour: 0.1,
        gfsSnowPerHour: 0.1,
      ),
    ]);
    final summitJson = jsonEncode([
      buildLocation(
        temp: -3.5,
        wind: 28,
        gust: 42,
        ukmoSnowPerHour: 0.5,
        ecmwfSnowPerHour: 0.25,
        gfsSnowPerHour: 0.5,
      ),
    ]);

    final parsed = parseOpenMeteoBatches(
      OpenMeteoParsePayload(
        baseJson: baseJson,
        summitJson: summitJson,
        hillIds: const ['glenshee'],
        fetchedAtIso: now.toIso8601String(),
      ),
    );

    final fc = parsed['glenshee']!;
    expect(fc.baseCurrent.tempC, 1.5);
    expect(fc.summitCurrent.tempC, -3.5);
    expect(fc.summitCurrent.gustMph, 42);
    // 0.42 m -> 42.0 cm
    expect(fc.modelSnowDepthCm, closeTo(42.0, 0.01));
    // Fallback to GFS freezing level
    expect(fc.currentFreezingLevelM, closeTo(580.0, 0.01));
    // 24h UKMO: 24 * 0.5 = 12.0 cm
    expect(fc.models[0].next24hCm, closeTo(12.0, 0.01));
    // 72h ECMWF: 72 * 0.25 = 18.0 cm
    expect(fc.models[1].next72hCm, closeTo(18.0, 0.01));
    // Legacy v0.3.1 payload without past_days=7 falls back to null RecentSnowTrend
    expect(fc.recentSnowTrend, isNull);
  });

  test('preserves null telemetry instead of fabricating 900m/0C/wind-as-gust', () {
    final now = DateTime.utc(2026, 12, 18, 10, 0);
    final times = List<String>.generate(
      24,
      (i) => DateTime.utc(2026, 12, 18, i, 0).toIso8601String(),
    );

    final emptyHourly = {
      'time': times,
      'temperature_2m_ukmo_seamless': List<double?>.filled(24, null),
      'wind_speed_10m_ukmo_seamless': List<double?>.filled(24, 22.0),
      'wind_gusts_10m_ukmo_seamless': List<double?>.filled(24, null),
      'freezing_level_height_ukmo_seamless': List<double?>.filled(24, null),
      'freezing_level_height_gfs_seamless': List<double?>.filled(24, null),
      'snow_depth_ecmwf_ifs025': List<double?>.filled(24, null),
      'snow_depth_gfs_seamless': List<double?>.filled(24, null),
    };

    final jsonStr = jsonEncode([{'hourly': emptyHourly}]);
    final parsed = parseOpenMeteoBatches(
      OpenMeteoParsePayload(
        baseJson: jsonStr,
        summitJson: jsonStr,
        hillIds: const ['glenshee'],
        fetchedAtIso: now.toIso8601String(),
      ),
    );

    final fc = parsed['glenshee']!;
    expect(fc.summitCurrent.tempC, isNull);
    expect(fc.summitCurrent.windMph, 22.0);
    expect(fc.summitCurrent.gustMph, isNull);
    expect(fc.summitCurrent.visibilityTier, SummitVisibility.unknown);
    expect(fc.currentFreezingLevelM, isNull);
    expect(fc.modelSnowDepthCm, isNull);
    expect(fc.daily.first.minSummitTempC, isNull);
    expect(fc.daily.first.maxSummitGustMph, isNull);
    expect(fc.daily.first.minFreezingLevelM, isNull);
    expect(fc.daily.first.visibility, SummitVisibility.unknown);
  });

  test('filters DailyMountainSummary to 09:00-16:00 UK & falls back visibility', () {
    final dayStart = DateTime.utc(2026, 12, 18, 0, 0);
    final times = List<String>.generate(
      24,
      (i) => dayStart.add(Duration(hours: i)).toIso8601String(),
    );

    final gusts = List<double>.filled(24, 18.0);
    gusts[3] = 80.0; // 03:00 overnight storm gust must be ignored in daylight summary.

    final temps = List<double>.filled(24, -2.0);
    temps[3] = -12.0; // 03:00 overnight freeze must be ignored in daylight summary.

    final visUkmo = List<double?>.filled(24, null);
    final visGfs = List<double>.filled(24, 12000.0);
    final lowCloudUkmo = List<double?>.filled(24, null);
    final lowCloudEcmwf = List<double>.filled(24, 25.0);

    final summitHourly = {
      'time': times,
      'temperature_2m_ukmo_seamless': temps,
      'wind_gusts_10m_ukmo_seamless': gusts,
      'freezing_level_height_gfs_seamless': List<double>.filled(24, 650.0),
      'snowfall_ukmo_seamless': List<double>.filled(24, 0.5),
      'snowfall_ecmwf_ifs025': List<double>.filled(24, 0.5),
      'snowfall_gfs_seamless': List<double>.filled(24, 0.5),
      'visibility_ukmo_seamless': visUkmo,
      'visibility_ecmwf_ifs025': List<double?>.filled(24, null),
      'visibility_gfs_seamless': visGfs,
      'cloud_cover_low_ukmo_seamless': lowCloudUkmo,
      'cloud_cover_low_ecmwf_ifs025': lowCloudEcmwf,
    };

    final jsonStr = jsonEncode([{'hourly': summitHourly}]);
    final parsed = parseOpenMeteoBatches(
      OpenMeteoParsePayload(
        baseJson: jsonStr,
        summitJson: jsonStr,
        hillIds: const ['cairngorm'],
        fetchedAtIso: dayStart.add(const Duration(hours: 12)).toIso8601String(),
      ),
    );

    final fc = parsed['cairngorm']!;
    expect(fc.summitCurrent.visibilityM, 12000.0);
    expect(fc.summitCurrent.cloudCoverLowPct, 25.0);
    expect(fc.summitCurrent.visibilityTier, SummitVisibility.good);

    final day0 = fc.daily.first;
    expect(day0.maxSummitGustMph, 18.0);
    expect(day0.minSummitTempC, -2.0);
    expect(day0.averageSnowCm, closeTo(12.0, 0.01)); // 24h snowfall preserved
    expect(day0.visibility, SummitVisibility.good);

    expect(
      SummitVisibility.classify(visibilityM: 600, cloudCoverLowPct: 90),
      SummitVisibility.poor,
    );
    expect(
      SummitVisibility.classify(visibilityM: 3000, cloudCoverLowPct: 40),
      SummitVisibility.patchy,
    );
    expect(
      SummitVisibility.classify(visibilityM: 12000, cloudCoverLowPct: 75),
      SummitVisibility.patchy,
    );
    expect(
      SummitVisibility.classify(visibilityM: null, cloudCoverLowPct: null),
      SummitVisibility.unknown,
    );
  });

  test(
      'splits 7-past-days + 7-future-days (336h) strictly by timestamp: '
      'forward totals ignore past days while RecentSnowTrend aggregates past 168h',
      () {
    // Past 7 days start 2026-12-14 00:00; "now" is 2026-12-21 10:30 UK.
    final start = DateTime.utc(2026, 12, 14, 0, 0);
    final now = DateTime.utc(2026, 12, 21, 10, 30);
    // Current hour floor is 2026-12-21 10:00 -> index 178.
    const totalHours = 336;
    const todayZeroIdx = 168; // 2026-12-21 00:00
    const currentIdx = 178; // 2026-12-21 10:00

    final times = List<String>.generate(
      totalHours,
      (i) {
        final dt = start.add(Duration(hours: i));
        // Format without Z like Open-Meteo `timezone=Europe/London`.
        final y = dt.year.toString().padLeft(4, '0');
        final m = dt.month.toString().padLeft(2, '0');
        final d = dt.day.toString().padLeft(2, '0');
        final h = dt.hour.toString().padLeft(2, '0');
        return '$y-$m-${d}T$h:00';
      },
    );

    final snow = List<double>.filled(totalHours, 0.0);
    final temps = List<double>.filled(totalHours, -3.0);
    final gusts = List<double>.filled(totalHours, 22.0);
    final freeze = List<double>.filled(totalHours, 850.0);

    // Put huge past storm gusts (75 mph) & high freezing level (1800m) in past 7 days
    // to verify DailyMountainSummary completely ignores past days.
    for (var i = 0; i < todayZeroIdx; i++) {
      gusts[i] = 75.0;
      freeze[i] = 1800.0;
    }

    // Yesterday (2026-12-20 -> indices 144..167): 24h * 1.0 cm = 24.0 cm past snowfall.
    for (var i = 144; i < 168; i++) {
      snow[i] = 1.0;
    }

    // 20 thaw hours (> 1.0 C) inside the past 168h window [currentIdx - 168 .. currentIdx - 1] = [10 .. 177].
    for (var i = 20; i < 40; i++) {
      temps[i] = 2.5;
    }
    // Outside the past 168h window (indices 0..9): thaw temps here must be ignored!
    for (var i = 0; i < 10; i++) {
      temps[i] = 5.0;
      snow[i] = 5.0;
    }

    // Forward hours (>= currentIdx = 178): constant 0.25 cm/h snowfall, -3.0 C temp.
    for (var i = currentIdx; i < totalHours; i++) {
      snow[i] = 0.25;
    }

    final hourly = {
      'time': times,
      'temperature_2m_ukmo_seamless': temps,
      'wind_gusts_10m_ukmo_seamless': gusts,
      'freezing_level_height_gfs_seamless': freeze,
      'snowfall_ukmo_seamless': snow,
      'snowfall_ecmwf_ifs025': snow,
      'snowfall_gfs_seamless': snow,
      'weather_code_ukmo_seamless': List<int>.filled(totalHours, 71),
    };

    final jsonStr = jsonEncode([
      {
        'utc_offset_seconds': 0,
        'hourly': hourly,
      },
    ]);

    final parsed = parseOpenMeteoBatches(
      OpenMeteoParsePayload(
        baseJson: jsonStr,
        summitJson: jsonStr,
        hillIds: const ['glenshee'],
        fetchedAtIso: now.toIso8601String(),
      ),
    );

    final fc = parsed['glenshee']!;
    // Forward rolling windows start strictly at 2026-12-21 10:00 (158 forward hours left in 336h array):
    // 24h: 24 * 0.25 = 6.0 cm; 72h: 72 * 0.25 = 18.0 cm; 7d: 158 * 0.25 = 39.5 cm (zero past snow leaked!).
    expect(fc.consensus24hSnowCm, closeTo(6.0, 0.01));
    expect(fc.consensus72hSnowCm, closeTo(18.0, 0.01));
    expect(fc.consensus7dSnowCm, closeTo(39.5, 0.01));

    // Daily summaries start on 2026-12-21 (today) and ignore the 75 mph / 1800m past days.
    expect(fc.daily.length, 7);
    expect(fc.daily.first.date, DateTime.utc(2026, 12, 21));
    expect(fc.daily.first.maxSummitGustMph, 22.0);
    expect(fc.daily.first.daylightFreezingLevelM, 850.0);

    // RecentSnowTrend aggregates strictly [currentIdx - 168 .. currentIdx - 1] (< now):
    final trend = fc.recentSnowTrend!;
    expect(trend.past7dSnowfallCm, closeTo(24.0, 0.01));
    expect(trend.past7dThawHours, 20);
    expect(trend.daysSinceLastSnow, 1); // Yesterday had 24.0 cm >= 2.0 cm
    expect(trend.surfaceHint, SnowSurfaceHint.freezeThawRisk);
  });
}
