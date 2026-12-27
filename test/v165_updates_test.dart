import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scotsnow/data/services/open_meteo_service.dart';
import 'package:scotsnow/ui/features/maps/snow_3d_map_view.dart';
import 'package:scotsnow/ui/features/snow_tracker/widgets/scotland_snow_map.dart';

void main() {
  group('ScotSnow v1.6.5 Updates', () {
    test('Rolling 24h / 72h / 7d accumulation preserves snow across dry gaps',
        () {
      // 100 hours: snow in hours 0..5 (1cm/h = 6cm), dry 6..49, snow 50..53 (2cm/h = 8cm), dry 54..99
      final hourly = List<double>.filled(100, 0.0);
      for (var i = 0; i <= 5; i++) {
        hourly[i] = 1.0;
      }
      for (var i = 50; i <= 53; i++) {
        hourly[i] = 2.0;
      }

      // At hour 60 (dry hour):
      // 24h window [37..60] captures 50..53 => 8.0 cm
      expect(Snow3DTimelineMath.rollingAccumulation(hourly, 60, 24), 8.0);
      // 72h window [0..60] captures both bursts => 14.0 cm
      expect(Snow3DTimelineMath.rollingAccumulation(hourly, 60, 72), 14.0);
      // At hour 99 (46h after last shower):
      // 24h window [76..99] => 0.0 cm, 72h window [28..99] => 8.0 cm, 7d => 14.0 cm
      expect(Snow3DTimelineMath.rollingAccumulation(hourly, 99, 24), 0.0);
      expect(Snow3DTimelineMath.rollingAccumulation(hourly, 99, 72), 8.0);
      expect(Snow3DTimelineMath.rollingAccumulation(hourly, 99, 168), 14.0);
    });

    test('snow_depth parses from Open-Meteo m -> cm and falls back cleanly', () async {
      final now = DateTime.now().toUtc();
      final currentHour = DateTime.utc(now.year, now.month, now.day, now.hour);
      final times = List<String>.generate(
        24,
        (i) => currentHour.add(Duration(hours: i)).toIso8601String(),
      );
      final payload = [
        // Cairngorm slot 0 (base)
        {
          'hourly': {
            'time': times,
            'temperature_2m_ukmo_seamless': List.filled(24, 1.0),
            'rain_ukmo_seamless': List.filled(24, 1.2),
          },
        },
        // Cairngorm slot 1 (mid / slopes)
        {
          'hourly': {
            'time': times,
            'temperature_2m_ukmo_seamless': List.filled(24, -1.0),
            'snowfall_ukmo_seamless': List.filled(24, 0.5),
            'snow_depth_ecmwf_ifs025': List.filled(24, 0.28), // 28 cm
            'snow_depth_gfs_seamless': List.filled(24, 0.22), // 22 cm
            'wind_gusts_10m_ukmo_seamless': List.filled(24, 20.0),
            'freezing_level_height_ukmo_seamless': List.filled(24, 750.0),
          },
        },
        // Cairngorm slot 2 (summit)
        {
          'hourly': {
            'time': times,
            'temperature_2m_ukmo_seamless': List.filled(24, -3.0),
            'wind_gusts_10m_ukmo_seamless': List.filled(24, 26.0),
          },
        },
      ];

      final parsed = parseOpenMeteoBatches(
        OpenMeteoParsePayload.combined(
          combinedJson: jsonEncode(payload),
          slotsPerHill: const [3],
          hillIds: const ['cairngorm'],
          fetchedAtIso: now.toIso8601String(),
        ),
      );
      final fc = parsed['cairngorm']!;
      expect(fc.next24Hours.first.ecmwfSnowDepthCm, closeTo(28.0, 0.01));
      expect(fc.next24Hours.first.gfsSnowDepthCm, closeTo(22.0, 0.01));
      expect(fc.next24Hours.first.snowDepthCm, closeTo(28.0, 0.01));
      expect(fc.next24Hours.first.baseRainMm, closeTo(1.2, 0.01));

      // Fallback when reported depth is null
      final exact = Snow3DTimelineMath.resolveDepthCm(
        reportedDepthCm: 28.0,
        fallbackBaseDepthCm: 5.0,
        cumulativeSnowCm: 10.0,
      );
      expect(exact.depthCm, 28.0);
      expect(exact.isEstimated, isFalse);

      final est = Snow3DTimelineMath.resolveDepthCm(
        reportedDepthCm: null,
        fallbackBaseDepthCm: 5.0,
        cumulativeSnowCm: 10.0,
      );
      expect(est.depthCm, 15.0);
      expect(est.isEstimated, isTrue);
    });

    test('Day-jump targets pick midday / peak frame per calendar day', () {
      final baseDay = DateTime(2026, 12, 27, 9);
      final times = List<DateTime>.generate(
        72,
        (i) => baseDay.add(Duration(hours: i)),
      );
      final jumps = Snow3DTimelineMath.buildDayJumpTargets(times);
      expect(jumps.length, 4); // Dec 27, 28, 29, 30
      // Dec 27 12:00 is index 3 (9+3)
      expect(jumps.first.frameIndex, 3);
      // Dec 28 12:00 is index 27
      expect(jumps[1].frameIndex, 27);
    });

    test('Windy WebView navigation guard allows embed & redirects external links',
        () {
      expect(
        ScotlandSnowMap.shouldAllowWindyNavigation(
          Uri.parse('https://embed.windy.com/embed.html?overlay=snowAccu'),
        ),
        isTrue,
      );
      expect(
        ScotlandSnowMap.shouldAllowWindyNavigation(
          Uri.parse('https://scotsnow.app/'),
        ),
        isTrue,
      );
      expect(
        ScotlandSnowMap.shouldAllowWindyNavigation(Uri.parse('about:blank')),
        isTrue,
      );
      expect(
        ScotlandSnowMap.shouldAllowWindyNavigation(
          Uri.parse('https://www.openstreetmap.org/copyright'),
        ),
        isFalse,
      );
      expect(
        ScotlandSnowMap.shouldAllowWindyNavigation(
          Uri.parse('https://www.windy.com/56.85/-4.15'),
        ),
        isFalse,
      );
    });

    test('3D viewer HTML includes modes, playback, day-jumps & anti-flicker', () {
      final html = File('assets/maps/snow_3d_viewer.html').readAsStringSync();
      expect(html, contains('raster-fade-duration'));
      expect(html, contains('New Snow'));
      expect(html, contains('Depth'));
      expect(html, contains('Precip'));
      expect(html, contains('day-jumps'));
      expect(html, contains('btn-play'));
      expect(html, contains('visibilitychange'));
    });
  });
}
