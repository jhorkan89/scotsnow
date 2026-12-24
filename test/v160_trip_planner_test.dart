import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scotsnow/data/catalog/hills_catalog.dart';
import 'package:scotsnow/data/catalog/resort_travel_catalog.dart';
import 'package:scotsnow/data/services/open_meteo_service.dart';
import 'package:scotsnow/data/services/postcode_travel_service.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/models/travel_origin.dart';
import 'package:scotsnow/domain/use_cases/trip_planner_engine.dart';
import 'package:scotsnow/domain/use_cases/watched_weekend_evaluator.dart';

void main() {
  final glenshee =
      HillsCatalog.allHills.firstWhere((h) => h.id == 'glenshee');
  final glencoe =
      HillsCatalog.allHills.firstWhere((h) => h.id == 'glencoe');

  group('Partial & outcode UK postcode lookups', () {
    test('normalizes and validates full, sector (G1 1, EH2 2), and outcodes (PH1, DD1, AB11)',
        () {
      expect(TravelOrigin.isValidUkPostcode('G1 1'), isTrue);
      expect(TravelOrigin.isValidUkPostcode('EH2 2'), isTrue);
      expect(TravelOrigin.isValidUkPostcode('PH1'), isTrue);
      expect(TravelOrigin.isValidUkPostcode('DD1'), isTrue);
      expect(TravelOrigin.isValidUkPostcode('AB11'), isTrue);
      expect(TravelOrigin.extractOutcode('G1 1'), 'G1');
      expect(TravelOrigin.extractOutcode('EH2 2'), 'EH2');
      expect(TravelOrigin.extractOutcode('PH1'), 'PH1');
      expect(TravelOrigin.extractOutcode('NE6 5XX'), isNull);
    });

    test('sector code strips trailing digit and queries /outcodes/{outcode}',
        () async {
      final client = MockClient((req) async {
        expect(req.url.path, '/outcodes/G1');
        return http.Response(
          jsonEncode({
            'status': 200,
            'result': {
              'outcode': 'G1',
              'latitude': 55.8609,
              'longitude': -4.2514,
            },
          }),
          200,
        );
      });

      final service = PostcodeTravelService(client: client);
      final res = await service.lookupPostcode('G1 1');
      expect(res.isSuccess, isTrue);
      expect(res.origin!.postcode, 'G1 1');
      expect(res.origin!.latitude, closeTo(55.8609, 0.001));
    });

    test('formats drive badge with primary Scottish road label', () {
      const route = RouteEstimate(
        hillId: 'glencoe',
        distanceMiles: 110,
        durationMinutes: 135,
        isApprox: false,
      );
      expect(
        TripPlannerEngine.formatDriveBadge(glencoe, route),
        '2h 15m (110 mi) via A82',
      );
    });
  });

  group('Weekend date rollover & daytime-only gust filtering', () {
    test('rolls over This Weekend after Sunday 16:00 local time', () {
      // Sunday 2026-12-27 15:30 -> still Sat 26 - Sun 27 Dec
      final beforeRoll = TripPlannerEngine.resolveWeekends(
        DateTime(2026, 12, 27, 15, 30),
      );
      expect(beforeRoll.thisWeekend.weekendStartIso, '2026-12-26');
      expect(beforeRoll.nextWeekend.weekendStartIso, '2027-01-02');

      // Sunday 2026-12-27 16:00 -> advances to Sat 2 - Sun 3 Jan
      final afterRoll = TripPlannerEngine.resolveWeekends(
        DateTime(2026, 12, 27, 16, 0),
      );
      expect(afterRoll.thisWeekend.weekendStartIso, '2027-01-02');
      expect(afterRoll.nextWeekend.weekendStartIso, '2027-01-09');
    });

    test('ignores overnight 60 mph gales and triggers Wind Hold only on 09:00–16:00 gusts',
        () {
      final window = TripPlannerEngine.resolveWeekends(
        DateTime(2026, 12, 24, 12, 0),
      ).thisWeekend;

      final overnightGaleHours = <HourlyForecastPoint>[
        for (final day in [window.thursday, window.friday, window.saturday, window.sunday])
          for (var h = 0; h < 24; h++)
            HourlyForecastPoint(
              time: DateTime(day.year, day.month, day.day, h),
              baseTempC: 0.0,
              summitTempC: -3.0,
              freezingLevelM: 550.0,
              // 62 mph overnight at 02:00, calm 18 mph during 09:00-16:00!
              summitGustMph: (h >= 9 && h <= 16) ? 18.0 : 62.0,
              snowfallCm: (day == window.friday) ? 0.6 : 0.0,
            ),
      ];

      final fcCalmDay = HillForecast(
        hillId: glencoe.id,
        fetchedAt: DateTime(2026, 12, 24, 12, 0),
        baseCurrent: const ElevationWeatherSnapshot(
          tempC: 0,
          feelsLikeC: -2,
          windMph: 10,
          gustMph: 18,
          weatherCode: 73,
        ),
        summitCurrent: const ElevationWeatherSnapshot(
          tempC: -3,
          feelsLikeC: -6,
          windMph: 12,
          gustMph: 18,
          weatherCode: 73,
        ),
        currentFreezingLevelM: 550,
        modelSnowDepthCm: 35,
        models: const [],
        daily: const [],
        next14dHourly: overnightGaleHours,
      );

      final evalCalm = TripPlannerEngine.evaluateResort(
        hill: glencoe,
        forecast: fcCalmDay,
        window: window,
        routeEstimate: null,
      );
      expect(evalCalm.peakDaytimeGustMph, 18.0);
      expect(evalCalm.verdict, TripVerdict.prime);

      // Now put 48 mph during 11:00 lift hours -> Wind Hold!
      final windyDayHours = overnightGaleHours
          .map(
            (pt) => (pt.time.day == window.saturday.day && pt.time.hour == 11)
                ? HourlyForecastPoint(
                    time: pt.time,
                    baseTempC: pt.baseTempC,
                    summitTempC: pt.summitTempC,
                    freezingLevelM: pt.freezingLevelM,
                    summitGustMph: 48.0,
                    snowfallCm: pt.snowfallCm,
                  )
                : pt,
          )
          .toList();

      final fcWindyDay = HillForecast(
        hillId: glencoe.id,
        fetchedAt: DateTime(2026, 12, 24, 12, 0),
        baseCurrent: fcCalmDay.baseCurrent,
        summitCurrent: fcCalmDay.summitCurrent,
        currentFreezingLevelM: 550,
        modelSnowDepthCm: 35,
        models: const [],
        daily: const [],
        next14dHourly: windyDayHours,
      );
      final evalWindy = TripPlannerEngine.evaluateResort(
        hill: glencoe,
        forecast: fcWindyDay,
        window: window,
        routeEstimate: null,
      );
      expect(evalWindy.peakDaytimeGustMph, 48.0);
      expect(evalWindy.verdict, TripVerdict.windHold);
    });
  });

  group('14-day Open-Meteo null UKMO fallback', () {
    test('handles null UKMO values on days 8–14 cleanly using ECMWF + GFS', () {
      final now = DateTime.utc(2026, 12, 24, 10, 0);
      const totalHours = 336; // 14 days
      final times = List<String>.generate(
        totalHours,
        (i) => now.add(Duration(hours: i)).toIso8601String(),
      );
      // UKMO populated only for first 144h, null after!
      final ukmoSnow = List<double?>.generate(
        totalHours,
        (i) => i < 144 ? 0.5 : null,
      );
      final ecmwfSnow = List<double>.filled(totalHours, 0.4);
      final gfsSnow = List<double>.filled(totalHours, 0.6);

      final baseJson = jsonEncode([
        {
          'hourly': {
            'time': times,
            'temperature_2m_ecmwf_ifs025': List<double>.filled(totalHours, 1.0),
            'wind_gusts_10m_ecmwf_ifs025': List<double>.filled(totalHours, 20.0),
          },
        },
      ]);
      final summitJson = jsonEncode([
        {
          'hourly': {
            'time': times,
            'temperature_2m_ecmwf_ifs025': List<double>.filled(totalHours, -3.0),
            'wind_gusts_10m_ecmwf_ifs025': List<double>.filled(totalHours, 24.0),
            'freezing_level_height_gfs_seamless': List<double>.filled(totalHours, 600.0),
            'snowfall_ukmo_seamless': ukmoSnow,
            'snowfall_ecmwf_ifs025': ecmwfSnow,
            'snowfall_gfs_seamless': gfsSnow,
          },
        },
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
      expect(fc.next14dHourly.length, 336);
      expect(fc.next14dHourly[240].ukmoSnowCm, isNull);
      expect(fc.next14dHourly[240].snowfallCm, closeTo(0.5, 0.01));
    });
  });

  group('Public transit & Places to Stay', () {
    test('provides transit routes for all Big 5 and Fri–Sun Booking URLs', () {
      for (final id in ['cairngorm', 'glencoe', 'nevis_range', 'glenshee', 'lecht']) {
        final transit = ResortTravelCatalog.transitFor(id);
        expect(transit.steps, isNotEmpty);
        expect(transit.links, isNotEmpty);
        final stays = ResortTravelCatalog.staysFor(
          hillId: id,
          fridayIso: '2026-12-25',
          sundayIso: '2026-12-27',
        );
        expect(stays.length, 4);
        expect(stays.first.url, contains('checkin=2026-12-25'));
        expect(stays.first.url, contains('checkout=2026-12-27'));
      }
      expect(
        ResortTravelCatalog.transitFor('lecht').cautionNote,
        contains('self-drive recommended'),
      );
    });
  });

  group('WatchedWeekendEvaluator hysteresis', () {
    test('detects verdict flip, >=5cm swing, 45mph crossing, cooldown, Wind Hold bypass, and Sun 15:00 expiry',
        () {
      final now = DateTime(2026, 12, 24, 12, 0);
      final watch = WatchedWeekend(
        hillId: glenshee.id,
        hillName: glenshee.name,
        weekendStartIso: '2026-12-26',
        weekendEndIso: '2026-12-27',
        snapshotVerdict: TripVerdict.marginal.name,
        snapshotTotalSnowCm: 3.0,
        snapshotPeakDaytimeGustMph: 25.0,
        createdAtMs: now.millisecondsSinceEpoch,
      );

      // Minor 2cm drift -> suppressed
      expect(
        WatchedWeekendEvaluator.evaluateShift(
          watch: watch,
          newVerdict: TripVerdict.marginal,
          newTotalSnowCm: 5.0,
          newPeakDaytimeGustMph: 28.0,
          now: now,
          quietHoursEnabled: true,
        ).shouldNotify,
        isFalse,
      );

      // >=5cm snow swing -> triggers
      expect(
        WatchedWeekendEvaluator.evaluateShift(
          watch: watch,
          newVerdict: TripVerdict.marginal,
          newTotalSnowCm: 8.5,
          newPeakDaytimeGustMph: 28.0,
          now: now,
          quietHoursEnabled: true,
        ).shouldNotify,
        isTrue,
      );

      // Inside 12h cooldown -> normal shift suppressed
      final cooledWatch = watch.copyWith(
        lastNotifiedAtMs: now.subtract(const Duration(hours: 4)).millisecondsSinceEpoch,
      );
      expect(
        WatchedWeekendEvaluator.evaluateShift(
          watch: cooledWatch,
          newVerdict: TripVerdict.good,
          newTotalSnowCm: 9.0,
          newPeakDaytimeGustMph: 22.0,
          now: now,
          quietHoursEnabled: true,
        ).shouldNotify,
        isFalse,
      );

      // Wind Hold downgrade bypasses 12h cooldown!
      final windBypass = WatchedWeekendEvaluator.evaluateShift(
        watch: cooledWatch,
        newVerdict: TripVerdict.windHold,
        newTotalSnowCm: 9.0,
        newPeakDaytimeGustMph: 50.0,
        now: now,
        quietHoursEnabled: true,
      );
      expect(windBypass.shouldNotify, isTrue);
      expect(windBypass.isWindHoldDowngrade, isTrue);

      // Quiet hours 23:00 -> suppressed
      expect(
        WatchedWeekendEvaluator.evaluateShift(
          watch: watch,
          newVerdict: TripVerdict.windHold,
          newTotalSnowCm: 9.0,
          newPeakDaytimeGustMph: 50.0,
          now: DateTime(2026, 12, 24, 23, 0),
          quietHoursEnabled: true,
        ).shouldNotify,
        isFalse,
      );

      // Expired after Sunday 15:00
      expect(watch.isExpired(DateTime(2026, 12, 27, 15, 0)), isTrue);
    });
  });
}
