import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/data/catalog/hills_catalog.dart';
import 'package:scotsnow/data/repositories/hills_repository.dart';
import 'package:scotsnow/data/services/open_meteo_service.dart';
import 'package:scotsnow/data/services/preferences_service.dart';
import 'package:scotsnow/data/services/webcam_archive_service.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/use_cases/send_it_calculator.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/features/hills/views/hill_detail_screen.dart';
import 'package:scotsnow/ui/features/hills/widgets/hourly_trend_chart.dart';
import 'package:scotsnow/ui/features/hills/widgets/webcam_archive_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubForecastRepo extends HillsRepository {
  _StubForecastRepo(PreferencesService prefs, this.forecasts)
      : super(
          openMeteoService: OpenMeteoService(),
          preferencesService: prefs,
        );

  final Map<String, HillForecast> forecasts;

  @override
  Future<HillsSnapshot> loadAll({
    bool forceRefresh = false,
    void Function(HillsSnapshot)? onPartialUpdate,
  }) async {
    return HillsSnapshot(
      hills: HillsCatalog.allHills,
      coverageByHill: HillsCatalog.seedCoverage(),
      forecastsByHill: forecasts,
      fetchedAt: DateTime.now(),
      isFromCache: false,
    );
  }
}

List<HourlyForecastPoint> _makeHourlyPoints(int count) {
  final base = DateTime(2026, 12, 29, 9, 0);
  return List.generate(count, (i) {
    return HourlyForecastPoint(
      time: base.add(Duration(hours: i)),
      baseTempC: 2.0 - (i % 6) * 0.4,
      summitTempC: -3.5 - (i % 6) * 0.3,
      midTempC: -1.0 - (i % 6) * 0.3,
      snowfallCm: i % 4 == 0 ? 1.2 : 0.0,
      summitGustMph: 24.0 + (i % 8) * 3.0,
      midGustMph: 18.0 + (i % 8) * 2.5,
      windDirectionDeg: 270,
      freezingLevelM: 750.0 + (i % 5) * 60.0,
      weatherCode: i % 4 == 0 ? 73 : 3,
    );
  });
}

