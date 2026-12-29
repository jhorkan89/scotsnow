import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/data/catalog/hills_catalog.dart';
import 'package:scotsnow/data/repositories/hills_repository.dart';
import 'package:scotsnow/data/services/open_meteo_service.dart';
import 'package:scotsnow/data/services/preferences_service.dart';
import 'package:scotsnow/data/services/web_proxy_helper.dart';
import 'package:scotsnow/data/services/webcam_archive_service.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/models/ski_hill.dart';
import 'package:scotsnow/main.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/features/hills/views/hill_detail_screen.dart';
import 'package:scotsnow/ui/features/hills/widgets/webcam_archive_card.dart';
import 'package:scotsnow/ui/features/hills/widgets/webcam_compare_view.dart';
import 'package:scotsnow/ui/features/maps/snow_3d_map_view.dart';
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

HillForecast _makeForecast(String hillId, {double snow24 = 6.3, double snow72 = 14.3}) {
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
    summitCurrent: const ElevationWeatherSnapshot(
      tempC: -3.0,
      feelsLikeC: -8.0,
      windMph: 22,
      gustMph: 30,
      weatherCode: 73,
    ),
    currentFreezingLevelM: 700,
    modelSnowDepthCm: 18.0,
    baseSnowDepthCm: 6.0,
    summitSnowDepthCm: 32.0,
    models: [
      ModelSnowTotals(
        modelId: 'ukmo_seamless',
        modelLabel: 'UKMO',
        next24hCm: snow24,
        next72hCm: snow72,
        next7dCm: snow72 + 4.0,
        dailyCm: const [6.3, 4.0, 4.0],
      ),
      ModelSnowTotals(
        modelId: 'ecmwf_ifs025',
        modelLabel: 'ECMWF',
        next24hCm: snow24,
        next72hCm: snow72,
        next7dCm: snow72 + 4.0,
        dailyCm: const [6.3, 4.0, 4.0],
      ),
      ModelSnowTotals(
        modelId: 'gfs_seamless',
        modelLabel: 'GFS',
        next24hCm: snow24,
        next72hCm: snow72,
        next7dCm: snow72 + 4.0,
        dailyCm: const [6.3, 4.0, 4.0],
      ),
    ],
    daily: const [],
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

  group('WebcamArchiveService & Daylight Math', () {
    test('parses manifest, sorts chronologically, filters 48h, and selects yesterday midday & latest daylight', () {
      final nowLocal = DateTime(2026, 12, 29, 21, 0);
      final rawJson = <String, dynamic>{
        'generated_at': '2026-12-29T16:05:00Z',
        'retention_hours': 72,
        'cams': {
          'cairngorm/base_station': [
            // 55h ago -> excluded from 48h timelapse
            {
              'ts': '2026-12-27T09:00:00Z',
              'path': 'frames/cairngorm/base_station/2026-12-27T09.jpg',
            },
            // Today late afternoon (out of order intentionally)
            {
              'ts': '2026-12-29T15:00:00Z',
              'path': 'frames/cairngorm/base_station/2026-12-29T15.jpg',
            },
            // Yesterday morning & midday (13:00 is closest to 12:30)
            {
              'ts': '2026-12-28T09:00:00Z',
              'path': 'frames/cairngorm/base_station/2026-12-28T09.jpg',
            },
            {
              'ts': '2026-12-28T13:00:00Z',
              'path': 'frames/cairngorm/base_station/2026-12-28T13.jpg',
            },
          ],
        },
      };

      final manifest = WebcamArchiveManifest.fromJson(rawJson);
      final frames48 =
          manifest.framesLast48h('cairngorm/base_station', now: nowLocal);
      expect(frames48.length, 3);
      expect(frames48.first.timestampUtc.toIso8601String(),
          '2026-12-28T09:00:00.000Z');
      expect(frames48.last.timestampUtc.toIso8601String(),
          '2026-12-29T15:00:00.000Z');

      final yesterdayMidday =
          manifest.yesterdayMiddayFrame('cairngorm/base_station', now: nowLocal);
      expect(yesterdayMidday, isNotNull);
      expect(yesterdayMidday!.timestampUtc.toIso8601String(),
          '2026-12-28T13:00:00.000Z');

      final latest =
          manifest.latestDaylightFrame('cairngorm/base_station', now: nowLocal);
      expect(latest, isNotNull);
      expect(latest!.timestampUtc.toIso8601String(),
          '2026-12-29T15:00:00.000Z');
    });

    test('isHighlandDaylight gates winter midday vs night and fetchManifest uses plain GET with zero custom headers', () async {
      expect(
        WebcamArchiveService.isHighlandDaylight(
          DateTime.utc(2026, 12, 21, 12, 0),
        ),
        isTrue,
      );
      expect(
        WebcamArchiveService.isHighlandDaylight(
          DateTime.utc(2026, 12, 21, 22, 0),
        ),
        isFalse,
      );

      http.Request? capturedReq;
      final client = MockClient((req) async {
        capturedReq = req;
        return http.Response(
          jsonEncode({
            'generated_at': '2026-12-29T12:00:00Z',
            'retention_hours': 72,
            'cams': {
              'cairngorm/base_station': [
                {
                  'ts': '2026-12-29T12:00:00Z',
                  'path': 'frames/cairngorm/base_station/2026-12-29T12.jpg',
                },
              ],
            },
          }),
          200,
        );
      });

      final service = WebcamArchiveService(
        client: client,
        clock: () => DateTime.utc(2026, 12, 29, 12, 5),
      );
      final manifest = await service.fetchManifest();
      expect(manifest.isEmpty, isFalse);
      expect(capturedReq, isNotNull);
      expect(capturedReq!.method, 'GET');
      expect(capturedReq!.headers, isEmpty);
      expect(capturedReq!.url.queryParameters.containsKey('v'), isTrue);
    });
  });

  group('WebcamArchiveCard Widget', () {
    testWidgets('supports Live | 48h Timelapse | Yesterday vs. Today and after-dark Last Daylight pill', (tester) async {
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
            body: SingleChildScrollView(
              child: WebcamArchiveCard(
                cam: cam,
                liveImageUrl: cam.imageUrl!,
                archiveBaseUrl: 'https://example.com/webcam-archive',
                archivedFrames: frames,
                yesterdayMidday: frames.first,
                latestDaylight: frames.last,
                isDaylight: false,
                isOffline: false,
                onTapLiveLightbox: () {},
                onOpenCamFallback: (_) => const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Live'), findsOneWidget);
      expect(find.text('48h Timelapse'), findsOneWidget);
      expect(find.text('Yesterday vs. Today'), findsOneWidget);

      // After-dark Last Daylight pill appears & toggles to Back to Live
      final pill = find.byKey(ValueKey('last_daylight_pill_${cam.title}'));
      expect(pill, findsOneWidget);
      await tester.tap(pill);
      await tester.pump();
      expect(find.text('Back to Live'), findsOneWidget);

      // Switch to 48h Timelapse -> shows Slider & Play button
      await tester.tap(find.text('48h Timelapse'));
      await tester.pump();
      expect(find.byKey(ValueKey('timelapse_slider_${cam.title}')), findsOneWidget);
      expect(find.byKey(ValueKey('timelapse_play_${cam.title}')), findsOneWidget);
      expect(find.text('2/2 daylight frames'), findsOneWidget);

      // Switch to Yesterday vs. Today -> renders WebcamCompareView
      await tester.tap(find.text('Yesterday vs. Today'));
      await tester.pump();
      expect(find.text('Side-by-Side'), findsOneWidget);

      // Verify BoxFit.contain & dark matte inside AspectRatio(16/9)
      final compareImgs = tester
          .widgetList<Image>(
            find.descendant(
              of: find.byType(WebcamCompareView),
              matching: find.byType(Image),
            ),
          )
          .toList();
      expect(compareImgs, isNotEmpty);
      for (final img in compareImgs) {
        expect(img.fit, BoxFit.contain);
      }
      expect(
        find.descendant(
          of: find.byType(WebcamCompareView),
          matching: find.byWidgetPredicate(
            (w) => w is ColoredBox && w.color == AppTheme.abyssBg,
          ),
        ),
        findsWidgets,
      );
    });
  });

  group('Desktop 2-Column Resort Grid & Uncropped Webcam Grid', () {
    testWidgets(
        'HillsScreen renders 2-column 276px grid at 1280x800 across all categories and single-column at 400x800',
        (tester) async {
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

      // 1. Desktop viewport (1280x800) -> 2-column grid
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(ScotSnowApp(appState: appState));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('hills_desktop_grid')), findsOneWidget);

      final cairngormRect =
          tester.getRect(find.text('Cairngorm Mountain').first);
      final glensheeRect =
          tester.getRect(find.text('Glenshee Ski Centre').first);
      // Both cards sit on the first row side-by-side (ordered by 72h snow or catalog order)
      expect((cairngormRect.top - glensheeRect.top).abs(), lessThan(8.0));
      expect((cairngormRect.left - glensheeRect.left).abs(), greaterThan(300.0));

      final cardBoxes = find
          .descendant(
            of: find.byKey(const ValueKey('hills_desktop_grid')),
            matching: find.byType(InkWell),
          )
          .evaluate()
          .map((e) => (e.renderObject as RenderBox).size.height)
          .where((h) => h >= 200.0)
          .toList();
      expect(cardBoxes, isNotEmpty);
      expect(cardBoxes.first, 350.0);

      // Club Hills & Dry Slopes also use 2-column grid cleanly
      await tester.tap(find.text('Club Hills'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('hills_desktop_grid')), findsOneWidget);

      await tester.tap(find.text('Dry Slopes'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('hills_desktop_grid')), findsOneWidget);

      // 2. Mid-desktop viewport (1000x800) -> 2-column grid at 330px height
      tester.view.physicalSize = const Size(1000, 800);
      await tester.pumpWidget(ScotSnowApp(
        key: const ValueKey('mid_desktop_app'),
        appState: appState,
      ));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('hills_desktop_grid')), findsOneWidget);
      final midCardBoxes = find
          .descendant(
            of: find.byKey(const ValueKey('hills_desktop_grid')),
            matching: find.byType(InkWell),
          )
          .evaluate()
          .map((e) => (e.renderObject as RenderBox).size.height)
          .where((h) => h >= 200.0)
          .toList();
      expect(midCardBoxes, isNotEmpty);
      expect(midCardBoxes.first, 330.0);

      // 3. Mobile viewport (400x800) -> single-column layout preserved
      tester.view.physicalSize = const Size(400, 800);
      await tester.pumpWidget(ScotSnowApp(
        key: const ValueKey('mobile_app'),
        appState: appState,
      ));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('hills_desktop_grid')), findsNothing);
    });

    testWidgets(
        'Lecht Cams & Roads renders 2-column webcam grid with BoxFit.contain at 1280x800',
        (tester) async {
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
          theme: AppTheme.daylightSnow(),
          darkTheme: AppTheme.darkAlpine(),
          home: HillDetailScreen(
            hillId: 'lecht',
            viewModel: appState,
            initialTab: 2,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('webcams_desktop_grid')), findsOneWidget);
      final upperRect = tester.getRect(find.text('Upper Chairlift'));
      final lowerRect = tester.getRect(find.text('Lower Chairlift'));
      expect((upperRect.top - lowerRect.top).abs(), lessThan(4.0));
      expect(lowerRect.left, greaterThan(upperRect.right));

      final camImages = tester
          .widgetList<Image>(
            find.descendant(
              of: find.byKey(const ValueKey('webcams_desktop_grid')),
              matching: find.byType(Image),
            ),
          )
          .toList();
      expect(camImages.length, 4);
      for (final img in camImages) {
        expect(img.fit, BoxFit.contain);
      }
    });
  });

  group('Honest Forecast Labels, Cams Shortcut & Glenshee 3D Framing', () {
    testWidgets('HillsScreen displays 72h fcst & +6.3 cm · 24h (no Fresh) and Cams button opens Cams & Roads tab', (tester) async {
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

      await tester.pumpWidget(ScotSnowApp(appState: appState));
      await tester.pumpAndSettle();

      expect(find.text('14.3 cm'), findsWidgets);
      expect(find.text('72h fcst'), findsWidgets);
      expect(find.text('+6.3 cm · 24h'), findsWidgets);
      expect(find.textContaining('Fresh'), findsNothing);

      // Tap Cams shortcut on Cairngorm -> opens HillDetailScreen on Cams & Roads tab
      final camsBtn = find.byKey(const ValueKey('cams_shortcut_cairngorm'));
      expect(camsBtn, findsOneWidget);
      await tester.tap(camsBtn);
      await tester.pumpAndSettle();

      expect(find.byType(HillDetailScreen), findsOneWidget);
      expect(find.text('Slope & Pass Webcams'), findsOneWidget);
    });

    test('Glenshee 3D Snow Map payload uses tightened A93 pass framing', () async {
      SharedPreferences.setMockInitialValues({'has_completed_onboarding': true});
      final prefs = PreferencesService(await SharedPreferences.getInstance());
      final appState = AppStateViewModel(
        hillsRepository: _StubForecastRepo(prefs, const {}),
        preferencesService: prefs,
      );
      final payload = Snow3DMapView.buildBridgePayload(
        appState,
        'glenshee',
        isDark: true,
        isInline: false,
      );
      final resorts = payload['resorts'] as List<dynamic>;
      final glenshee = resorts
          .cast<Map<String, dynamic>>()
          .firstWhere((r) => r['id'] == 'glenshee');
      expect(glenshee['zoom'], 12.8);
      expect(glenshee['pitch'], 62);
      expect(glenshee['bearing'], 168.0);
      expect(glenshee['lat'], 56.8855);
      expect(glenshee['lon'], -3.4085);
    });
  });

  group('Archive Script & Assets Guards', () {
    test('scripts/archive_webcams.py mirrors all 27 Big 5 still webcam URLs', () {
      final script = File('scripts/archive_webcams.py').readAsStringSync();
      final big5StillUrls = HillsCatalog.allHills
          .where((h) => h.category == HillCategory.scottishBig5)
          .expand((h) => h.webcams)
          .where((c) => c.imageUrl != null)
          .map((c) => c.imageUrl!)
          .toList();

      expect(big5StillUrls.length, 27);
      for (final url in big5StillUrls) {
        expect(script, contains(url));
      }
      for (final lechtFeed in const [
        'https://www.lecht.co.uk/feeds/webcams/ski-lifts',
        'https://www.lecht.co.uk/feeds/webcams/car-park',
        'https://www.lecht.co.uk/feeds/webcams/webcam-3',
      ]) {
        final proxied = WebProxyHelper.resolveUrl(
          lechtFeed,
          isWeb: true,
          useProxyOverride: true,
        );
        expect(proxied, startsWith('/api/proxy?url='));
      }
      expect(File('scripts/test_archive_webcams.py').existsSync(), isTrue);
      expect(File('.github/workflows/archive_webcams.yml').existsSync(), isTrue);
      expect(Directory('assets/incoming').existsSync(), isFalse);
    });
  });
}
