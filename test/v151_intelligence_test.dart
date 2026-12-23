import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scotsnow/data/catalog/hills_catalog.dart';
import 'package:scotsnow/data/services/sais_service.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/models/travel_origin.dart';
import 'package:scotsnow/domain/use_cases/scottish_intelligence.dart';
import 'package:scotsnow/domain/use_cases/send_it_calculator.dart';
import 'package:scotsnow/domain/use_cases/weekend_planner.dart';

HillForecast _makeForecast({
  required String hillId,
  double? baseTempC = -1.0,
  double? summitTempC = -4.0,
  double? windMph = 12.0,
  double? gustMph = 18.0,
  double? windDirectionDeg = 225.0,
  double? visibilityM = 15000.0,
  double? cloudCoverLowPct = 20.0,
  double? cloudCoverPct = 25.0,
  double next24SnowCm = 6.0,
  Past48hSummary? past48h,
  bool hasPrecipNext24h = false,
  List<HourlyForecastPoint> next7dHourly = const [],
  List<DailyMountainSummary> daily = const [],
}) {
  final now = DateTime(2026, 2, 12, 9, 0);
  final code = (hasPrecipNext24h || next24SnowCm > 0) ? 73 : 2;
  return HillForecast(
    hillId: hillId,
    fetchedAt: now,
    baseCurrent: ElevationWeatherSnapshot(
      tempC: baseTempC,
      feelsLikeC: baseTempC != null ? baseTempC - 2 : null,
      windMph: windMph,
      gustMph: gustMph,
      weatherCode: code,
      windDirectionDeg: windDirectionDeg,
    ),
    summitCurrent: ElevationWeatherSnapshot(
      tempC: summitTempC,
      feelsLikeC: summitTempC != null ? summitTempC - 4 : null,
      windMph: windMph,
      gustMph: gustMph,
      weatherCode: code,
      windDirectionDeg: windDirectionDeg,
      visibilityM: visibilityM,
      cloudCoverLowPct: cloudCoverLowPct,
      cloudCoverPct: cloudCoverPct,
    ),
    currentFreezingLevelM: 600,
    modelSnowDepthCm: 35,
    models: [
      ModelSnowTotals(
        modelId: 'ukmo',
        modelLabel: 'UK Met Office',
        next24hCm: next24SnowCm,
        next72hCm: next24SnowCm * 2,
        next7dCm: next24SnowCm * 3,
        dailyCm: const [2, 2, 2, 0, 0, 0, 0],
      ),
    ],
    daily: daily,
    next24Hours: next7dHourly.take(24).toList(),
    next7dHourly: next7dHourly,
    past48h: past48h,
    hasPrecipNext24h: hasPrecipNext24h,
  );
}