HillForecast _makeForecast(String hillId) {
  final now = DateTime.now();
  return HillForecast(
    hillId: hillId,
    fetchedAt: now,
    baseCurrent: const ElevationWeatherSnapshot(
      tempC: 1.0,
      feelsLikeC: -2.0,
      windMph: 14,
      gustMph: 20,
      weatherCode: 73,
    ),
    midCurrent: const ElevationWeatherSnapshot(
      tempC: -1.0,
      feelsLikeC: -5.0,
      windMph: 18,
      gustMph: 26,
      weatherCode: 73,
    ),
    summitCurrent: const ElevationWeatherSnapshot(
      tempC: -3.5,
      feelsLikeC: -9.0,
      windMph: 24,
      gustMph: 32,
      weatherCode: 73,
    ),
    currentFreezingLevelM: 750,
    modelSnowDepthCm: 18.0,
    baseSnowDepthCm: 6.0,
    summitSnowDepthCm: 32.0,
    next24Hours: _makeHourlyPoints(24),
    next7dHourly: _makeHourlyPoints(72),
    models: [
      ModelSnowTotals(
        modelId: 'ukmo_seamless',
        modelLabel: 'UKMO',
        next24hCm: 8.0,
        next72hCm: 16.0,
        next7dCm: 22.0,
        dailyCm: const [8.0, 4.0, 4.0],
      ),
    ],
    daily: [
      DailyMountainSummary(
        date: now,
        minSummitTempC: -4.0,
        maxSummitGustMph: 20.0,
        minFreezingLevelM: 700.0,
        maxMidGustMph: 16.0,
        dominantWindDirectionDeg: 270,
        ukmoSnowCm: 8.0,
        ecmwfSnowCm: 7.0,
        gfsSnowCm: 6.0,
        dominantWeatherCode: 73,
      ),
    ],
  );
}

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

  group('Desktop Combined Forecast Chart & Honesty Labels', () {
    testWidgets('renders combined dual-axis chart & centred 1200px container at >= 900px', (tester) async {
      SharedPreferences.setMockInitialValues({'has_completed_onboarding': true});
      final prefs = PreferencesService(await SharedPreferences.getInstance());
      final forecasts = <String, HillForecast>{
        for (final h in HillsCatalog.allHills) h.id: _makeForecast(h.id),
      };
      final appState = AppStateViewModel(
        hillsRepository: _StubForecastRepo(prefs, forecasts),
        preferencesService: prefs,
      );
      await appState.initialize();

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkAlpine(),
          home: HillDetailScreen(hillId: 'cairngorm', viewModel: appState),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('forecast_desktop_container')), findsOneWidget);
      final containerBox = tester.renderObject<RenderBox>(
        find.byKey(const ValueKey('forecast_desktop_container')),
      );
      expect(containerBox.size.width, lessThanOrEqualTo(1200.0));

      expect(find.byKey(const ValueKey('hourly_combined_desktop_chart')), findsOneWidget);
      expect(find.byKey(const ValueKey('hourly_mobile_metric_bar')), findsNothing);
      expect(find.byKey(const ValueKey('legend_toggle_temp')), findsOneWidget);
      expect(find.byKey(const ValueKey('legend_toggle_gusts')), findsOneWidget);
      expect(find.byKey(const ValueKey('legend_toggle_freeze')), findsOneWidget);

      // Toggle 7 Days & individual series legend pills without overflow/error
      await tester.tap(find.text('7 Days'));
      await tester.pumpAndSettle();
      expect(find.text('7-Day Trend'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('legend_toggle_freeze')));
      await tester.tap(find.byKey(const ValueKey('legend_toggle_gusts')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('24h'));
      await tester.pumpAndSettle();
      expect(find.text('Next 24h Trend'), findsOneWidget);
    });

    testWidgets('preserves mobile metric switcher at < 900px', (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fc = _makeForecast('cairngorm');
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkAlpine(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: HourlyTrendChartCard(
                hours: fc.next24Hours,
                hours7d: fc.next7dHourly,
                hill: HillsCatalog.findById('cairngorm'),
                forecast: fc,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('hourly_mobile_metric_bar')), findsOneWidget);
      expect(find.byKey(const ValueKey('hourly_combined_desktop_chart')), findsNothing);
      expect(find.text('Temp °C'), findsOneWidget);
      expect(find.text('Freeze m'), findsOneWidget);
      expect(find.text('Gusts mph'), findsOneWidget);
    });

    test('BestDayOutlook.conditionPillLabel uses Snow Fcst rather than Fresh Snow', () {
      final calm = BestDayOutlook(
        dayIndex: 0,
        date: DateTime(2026, 12, 29),
        dayLabel: 'Tue 29 Dec',
        forecastSnowCm: 8.0,
        minSummitTempC: -3.0,
        maxSummitGustMph: 18.0,
        minFreezingLevelM: 700,
        visibility: SummitVisibility.good,
        disclaimer: '',
        lightState: MountainLightState.brightBroken,
      );
      final windy = BestDayOutlook(
        dayIndex: 1,
        date: DateTime(2026, 12, 30),
        dayLabel: 'Wed 30 Dec',
        forecastSnowCm: 10.0,
        minSummitTempC: -4.0,
        maxSummitGustMph: 32.0,
        minFreezingLevelM: 650,
        visibility: SummitVisibility.poor,
        disclaimer: '',
        lightState: MountainLightState.flatLight,
      );

      expect(calm.conditionPillLabel, 'Snow Fcst • Light Wind');
      expect(windy.conditionPillLabel, 'Snow Fcst');
      expect(calm.conditionPillLabel, isNot(contains('Fresh Snow')));
      expect(windy.conditionPillLabel, isNot(contains('Fresh Snow')));
    });
  });

  group('Yesterday vs. Today Removal', () {
    test('webcam_compare_view.dart is deleted', () {
      expect(
        File('lib/ui/features/hills/widgets/webcam_compare_view.dart')
            .existsSync(),
        isFalse,
      );
    });

    testWidgets('WebcamArchiveCard renders Live and 48h Timelapse only', (tester) async {
      final cam = HillsCatalog.allHills.first.webcams.first;
      final frames = [
        WebcamArchiveFrame(
          timestampUtc: DateTime.utc(2026, 12, 28, 12, 0),
          path: 'frames/cairngorm/base_station/2026-12-28T12.jpg',
        ),
        WebcamArchiveFrame(
          timestampUtc: DateTime.utc(2026, 12, 29, 14, 0),
          path: 'frames/cairngorm/base_station/2026-12-29T14.jpg',
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WebcamArchiveCard(
              cam: cam,
              liveImageUrl: cam.imageUrl!,
              archiveBaseUrl: 'https://example.com/webcam-archive',
              archivedFrames: frames,
              latestDaylight: frames.last,
              isDaylight: true,
              isOffline: false,
              onTapLiveLightbox: () {},
              onOpenCamFallback: (_) => const SizedBox.shrink(),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Live'), findsOneWidget);
      expect(find.text('48h Timelapse'), findsOneWidget);
      expect(find.text('Yesterday vs. Today'), findsNothing);
    });
  });
}
