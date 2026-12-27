import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/data/catalog/hills_catalog.dart';
import 'package:scotsnow/data/repositories/hills_repository.dart';
import 'package:scotsnow/data/services/offline_map_pack_service.dart';
import 'package:scotsnow/data/services/open_meteo_service.dart';
import 'package:scotsnow/data/services/preferences_service.dart';
import 'package:scotsnow/data/services/web_proxy_helper.dart';
import 'package:scotsnow/domain/models/ski_hill.dart';
import 'package:scotsnow/main.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/desktop_frame.dart';
import 'package:scotsnow/ui/features/hills/views/hills_screen.dart';
import 'package:scotsnow/ui/features/snow_tracker/views/snow_tracker_screen.dart';
import 'package:scotsnow/ui/features/snow_tracker/widgets/scotland_snow_map.dart';
import 'package:scotsnow/ui/features/trip_planner/views/trip_planner_screen.dart';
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

class _StatefulProbe extends StatefulWidget {
  const _StatefulProbe();

  @override
  State<_StatefulProbe> createState() => _StatefulProbeState();
}

class _StatefulProbeState extends State<_StatefulProbe> {
  int count = 0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => TextButton(
        onPressed: () => setState(() => count++),
        child: Text('count=$count w=${constraints.maxWidth.round()}'),
      ),
    );
  }
}

