import 'dart:io';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/data/catalog/hills_catalog.dart';
import 'package:scotsnow/data/catalog/resort_inventory_catalog.dart';
import 'package:scotsnow/data/repositories/hills_repository.dart';
import 'package:scotsnow/data/services/lift_status_service.dart';
import 'package:scotsnow/data/services/local_cache_service.dart';
import 'package:scotsnow/data/services/open_meteo_service.dart';
import 'package:scotsnow/data/services/preferences_service.dart';
import 'package:scotsnow/data/services/sais_service.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/use_cases/scottish_intelligence.dart';
import 'package:scotsnow/domain/use_cases/wind_direction_helper.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/wind_direction_badge.dart';
import 'package:scotsnow/ui/features/hills/views/hill_detail_screen.dart';
import 'package:scotsnow/ui/features/hills/widgets/hourly_trend_chart.dart';
import 'package:scotsnow/ui/features/snow_tracker/views/snow_tracker_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('ScotSnow v1.6.3 Polish', () {
    test('WindDirectionHelper converts origin degrees to travel direction', () {
      // 270° W wind blows East (90° right)
      expect(WindDirectionHelper.travelDegreesFromOrigin(270), 90.0);
      expect(WindDirectionHelper.cardinal8(270), 'W');
      expect(WindDirectionHelper.travelArrowGlyph(270), '→');

      // 225° SW wind blows NE (45° up-right)
      expect(WindDirectionHelper.travelDegreesFromOrigin(225), 45.0);
      expect(WindDirectionHelper.cardinal8(225), 'SW');
      expect(WindDirectionHelper.travelArrowGlyph(225), '↗');

      // 0° N wind blows South (180° down)
      expect(WindDirectionHelper.travelDegreesFromOrigin(0), 180.0);
      expect(WindDirectionHelper.cardinal8(0), 'N');
      expect(WindDirectionHelper.travelArrowGlyph(0), '↓');
    });

    test('Open-Meteo batched URI uses 3 slots for real-snow and 1 for dry slopes',
        () {
      final uri = OpenMeteoService().buildCombinedBatchUri(HillsCatalog.allHills);
      final elevations = uri.queryParameters['elevation']!.split(',');
      final realSnowCount =
          HillsCatalog.allHills.where((h) => h.category.isRealSnow).length;
      final drySlopeCount =
          HillsCatalog.allHills.where((h) => !h.category.isRealSnow).length;

      expect(elevations.length, realSnowCount * 3 + drySlopeCount * 1);
      expect(uri.queryParameters['forecast_days'], '14');
      expect(uri.queryParameters['hourly'], contains('wind_direction_10m'));
    });

    test('LocalCacheService stores combined forecast JSON in file only', () async {
      SharedPreferences.setMockInitialValues({});
      final tempDir = await Directory.systemTemp.createTemp('scotsnow_v163_cache');
      addTearDown(() => tempDir.delete(recursive: true));

      final cache = LocalCacheService(baseDir: tempDir);
      const payload = '{"combined":"ok"}';
      final savedAt = DateTime.utc(2026, 12, 26, 12, 0);
      await cache.saveCombinedForecastJson(
        combinedJson: payload,
        hillIds: const ['glencoe', 'hillend'],
        slotsPerHill: const [3, 1],
        fetchedAt: savedAt,
      );

      final loaded = await cache.loadCombinedForecastJson();
      expect(loaded?.combinedJson, payload);
      expect(loaded?.hillIds, const ['glencoe', 'hillend']);
      expect(loaded?.slotsPerHill, const [3, 1]);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), isEmpty);
    });

    test('Mid-mountain Slopes elevations & wind-hold thresholds are configured',
        () {
      expect(HillsCatalog.findById('cairngorm')!.midElevationM, 920);
      expect(HillsCatalog.findById('glencoe')!.midElevationM, 850);
      expect(HillsCatalog.findById('nevis_range')!.midElevationM, 890);
      expect(HillsCatalog.findById('glenshee')!.midElevationM, 840);
      expect(HillsCatalog.findById('lecht')!.midElevationM, 705);

      expect(HillsCatalog.findById('glencoe')!.windHoldMph, 35);
      expect(HillsCatalog.findById('nevis_range')!.windHoldMph, 38);
      expect(HillsCatalog.findById('cairngorm')!.windHoldMph, 45);
    });

    test('Thin / Patchy guard triggers when modelDepth < 3cm and no pistes open',
        () {
      final hill = HillsCatalog.findById('glencoe')!;
      final lowDepthFc = HillForecast(
        hillId: hill.id,
        fetchedAt: DateTime.now(),
        models: const [],
        daily: const [],
        currentFreezingLevelM: 900,
        baseCurrent: const ElevationWeatherSnapshot(
          tempC: 2.0,
          feelsLikeC: -1.0,
          windMph: 10,
          gustMph: 15,
          weatherCode: 3,
        ),
        midCurrent: const ElevationWeatherSnapshot(
          tempC: 0.5,
          feelsLikeC: -3.5,
          windMph: 14,
          gustMph: 20,
          weatherCode: 3,
        ),
        summitCurrent: const ElevationWeatherSnapshot(
          tempC: -1.0,
          feelsLikeC: -6.0,
          windMph: 18,
          gustMph: 25,
          weatherCode: 3,
        ),
        modelSnowDepthCm: 1.2,
      );

      final closedRes = ScottishIntelligence.evaluateSurface(
        hill: hill,
        forecast: lowDepthFc,
        hasOpenPistes: false,
      );
      expect(closedRes.type, ScottishSurfaceType.thinPatchy);

      final openRes = ScottishIntelligence.evaluateSurface(
        hill: hill,
        forecast: lowDepthFc,
        hasOpenPistes: true,
      );
      expect(openRes.type, isNot(ScottishSurfaceType.thinPatchy));
    });

    test('SAIS parser matches flexible class attributes and guards winter months',
        () {
      const sampleHtml = '''
        <div class="forecast-grid">
          <a href="/forecasts/lochaber" class="box card-item sais-considerable active">
            <h3>Lochaber</h3>
            <p>Considerable avalanche hazard above 900m</p>
          </a>
          <a href="/forecasts/cairngorms" class="sais-moderate box">
            <h3>Northern Cairngorms</h3>
          </a>
          <a href="/forecasts/glencoe" class="box sais-very-high">
            <h3>Glencoe</h3>
          </a>
        </div>
      ''';

      final parsed = SaisService.parseHomepageHtml(sampleHtml);
      expect(parsed['Lochaber']?.level, SaisHazardLevel.considerable);
      expect(parsed['Northern Cairngorms']?.level, SaisHazardLevel.moderate);
      expect(parsed['Glencoe']?.level, SaisHazardLevel.veryHigh);

      // Dec-Apr never falls back to Off-season
      expect(SaisService.isWinterSeason(DateTime(2026, 1, 15)), isTrue);
      expect(
        SaisService.fallbackLevel(DateTime(2026, 2, 1)),
        SaisHazardLevel.checkBulletin,
      );
      expect(
        SaisService.fallbackLevel(DateTime(2026, 12, 26)),
        SaisHazardLevel.checkBulletin,
      );

      // May-Nov falls back to Off-season
      expect(SaisService.isWinterSeason(DateTime(2026, 7, 15)), isFalse);
      expect(
        SaisService.fallbackLevel(DateTime(2026, 8, 1)),
        SaisHazardLevel.offSeason,
      );
    });

    test('HourlyTrendChartCard.computeTempAxisBounds aligns 0°C on grid step',
        () {
      final bounds = HourlyTrendChartCard.computeTempAxisBounds([-3.4, 1.8, 5.1]);
      expect(bounds.minV <= -3.4, isTrue);
      expect(bounds.maxV >= 5.1, isTrue);
      expect(bounds.ticks, contains(0.0));
    });

    test('SnowTrackerScreen 7-day header sum matches active daily rows & drops elapsed days',
        () {
      final now = DateTime(2026, 12, 26, 14, 0);
      final days = [
        DailyMountainSummary(
          date: DateTime(2026, 12, 25), // yesterday (elapsed)
          ukmoSnowCm: 10,
          ecmwfSnowCm: 10,
          gfsSnowCm: 10,
          minSummitTempC: -2,
          maxSummitGustMph: 20,
          minFreezingLevelM: 700,
        ),
        ...List.generate(7, (i) {
          return DailyMountainSummary(
            date: DateTime(2026, 12, 26 + i),
            ukmoSnowCm: 2.0 + i,
            ecmwfSnowCm: 3.0 + i,
            gfsSnowCm: 1.0 + i,
            minSummitTempC: -2,
            maxSummitGustMph: 20,
            minFreezingLevelM: 700,
          );
        }),
      ];

      final active = SnowTrackerScreen.filterActiveDaily(days, now: now);
      expect(active.length, 7);
      expect(active.first.date, DateTime(2026, 12, 26));

      final totals = SnowTrackerScreen.sevenDayTotalsFromDaily(active);
      final sumUkmo = active.fold<double>(0, (s, d) => s + d.ukmoSnowCm);
      final sumEcmwf = active.fold<double>(0, (s, d) => s + d.ecmwfSnowCm);
      final sumGfs = active.fold<double>(0, (s, d) => s + d.gfsSnowCm);

      expect(totals.ukmo, closeTo(sumUkmo, 1e-6));
      expect(totals.ecmwf, closeTo(sumEcmwf, 1e-6));
      expect(totals.gfs, closeTo(sumGfs, 1e-6));
    });

    test('Big Snow Dump populates all 5 Big 5 resorts & partial-open dot rule works',
        () async {
      SharedPreferences.setMockInitialValues({'has_completed_onboarding': true});
      final prefs = PreferencesService(await SharedPreferences.getInstance());
      final vm = AppStateViewModel(
        hillsRepository: HillsRepository(
          openMeteoService: OpenMeteoService(),
          preferencesService: prefs,
        ),
        preferencesService: prefs,
      );
      vm.setQaPreset(QaSimulationPreset.bigSnowDump);

      for (final id in const [
        'glencoe',
        'nevis_range',
        'cairngorm',
        'glenshee',
        'lecht',
      ]) {
        final live = vm.liveLiftStatusFor(id);
        expect(live, isNotNull, reason: 'Missing Big Snow Dump live status for $id');
        expect(live!.liftsOpen, greaterThan(0));
      }

      // Partial-open with empty per-lift map -> verifyOfficial (amber)
      const partial = ResortLiftStatus(
        hillId: 'cairngorm',
        status: 'Open',
        liftsOpen: 6,
        liftsTotal: 13,
        runsOpen: 14,
        liftStatuses: {},
      );
      expect(
        HillDetailScreen.resolveLiftDotState(
          liftName: 'Daylodge Poma',
          live: partial,
        ),
        LiftDotState.verifyOfficial,
      );

      // 100% open -> open (green)
      const allOpen = ResortLiftStatus(
        hillId: 'glencoe',
        status: 'Open',
        liftsOpen: 8,
        liftsTotal: 8,
        runsOpen: 20,
        liftStatuses: {},
      );
      expect(
        HillDetailScreen.resolveLiftDotState(
          liftName: 'Access Chair',
          live: allOpen,
        ),
        LiftDotState.open,
      );
    });

    testWidgets('All 9 local SVGs exist and WindDirectionBadge renders cleanly',
        (tester) async {
      final expectedSvgs = [
        ...LiftType.values.map((t) => t.svgAssetPath),
        'assets/icons/nav_traffic_scotland.svg',
        'assets/icons/nav_google_maps.svg',
        'assets/icons/nav_waze.svg',
      ];
      for (final path in expectedSvgs) {
        expect(File(path).existsSync(), isTrue, reason: 'Missing SVG: $path');
      }

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                const WindDirectionBadge(
                  speedMph: 28,
                  windDirectionDeg: 225,
                  size: 26,
                ),
                const WindDirectionBadge(
                  speedMph: 14,
                  windDirectionDeg: 270,
                  size: 20,
                ),
                SvgPicture.asset(
                  LiftType.funicular.svgAssetPath,
                  width: 18,
                  height: 18,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(WindDirectionBadge), findsNWidgets(2));
      expect(find.byType(SvgPicture), findsOneWidget);
    });
  });
}
