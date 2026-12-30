import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scotsnow/data/catalog/trails_catalog.dart';
import 'package:scotsnow/data/services/trail_weather_service.dart';
import 'package:scotsnow/domain/models/trail_models.dart';
import 'package:scotsnow/domain/use_cases/gpx_parser.dart';
import 'package:scotsnow/domain/use_cases/os_grid_ref.dart';
import 'package:scotsnow/domain/use_cases/trail_trip_planner_engine.dart';
import 'package:scotsnow/domain/use_cases/trail_weather_analytics.dart';

void main() {
  group('Track Geometry & Ascent', () {
    test('all 8 bundled JSON tracks have 140-210 smooth points', () {
      for (final route in TrailsCatalog.bundledRoutes) {
        final file = File(route.trackAssetPath!);
        expect(file.existsSync(), isTrue, reason: '${route.id} missing');
        final decoded = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
        final pts = decoded['points'] as List<dynamic>;
        expect(pts.length, inInclusiveRange(140, 210), reason: route.id);
      }
    });

    test('Great Glen Way stages sum accurately to ~1,850m ascent', () {
      final ggw = TrailsCatalog.findById('great_glen_way')!;
      final raw = jsonDecode(File(ggw.trackAssetPath!).readAsStringSync())
          as Map<String, dynamic>;
      final rawPts = raw['points'] as List<dynamic>;
      final pts = <TrailTrackPoint>[];
      var cumKm = 0.0;
      for (var i = 0; i < rawPts.length; i++) {
        final row = rawPts[i] as List<dynamic>;
        final lat = (row[0] as num).toDouble();
        final lon = (row[1] as num).toDouble();
        final ele = (row[2] as num).toDouble();
        final surf = TrailSurfaceType.fromCode(row[3] as String?);
        if (i > 0) {
          cumKm += TrailsCatalog.haversineKm(
            pts.last.lat,
            pts.last.lon,
            lat,
            lon,
          );
        }
        pts.add(
          TrailTrackPoint(
            lat: lat,
            lon: lon,
            eleM: ele,
            cumulativeKm: cumKm,
            surfaceType: surf,
          ),
        );
      }

      final plan = TrailTripPlannerEngine.buildDefaultPlan(ggw, days: 5);
      final stages = TrailTripPlannerEngine.evaluatePlan(
        route: ggw,
        plan: plan,
        points: pts,
        briefing: null,
      );
      final totalAscent = stages.fold<int>(0, (s, e) => s + e.ascentM);
      expect(totalAscent, inInclusiveRange(1650, 2100));
    });
  });

  group('Underfoot Engine, Sky Classification & Pack Call', () {
    test('surface drainage modifier separates canal towpath from peat moorland', () {
      final towpath = TrailWeatherAnalytics.classifyUnderfoot(
        past72hRainMm: 22.0,
        next24hRainMm: 4.0,
        surface: TrailSurfaceType.canalTowpath,
      );
      final peat = TrailWeatherAnalytics.classifyUnderfoot(
        past72hRainMm: 22.0,
        next24hRainMm: 4.0,
        surface: TrailSurfaceType.peatMoorland,
      );
      expect(towpath, UnderfootState.damp);
      expect(peat, UnderfootState.peatSoup);
    });

    test('sky classification overrides to sleet/snow when lapse temp <= 1.0C with precip', () {
      expect(
        TrailWeatherAnalytics.classifySky(
          wmoCode: 61,
          precipMmH: 1.5,
          lapseTempC: 0.5,
        ),
        TrailSkyCondition.sleet,
      );
      expect(
        TrailWeatherAnalytics.classifySky(
          wmoCode: 63,
          precipMmH: 2.5,
          lapseTempC: -1.0,
        ),
        TrailSkyCondition.snow,
      );
      expect(
        TrailWeatherAnalytics.classifySky(
          wmoCode: 63,
          precipMmH: 3.0,
          lapseTempC: 7.0,
        ),
        TrailSkyCondition.moderateRain,
      );
    });

    test('pack call reflects Boggy/Peat Soup vs Firm footwear', () {
      final firmPack = TrailWeatherAnalytics.buildPackCall(
        underfoot: UnderfootState.firm,
        rain72hMm: 1.0,
        wetDaysCount: 0,
        worstCamp02TempC: 7.0,
      );
      final bogPack = TrailWeatherAnalytics.buildPackCall(
        underfoot: UnderfootState.boggy,
        rain72hMm: 20.0,
        wetDaysCount: 2,
        worstCamp02TempC: 0.0,
      );
      expect(firmPack.footwearTitle, contains('Trail runners'));
      expect(bogPack.footwearTitle, contains('Waterproof boots'));
      expect(bogPack.shellAndCampDetail, contains('02:00 AM'));
    });
  });

  group('Nighttime 02:00 AM Camp Low & Open-Meteo Payload', () {
    test('parseAnchorJson extracts nighttime 00:00-04:00 camp low separately from daytime', () {
      final now = DateTime(2026, 7, 10, 12, 0);
      final times = <String>[];
      final temps = <double>[];
      final precip = <double>[];

      // Build 48 hours from 2026-07-10 00:00
      for (var h = 0; h < 48; h++) {
        final t = DateTime(2026, 7, 10, 0).add(Duration(hours: h));
        times.add(t.toIso8601String().substring(0, 16));
        // Daytime warm (16C), 02:00 AM cool (3C)
        final isNight = t.hour >= 0 && t.hour <= 4;
        temps.add(isNight ? 3.0 : 16.0);
        precip.add(0.5);
      }

      final snap = TrailWeatherService.parseAnchorJson(
        {
          'hourly': {
            'time': times,
            'temperature_2m_ukmo_seamless': temps,
            'precipitation_ukmo_seamless': precip,
          },
          'daily': {
            'time': ['2026-07-10'],
            'sunrise': ['2026-07-10T04:45'],
            'sunset': ['2026-07-10T22:00'],
          },
        },
        km: 20,
        lat: 56.8,
        lon: -4.9,
        eleM: 100,
        now: now,
      );

      expect(snap.daily.first.dayHighTempC, 16.0);
      expect(snap.daily.first.camp02TempC, 3.0);
    });

    test('Open-Meteo decoder handles single-object and array JSON', () {
      expect(TrailWeatherService.decodeOpenMeteoPayload('{"a":1}').length, 1);
      expect(
        TrailWeatherService.decodeOpenMeteoPayload('[{"a":1},{"a":2}]').length,
        2,
      );
    });
  });

  group('GPX & OS Grid Ref Helpers', () {
    test('GpxParser simplifies > 400 points to <= 250 points', () {
      final buf = StringBuffer()
        ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
        ..writeln('<gpx version="1.1"><trk><name>Test Ridge</name><trkseg>');
      for (var i = 0; i <= 420; i++) {
        final t = i / 420.0;
        buf.writeln(
          '<trkpt lat="${(56.80 + t * 0.08).toStringAsFixed(5)}" lon="${(-5.05 + t * 0.09).toStringAsFixed(5)}"><ele>${(100 + t * 800).toStringAsFixed(1)}</ele></trkpt>',
        );
      }
      buf.writeln('</trkseg></trk></gpx>');
      final route = GpxParser.parseGpxToTrailRoute(buf.toString());
      expect(route.inlinePoints!.length, lessThanOrEqualTo(250));
    });

    test('OsGridRef converts Ben Nevis & Caister benchmarks', () {
      expect(OsGridRef.toSixFigure(56.7969, -5.0036), 'NN 166 712');
      expect(OsGridRef.toSixFigure(52.65797861, 1.71605222), 'TG 514 131');
    });
  });
}