void main() {
  group('WebProxyHelper', () {
    const saisUrl = 'https://www.sais.gov.uk/';
    const metOfficeUrl =
        'https://www.metoffice.gov.uk/public/data/PWSCache/WarningsRSS/Region/he';
    const trafficUrl =
        'https://www.traffic.gov.scot/traffic-information/snowgates';
    const cairngormCamUrl =
        'https://www.cairngormmountain.co.uk/wp-content/uploads/webcams/BaseStation-full.jpg';
    const winterHighlandCamUrl =
        'https://www.winterhighland.info/cams/glencoe/flypaper.jpeg';
    const snowgateCamUrl =
        'https://www.snowgatecameras.co.uk/braemar/image.jpg';
    const liftStatusUrl =
        'https://raw.githubusercontent.com/jhorkan89/scotsnow/main/data/lift_status.json';
    const openMeteoUrl =
        'https://api.open-meteo.com/v1/forecast?latitude=57.13&longitude=-3.67';
    const postcodesUrl = 'https://api.postcodes.io/postcodes/EH11AA';
    const osrmUrl = 'https://router.project-osrm.org/table/v1/driving/0,0;1,1';
    const osmTileUrl = 'https://tile.openstreetmap.org/7/62/40.png';

    test('returns origin URLs verbatim when not running on web', () {
      for (final url in const [
        saisUrl,
        metOfficeUrl,
        trafficUrl,
        cairngormCamUrl,
        winterHighlandCamUrl,
        snowgateCamUrl,
        liftStatusUrl,
        openMeteoUrl,
      ]) {
        expect(
          WebProxyHelper.resolveUrl(url, isWeb: false, useProxyOverride: true),
          url,
        );
      }
    });

    test('wraps cross-origin allowlisted URLs via /api/proxy?url=... on web',
        () {
      for (final url in const [
        saisUrl,
        metOfficeUrl,
        trafficUrl,
        cairngormCamUrl,
        winterHighlandCamUrl,
        snowgateCamUrl,
        liftStatusUrl,
      ]) {
        final resolved = WebProxyHelper.resolveUrl(
          url,
          isWeb: true,
          useProxyOverride: true,
        );
        expect(resolved, startsWith('/api/proxy?url='));
        final parsed = Uri.parse(resolved);
        expect(parsed.path, '/api/proxy');
        expect(parsed.queryParameters['url'], url);
      }
    });

    test('auto-enables proxy on HTTPS non-localhost web origins', () {
      final resolvedProd = WebProxyHelper.resolveUrl(
        saisUrl,
        isWeb: true,
        baseUriOverride: Uri.parse('https://scotsnow.pages.dev/hills/cairngorm'),
      );
      expect(resolvedProd, startsWith('/api/proxy?url='));

      final resolvedLocal = WebProxyHelper.resolveUrl(
        saisUrl,
        isWeb: true,
        baseUriOverride: Uri.parse('http://localhost:8080/'),
      );
      // Localhost without USE_WEB_PROXY=true passes through directly.
      if (!WebProxyHelper.useWebProxyDefine) {
        expect(resolvedLocal, saisUrl);
      }
    });

    test('passes through CORS-friendly hosts, relative assets, and disallowed GitHub paths', () {
      for (final url in const [
        openMeteoUrl,
        postcodesUrl,
        osrmUrl,
        osmTileUrl,
        'assets/assets/maps/snow_3d_viewer.html',
      ]) {
        expect(
          WebProxyHelper.resolveUrl(url, isWeb: true, useProxyOverride: true),
          url,
        );
      }

      const disallowedGitHub =
          'https://raw.githubusercontent.com/otheruser/otherrepo/main/secret.json';
      expect(
        WebProxyHelper.resolveUrl(
          disallowedGitHub,
          isWeb: true,
          useProxyOverride: true,
        ),
        disallowedGitHub,
      );
    });
  });

  group('Cloudflare Pages Proxy & PWA Assets', () {
    test('functions/api/proxy.js exists and enforces strict allowlist & security guards', () {
      final file = File('functions/api/proxy.js');
      expect(file.existsSync(), isTrue);
      final src = file.readAsStringSync();

      expect(src, contains('ALLOWED_HOSTS'));
      expect(src, contains('403'));
      expect(src, contains('/jhorkan89/scotsnow/'));
      expect(src, contains('ScotSnow/2.0 (+https://scotsnow.pages.dev)'));
      expect(src, contains('Access-Control-Allow-Origin'));
      expect(src, contains('Cache-Control'));
      expect(src, contains('isBlockedIpOrHost'));
      expect(src, contains("redirect: 'manual'"));
    });

    test('PWA index.html, manifest.json, and icons are configured', () {
      final indexHtml = File('web/index.html').readAsStringSync();
      expect(indexHtml, contains('ScotSnow — Scottish Ski &amp; Snow Forecast'));
      expect(indexHtml, contains('#0D5C63'));
      expect(indexHtml, contains('apple-mobile-web-app-capable'));
      expect(indexHtml, contains('apple-mobile-web-app-status-bar-style'));

      final manifestRaw = File('web/manifest.json').readAsStringSync();
      final manifest = jsonDecode(manifestRaw) as Map<String, dynamic>;
      expect(manifest['name'], 'ScotSnow — Scottish Ski & Snow Forecast');
      expect(manifest['short_name'], 'ScotSnow');
      expect(manifest['theme_color'], '#0D5C63');
      expect(manifest['background_color'], '#F2F6F9');

      for (final iconPath in const [
        'web/icons/Icon-192.png',
        'web/icons/Icon-512.png',
        'web/icons/Icon-maskable-192.png',
        'web/icons/Icon-maskable-512.png',
        'web/icons/apple-touch-icon.png',
        'web/favicon.png',
      ]) {
        final f = File(iconPath);
        expect(f.existsSync(), isTrue, reason: '$iconPath should exist');
        expect(f.lengthSync(), greaterThan(500));
      }
    });

    test('.github/workflows/deploy-web.yml exists with paths-ignore and Wrangler deploy', () {
      final wf = File('.github/workflows/deploy-web.yml');
      expect(wf.existsSync(), isTrue);
      final src = wf.readAsStringSync();
      expect(src, contains('paths-ignore:'));
      expect(src, contains('data/**'));
      expect(src, contains('scripts/**'));
      expect(src, contains('android/**'));
      expect(src, contains('deployments: write'));
      expect(src, contains('cloudflare/wrangler-action@v4'));
      expect(src, contains('pages deploy build/web --project-name=scotsnow'));
    });
  });

  group('Platform Isolation & Catalog Guards', () {
    test('only *_io.dart files in lib/ import dart:io', () {
      final libDir = Directory('lib');
      final nonIoFilesWithDartIo = <String>[];
      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final content = entity.readAsStringSync();
        if (content.contains("import 'dart:io'") &&
            !entity.path.endsWith('_io.dart')) {
          nonIoFilesWithDartIo.add(entity.path);
        }
      }
      expect(nonIoFilesWithDartIo, isEmpty);
    });

    test('frozen HillsCatalog retains all 14 hills and valid HTTPS URLs', () {
      final all = HillsCatalog.allHills;
      expect(all.length, 14);
      expect(
        all.where((h) => h.category == HillCategory.scottishBig5).length,
        5,
      );
      expect(
        all.where((h) => h.category == HillCategory.clubHills).length,
        5,
      );
      expect(
        all.where((h) => h.category == HillCategory.drySlopes).length,
        4,
      );
      for (final hill in all) {
        expect(hill.websiteUrl, startsWith('https://'));
        expect(hill.snowReportUrl, startsWith('https://'));
      }
    });
  });

  group('DesktopResponsiveFrame', () {
    testWidgets('full-bleed below 640px, 600px centered at >=640px, and expands when fullWidth=true',
        (tester) async {
      Size? capturedSize;

      Future<void> pumpAt(Size surface, {required bool fullWidth}) async {
        tester.view.physicalSize = surface;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          MaterialApp(
            home: DesktopResponsiveFrame(
              forceDesktopFrame: true,
              fullWidth: fullWidth,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  capturedSize = constraints.biggest;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        );
        await tester.pump();
      }

      await pumpAt(const Size(400, 800), fullWidth: false);
      expect(capturedSize?.width, 400.0);

      await pumpAt(const Size(1280, 800), fullWidth: false);
      expect(capturedSize?.width, 600.0);

      await pumpAt(const Size(1280, 800), fullWidth: true);
      expect(capturedSize?.width, 1280.0);
    });

    testWidgets('toggling fullWidth preserves child State without remounting',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var fullWidth = false;
      late StateSetter outerSetState;

      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              outerSetState = setState;
              return DesktopResponsiveFrame(
                forceDesktopFrame: true,
                fullWidth: fullWidth,
                child: const _StatefulProbe(),
              );
            },
          ),
        ),
      );
      await tester.pump();
      expect(find.text('count=0 w=600'), findsOneWidget);

      await tester.tap(find.byType(TextButton));
      await tester.pump();
      expect(find.text('count=1 w=600'), findsOneWidget);

      outerSetState(() => fullWidth = true);
      await tester.pump();
      expect(find.text('count=1 w=1280'), findsOneWidget);

      outerSetState(() => fullWidth = false);
      await tester.pump();
      expect(find.text('count=1 w=600'), findsOneWidget);
    });
  });

  group('Desktop Web Shell Tab & Full-Width Map Navigation', () {
    testWidgets(
        'navigates Resorts -> Snow Forecast (600px) -> Map (1280px) -> Trip Planner (600px) -> Resorts (600px) without snap-back',
        (tester) async {
      GoogleFonts.config.allowRuntimeFetching = false;
      OfflineMapPackService.diskCacheEnabled = false;
      DesktopResponsiveFrame.debugForceDesktopFrame = true;
      addTearDown(() {
        DesktopResponsiveFrame.debugForceDesktopFrame = false;
      });

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('uk.co.scotsnow/home_widget'),
        (call) async => null,
      );

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues({'has_completed_onboarding': true});
      final prefs = PreferencesService(await SharedPreferences.getInstance());
      final appState = AppStateViewModel(
        hillsRepository: _StubHillsRepository(prefs),
        preferencesService: prefs,
      );
      await appState.initialize();

      await tester.pumpWidget(ScotSnowApp(appState: appState));
      await tester.pumpAndSettle();

      // 1. Initial Resorts tab constrained to 600px
      expect(find.byType(HillsScreen), findsOneWidget);
      expect(tester.getSize(find.byType(HillsScreen)).width, 600.0);

      final bottomNav = find.byKey(const ValueKey('bottom_nav_bar'));
      expect(bottomNav, findsOneWidget);

      // 2. Tap Snow Forecast -> stays mounted in List mode at 600px
      await tester.tap(
        find.descendant(of: bottomNav, matching: find.text('Snow Forecast')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SnowTrackerScreen), findsOneWidget);
      expect(find.byKey(const ValueKey('snow_view_toggle')), findsOneWidget);
      expect(find.byType(ScotlandSnowMap), findsNothing);
      expect(tester.getSize(find.byType(SnowTrackerScreen)).width, 600.0);

      // 3. Tap Map -> ScotlandSnowMap renders with Pins | Contours | Wind at 1280px
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('snow_view_toggle')),
          matching: find.text('Map'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ScotlandSnowMap), findsOneWidget);
      expect(find.text('Pins'), findsOneWidget);
      expect(find.text('Contours'), findsOneWidget);
      expect(find.text('Wind'), findsOneWidget);
      expect(tester.getSize(find.byType(SnowTrackerScreen)).width, 1280.0);

      // Switch to Contours and Wind without snapping back
      await tester.tap(find.text('Contours'));
      await tester.pumpAndSettle();
      expect(find.byType(ScotlandSnowMap), findsOneWidget);
      expect(tester.getSize(find.byType(SnowTrackerScreen)).width, 1280.0);

      await tester.tap(find.text('Wind'));
      await tester.pumpAndSettle();
      expect(find.byType(ScotlandSnowMap), findsOneWidget);
      expect(tester.getSize(find.byType(SnowTrackerScreen)).width, 1280.0);

      // 4. Tap Trip Planner -> TripPlannerScreen renders & fullWidth resets to 600px
      await tester.tap(
        find.descendant(of: bottomNav, matching: find.text('Trip Planner')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TripPlannerScreen), findsOneWidget);
      expect(find.text('This Wknd'), findsOneWidget);
      expect(tester.getSize(find.byType(TripPlannerScreen)).width, 600.0);

      // Open Trip Sheet modal & verify it is constrained <= 600px
      await tester.tap(find.text('Cairngorm Mountain').first);
      await tester.pumpAndSettle();
      expect(find.text('Places to Stay'), findsOneWidget);
      expect(
        tester.getSize(find.byType(DraggableScrollableSheet)).width,
        lessThanOrEqualTo(600.0),
      );
      Navigator.of(tester.element(find.text('Places to Stay'))).pop();
      await tester.pumpAndSettle();

      // 5. Return to Snow Forecast -> opens cleanly in List mode at 600px
      await tester.tap(
        find.descendant(of: bottomNav, matching: find.text('Snow Forecast')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SnowTrackerScreen), findsOneWidget);
      expect(find.byType(ScotlandSnowMap), findsNothing);
      expect(tester.getSize(find.byType(SnowTrackerScreen)).width, 600.0);

      // 6. Tap Resorts -> HillsScreen renders at 600px
      await tester.tap(
        find.descendant(of: bottomNav, matching: find.text('Resorts')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(HillsScreen), findsOneWidget);
      expect(tester.getSize(find.byType(HillsScreen)).width, 600.0);
    });
  });
}
