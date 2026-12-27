import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scotsnow/data/catalog/hills_catalog.dart';
import 'package:scotsnow/data/catalog/resort_inventory_catalog.dart';
import 'package:scotsnow/data/repositories/hills_repository.dart';
import 'package:scotsnow/data/services/lift_status_service.dart';
import 'package:scotsnow/data/services/open_meteo_service.dart';
import 'package:scotsnow/data/services/preferences_service.dart';
import 'package:scotsnow/data/services/snow_gate_service.dart';
import 'package:scotsnow/domain/models/hill_coverage.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/use_cases/trip_planner_engine.dart';
import 'package:scotsnow/domain/use_cases/wind_direction_helper.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/features/maps/snow_3d_map_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('ScotSnow v1.6.4 Updates', () {
    test('Cairngorm 13-lift alias map resolves every official label to catalog',
        () {
      final catalogNames = ResortInventoryCatalog.forHill('cairngorm')!
          .lifts
          .map((l) => l.name)
          .toSet();
      expect(catalogNames.length, 13);

      const officialToExpected = {
        'Funicular': 'Cairngorm Mountain Railway',
        'Day Lodge Poma': 'Daylodge Poma',
        'Ptarmigan T-Bar': 'Ptarmigan Tow',
        'Coire Na Ciste T-Bar': 'Ciste T-Bar',
        'Coire Cas T-bar': 'Coire Cas T-Bar',
        'Snowbadger Magic Carpet 1': 'Snowbadger Magic Carpet 1',
        'Snowbadger Magic Carpet 2': 'Snowbadger Magic Carpet 2',
        'Sunkid Tow': 'Sunkid Tow',
        'Polar Express Trainer Lift': 'Polar Express Trainer Lift',
      };

      for (final entry in officialToExpected.entries) {
        final mapped =
            ResortLiftStatus.canonicalLiftName('cairngorm', entry.key);
        expect(mapped, entry.value);
        expect(catalogNames.contains(mapped), isTrue);
      }
    });

    test('Silent-empty-parse preservation keeps last-known-good with staleWarning',
        () {
      const prior = ResortLiftStatus(
        hillId: 'cairngorm',
        liftsOpen: 2,
        liftsTotal: 13,
        runsOpen: 1,
        status: 'Partial',
        opsNote: 'Funicular & Magic Carpet 1 open',
      );
      const emptyParse = ResortLiftStatus(
        hillId: 'cairngorm',
        liftsOpen: 0,
        liftsTotal: 13,
        runsOpen: 0,
        status: 'Closed',
      );

      final merged = ResortLiftStatus.mergeWithPrevious(
        previous: {'cairngorm': prior},
        hillId: 'cairngorm',
        parsed: emptyParse,
        parsedRowCount: 0,
      );

      expect(merged, isNotNull);
      expect(merged!.liftsOpen, 2);
      expect(merged.status, 'Partial');
      expect(merged.staleWarning, isTrue);
    });

    test('Traffic Scotland settlement gate parser matches settlement names only',
        () {
      const html = '''
        <div class="container snowgates">
          <div>
            <h2 class="qsf">A82 <span class="road-name">Glencoe</span></h2>
            <p><span class="label">Status: </span>Open</p>
          </div>
          <div>
            <h2 class="qsf">A82 <span class="road-name">Tyndrum</span></h2>
            <p><span class="label">Status: </span>Open</p>
          </div>
          <div>
            <h2 class="qsf">A93 <span class="road-name">Spittal of Glenshee</span></h2>
            <p><span class="label">Status: </span>Open</p>
          </div>
          <div>
            <h2 class="qsf">A93 <span class="road-name">Braemar at caravan park</span></h2>
            <p><span class="label">Status: </span>Closed</p>
          </div>
        </div>
      ''';

      final parsed = TrafficScotlandSnowGateService.parseSnowGatesHtml(html);
      expect(parsed['A82 Glencoe'], 'Open');
      expect(parsed['A93 Spittal of Glenshee'], 'Open');
      expect(parsed['A93 Braemar at caravan park'], 'Closed');

      expect(
        TrafficScotlandSnowGateService.resolveRoadStatusForHill(
          'glencoe',
          parsed,
        ),
        RoadGateStatus.open,
      );
      expect(
        TrafficScotlandSnowGateService.resolveRoadStatusForHill(
          'glenshee',
          parsed,
        ),
        RoadGateStatus.closed,
      );
      expect(
        TrafficScotlandSnowGateService.resolveRoadStatusForHill(
          'glencoe',
          const {'Rannoch Moor': 'Open', 'Cairnwell': 'Open'},
        ),
        RoadGateStatus.unknown,
      );
    });

    test('TripPlannerEngine caps Prime at Good on Clag or wind >= 25 mph', () {
      final hill = HillsCatalog.findById('glencoe')!;
      final now = DateTime(2026, 12, 27, 8, 0);
      final sat = DateTime(2026, 12, 26);
      final sun = DateTime(2026, 12, 27);
      final window = WeekendWindowSpec(
        thursday: DateTime(2026, 12, 24),
        friday: DateTime(2026, 12, 25),
        saturday: sat,
        sunday: sun,
        isLongRange: false,
      );

      HillForecast buildFc({
        required double gustMph,
        required double visibilityM,
        required double directRad,
        required int weatherCode,
      }) {
        final hours = <HourlyForecastPoint>[];
        for (var d = 0; d < 2; d++) {
          final day = d == 0 ? sat : sun;
          for (var h = 9; h <= 16; h++) {
            hours.add(
              HourlyForecastPoint(
                time: DateTime(day.year, day.month, day.day, h),
                baseTempC: 0.0,
                summitTempC: -3.0,
                midTempC: -2.0,
                freezingLevelM: 600.0,
                snowfallCm: 1.5,
                summitGustMph: gustMph,
                midGustMph: gustMph,
                visibilityM: visibilityM,
                directRadiationWm2: directRad,
                diffuseRadiationWm2: 60.0,
                sunshineDurationSec: directRad > 150 ? 3000.0 : 0.0,
                cloudCoverLowPct: visibilityM < 500 ? 95.0 : 10.0,
                cloudCoverPct: visibilityM < 500 ? 98.0 : 15.0,
                weatherCode: weatherCode,
              ),
            );
          }
        }
        return HillForecast(
          hillId: hill.id,
          fetchedAt: now,
          baseCurrent: const ElevationWeatherSnapshot(
            tempC: 0.0,
            feelsLikeC: -4.0,
            windMph: 10.0,
            gustMph: 15.0,
            weatherCode: 73,
          ),
          summitCurrent: ElevationWeatherSnapshot(
            tempC: -3.0,
            feelsLikeC: -9.0,
            windMph: 15.0,
            gustMph: gustMph,
            weatherCode: weatherCode,
          ),
          currentFreezingLevelM: 600.0,
          modelSnowDepthCm: 20.0,
          models: const [],
          daily: const [],
          next7dHourly: hours,
        );
      }

      // 1. Bluebird + 18 mph -> Prime
      final primeEval = TripPlannerEngine.evaluateResort(
        hill: hill,
        forecast: buildFc(
          gustMph: 18.0,
          visibilityM: 20000.0,
          directRad: 320.0,
          weatherCode: 0,
        ),
        window: window,
        routeEstimate: null,
      );
      expect(primeEval.verdict, TripVerdict.prime);

      // 2. Wind 27 mph (>= 25 mph) -> capped at Good
      final windyEval = TripPlannerEngine.evaluateResort(
        hill: hill,
        forecast: buildFc(
          gustMph: 27.0,
          visibilityM: 20000.0,
          directRad: 320.0,
          weatherCode: 0,
        ),
        window: window,
        routeEstimate: null,
      );
      expect(windyEval.verdict, TripVerdict.good);

      // 3. Clag / Whiteout (<500m vis) -> capped at Good
      final clagEval = TripPlannerEngine.evaluateResort(
        hill: hill,
        forecast: buildFc(
          gustMph: 15.0,
          visibilityM: 250.0,
          directRad: 0.0,
          weatherCode: 45,
        ),
        window: window,
        routeEstimate: null,
      );
      expect(clagEval.verdict, TripVerdict.good);
    });

    test('Models Split flags wide >8cm and >40% spread even when min >= 5cm',
        () {
      final fc = HillForecast(
        hillId: 'cairngorm',
        fetchedAt: DateTime.now(),
        baseCurrent: const ElevationWeatherSnapshot(
          tempC: 0.0,
          feelsLikeC: -3.0,
          windMph: 12.0,
          gustMph: 18.0,
          weatherCode: 73,
        ),
        summitCurrent: const ElevationWeatherSnapshot(
          tempC: -3.0,
          feelsLikeC: -9.0,
          windMph: 20.0,
          gustMph: 28.0,
          weatherCode: 73,
        ),
        currentFreezingLevelM: 700.0,
        modelSnowDepthCm: 15.0,
        models: const [
          ModelSnowTotals(
            modelId: 'ukmo',
            modelLabel: 'UKMO',
            next24hCm: 2.0,
            next72hCm: 10.0,
            next7dCm: 10.0,
            dailyCm: [10.0],
          ),
          ModelSnowTotals(
            modelId: 'ecmwf',
            modelLabel: 'ECMWF',
            next24hCm: 3.0,
            next72hCm: 12.0,
            next7dCm: 12.0,
            dailyCm: [12.0],
          ),
          ModelSnowTotals(
            modelId: 'gfs',
            modelLabel: 'GFS',
            next24hCm: 8.0,
            next72hCm: 24.0,
            next7dCm: 24.0,
            dailyCm: [24.0],
          ),
        ],
        daily: const [],
      );

      expect(fc.agreement7d, SnowModelAgreement.spread);
      expect(fc.agreement7d.label, 'Models Split');
    });

    test('Wind-Scour Risk flags snow > 10cm with gusts >= 35mph', () {
      expect(
        HillForecast.hasWindScourRisk(snowCm: 12.5, gustMph: 38.0),
        isTrue,
      );
      expect(
        HillForecast.hasWindScourRisk(snowCm: 8.0, gustMph: 42.0),
        isFalse,
      );
      expect(
        HillForecast.hasWindScourRisk(snowCm: 16.0, gustMph: 30.0),
        isFalse,
      );
    });

    test('LeeSlopeDriftMath computes downwind lee aspect and slope/wind guards',
        () {
      // 270° W wind blows East (90°) -> East-facing 25° slope at 22 mph is lee-loaded
      expect(LeeSlopeDriftMath.downwindDegrees(270), 90.0);
      expect(
        LeeSlopeDriftMath.isLeeLoaded(
          slopeDeg: 25.0,
          aspectDeg: 90.0,
          windOriginDeg: 270.0,
          windMph: 22.0,
          hasSnow: true,
        ),
        isTrue,
      );
      // 225° SW wind blows NE (45°)
      expect(
        LeeSlopeDriftMath.isLeeLoaded(
          slopeDeg: 30.0,
          aspectDeg: 45.0,
          windOriginDeg: 225.0,
          windMph: 24.0,
          hasSnow: true,
        ),
        isTrue,
      );
      // Windward West-facing slope (270°) under West wind (270°) is scoured, not loaded
      expect(
        LeeSlopeDriftMath.isLeeLoaded(
          slopeDeg: 25.0,
          aspectDeg: 270.0,
          windOriginDeg: 270.0,
          windMph: 24.0,
          hasSnow: true,
        ),
        isFalse,
      );
      // Guards: slope < 15°, slope > 40°, wind < 18 mph, or no snow
      expect(
        LeeSlopeDriftMath.isLeeLoaded(
          slopeDeg: 10.0,
          aspectDeg: 90.0,
          windOriginDeg: 270.0,
          windMph: 24.0,
          hasSnow: true,
        ),
        isFalse,
      );
      expect(
        LeeSlopeDriftMath.isLeeLoaded(
          slopeDeg: 25.0,
          aspectDeg: 90.0,
          windOriginDeg: 270.0,
          windMph: 14.0,
          hasSnow: true,
        ),
        isFalse,
      );
    });

    test('3D viewer HTML, bridge payload & transparent vector notification icon exist',
        () async {
      final htmlFile = File('assets/maps/snow_3d_viewer.html');
      expect(htmlFile.existsSync(), isTrue);
      final html = htmlFile.readAsStringSync();
      expect(html, contains('maplibre-gl@6.23.1'));
      expect(html, contains('addProtocol'));
      expect(html, contains('scotsnow-weather'));
      expect(html, contains('pointer-events: none'));
      expect(html, contains('OpenSnowMap.org'));

      expect(
        File('android/app/src/main/res/drawable/ic_stat_scotsnow.xml')
            .existsSync(),
        isTrue,
      );
      expect(
        File('android/app/src/main/res/drawable/ic_stat_scotsnow.png')
            .existsSync(),
        isFalse,
      );

      SharedPreferences.setMockInitialValues({'has_completed_onboarding': true});
      final prefs = PreferencesService(await SharedPreferences.getInstance());
      final vm = AppStateViewModel(
        hillsRepository: HillsRepository(
          openMeteoService: OpenMeteoService(),
          preferencesService: prefs,
        ),
        preferencesService: prefs,
      );
      final payload = Snow3DMapView.buildBridgePayload(
        vm,
        'cairngorm',
        isDark: false,
        isInline: true,
      );
      expect((payload['resorts'] as List).length, 5);
    });
  });
}
