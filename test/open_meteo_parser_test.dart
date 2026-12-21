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
}
