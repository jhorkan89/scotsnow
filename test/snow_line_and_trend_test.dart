import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/data/catalog/hills_catalog.dart';
import 'package:scotsnow/data/repositories/hills_repository.dart';
import 'package:scotsnow/data/services/offline_map_pack_service.dart';
import 'package:scotsnow/data/services/open_meteo_service.dart';
import 'package:scotsnow/data/services/preferences_service.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/models/ski_hill.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/features/hills/views/hill_detail_screen.dart';
import 'package:scotsnow/ui/features/hills/views/hills_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CustomForecastHillsRepository extends HillsRepository {
  _CustomForecastHillsRepository(
    PreferencesService prefs,
    this._forecasts,
  ) : super(
          openMeteoService: OpenMeteoService(),
          preferencesService: prefs,
        );

  final Map<String, HillForecast> _forecasts;

  @override
  Future<HillsSnapshot> loadAll({bool forceRefresh = false}) async {
    return HillsSnapshot(
      hills: HillsCatalog.allHills,
      coverageByHill: HillsCatalog.seedCoverage(),
      forecastsByHill: _forecasts,
      fetchedAt: DateTime(2026, 12, 21, 10, 0),
      isFromCache: false,
    );
  }
}

void main() {
  test('SnowLineAssessment classifies all 4 bands, null freezing level, and dry slopes', () {
    // Glenshee: base = 650m, summit = 1068m -> mid = 859m
    // base + 50 = 700m (freeze <= 900m)
    // mid = 859m (freeze <= 1059m)
    // summit - 50 = 1018m (freeze <= 1218m)
    const base = 650;
    const summit = 1068;

    final toBase = SnowLineAssessment.evaluate(
      freezingLevelM: 900, // estSnowLine = 700 <= 700
      baseElevationM: base,
      summitElevationM: summit,
    );
    expect(toBase.band, SnowLineBand.snowToBase);
    expect(toBase.estSnowLineM, 700);

    final mixedLower = SnowLineAssessment.evaluate(
      freezingLevelM: 1000, // estSnowLine = 800 <= 859
      baseElevationM: base,
      summitElevationM: summit,
    );
    expect(mixedLower.band, SnowLineBand.mixedLowerSnowUpper);
    expect(mixedLower.estSnowLineM, 800);

    final rainLower = SnowLineAssessment.evaluate(
      freezingLevelM: 1180, // estSnowLine = 980 <= 1018
      baseElevationM: base,
      summitElevationM: summit,
    );
    expect(rainLower.band, SnowLineBand.rainLowerSnowTop);
    expect(rainLower.estSnowLineM, 980);

    final rainSummit = SnowLineAssessment.evaluate(
      freezingLevelM: 1350, // estSnowLine = 1150 > 1018
      baseElevationM: base,
      summitElevationM: summit,
    );
    expect(rainSummit.band, SnowLineBand.rainToSummit);
    expect(rainSummit.estSnowLineM, 1150);

    final unknown = SnowLineAssessment.evaluate(
      freezingLevelM: null,
      baseElevationM: base,
      summitElevationM: summit,
    );
    expect(unknown.band, SnowLineBand.unknown);
    expect(unknown.estSnowLineM, isNull);

    final drySlope = SnowLineAssessment.evaluate(
      freezingLevelM: 500,
      baseElevationM: 245,
      summitElevationM: 385,
      isDrySlope: true,
    );
    expect(drySlope.band, SnowLineBand.notApplicable);
    expect(drySlope.estSnowLineM, isNull);
  });

  test('RecentSnowTrend classifies all 5 surface hints and supports v0.3.1 cache fallback', () async {
    expect(
      RecentSnowTrend.classifySurfaceHint(
        past7dSnowfallCm: null,
        past7dThawHours: 10,
        currentTempC: -2.0,
      ),
      SnowSurfaceHint.unknown,
    );
    expect(
      RecentSnowTrend.classifySurfaceHint(
        past7dSnowfallCm: 8.0,
        past7dThawHours: 20,
        currentTempC: -1.5,
      ),
      SnowSurfaceHint.freezeThawRisk,
    );
    expect(
      RecentSnowTrend.classifySurfaceHint(
        past7dSnowfallCm: 14.0,
        past7dThawHours: 6,
        currentTempC: -4.0,
      ),
      SnowSurfaceHint.freshBuild,
    );
    expect(
      RecentSnowTrend.classifySurfaceHint(
        past7dSnowfallCm: 4.0,
        past7dThawHours: 30,
        currentTempC: 2.5,
      ),
      SnowSurfaceHint.thawCycle,
    );
    expect(
      RecentSnowTrend.classifySurfaceHint(
        past7dSnowfallCm: 2.0,
        past7dThawHours: 4,
        currentTempC: -3.0,
      ),
      SnowSurfaceHint.coldDry,
    );

    const trend = RecentSnowTrend(
      past7dSnowfallCm: 16.4,
      past7dThawHours: 5,
      daysSinceLastSnow: 1,
      surfaceHint: SnowSurfaceHint.freshBuild,
    );
    final roundTrip = RecentSnowTrend.fromJson(trend.toJson())!;
    expect(roundTrip.past7dSnowfallCm, 16.4);
    expect(roundTrip.past7dThawHours, 5);
    expect(roundTrip.daysSinceLastSnow, 1);
    expect(roundTrip.surfaceHint, SnowSurfaceHint.freshBuild);
    expect(roundTrip.lastSnowLabel, 'Last snow: 1d ago');

    // Backwards-compatible v0.3.1 SharedPreferences cache (missing om_cache_trends_v1).
    SharedPreferences.setMockInitialValues({
      'om_cache_base_v1': '{"hourly":{}}',
      'om_cache_summit_v1': '{"hourly":{}}',
      'om_cache_time_v1': '2026-12-20T08:00:00.000Z',
    });
    final prefs = PreferencesService(await SharedPreferences.getInstance());
    final legacyCached = prefs.getCachedForecasts();
    expect(legacyCached, isNotNull);
    expect(legacyCached!.recentTrends, isNull);

    // Saving v0.3.2 cache persists and restores recentTrends cleanly.
    await prefs.saveForecastCache(
      baseJson: '{"hourly":{}}',
      summitJson: '{"hourly":{}}',
      fetchedAt: DateTime.utc(2026, 12, 21, 9, 0),
      recentTrends: const {'glenshee': trend},
    );
    final v032Cached = prefs.getCachedForecasts();
    expect(v032Cached!.recentTrends!['glenshee']!.surfaceHint, SnowSurfaceHint.freshBuild);
  });

  testWidgets('Dry slopes hide Est. Snow Line and Past 7d Model Trend while natural hills show both',
      (tester) async {
    OfflineMapPackService.diskCacheEnabled = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('uk.co.scotsnow/home_widget'),
      (call) async => null,
    );
    SharedPreferences.setMockInitialValues({});
    final prefs = PreferencesService(await SharedPreferences.getInstance());
    final vm = AppStateViewModel(
      hillsRepository: HillsRepository(
        openMeteoService: OpenMeteoService(),
        preferencesService: prefs,
      ),
      preferencesService: prefs,
    );
    vm.setQaPreset(QaSimulationPreset.bigSnowDump);

    // Natural-snow hill (Glenshee) displays both Est. Snow Line & Past 7d Model Trend.
    await tester.pumpWidget(
      MaterialApp(
        home: HillDetailScreen(hillId: 'glenshee', viewModel: vm),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Est. Snow Line'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -550));
    await tester.pumpAndSettle();
    expect(find.text('Past 7d Model Trend'), findsOneWidget);

    // Dry slope (Hillend) hides both Est. Snow Line & Past 7d Model Trend (even when scrolled).
    final hillend = HillsCatalog.findById('hillend')!;
    expect(hillend.category, HillCategory.drySlopes);
    await tester.pumpWidget(
      MaterialApp(
        home: HillDetailScreen(hillId: 'hillend', viewModel: vm),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Est. Snow Line'), findsNothing);
    await tester.drag(find.byType(ListView), const Offset(0, -550));
    await tester.pumpAndSettle();
    expect(find.text('Past 7d Model Trend'), findsNothing);
  });

  testWidgets('HillsScreen shows streamlined Base Temp, 72h Snow, Wind without secondary badge clutter',
      (tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('uk.co.scotsnow/home_widget'),
      (call) async => null,
    );
    SharedPreferences.setMockInitialValues({});
    final prefs = PreferencesService(await SharedPreferences.getInstance());

    const rainySnap = ElevationWeatherSnapshot(
      tempC: 4.0,
      feelsLikeC: 0.0,
      windMph: 18.0,
      gustMph: 26.0,
      weatherCode: 63, // Moderate rain (>= 51)
    );
    final warmRainForecast = HillForecast(
      hillId: 'glenshee',
      fetchedAt: DateTime(2026, 12, 21, 10, 0),
      baseCurrent: rainySnap,
      summitCurrent: rainySnap,
      currentFreezingLevelM: 1600, // estSnowLine = 1400 > 1068 - 50
      modelSnowDepthCm: 5,
      models: const [
        ModelSnowTotals(
          modelId: 'ukmo',
          modelLabel: 'UK Met Office',
          next24hCm: 0,
          next72hCm: 0,
          next7dCm: 0,
          dailyCm: [0, 0, 0, 0, 0, 0, 0],
        ),
      ],
      daily: const [],
      hasPrecipNext24h: true,
    );

    final vm = AppStateViewModel(
      hillsRepository: _CustomForecastHillsRepository(
        prefs,
        {'glenshee': warmRainForecast},
      ),
      preferencesService: prefs,
    );
    await vm.refresh();

    await tester.pumpWidget(
      MaterialApp(
        home: HillsScreen(viewModel: vm),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('BASE TEMP'), findsWidgets);
    expect(find.text('72H SNOW'), findsWidgets);
    expect(find.text('WIND'), findsWidgets);
    expect(find.text('Rain to Summit'), findsNothing);
  });
}