void main() {
  final glenshee =
      HillsCatalog.allHills.firstWhere((h) => h.id == 'glenshee');
  final cairngorm =
      HillsCatalog.allHills.firstWhere((h) => h.id == 'cairngorm');

  group('ScottishIntelligence.evaluateSurface', () {
    test('detects Cold Pow', () {
      final fc = _makeForecast(
        hillId: glenshee.id,
        summitTempC: -4.0,
        gustMph: 18.0,
        next24SnowCm: 8.0,
      );
      final res = ScottishIntelligence.evaluateSurface(hill: glenshee, forecast: fc);
      expect(res.type, ScottishSurfaceType.coldPow);
    });

    test('detects Wind-Packed Chalk', () {
      final fc = _makeForecast(
        hillId: glenshee.id,
        summitTempC: -3.0,
        gustMph: 38.0,
        next24SnowCm: 5.0,
      );
      final res = ScottishIntelligence.evaluateSurface(hill: glenshee, forecast: fc);
      expect(res.type, ScottishSurfaceType.windPackedChalk);
    });

    test('detects Bulletproof Ice', () {
      final fc = _makeForecast(
        hillId: glenshee.id,
        summitTempC: -3.0,
        gustMph: 15.0,
        next24SnowCm: 0.0,
        past48h: const Past48hSummary(
          snowfallCm: 0.5,
          thawHours: 14,
          minSummitTempC: -2.0,
          maxSummitTempC: 3.5,
          hadRainOrSleet: true,
        ),
      );
      final res = ScottishIntelligence.evaluateSurface(hill: glenshee, forecast: fc);
      expect(res.type, ScottishSurfaceType.bulletproofIce);
    });

    test('detects Wet Cement', () {
      final fc = _makeForecast(
        hillId: glenshee.id,
        baseTempC: 3.0,
        summitTempC: 0.5,
        next24SnowCm: 3.0,
        hasPrecipNext24h: true,
      );
      final res = ScottishIntelligence.evaluateSurface(hill: glenshee, forecast: fc);
      expect(res.type, ScottishSurfaceType.wetCement);
    });

    test('detects Spring Corn', () {
      final fc = _makeForecast(
        hillId: glenshee.id,
        baseTempC: 4.0,
        summitTempC: 1.5,
        next24SnowCm: 0.0,
        hasPrecipNext24h: false,
        past48h: const Past48hSummary(
          snowfallCm: 0.0,
          thawHours: 4,
          minSummitTempC: -3.0,
          maxSummitTempC: 2.0,
          hadRainOrSleet: false,
        ),
      );
      final res = ScottishIntelligence.evaluateSurface(hill: glenshee, forecast: fc);
      expect(res.type, ScottishSurfaceType.springCorn);
    });

    test('returns Unknown when temps are null', () {
      final fc = _makeForecast(
        hillId: glenshee.id,
        baseTempC: null,
        summitTempC: null,
      );
      final res = ScottishIntelligence.evaluateSurface(hill: glenshee, forecast: fc);
      expect(res.type, ScottishSurfaceType.unknown);
    });
  });

  group('ScottishIntelligence.evaluateVisibility', () {
    test('detects Bluebird', () {
      final fc = _makeForecast(
        hillId: glenshee.id,
        visibilityM: 20000,
        cloudCoverLowPct: 10,
        cloudCoverPct: 15,
      );
      final res = ScottishIntelligence.evaluateVisibility(hill: glenshee, forecast: fc);
      expect(res.state, ScottishVisibilityState.bluebird);
    });

    test('detects Inversion Likely on thermal inversion', () {
      final fc = _makeForecast(
        hillId: glenshee.id,
        baseTempC: -2.0,
        summitTempC: 2.0,
        visibilityM: 15000,
        cloudCoverLowPct: 75,
        cloudCoverPct: 20,
      );
      final res = ScottishIntelligence.evaluateVisibility(hill: glenshee, forecast: fc);
      expect(res.state, ScottishVisibilityState.inversionLikely);
    });

    test('detects Clagged In', () {
      final fc = _makeForecast(
        hillId: glenshee.id,
        visibilityM: 400,
        cloudCoverLowPct: 95,
        cloudCoverPct: 95,
      );
      final res = ScottishIntelligence.evaluateVisibility(hill: glenshee, forecast: fc);
      expect(res.state, ScottishVisibilityState.claggedIn);
    });

    test('detects Clear Below Xm', () {
      final fc = _makeForecast(
        hillId: glenshee.id,
        visibilityM: 4000,
        cloudCoverLowPct: 50,
        cloudCoverPct: 55,
      );
      final res = ScottishIntelligence.evaluateVisibility(hill: glenshee, forecast: fc);
      expect(res.state, ScottishVisibilityState.clearBelow);
      expect(res.shortLabel, startsWith('Clear Below '));
    });

    test('returns Unknown when visibility and cloud missing', () {
      final fc = _makeForecast(
        hillId: glenshee.id,
        visibilityM: null,
        cloudCoverLowPct: null,
        cloudCoverPct: null,
      );
      final res = ScottishIntelligence.evaluateVisibility(hill: glenshee, forecast: fc);
      expect(res.state, ScottishVisibilityState.unknown);
    });
  });

  group('ScottishIntelligence.evaluateWindLoading', () {
    test('computes compass direction, leeward aspect, and resort risk', () {
      final fc = _makeForecast(
        hillId: cairngorm.id,
        windDirectionDeg: 225.0,
        gustMph: 36.0,
      );
      final res = ScottishIntelligence.evaluateWindLoading(
        hill: cairngorm,
        forecast: fc,
      );
      expect(res.compassDirection, 'SW');
      expect(res.leewardAspect, 'NE');
      expect(res.risk, WindHoldRisk.moderate);
      expect(res.summaryLine, contains('SW 36 mph → loading NE gullies'));
    });
  });

  group('WeekendPlanner.plan', () {
    test('ranks Big 5, selects best 4h window, and computes Leave-By time', () {
      // Thursday 2026-02-12 -> upcoming weekend is Fri 13, Sat 14, Sun 15.
      final now = DateTime(2026, 2, 12, 12, 0);
      final sat = DateTime(2026, 2, 14);

      final glensheeHours = <HourlyForecastPoint>[
        for (var h = 0; h < 24; h++)
          HourlyForecastPoint(
            time: DateTime(sat.year, sat.month, sat.day, h),
            baseTempC: h < 7 ? -4.0 : -1.5,
            summitTempC: -5.0,
            freezingLevelM: 450,
            summitGustMph: (h >= 10 && h < 14) ? 14.0 : 35.0,
            snowfallCm: (h >= 10 && h < 14) ? 2.5 : 0.0,
            windDirectionDeg: 225,
          ),
      ];

      final glensheeFc = _makeForecast(
        hillId: 'glenshee',
        next7dHourly: glensheeHours,
        daily: [
          DailyMountainSummary(
            date: sat,
            ukmoSnowCm: 10,
            ecmwfSnowCm: 10,
            gfsSnowCm: 10,
            minSummitTempC: -5,
            maxSummitGustMph: 14,
            minFreezingLevelM: 450,
          ),
        ],
      );

      final plans = WeekendPlanner.plan(
        now: now,
        hills: HillsCatalog.allHills,
        forecastsByHill: {'glenshee': glensheeFc},
        routeForHill: (id) => id == 'glenshee'
            ? const RouteEstimate(
                hillId: 'glenshee',
                distanceMiles: 120,
                durationMinutes: 150, // 2h 30m
                isApprox: false,
              )
            : null,
      );

      expect(plans.length, 5);
      expect(plans.first.hill.id, 'glenshee');
      expect(plans.first.bestWindowLabel, '10:00–14:00');
      expect(plans.first.leaveByLabel, 'Sat 07:30');
      expect(plans.first.overnightCarParkTempC, -4.0);
    });
  });

  group('SaisService', () {
    test('returns empty map gracefully on network error or HTTP 500', () async {
      final errService = SaisService(
        client: MockClient((_) async => http.Response('Error', 500)),
      );
      expect(await errService.fetchAll(), isEmpty);

      final throwService = SaisService(
        client: MockClient((_) async => throw Exception('offline')),
      );
      expect(await throwService.fetchAll(), isEmpty);
    });

    test('parses valid RSS feed entries for SAIS regions', () {
      const xml = '''
        <rss><channel>
          <item>
            <title>Glencoe Avalanche Report</title>
            <description>Considerable avalanche hazard above 800m.</description>
          </item>
        </channel></rss>
      ''';
      final parsed = SaisService.parseFeedXml(xml);
      expect(parsed['Glencoe']?.level, SaisHazardLevel.considerable);
    });
  });
}
