import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/data/catalog/hills_catalog.dart';
import 'package:scotsnow/data/repositories/hills_repository.dart';
import 'package:scotsnow/data/services/offline_map_pack_service.dart';
import 'package:scotsnow/data/services/open_meteo_service.dart';
import 'package:scotsnow/data/services/preferences_service.dart';
import 'package:scotsnow/main.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubHillsRepository extends HillsRepository {
  _StubHillsRepository(PreferencesService prefs)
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
      forecastsByHill: const {},
      fetchedAt: DateTime.now(),
      isFromCache: true,
    );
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
      ),
    );
    await tester.pumpAndSettle();

    // All 3 navigation destinations present inside edge-to-edge bottom navigation bar.
    expect(find.byKey(const ValueKey('bottom_nav_bar')), findsOneWidget);
    expect(find.text('Resorts'), findsWidgets);
    expect(find.text('Snow Forecast'), findsOneWidget);
    expect(find.text('Trip Planner'), findsOneWidget);
    expect(find.text('Weather Radar'), findsNothing);
    expect(find.text('News'), findsNothing);
    expect(find.text('Favourites'), findsNothing);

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
    expect(find.text('Alerts & Links'), findsOneWidget);

    await tester.tap(find.text('Lifts & Map'));
    await tester.pumpAndSettle();
    expect(find.text('2 lifts • 3 runs total.'), findsOneWidget);
    expect(find.textContaining('Phase 2'), findsNothing);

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
    expect(find.text('Alerts & Links'), findsOneWidget);
    expect(find.text('Cams & Roads'), findsNothing);

    // Navigate back, switch to Daylight Snow theme via Drawer, and verify About v1.6.2 via Drawer.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('drawer_theme_switch')));
    await tester.pumpAndSettle();
    expect(appState.isDarkMode, isFalse);
    await tester.scrollUntilVisible(
      find.text('Credits & Info'),
      250,
      scrollable: find.descendant(
        of: find.byType(Drawer),
        matching: find.byType(Scrollable),
      ).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Credits & Info'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ScotSnow v1.6.4'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.text('postcodes.io'), findsOneWidget);
    expect(find.text('OSRM (Open Source Routing Machine)'), findsOneWidget);
  });
}
