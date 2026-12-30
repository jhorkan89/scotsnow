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
import 'package:scotsnow/ui/features/onboarding/views/postcode_onboarding_screen.dart';
import 'package:scotsnow/ui/features/trails/view_models/trails_view_model.dart';
import 'package:scotsnow/ui/features/trails/views/trail_map_pois_screen.dart';
import 'package:scotsnow/ui/features/trails/views/trail_trip_planner_screen.dart';
import 'package:scotsnow/ui/features/trails/views/trails_screen.dart';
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
  bool clearPostcode = true,
}) async {
  SharedPreferences.setMockInitialValues({
    if (!clearPostcode) 'origin_postcode': 'EH1 1AA',
    if (!clearPostcode) 'origin_postcode_lat': 55.9533,
    if (!clearPostcode) 'origin_postcode_lon': -3.1883,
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

  testWidgets('App launches directly without blocking postcode onboarding', (tester) async {
    final deps = await _buildDeps(trailsMode: false, clearPostcode: true);
    await tester.pumpWidget(
      ScotSnowApp(
        appState: deps.appState,
        trailsViewModel: deps.trailsVm,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(PostcodeOnboardingScreen), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('bottom_nav_bar')),
        matching: find.text('Resorts'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Trails Mode drawer switch swaps to 3 focused tabs with zero SOS/model clutter', (tester) async {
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

    await tester.tap(find.byKey(const ValueKey('drawer_trails_mode_switch')));
    await tester.pumpAndSettle();

    expect(find.text('TRAILS'), findsOneWidget);
    expect(find.text('Trails'), findsOneWidget);
    expect(find.text('Map & POIs'), findsOneWidget);
    expect(find.text('Mission Plan'), findsOneWidget);
    expect(find.text('SOS'), findsNothing);
    expect(find.text('UKMO'), findsNothing);
    expect(find.text('ECMWF'), findsNothing);
    expect(find.text('GFS'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final size in const [Size(390, 844), Size(1280, 800)]) {
    testWidgets('Trails 3 tabs render with zero overflows & synced scrubber at ${size.width}x${size.height}', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final deps = await _buildDeps(trailsMode: true);
      await deps.trailsVm.initialize();

      // 1. Tab 1: TrailsScreen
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
      expect(find.text('SOS'), findsNothing);
      expect(tester.takeException(), isNull);

      // 2. Tab 2: TrailMapPoisScreen + live scrubber + Google Maps POI link
      deps.trailsVm.selectActiveTrail('great_glen_way');
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkAlpine(),
          home: TrailMapPoisScreen(
            appState: deps.appState,
            trailsViewModel: deps.trailsVm,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('floating_live_weather_pill')), findsOneWidget);
      expect(find.byKey(const ValueKey('trail_telemetry_strip')), findsOneWidget);
      expect(find.text('Open in Google Maps ↗'), findsWidgets);
      expect(find.text('SOS'), findsNothing);

      final chartFinder = find.byKey(const ValueKey('trail_elevation_chart'));
      expect(chartFinder, findsOneWidget);
      await tester.ensureVisible(chartFinder);
      await tester.pumpAndSettle();
      final beforeFrac = deps.trailsVm.scrubFraction;
      await tester.drag(chartFinder, const Offset(100, 0));
      await tester.pump();
      expect(deps.trailsVm.scrubFraction, isNot(beforeFrac));
      expect(tester.takeException(), isNull);

      // 3. Tab 3: TrailTripPlannerScreen (non-blocking postcode nudge + ultra-tight cards)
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
      expect(find.byKey(const ValueKey('planner_postcode_nudge')), findsOneWidget);
      expect(find.text('SOS'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
