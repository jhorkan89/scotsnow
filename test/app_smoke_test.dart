import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/data/catalog/hills_catalog.dart';
import 'package:scotsnow/data/repositories/hills_repository.dart';
import 'package:scotsnow/data/services/offline_map_pack_service.dart';
import 'package:scotsnow/data/services/open_meteo_service.dart';
import 'package:scotsnow/data/services/preferences_service.dart';
import 'package:scotsnow/data/services/rainviewer_service.dart';
import 'package:scotsnow/domain/models/radar_and_news.dart';
import 'package:scotsnow/main.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/atmospheric_glass.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubHillsRepository extends HillsRepository {
  _StubHillsRepository(PreferencesService prefs)
      : super(
          openMeteoService: OpenMeteoService(),
          preferencesService: prefs,
        );

  @override
  Future<HillsSnapshot> loadAll({bool forceRefresh = false}) async {
    return HillsSnapshot(
      hills: HillsCatalog.allHills,
      coverageByHill: HillsCatalog.seedCoverage(),
      forecastsByHill: const {},
      fetchedAt: DateTime.now(),
      isFromCache: true,
    );
  }
}

class _StubRadarRepository extends RadarRepository {
  _StubRadarRepository() : super(rainViewerService: RainViewerService());

  @override
  Future<({String host, List<RadarFrame> frames})> loadRadar() async {
    return (host: 'https://tilecache.rainviewer.com', frames: const <RadarFrame>[]);
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('ScotSnow renders 4 tabs, filters Club Hills, and opens detail',
      (tester) async {
    OfflineMapPackService.diskCacheEnabled = false;
    // No native Android side exists in widget tests; answer the widget/alert
    // channel immediately so startup sync cannot wait on the real platform.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('uk.co.scotsnow/home_widget'),
      (call) async => null,
    );
    SharedPreferences.setMockInitialValues({'has_completed_onboarding': true});
    final prefs = PreferencesService(await SharedPreferences.getInstance());
    final appState = AppStateViewModel(
      hillsRepository: _StubHillsRepository(prefs),
      preferencesService: prefs,
    );
    await appState.initialize();

    await tester.pumpWidget(
      ScotSnowApp(
        appState: appState,
        radarRepository: _StubRadarRepository(),
      ),
    );
    await tester.pumpAndSettle();

    // All 3 navigation destinations present inside floating frosted-glass dock.
    expect(find.byType(FrostedGlassBar), findsOneWidget);
    expect(find.byType(AtmosphericGlassCard), findsWidgets);
    expect(find.text('Resorts'), findsWidgets);
    expect(find.text('Snow Forecast'), findsOneWidget);
    expect(find.text('Weather Radar'), findsOneWidget);
    expect(find.text('News'), findsNothing);

    // Filter to Club Hills and verify Weardale appears.
    await tester.tap(find.text('Club Hills'));
    await tester.pumpAndSettle();
    expect(find.text('Weardale Ski Club'), findsOneWidget);

    // Tap Weardale Ski Club -> opens HillDetailScreen (4 tabs for real snow).
    await tester.ensureVisible(find.text('Weardale Ski Club'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Weardale Ski Club'));
    await tester.pumpAndSettle();
    expect(find.text('Forecast'), findsOneWidget);
    expect(find.text('Lifts & Map'), findsOneWidget);
    expect(find.text('Cams & Roads'), findsOneWidget);
    expect(find.text('Socials & Alerts'), findsOneWidget);

    await tester.tap(find.text('Lifts & Map'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('2 lifts • 3 runs total. Live lift scraping arrives in Phase 2.'),
      findsOneWidget,
    );

    // Navigate back, filter to Dry Slopes, and verify 3-tab detail view.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 400));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Dry Slopes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dry Slopes'));
    await tester.pumpAndSettle();
    expect(find.text('Midlothian (Hillend)'), findsOneWidget);
    await tester.tap(find.text('Midlothian (Hillend)'));
    await tester.pumpAndSettle();
    expect(find.text('Forecast'), findsOneWidget);
    expect(find.text('Venue & Map'), findsOneWidget);
    expect(find.text('Socials & Alerts'), findsOneWidget);
    expect(find.text('Cams & Roads'), findsNothing);

    // Navigate back, switch to Crisp Glacial Daylight theme, and verify About v1.4.0.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Switch to Daylight Snow theme'));
    await tester.pumpAndSettle();
    expect(appState.isDarkMode, isFalse);
    await tester.tap(find.byTooltip('Data Sources & Credits'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ScotSnow v1.5.0'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.text('postcodes.io'), findsOneWidget);
    expect(find.text('OSRM (Open Source Routing Machine)'), findsOneWidget);
  });
}
