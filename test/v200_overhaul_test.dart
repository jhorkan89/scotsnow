import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/data/catalog/hills_catalog.dart';
import 'package:scotsnow/domain/models/ski_hill.dart';
import 'package:scotsnow/ui/features/hills/widgets/webcam_compare_view.dart';
import 'package:scotsnow/ui/features/maps/snow_3d_map_view.dart';

// Valid 1x1 transparent PNG image for widget-test MemoryImage decoding.
final Uint8List _kSamplePngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('URL & Catalog Integrity Guard', () {
    test('all Big 5, Club Hills, and Dry Slopes retain valid non-empty URLs', () {
      final all = HillsCatalog.allHills;
      final big5 =
          all.where((h) => h.category == HillCategory.scottishBig5).toList();
      final club =
          all.where((h) => h.category == HillCategory.clubHills).toList();
      final dry =
          all.where((h) => h.category == HillCategory.drySlopes).toList();

      expect(big5.length, 5);
      expect(club, isNotEmpty);
      expect(dry, isNotEmpty);

      for (final hill in all) {
        expect(hill.websiteUrl, startsWith('https://'));
        expect(hill.snowReportUrl, startsWith('http'));
        expect(hill.pisteMapUrl, startsWith('http'));
        expect(hill.roadAccess.trafficUrl, startsWith('http'));
        if (hill.category == HillCategory.scottishBig5) {
          expect(hill.mwisUrl, isNotNull);
          expect(hill.metOfficeUrl, isNotNull);
          expect(hill.saisUrl, isNotNull);
          expect(hill.webcams, isNotEmpty);
          for (final cam in hill.webcams) {
            expect(cam.pageUrl, startsWith('http'));
          }
        }
      }
    });
  });

  group('Dynamic 8-Day Pill Rollover', () {
    test('168h array spanning 8 calendar days produces 8 targets and maps Day 8 to index 7', () {
      final start = DateTime(2026, 12, 27, 15, 0);
      final times = List<DateTime>.generate(
        168,
        (i) => start.add(Duration(hours: i)),
      );
      final targets = Snow3DTimelineMath.buildDayJumpTargets(times);

      expect(targets.length, 8);
      expect(targets.last.dateIso, '2027-01-03');
      // Last hour falls on Day 8 -> must resolve to pill index 7, not 6.
      final active = Snow3DTimelineMath.activeDayJumpIndex(
        times,
        167,
        targets,
      );
      expect(active, 7);
    });
  });

  group('Terrain Point Inspector Math', () {
    test('derives Local Temp from 0°C freezingLevelM (and snowLineM + 200 fallback)', () {
      // Freezing level 1000m -> at 1000m temp is 0.0°C; at 1200m temp is -1.3°C; at 600m temp is +2.6°C
      expect(
        Snow3DPointInspectorMath.localTempC(
          elevationM: 1000,
          freezingLevelM: 1000,
        ),
        closeTo(0.0, 0.001),
      );
      expect(
        Snow3DPointInspectorMath.localTempC(
          elevationM: 1200,
          freezingLevelM: 1000,
        ),
        closeTo(-1.3, 0.01),
      );
      expect(
        Snow3DPointInspectorMath.localTempC(
          elevationM: 600,
          freezingLevelM: 1000,
        ),
        closeTo(2.6, 0.01),
      );
      // Fallback from snowLineM = 800 (+200m = 1000m freezing level)
      expect(
        Snow3DPointInspectorMath.localTempC(
          elevationM: 1000,
          snowLineM: 800,
        ),
        closeTo(0.0, 0.001),
      );
    });

    test('orographic multiplier scales valley -> base -> 1.0x slopes -> 1.10x summit cap', () {
      expect(
        Snow3DPointInspectorMath.orographicMultiplier(
          elevationM: 0,
          baseElevM: 655,
          slopesElevM: 920,
          summitElevM: 1245,
        ),
        closeTo(0.15, 0.001),
      );
      expect(
        Snow3DPointInspectorMath.orographicMultiplier(
          elevationM: 655,
          baseElevM: 655,
          slopesElevM: 920,
          summitElevM: 1245,
        ),
        closeTo(0.55, 0.001),
      );
      expect(
        Snow3DPointInspectorMath.orographicMultiplier(
          elevationM: 920,
          baseElevM: 655,
          slopesElevM: 920,
          summitElevM: 1245,
        ),
        closeTo(1.00, 0.001),
      );
      expect(
        Snow3DPointInspectorMath.orographicMultiplier(
          elevationM: 1245,
          baseElevM: 655,
          slopesElevM: 920,
          summitElevM: 1245,
        ),
        closeTo(1.10, 0.001),
      );
    });

    test('honest depth threshold hides <2.5cm and flags <=5cm or fallback as Grid Est.', () {
      expect(Snow3DPointInspectorMath.isDepthVisible(2.0), isFalse);
      expect(Snow3DPointInspectorMath.isDepthVisible(2.5), isTrue);
      expect(
        Snow3DPointInspectorMath.isGridEstimatedDepth(
          isFallbackEstimated: false,
          rawDepthCm: 2.0,
        ),
        isTrue,
      );
      expect(
        Snow3DPointInspectorMath.isGridEstimatedDepth(
          isFallbackEstimated: false,
          rawDepthCm: 14.0,
        ),
        isFalse,
      );
    });

    test('classifies Lee-Loading, Wind-Scoured Ridge, Dry Powder, Wet/Thaw, and Cold & Dry', () {
      // Wind from W (270) -> downwind lee is E (90)
      expect(
        Snow3DPointInspectorMath.classifyCondition(
          elevationM: 950,
          slopeDeg: 28,
          aspectDeg: 95,
          windOriginDeg: 270,
          estWindMph: 26,
          localTempC: -2.0,
          snowLineM: 600,
          summitElevM: 1245,
          estSnowCm: 4.0,
          effectiveDepthCm: 12.0,
        ),
        PointInspectorCondition.leeLoading,
      );

      // Windward upper ridge at 40 mph
      expect(
        Snow3DPointInspectorMath.classifyCondition(
          elevationM: 1200,
          slopeDeg: 10,
          aspectDeg: 270,
          windOriginDeg: 270,
          estWindMph: 40,
          localTempC: -3.0,
          snowLineM: 600,
          summitElevM: 1245,
          estSnowCm: 4.0,
          effectiveDepthCm: 12.0,
        ),
        PointInspectorCondition.windScouredRidge,
      );

      // Wet / Thaw Zone
      expect(
        Snow3DPointInspectorMath.classifyCondition(
          elevationM: 500,
          slopeDeg: 8,
          aspectDeg: 180,
          windOriginDeg: 270,
          estWindMph: 12,
          localTempC: 2.0,
          snowLineM: 800,
          summitElevM: 1245,
          estSnowCm: 0.0,
          effectiveDepthCm: 0.0,
        ),
        PointInspectorCondition.wetThawZone,
      );

      // Dry Powder
      expect(
        Snow3DPointInspectorMath.classifyCondition(
          elevationM: 950,
          slopeDeg: 10,
          aspectDeg: 180,
          windOriginDeg: 270,
          estWindMph: 12,
          localTempC: -2.5,
          snowLineM: 600,
          summitElevM: 1245,
          estSnowCm: 5.0,
          effectiveDepthCm: 10.0,
        ),
        PointInspectorCondition.dryPowder,
      );

      // Cold & Dry
      expect(
        Snow3DPointInspectorMath.classifyCondition(
          elevationM: 950,
          slopeDeg: 10,
          aspectDeg: 180,
          windOriginDeg: 270,
          estWindMph: 10,
          localTempC: -1.5,
          snowLineM: 600,
          summitElevM: 1245,
          estSnowCm: 0.0,
          effectiveDepthCm: 0.5,
        ),
        PointInspectorCondition.coldDry,
      );
    });
  });

  group('Webcam Comparison No-Slider Guard', () {
    testWidgets('renders Side-by-Side / Yesterday / Today with zero Slider widgets', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: WebcamCompareView(
                yesterdayBytes: _kSamplePngBytes,
                todayBytes: _kSamplePngBytes,
                yesterdayLabel: '26 Dec',
                todayLabel: '27 Dec',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(Slider), findsNothing);
      expect(find.byIcon(Icons.compare_arrows), findsNothing);
      expect(find.text('Side-by-Side'), findsOneWidget);
      expect(find.text('Yesterday'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Yesterday • 26 Dec'), findsOneWidget);
      expect(find.text('Today • 27 Dec'), findsOneWidget);

      await tester.tap(find.text('Yesterday'));
      await tester.pumpAndSettle();
      expect(find.text('Tap photo to swap Yesterday / Today'), findsOneWidget);

      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      expect(find.text('Today • 27 Dec'), findsOneWidget);
    });
  });
}
