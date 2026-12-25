import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/data/catalog/hills_catalog.dart';
import 'package:scotsnow/data/repositories/hills_repository.dart';
import 'package:scotsnow/data/services/local_cache_service.dart';
import 'package:scotsnow/data/services/open_meteo_service.dart';
import 'package:scotsnow/data/services/preferences_service.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/models/travel_origin.dart';
import 'package:scotsnow/domain/use_cases/trip_planner_engine.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/atmospheric_glass.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('uk.co.scotsnow/home_widget'),
      (call) async => null,
    );
  });

  testWidgets('AnimatedTelemetryBar renders no coloured fill when fraction is 0',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 200,
            child: AnimatedTelemetryBar(
              fraction: 0.0,
              color: Colors.cyan,
              height: 6,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TweenAnimationBuilder<double>), findsNothing);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 200,
            child: AnimatedTelemetryBar(
              fraction: 0.01,
              color: Colors.cyan,
              height: 6,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TweenAnimationBuilder<double>), findsOneWidget);
  });

  test('Pin to Top floats starred hills & Custom Order persists via PreferencesService',
      () async {
    SharedPreferences.setMockInitialValues({
      'has_completed_onboarding': true,
      'favourite_hill_ids': ['lecht'],
    });
    final prefs = PreferencesService(await SharedPreferences.getInstance());
    final vm = AppStateViewModel(
      hillsRepository: HillsRepository(
        openMeteoService: OpenMeteoService(),
        preferencesService: prefs,
      ),
      preferencesService: prefs,
    );

    // Pin to Top under Best Conditions & Incoming Snow & Shortest Drive
    for (final mode in [
      HillSortMode.bestConditions,
      HillSortMode.incomingSnow,
      HillSortMode.shortestDrive,
    ]) {
      vm.setSortMode(mode);
      expect(vm.filteredAndSortedHills.first.hill.id, 'lecht');
    }

    // Custom Order ignores pin-to-top and persists user drag order
    vm.setSortMode(HillSortMode.customOrder);
    final initial = vm.filteredAndSortedHills.map((e) => e.hill.id).toList();
    expect(initial.length, 5);
    await vm.reorderVisibleHills(0, 3);
    final reordered = vm.filteredAndSortedHills.map((e) => e.hill.id).toList();
    expect(reordered[2], initial[0]);
    expect(prefs.getCustomHillOrder(), containsAllInOrder(reordered));
  });

  test('TripPlannerEngine computes pre-weekend retained snowpack and Freeze Sea Level',
      () {
    expect(TripPlannerEngine.formatFreezingLevel(8.0), 'Freeze Sea Level');
    expect(TripPlannerEngine.formatFreezingLevel(49.0), 'Freeze Sea Level');
    expect(
      TripPlannerEngine.formatFreezingLevel(8.0, prefix: false),
      'Sea Level',
    );
    expect(TripPlannerEngine.formatFreezingLevel(650.0), 'Freeze 650m');
    expect(TripPlannerEngine.formatFreezingLevel(null), 'Freeze --');

    final glenshee =
        HillsCatalog.allHills.firstWhere((h) => h.id == 'glenshee');
    final window = TripPlannerEngine.resolveWeekends(
      DateTime(2026, 12, 24, 12, 0),
    ).thisWeekend;

    // 12 cm of cold snow on Monday/Tuesday (4–5 days before Saturday)
    final coldPastHours = <HourlyForecastPoint>[
      for (var d = 1; d <= 5; d++)
        HourlyForecastPoint(
          time: window.saturday.subtract(Duration(days: d, hours: -12)),
          baseTempC: -2.0,
          summitTempC: -4.0,
          freezingLevelM: 500.0,
          summitGustMph: 16.0,
          snowfallCm: d >= 3 ? 4.0 : 0.0, // 12 cm early in the week
          rainMm: 0.0,
        ),
    ];
    final weekendHours = <HourlyForecastPoint>[
      for (final day in [window.saturday, window.sunday])
        HourlyForecastPoint(
          time: DateTime(day.year, day.month, day.day, 11),
          baseTempC: -1.0,
          summitTempC: -3.0,
          freezingLevelM: 550.0,
          summitGustMph: 18.0,
          snowfallCm: 1.0,
        ),
    ];

    final coldFc = HillForecast(
      hillId: glenshee.id,
      fetchedAt: DateTime(2026, 12, 24, 12, 0),
      baseCurrent: const ElevationWeatherSnapshot(
        tempC: -1,
        feelsLikeC: -3,
        windMph: 10,
        gustMph: 16,
        weatherCode: 73,
      ),
      summitCurrent: const ElevationWeatherSnapshot(
        tempC: -4,
        feelsLikeC: -7,
        windMph: 12,
        gustMph: 18,
        weatherCode: 73,
      ),
      currentFreezingLevelM: 500,
      modelSnowDepthCm: 25,
      models: const [],
      daily: const [],
      past7dHourly: coldPastHours,
      next14dHourly: weekendHours,
    );

    final coldEval = TripPlannerEngine.evaluateResort(
      hill: glenshee,
      forecast: coldFc,
      window: window,
      routeEstimate: const RouteEstimate(
        hillId: 'glenshee',
        distanceMiles: 90,
        durationMinutes: 110,
        isApprox: false,
      ),
    );
    expect(coldEval.weekBuildUpCm, closeTo(12.0, 0.01));
    expect(coldEval.verdict, TripVerdict.prime);

    // Add heavy rain + warm hours on Thursday/Friday -> reduces retained snowpack
    final rainyHours = [
      ...coldPastHours,
      for (var h = 0; h < 6; h++)
        HourlyForecastPoint(
          time: window.friday.add(Duration(hours: 10 + h)),
          baseTempC: 6.0,
          summitTempC: 4.0,
          freezingLevelM: 1400.0,
          summitGustMph: 20.0,
          snowfallCm: 0.0,
          rainMm: 3.0,
        ),
    ];
    final rainyFc = HillForecast(
      hillId: glenshee.id,
      fetchedAt: coldFc.fetchedAt,
      baseCurrent: coldFc.baseCurrent,
      summitCurrent: coldFc.summitCurrent,
      currentFreezingLevelM: 500,
      modelSnowDepthCm: 25,
      models: const [],
      daily: const [],
      past7dHourly: rainyHours,
      next14dHourly: weekendHours,
    );
    final rainyEval = TripPlannerEngine.evaluateResort(
      hill: glenshee,
      forecast: rainyFc,
      window: window,
      routeEstimate: null,
    );
    expect(rainyEval.weekBuildUpCm, lessThan(coldEval.weekBuildUpCm));
  });

  test('LocalCacheService stores independent Yesterday/Today snapshots per camKey',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('scotsnow_cam_test_');
    addTearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    final cache = LocalCacheService(baseDir: tempDir);
    final day1 = DateTime(2026, 12, 23, 12);
    final day2 = DateTime(2026, 12, 24, 12);

    await cache.saveWebcamSnapshot(
      'cairngorm',
      Uint8List.fromList([1, 2, 3]),
      now: day1,
      camKey: 'primary',
    );
    await cache.saveWebcamSnapshot(
      'cairngorm',
      Uint8List.fromList([4, 5, 6]),
      now: day2,
      camKey: 'primary',
    );

    await cache.saveWebcamSnapshot(
      'cairngorm',
      Uint8List.fromList([10, 20]),
      now: day1,
      camKey: 'cam_1_lower_slopes',
    );
    await cache.saveWebcamSnapshot(
      'cairngorm',
      Uint8List.fromList([30, 40]),
      now: day2,
      camKey: 'cam_1_lower_slopes',
    );

    final primarySnap =
        await cache.loadWebcamSnapshots('cairngorm', camKey: 'primary');
    final secondSnap = await cache.loadWebcamSnapshots(
      'cairngorm',
      camKey: 'cam_1_lower_slopes',
    );

    expect(primarySnap.yesterdayBytes, [1, 2, 3]);
    expect(primarySnap.todayBytes, [4, 5, 6]);
    expect(secondSnap.yesterdayBytes, [10, 20]);
    expect(secondSnap.todayBytes, [30, 40]);
  });

  test('SkiHill mapCenter uses piste centroids distinct from car park coordinates',
      () {
    final nevis =
        HillsCatalog.allHills.firstWhere((h) => h.id == 'nevis_range');
    final cairngorm =
        HillsCatalog.allHills.firstWhere((h) => h.id == 'cairngorm');

    expect(nevis.latitude, 56.8511);
    expect(nevis.mapCenterLat, 56.8240);
    expect(nevis.mapCenterLon, -4.9720);
    expect(cairngorm.mapCenterLat, 57.1255);
    expect(cairngorm.mapCenterLon, -3.6665);
  });
}
