import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:scotsnow/data/services/open_meteo_service.dart';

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
}
