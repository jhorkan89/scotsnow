import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/data/catalog/hills_catalog.dart';
import 'package:scotsnow/data/catalog/resort_travel_catalog.dart';
import 'package:scotsnow/data/repositories/hills_repository.dart';
import 'package:scotsnow/data/services/met_office_warnings_service.dart';
import 'package:scotsnow/data/services/open_meteo_service.dart';
import 'package:scotsnow/data/services/preferences_service.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/use_cases/trip_planner_engine.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/scotsnow_drawer.dart';
import 'package:scotsnow/ui/features/hills/views/hill_detail_screen.dart';
import 'package:scotsnow/ui/features/hills/views/hills_screen.dart';
import 'package:scotsnow/ui/features/snow_tracker/views/snow_tracker_screen.dart';
import 'package:scotsnow/ui/features/trip_planner/views/trip_planner_screen.dart';
import 'package:scotsnow/ui/features/trip_planner/widgets/trip_sheet_modal.dart';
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

  group('MountainLightState & Cloud Inversion', () {
    test('classifies all 4 light states and nighttime fallback accurately', () {
      expect(
        MountainLightState.classify(
          directRadiationWm2: 320,
          diffuseRadiationWm2: 60,
          sunshineDurationSec: 3200,
          cloudCoverLowPct: 10,
          cloudCoverPct: 15,
          visibilityM: 20000,
          weatherCode: 0,
        ),
        MountainLightState.bluebird,
      );

      expect(
        MountainLightState.classify(
          directRadiationWm2: 110,
          diffuseRadiationWm2: 120,
          sunshineDurationSec: 1200,
          cloudCoverLowPct: 35,
          cloudCoverPct: 55,
          visibilityM: 10000,
          weatherCode: 2,
        ),
        MountainLightState.brightBroken,
      );

      expect(
        MountainLightState.classify(
          directRadiationWm2: 8,
          diffuseRadiationWm2: 95,
          sunshineDurationSec: 0,
          cloudCoverLowPct: 60,
          cloudCoverPct: 95,
          visibilityM: 4000,
          weatherCode: 3,
        ),
        MountainLightState.flatLight,
      );

      expect(
        MountainLightState.classify(
          directRadiationWm2: 5,
          diffuseRadiationWm2: 30,
          sunshineDurationSec: 0,
          cloudCoverLowPct: 95,
          cloudCoverPct: 100,
          visibilityM: 350,
          weatherCode: 45,
        ),
        MountainLightState.clagWhiteout,
      );

      // Pre-dawn / nighttime low-irradiance fallback
      expect(
        MountainLightState.classify(
          directRadiationWm2: 0,
          diffuseRadiationWm2: 0,
          sunshineDurationSec: 0,
          cloudCoverLowPct: 10,
          cloudCoverPct: 10,
          visibilityM: 20000,
          weatherCode: 0,
        ),
        MountainLightState.bluebird,
      );
    });

    test('detects Cloud Inversion when base is clagged and summit is Bluebird',
        () {
      final fc = HillForecast(
        hillId: 'glencoe',
        fetchedAt: DateTime(2026, 12, 25, 11, 0),
        baseCurrent: const ElevationWeatherSnapshot(
          tempC: -1.0,
          feelsLikeC: -3.0,
          windMph: 8.0,
          gustMph: 12.0,
          weatherCode: 45,
          visibilityM: 250,
          cloudCoverLowPct: 95,
          cloudCoverPct: 95,
          directRadiationWm2: 5,
          diffuseRadiationWm2: 35,
          sunshineDurationSec: 0,
        ),
        summitCurrent: const ElevationWeatherSnapshot(
          tempC: 2.0,
          feelsLikeC: -1.0,
          windMph: 10.0,
          gustMph: 15.0,
          weatherCode: 0,
          visibilityM: 24000,
          cloudCoverLowPct: 5,
          cloudCoverPct: 10,
          directRadiationWm2: 310,
          diffuseRadiationWm2: 50,
          sunshineDurationSec: 3600,
        ),
        currentFreezingLevelM: 900,
        modelSnowDepthCm: 35,
        models: const [],
        daily: const [],
      );

      expect(fc.currentBaseLightState, MountainLightState.clagWhiteout);
      expect(fc.currentSummitLightState, MountainLightState.bluebird);
      expect(fc.isCloudInversion, isTrue);
    });
  });

  group('LiftWindRisk & 14-Day TripPlannerEngine', () {
    test('classifies LiftWindRisk thresholds (<25, 25-35, 35+)', () {
      expect(LiftWindRisk.classify(18), LiftWindRisk.low);
      expect(LiftWindRisk.classify(24.9), LiftWindRisk.low);
      expect(LiftWindRisk.classify(25.0), LiftWindRisk.moderate);
      expect(LiftWindRisk.classify(34.9), LiftWindRisk.moderate);
      expect(LiftWindRisk.classify(35.0), LiftWindRisk.high);
      expect(LiftWindRisk.classify(null), LiftWindRisk.unknown);
    });

    test('computes AM/PM wind trend, Days 8-14 Extended Outlook, and auto check-in/out dates',
        () {
      final today = DateTime(2026, 12, 25);
      // Select Mon 4 Jan – Wed 6 Jan (Days 10..12 -> Extended Outlook)
      final start = DateTime(2027, 1, 4);
      final end = DateTime(2027, 1, 6);
      final custom = WeekendWindowSpec.customRange(
        startDate: start,
        endDate: end,
        today: today,
      );

      expect(custom.effectiveRidingDays.length, 3);
      expect(custom.isLongRange, isTrue);
      // Check-in = evening before first riding day (Sun 3 Jan); Check-out = Wed 6 Jan
      expect(custom.checkInIso, '2027-01-03');
      expect(custom.checkOutIso, '2027-01-06');

      final hours = <HourlyForecastPoint>[
        for (final day in custom.effectiveRidingDays)
          for (var h = 9; h <= 16; h++)
            HourlyForecastPoint(
              time: DateTime(day.year, day.month, day.day, h),
              baseTempC: 0,
              summitTempC: -3,
              freezingLevelM: 420,
              summitGustMph: h <= 12 ? 33.0 : 29.0,
              snowfallCm: 1.5,
              ecmwfSnowCm: 1.5,
              gfsSnowCm: 1.5,
              directRadiationWm2: 260,
              diffuseRadiationWm2: 50,
              sunshineDurationSec: 3000,
              cloudCoverPct: 15,
              cloudCoverLowPct: 10,
              visibilityM: 18000,
              weatherCode: 0,
            ),
      ];

      final fc = HillForecast(
        hillId: 'glencoe',
        fetchedAt: today,
        baseCurrent: const ElevationWeatherSnapshot(
          tempC: 0,
          feelsLikeC: -2,
          windMph: 10,
          gustMph: 16,
          weatherCode: 0,
        ),
        summitCurrent: const ElevationWeatherSnapshot(
          tempC: -3,
          feelsLikeC: -6,
          windMph: 15,
          gustMph: 22,
          weatherCode: 0,
        ),
        currentFreezingLevelM: 420,
        modelSnowDepthCm: 40,
        models: const [],
        daily: const [],
        next14dHourly: hours,
      );

      final eval = TripPlannerEngine.evaluateResort(
        hill: HillsCatalog.findById('glencoe')!,
        forecast: fc,
        window: custom,
        routeEstimate: null,
        now: today,
      );

      expect(eval.hasExtendedOutlookDays, isTrue);
      expect(eval.modelTag, 'Extended Outlook (ECMWF/GFS)');
      expect(eval.effectiveDayBreakdowns.length, 3);
      expect(eval.effectiveDayBreakdowns.first.windTrendLabel, 'Wind 33 → 29 mph');
      expect(eval.effectiveDayBreakdowns.first.liftWindRisk, LiftWindRisk.moderate);
      expect(eval.effectiveDayBreakdowns.first.lightState, MountainLightState.bluebird);

      final stays = ResortTravelCatalog.staysFor(
        hillId: 'glencoe',
        checkInIso: eval.window.checkInIso,
        checkOutIso: eval.window.checkOutIso,
      );
      expect(stays.first.url, contains('Ballachulish'));
      expect(stays.first.url, contains('checkin=2027-01-03'));
      expect(stays.first.url, contains('checkout=2027-01-06'));
    });
  });

  group('MetOfficeWarningsService & Section 5 URLs', () {
    test('parses Met Office RSS XML and fails safe when offline', () async {
      const sampleXml = '''
        <rss><channel>
          <item>
            <title>Amber Warning of Snow &amp; Wind</title>
            <description>Heavy snow and 70 mph gusts over Highlands.</description>
            <link>https://www.metoffice.gov.uk/weather/warnings-and-advice</link>
          </item>
        </channel></rss>
      ''';
      final parsed = MetOfficeWarningsService.parseRssXml(
        sampleXml,
        regionCode: 'he',
      );
      expect(parsed.length, 1);
      expect(parsed.first.severity, MetOfficeSeverity.amber);
      expect(parsed.first.regionName, 'Highlands & Eilean Siar');

      final offline = MetOfficeWarningsService(
        client: MockClient((_) async => throw Exception('offline')),
      );
      final res = await offline.fetchAll();
      expect(res['he'], isEmpty);
      expect(res['gr'], isEmpty);
    });

    test('verifies Section 5 URL overrides and preserves existing webcams', () {
      expect(
        HillsCatalog.findById('cairngorm')!.metOfficeUrl,
        'https://weather.metoffice.gov.uk/forecast/gfjkvjeuz',
      );
      expect(
        HillsCatalog.findById('glencoe')!.metOfficeUrl,
        'https://weather.metoffice.gov.uk/forecast/gfhd4hnq0',
      );
      expect(
        HillsCatalog.findById('nevis_range')!.metOfficeUrl,
        'https://weather.metoffice.gov.uk/forecast/gfh7qfg88',
      );
      expect(
        HillsCatalog.findById('glenshee')!.metOfficeUrl,
        'https://weather.metoffice.gov.uk/forecast/gfjed570x',
      );
      expect(
        HillsCatalog.findById('lecht')!.metOfficeUrl,
        'https://weather.metoffice.gov.uk/forecast/gfjtmxtts',
      );

      expect(
        HillsCatalog.findById('cairngorm')!.snowReportUrl,
        'https://www.cairngormmountain.co.uk/weather-webcams/mountain-report/',
      );
      expect(
        HillsCatalog.findById('glenshee')!.snowReportUrl,
        'https://www.ski-glenshee.co.uk/Glenshee-Lift-Status',
      );
      expect(
        HillsCatalog.findById('glencoe')!.snowReportUrl,
        'https://www.glencoemountain.co.uk/snow-report/',
      );
      expect(
        HillsCatalog.findById('nevis_range')!.snowReportUrl,
        'https://www.nevisrange.co.uk/mountain-report/',
      );
      expect(
        HillsCatalog.findById('lecht')!.snowReportUrl,
        'https://www.lecht.co.uk/mountain-report',
      );

      for (final id in ['cairngorm', 'glenshee', 'glencoe', 'nevis_range', 'lecht']) {
        expect(
          HillsCatalog.findById(id)!.roadAccess.trafficUrl,
          'https://www.traffic.gov.scot/traffic-cameras',
        );
      }

      expect(
        ResortTravelCatalog.transitFor('cairngorm').links.any(
              (l) =>
                  l.url ==
                  'https://www.stagecoachbus.com/routes/north-scotland/30/cairngorm-car-park-aviemore/xafo030.i',
            ),
        isTrue,
      );
      expect(
        ResortTravelCatalog.transitFor('nevis_range').links.any(
              (l) => l.url == 'https://www.citylink.co.uk/',
            ),
        isTrue,
      );
      expect(
        MetOfficeWarningsService.highlandsFeedUrl,
        'https://www.metoffice.gov.uk/public/data/PWSCache/WarningsRSS/Region/he',
      );
      expect(
        MetOfficeWarningsService.grampianFeedUrl,
        'https://www.metoffice.gov.uk/public/data/PWSCache/WarningsRSS/Region/gr',
      );
    });
  });

  group('v1.6.2 Instrument Panel UI Checks', () {
    testWidgets('No rank numbers on Tabs 1-3 and Theme Switch lives in Drawer',
        (tester) async {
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

      // Tab 1: HillsScreen (no rank circles, no theme toggle in AppBar)
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.daylightSnow(),
          darkTheme: AppTheme.darkAlpine(),
          themeMode: ThemeMode.dark,
          home: HillsScreen(viewModel: vm),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Switch to Daylight Snow theme'), findsNothing);
      expect(find.byTooltip('Switch to Dark Alpine theme'), findsNothing);
      expect(find.byType(CircleAvatar), findsNothing);

      // Drawer has Theme Switch
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ScotSnowDrawer(viewModel: vm)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('drawer_theme_switch')), findsOneWidget);

      // Tab 2: SnowTrackerScreen (no rank circles)
      await tester.pumpWidget(
        MaterialApp(
          home: SnowTrackerScreen(viewModel: vm),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CircleAvatar), findsNothing);

      // Tab 3: TripPlannerScreen (3-way date selector, no rank circles)
      await tester.pumpWidget(
        MaterialApp(
          home: TripPlannerScreen(viewModel: vm),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(CircleAvatar), findsNothing);
      expect(find.text('This Wknd'), findsOneWidget);
      expect(find.text('Next Wknd'), findsOneWidget);
      expect(find.text('Custom Dates'), findsOneWidget);
    });

    testWidgets('TripSheetModal has 3 Drive buttons & high-contrast Watching icon',
        (tester) async {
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

      final summary = vm.getHillSummary('glencoe')!;
      final window = TripPlannerEngine.resolveWeekends(DateTime.now()).thisWeekend;
      final eval = TripPlannerEngine.evaluateResort(
        hill: summary.hill,
        forecast: summary.forecast,
        window: window,
        routeEstimate: null,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.daylightSnow(),
          darkTheme: AppTheme.darkAlpine(),
          themeMode: ThemeMode.dark,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showTripSheetModal(
                    context: context,
                    viewModel: vm,
                    evaluation: eval,
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      // Tap Watch Trip -> switches to Watching with onPrimary bell icon
      await tester.tap(find.byKey(const ValueKey('watch_weekend_button')));
      await tester.pumpAndSettle();
      expect(find.text('Watching'), findsOneWidget);
      final bellIcon = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(const ValueKey('watch_weekend_button')),
          matching: find.byType(Icon),
        ),
      );
      expect(bellIcon.color, AppTheme.abyssBg);

      // 3 single-row Drive buttons present
      expect(find.text('Traffic Scotland ↗'), findsOneWidget);
      expect(find.text('Google Maps ↗'), findsOneWidget);
      expect(find.text('Waze ↗'), findsOneWidget);

      // Verify Light Mode Watching bell contrast (Colors.white on deepGlacialCyan)
      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey('light_watching_app'),
          theme: AppTheme.daylightSnow(),
          darkTheme: AppTheme.darkAlpine(),
          themeMode: ThemeMode.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showTripSheetModal(
                    context: context,
                    viewModel: vm,
                    evaluation: eval,
                  ),
                  child: const Text('Open Light'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open Light'));
      await tester.pumpAndSettle();
      final lightBellIcon = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(const ValueKey('watch_weekend_button')),
          matching: find.byType(Icon),
        ),
      );
      expect(lightBellIcon.color, Colors.white);
    });

    testWidgets('HillDetailScreen renders SNOW | LIGHT | SAIS strip and Best Weather Day',
        (tester) async {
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

      await tester.pumpWidget(
        MaterialApp(
          home: HillDetailScreen(hillId: 'glenshee', viewModel: vm),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('SNOW'), findsOneWidget);
      expect(find.text('LIGHT'), findsOneWidget);
      expect(find.text('SAIS'), findsOneWidget);
      expect(find.textContaining('Best Day:'), findsOneWidget);
    });
  });
}
