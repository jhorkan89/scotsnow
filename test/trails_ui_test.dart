import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/data/catalog/hills_catalog.dart';
import 'package:scotsnow/data/repositories/hills_repository.dart';
import 'package:scotsnow/data/services/offline_map_pack_service.dart';
import 'package:scotsnow/data/services/open_meteo_service.dart';
import 'package:scotsnow/data/services/preferences_service.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/main.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/features/trails/view_models/trails_view_model.dart';
import 'package:scotsnow/ui/features/trails/views/route_forecast_screen.dart';
import 'package:scotsnow/ui/features/trails/views/trail_detail_screen.dart';
import 'package:scotsnow/ui/features/trails/views/trail_trip_planner_screen.dart';
import 'package:scotsnow/ui/features/trails/views/trails_screen.dart';
import 'package:scotsnow/ui/features/trails/widgets/trail_sos_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _EmptyStubRepo extends HillsRepository {
  _EmptyStubRepo(PreferencesService prefs)
      : super(
          openMeteoService: OpenMeteoService(),
          preferencesService: prefs,
        );

  @override
  Future<HillsSnapshot> loadAll({
    bool forceRefresh = false,
    void Function(HillsSnapshot)? onPartialUpdate,
  }) async {
    return HillsSnapshot(
      hills: HillsCatalog.allHills,
      coverageByHill: HillsCatalog.seedCoverage(),
      forecastsByHill: const <String, HillForecast>{},
      fetchedAt: DateTime.now(),
      isFromCache: false,
    );
  }
}

Future<({AppStateViewModel appState, TrailsViewModel trailsVm})> _buildDeps({
  bool trailsMode = true,
}) async {
  SharedPreferences.setMockInitialValues({
    'has_completed_onboarding': true,
    'trails_mode_enabled': trailsMode,
  });
  final prefs = await SharedPreferences.getInstance();
  final prefsService = PreferencesService(prefs);
  final appState = AppStateViewModel(
    hillsRepository: _EmptyStubRepo(prefsService),
    preferencesService: prefsService,
  );
  final trailsVm = TrailsViewModel(preferencesService: prefsService);
  return (appState: appState, trailsVm: trailsVm);
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    OfflineMapPackService.diskCacheEnabled = false;
  });

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('uk.co.scotsnow/home_widget'),
      (call) async => null,
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('uk.co.scotsnow/trails'),
      (call) async => null,
    );
  });

  testWidgets('Snow Mode default remains untouched when Trails Mode is off', (tester) async {
    final deps = await _buildDeps(trailsMode: false);
    await tester.pumpWidget(
      ScotSnowApp(
        appState: deps.appState,
        trailsViewModel: deps.trailsVm,
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byKey(const ValueKey('bottom_nav_bar')),
        matching: find.text('Resorts'),
      ),
      findsOneWidget,
    );
    expect(find.text('Snow Forecast'), findsOneWidget);
    expect(find.text('Trip Planner'), findsOneWidget);
    expect(find.text('TRAILS'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Trails Mode drawer switch swaps shell tabs cleanly', (tester) async {
    final deps = await _buildDeps(trailsMode: false);
    await tester.pumpWidget(
      ScotSnowApp(
        appState: deps.appState,
        trailsViewModel: deps.trailsVm,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();

    final toggle = find.byKey(const ValueKey('drawer_trails_mode_switch'));
    expect(toggle, findsOneWidget);
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(find.text('TRAILS'), findsOneWidget);
    expect(find.text('Trails'), findsOneWidget);
    expect(find.text('Route Forecast'), findsOneWidget);
    expect(find.text('Trip Planner'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final size in const [Size(360, 800), Size(1280, 800)]) {
    testWidgets('Trails screens & SOS render with zero overflows at ${size.width}x${size.height}', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final deps = await _buildDeps(trailsMode: true);
      await deps.trailsVm.initialize();

      // 1. TrailsScreen
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkAlpine(),
          home: TrailsScreen(
            appState: deps.appState,
            trailsViewModel: deps.trailsVm,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('West Highland Way'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 2. TrailDetailScreen + live scrubber sync
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkAlpine(),
          home: TrailDetailScreen(
            trailId: 'ben_nevis_cmd',
            appState: deps.appState,
            trailsViewModel: deps.trailsVm,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('trail_telemetry_strip')), findsOneWidget);
      final chartFinder = find.byKey(const ValueKey('trail_elevation_chart'));
      expect(chartFinder, findsOneWidget);

      // Scrub to right side of chart and verify telemetry updates cleanly
      await tester.drag(chartFinder, const Offset(120, 0));
      await tester.pump();
      expect(tester.takeException(), isNull);

      // 3. RouteForecastScreen
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkAlpine(),
          home: RouteForecastScreen(
            appState: deps.appState,
            trailsViewModel: deps.trailsVm,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Route Forecast'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 4. TrailTripPlannerScreen
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkAlpine(),
          home: TrailTripPlannerScreen(
            appState: deps.appState,
            trailsViewModel: deps.trailsVm,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Start & Finish Travel Logistics'),
        300,
      );
      expect(find.text('Start & Finish Travel Logistics'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 5. TrailSosSheet
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkAlpine(),
          home: const Scaffold(
            body: TrailSosSheet(trailName: 'Ben Nevis via CMD Arête'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('NN 166 712'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
