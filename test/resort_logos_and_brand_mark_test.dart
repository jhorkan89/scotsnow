import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/data/catalog/hills_catalog.dart';
import 'package:scotsnow/data/repositories/hills_repository.dart';
import 'package:scotsnow/data/services/open_meteo_service.dart';
import 'package:scotsnow/data/services/preferences_service.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/main.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/resort_logo_avatar.dart';
import 'package:scotsnow/ui/core/widgets/scotsnow_brand_logo.dart';
import 'package:scotsnow/ui/features/hills/views/hill_detail_screen.dart';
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
        next24hCm: 6.0,
        next72hCm: 14.0,
        next7dCm: 18.0,
        dailyCm: const [6.0, 4.0, 4.0],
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

  group('Scottish Big 5 Bundled Resort Logos', () {
    const big5Ids = [
      'cairngorm',
      'glenshee',
      'glencoe',
      'nevis_range',
      'lecht',
    ];

    test('all Big 5 resorts resolve valid bundled PNG assets declared in pubspec.yaml', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('assets/images/logos/'));

      for (final id in big5Ids) {
        final assetPath = ResortLogoAvatar.assetPathForHill(id);
        expect(assetPath, isNotNull, reason: 'Missing bundled asset for $id');
        final file = File(assetPath!);
        expect(file.existsSync(), isTrue, reason: 'Asset file missing: $assetPath');
        final bytes = file.readAsBytesSync();
        expect(bytes.length, greaterThan(1000), reason: 'Asset too small: $assetPath');
        expect(
          bytes.sublist(0, 4),
          equals([0x89, 0x50, 0x4E, 0x47]),
          reason: 'Invalid PNG magic bytes: $assetPath',
        );
      }
    });

    testWidgets('Glencoe & Lecht ResortLogoAvatar render bundled AssetImage in Light & Dark themes', (tester) async {
      final glencoe = HillsCatalog.findById('glencoe')!;
      final lecht = HillsCatalog.findById('lecht')!;

      for (final brightness in [Brightness.light, Brightness.dark]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: brightness == Brightness.dark
                ? AppTheme.darkAlpine()
                : AppTheme.daylightSnow(),
            home: Scaffold(
              body: Row(
                children: [
                  ResortLogoAvatar(hill: glencoe, size: 40),
                  ResortLogoAvatar(hill: lecht, size: 40),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final images = tester.widgetList<Image>(find.byType(Image)).toList();
        expect(images.length, 2);
        expect(
          (images[0].image as AssetImage).assetName,
          'assets/images/logos/glencoe.png',
        );
        expect(
          (images[1].image as AssetImage).assetName,
          'assets/images/logos/lecht.png',
        );

        for (final finder in [
          find.byType(ResortLogoAvatar).at(0),
          find.byType(ResortLogoAvatar).at(1),
        ]) {
          final box = tester.renderObject<RenderBox>(finder);
          expect(box.size, const Size(40, 40));
        }
      }
    });

    testWidgets('Glencoe & Lecht logos appear on HillsScreen (1280x800 & 400x800) and HillDetailScreen AppBar', (tester) async {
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

      // Desktop 1280x800
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(ScotSnowApp(appState: appState));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('The Lecht 2090'),
        400.0,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      final desktopAvatars = tester
          .widgetList<ResortLogoAvatar>(find.byType(ResortLogoAvatar))
          .map((w) => w.hill.id)
          .toSet();
      expect(desktopAvatars, contains('lecht'));

      // Mobile 400x800
      tester.view.physicalSize = const Size(400, 800);
      await tester.pumpWidget(ScotSnowApp(
        key: const ValueKey('mobile_logos_app'),
        appState: appState,
      ));
      await tester.pumpAndSettle();

      final initialMobileAvatars = tester
          .widgetList<ResortLogoAvatar>(find.byType(ResortLogoAvatar))
          .map((w) => w.hill.id)
          .toSet();
      expect(initialMobileAvatars, contains('cairngorm'));

      await tester.scrollUntilVisible(
        find.text('The Lecht 2090'),
        400.0,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      final mobileAvatars = tester
          .widgetList<ResortLogoAvatar>(find.byType(ResortLogoAvatar))
          .map((w) => w.hill.id)
          .toSet();
      expect(mobileAvatars, contains('lecht'));

      // HillDetailScreen AppBar for Glencoe & Lecht
      for (final id in ['glencoe', 'lecht']) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkAlpine(),
            home: HillDetailScreen(hillId: id, viewModel: appState),
          ),
        );
        await tester.pumpAndSettle();

        final detailAvatar = tester.widget<ResortLogoAvatar>(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.byType(ResortLogoAvatar),
          ),
        );
        expect(detailAvatar.hill.id, id);
        final img = tester.widget<Image>(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.byType(Image),
          ),
        );
        expect(
          (img.image as AssetImage).assetName,
          ResortLogoAvatar.assetPathForHill(id),
        );
      }
    });

    testWidgets('Non-bundled hill monogram fallback uses dark surface backing in Dark Mode', (tester) async {
      final yadMoss = HillsCatalog.findById('yad_moss')!;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkAlpine(),
          home: Scaffold(
            body: ResortLogoAvatar(hill: yadMoss, size: 40),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('YM'), findsOneWidget);
      final monogramText = tester.widget<Text>(find.text('YM'));
      expect(monogramText.style?.color, Colors.white);

      final fallbackContainer = tester
          .widgetList<Container>(
            find.descendant(
              of: find.byType(ResortLogoAvatar),
              matching: find.byType(Container),
            ),
          )
          .where((c) => c.color == AppTheme.alpineSurface)
          .toList();
      expect(fallbackContainer, isNotEmpty);
    });
  });

  group('ScotSnow Brand Mark & Launcher Icons', () {
    test('regenerated brand mark, PWA maskable, and Android adaptive icons exist as valid PNGs', () {
      const iconPaths = [
        'assets/icons/scotsnow_mark.png',
        'assets/icons/scotsnow_light.png',
        'assets/icons/scotsnow_dark.png',
        'assets/icons/scotsnow_fg_white.png',
        'assets/icons/scotsnow_fg_black.png',
        'assets/icons/scotsnow_monochrome.png',
        'web/favicon.png',
        'web/icons/Icon-192.png',
        'web/icons/Icon-512.png',
        'web/icons/Icon-maskable-192.png',
        'web/icons/Icon-maskable-512.png',
        'web/icons/apple-touch-icon.png',
        'android/app/src/main/res/drawable-xxxhdpi/ic_launcher_foreground.png',
        'android/app/src/main/res/drawable-xxxhdpi/ic_launcher_monochrome.png',
        'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png',
      ];
      for (final path in iconPaths) {
        final f = File(path);
        expect(f.existsSync(), isTrue, reason: 'Missing icon: $path');
        final bytes = f.readAsBytesSync();
        expect(bytes.length, greaterThan(500), reason: 'Empty icon: $path');
        expect(
          bytes.sublist(0, 4),
          equals([0x89, 0x50, 0x4E, 0x47]),
          reason: 'Not a valid PNG: $path',
        );
      }
    });

    testWidgets('ScotSnowBrandLogo defaults to full wordmark lockup and supports markOnly: true', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkAlpine(),
          home: const Scaffold(
            body: ScotSnowBrandLogo(size: 38, borderRadius: 10),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final darkImg = tester.widget<Image>(
        find.descendant(
          of: find.byType(ScotSnowBrandLogo),
          matching: find.byType(Image),
        ),
      );
      expect(darkImg.fit, BoxFit.contain);
      expect((darkImg.image as AssetImage).assetName, 'assets/icons/scotsnow_dark.png');

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.daylightSnow(),
          home: const Scaffold(
            body: ScotSnowBrandLogo(size: 38, borderRadius: 10),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final lightImg = tester.widget<Image>(
        find.descendant(
          of: find.byType(ScotSnowBrandLogo),
          matching: find.byType(Image),
        ),
      );
      expect(lightImg.fit, BoxFit.contain);
      expect((lightImg.image as AssetImage).assetName, 'assets/icons/scotsnow_light.png');

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkAlpine(),
          home: const Scaffold(
            body: ScotSnowBrandLogo(size: 38, borderRadius: 10, markOnly: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final markImg = tester.widget<Image>(
        find.descendant(
          of: find.byType(ScotSnowBrandLogo),
          matching: find.byType(Image),
        ),
      );
      expect(markImg.fit, BoxFit.contain);
      expect((markImg.image as AssetImage).assetName, 'assets/icons/scotsnow_mark.png');
    });
  });
}
