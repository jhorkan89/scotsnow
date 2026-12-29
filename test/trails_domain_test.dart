import 'package:flutter_test/flutter_test.dart';
import 'package:scotsnow/data/catalog/trails_catalog.dart';
import 'package:scotsnow/data/services/trail_weather_service.dart';
import 'package:scotsnow/domain/models/trail_models.dart';
import 'package:scotsnow/domain/use_cases/gpx_parser.dart';
import 'package:scotsnow/domain/use_cases/os_grid_ref.dart';
import 'package:scotsnow/domain/use_cases/trail_trip_planner_engine.dart';
import 'package:scotsnow/domain/use_cases/trail_weather_analytics.dart';

void main() {
  group('OsGridRef', () {
    test('converts Ben Nevis, Helvellyn, and OS Caister benchmark to exact 6-fig OS Grid Ref', () {
      expect(OsGridRef.toSixFigure(56.7969, -5.0036), 'NN 166 712');
      // 54.5270, -3.0165 is Easting 334,302m -> NY 343 151 (10m west at -3.0170 is NY 342 151)
      expect(OsGridRef.toSixFigure(54.5270, -3.0165), 'NY 343 151');
      expect(OsGridRef.toSixFigure(54.5270, -3.0170), 'NY 342 151');
      // Official OS Caister Water Tower benchmark: E=651409.90, N=313177.27 -> TG 514 131
      expect(OsGridRef.toSixFigure(52.65797861, 1.71605222), 'TG 514 131');
    });

    test('returns Outside UK Grid for out-of-bounds coordinates', () {
      expect(OsGridRef.toSixFigure(45.0, 6.0), 'Outside UK Grid');
    });
  });

  group('GpxParser', () {
    test('parses <trkpt> and simplifies > 400 points to <= 250 points', () {
      final buf = StringBuffer()
        ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
        ..writeln('<gpx version="1.1"><trk><name>Test Ridge Loop</name><trkseg>');
      for (var i = 0; i <= 420; i++) {
        final t = i / 420.0;
        final lat = 56.80 + t * 0.08 + (i.isEven ? 0.0004 : -0.0004);
        final lon = -5.05 + t * 0.09;
        final ele = 100.0 + (i <= 210 ? t * 2000.0 : (1.0 - t) * 2000.0);
        buf.writeln(
          '<trkpt lat="${lat.toStringAsFixed(5)}" lon="${lon.toStringAsFixed(5)}"><ele>${ele.toStringAsFixed(1)}</ele></trkpt>',
        );
      }
      buf.writeln('</trkseg></trk></gpx>');

      final route = GpxParser.parseGpxToTrailRoute(buf.toString());
      expect(route.name, 'Test Ridge Loop');
      expect(route.category, TrailCategory.customGpx);
      expect(route.inlinePoints, isNotNull);
      expect(route.inlinePoints!.length, lessThanOrEqualTo(250));
      expect(route.inlinePoints!.length, greaterThan(10));
      expect(route.distanceKm, greaterThan(5.0));
      expect(route.ascentM, greaterThan(500));
      expect(route.highPointM, greaterThanOrEqualTo(1090));
    });

    test('parses <rtept> when <trkpt> is absent', () {
      const xml = '''
<gpx><rte><name>Komoot Route</name>
  <rtept lat="54.5446" lon="-2.9502"><ele>150</ele></rtept>
  <rtept lat="54.5270" lon="-3.0165"><ele>950</ele></rtept>
</rte></gpx>
''';
      final route = GpxParser.parseGpxToTrailRoute(xml);
      expect(route.name, 'Komoot Route');
      expect(route.inlinePoints!.length, 2);
      expect(route.highPointM, 950);
    });
  });

  group('TrailTripPlannerEngine & Analytics', () {
    test('smart curated-stop slicing adapts to requested day count', () {
      final whw = TrailsCatalog.findById('west_highland_way')!;
      final plan5 = TrailTripPlannerEngine.buildDefaultPlan(whw, days: 5);
      final plan7 = TrailTripPlannerEngine.buildDefaultPlan(whw, days: 7);
      expect(plan5.stopIds.length, 6);
      expect(plan7.stopIds.length, 8);
      expect(plan5.stopIds.first, whw.stops.first.id);
      expect(plan5.stopIds.last, whw.stops.last.id);
    });

    test('Roof stay type sets isRoofedReset and clears midge risk; Wild in July shows midge risk', () {
      final whw = TrailsCatalog.findById('west_highland_way')!;
      final plan = TrailTripPlannerEngine.buildDefaultPlan(whw, days: 4).copyWith(
        stayTypesByDay: {
          1: TrailStayType.wild,
          2: TrailStayType.roof,
        },
      );
      final anchor = TrailAnchorSnapshot(
        km: 40,
        lat: 56.15,
        lon: -4.63,
        eleM: 50,
        currentTempC: 14,
        currentDewPointC: 12,
        currentFeelsLikeC: 14,
        currentWindMph: 4,
        currentGustMph: 6,
        currentWindDirDeg: 220,
        currentFreezingLevelM: 2500,
        past72hRainMm: 22,
        rain24hUkmo: 2,
        rain24hEcmwf: 2,
        rain24hGfs: 2,
        rain72hUkmo: 6,
        rain72hEcmwf: 6,
        rain72hGfs: 6,
        rain7dUkmo: 10,
        rain7dEcmwf: 10,
        rain7dGfs: 10,
        snow72hCm: 0,
        daily: List.generate(
          7,
          (i) => TrailAnchorDayData(
            dateIso: '2026-07-${(10 + i).toString().padLeft(2, '0')}',
            sunriseIso: '2026-07-${(10 + i).toString().padLeft(2, '0')}T04:45',
            sunsetIso: '2026-07-${(10 + i).toString().padLeft(2, '0')}T22:00',
            maxTempC: 17,
            minTempC: 12,
            camp02TempC: 13,
            camp02FeelsLikeC: 13,
            camp02WindMph: 3,
            camp02GustMph: 5,
            camp02DewPointC: 11,
            dayMaxGustMph: 10,
            dayAvgWindMph: 6,
            dayWindDirDeg: 220,
            dayDewPointC: 11,
            minFreezingLevelM: 2500,
            ukmoRainMm: 3,
            ecmwfRainMm: 3,
            gfsRainMm: 3,
            snowCm: 0,
            weatherCode: 3,
          ),
        ),
      );
      final briefing = TrailForecastBriefing(
        trailId: whw.id,
        fetchedAt: DateTime(2026, 7, 10, 8),
        anchors: [anchor],
      );

      final stages = TrailTripPlannerEngine.evaluatePlan(
        route: whw,
        plan: plan,
        points: const [],
        briefing: briefing,
        now: DateTime(2026, 7, 10, 8),
      );

      expect(stages[0].overnight.isRoofedReset, isFalse);
      expect(stages[0].overnight.midgeRisk, isNotNull);
      expect(stages[1].overnight.isRoofedReset, isTrue);
      expect(stages[1].overnight.midgeRisk, isNull);
    });

    test('Seasonal midge risk is hidden Oct-Apr', () {
      final jan = TrailWeatherAnalytics.computeSeasonalMidgeRisk(
        date: DateTime(2026, 1, 15),
        tempC: 14,
        windMph: 2,
        bogFactor: BogFactor.saturated,
        recentRainMm: 10,
      );
      expect(jan, isNull);
    });

    test('Headtorch Risk flags when winter daylight is shorter than stage time', () {
      final whw = TrailsCatalog.findById('west_highland_way')!;
      final plan = TrailTripPlannerEngine.buildDefaultPlan(whw, days: 2);
      final winterBriefing = TrailForecastBriefing(
        trailId: whw.id,
        fetchedAt: DateTime(2026, 12, 20, 8),
        anchors: [
          const TrailAnchorSnapshot(
            km: 50,
            lat: 56.3,
            lon: -4.7,
            eleM: 100,
            currentTempC: 3,
            currentDewPointC: 1,
            currentFeelsLikeC: -1,
            currentWindMph: 15,
            currentGustMph: 25,
            currentWindDirDeg: 240,
            currentFreezingLevelM: 700,
            past72hRainMm: 12,
            rain24hUkmo: 2,
            rain24hEcmwf: 2,
            rain24hGfs: 2,
            rain72hUkmo: 6,
            rain72hEcmwf: 6,
            rain72hGfs: 6,
            rain7dUkmo: 12,
            rain7dEcmwf: 12,
            rain7dGfs: 12,
            snow72hCm: 0,
            daily: [
              TrailAnchorDayData(
                dateIso: '2026-12-20',
                sunriseIso: '2026-12-20T08:45',
                sunsetIso: '2026-12-20T15:45',
                maxTempC: 4,
                minTempC: 1,
                camp02TempC: 1,
                camp02FeelsLikeC: -3,
                camp02WindMph: 12,
                camp02GustMph: 20,
                camp02DewPointC: 0,
                dayMaxGustMph: 25,
                dayAvgWindMph: 15,
                dayWindDirDeg: 240,
                dayDewPointC: 0,
                minFreezingLevelM: 700,
                ukmoRainMm: 2,
                ecmwfRainMm: 2,
                gfsRainMm: 2,
                snowCm: 0,
                weatherCode: 3,
              ),
            ],
          ),
        ],
      );

      final stages = TrailTripPlannerEngine.evaluatePlan(
        route: whw,
        plan: plan,
        points: const [],
        briefing: winterBriefing,
        now: DateTime(2026, 12, 20, 8),
      );
      expect(stages.first.hasHeadtorchRisk, isTrue);
    });

    test('Offline briefing cache staleness turns stale after 12 hours', () {
      final t0 = DateTime(2026, 12, 29, 8, 0);
      final b = TrailForecastBriefing(
        trailId: 'west_highland_way',
        fetchedAt: t0,
        anchors: const [],
      );
      expect(b.isStaleAt(t0.add(const Duration(hours: 11))), isFalse);
      expect(b.isStaleAt(t0.add(const Duration(hours: 13))), isTrue);
    });

    test('Open-Meteo payload decoder handles both single-object and array JSON', () {
      final single = TrailWeatherService.decodeOpenMeteoPayload('{"latitude": 56.8}');
      final multi = TrailWeatherService.decodeOpenMeteoPayload('[{"latitude": 56.8}, {"latitude": 54.5}]');
      expect(single.length, 1);
      expect(multi.length, 2);
    });
  });
}
