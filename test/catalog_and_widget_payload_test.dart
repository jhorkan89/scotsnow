import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:scotsnow/data/catalog/hills_catalog.dart';
import 'package:scotsnow/data/repositories/hills_repository.dart';
import 'package:scotsnow/data/services/home_widget_service.dart';
import 'package:scotsnow/data/services/preferences_service.dart';
import 'package:scotsnow/data/services/rainviewer_service.dart';
import 'package:scotsnow/domain/models/hill_coverage.dart';
import 'package:scotsnow/domain/use_cases/send_it_calculator.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FailingRainViewerService extends RainViewerService {
  @override
  Future<String> fetchRawRadarJson() => Future.error(Exception('offline'));
}

void main() {
  test('All 10 natural-snow hills report honest unverified lift & unknown road status', () {
    final seed = HillsCatalog.seedCoverage();
    for (final hill in HillsCatalog.allHills) {
      final cov = seed[hill.id]!;
      if (hill.category.isRealSnow) {
        expect(cov.operationStatus, LiftOperationStatus.unverified);
        expect(cov.roadStatus, RoadGateStatus.unknown);
        expect(cov.hasLiveLiftData, isFalse);
        expect(cov.liftsOpen, 0);
      } else {
        expect(cov.operationStatus, LiftOperationStatus.open);
        expect(cov.roadStatus, RoadGateStatus.open);
        expect(cov.hasLiveLiftData, isTrue);
      }
    }

    final unknownCov = HillCoverage(
      hillId: 'glenshee',
      operationStatus: LiftOperationStatus.unknown,
      liftsOpen: 0,
      liftsTotal: 22,
      runsOpen: 0,
      runsTotal: 36,
      baseDepthCm: 0,
      upperDepthCm: 0,
      surfaceSummary: '',
      reporterNote: '',
      roadStatus: RoadGateStatus.unknown,
      roadNote: '',
      updatedAt: DateTime(2026, 12, 21),
    );
    expect(unknownCov.hasLiveLiftData, isFalse);
  });

  test('Verified Instagram handles & logos are populated accurately', () {
    final glenshee = HillsCatalog.findById('glenshee')!;
    final weardale = HillsCatalog.findById('weardale')!;
    final yadMoss = HillsCatalog.findById('yad_moss')!;

    expect(glenshee.instagramHandle, '@glenshee_ski_centre');
    expect(weardale.instagramHandle, '@skiweardale');
    expect(yadMoss.instagramUrl, isNull);
    expect(yadMoss.instagramHandle, isNull);

    for (final hill in HillsCatalog.allHills) {
      expect(hill.logoUrl, startsWith('https://'));
      expect(hill.monogram.length, 2);
    }
  });

  test('HomeWidgetService serializes top 3 hills and active alert rules', () {
    final hills = HillsCatalog.allHills.take(4).toList();
    final seed = HillsCatalog.seedCoverage();
    final hub = HomeHub.byName('Newcastle');

    final summaries = hills
        .map(
          (h) => HillSummaryItem(
            hill: h,
            coverage: seed[h.id]!,
            forecast: null,
            assessment: SendItCalculator.evaluate(
              hill: h,
              coverage: seed[h.id]!,
              forecast: null,
              hub: hub,
            ),
            isFavourite: true,
          ),
        )
        .toList();

    final widgetJson = jsonDecode(
      HomeWidgetService.buildWidgetPayloadJson(
        topHills: summaries,
        updatedAt: DateTime.utc(2026, 12, 18, 6, 30),
      ),
    ) as Map<String, dynamic>;

    expect((widgetJson['hills'] as List).length, 3);

    final rulesJson = jsonDecode(
      HomeWidgetService.buildAlertRulesJson(
        hills: hills,
        getPrefs: (id) => id == 'glenshee'
            ? const HillAlertPrefs(powder10cm: true)
            : const HillAlertPrefs(),
      ),
    ) as Map<String, dynamic>;

    final rules = rulesJson['rules'] as List<dynamic>;
    expect(rules.length, 1);
    expect((rules.first as Map<String, dynamic>)['id'], 'glenshee');
  });

  test('Webcam, MWIS, piste map & road catalog matches verified URLs', () {
    for (final emptyId in const [
      'nevis_range',
      'lowther_hills',
      'allenheads',
      'hillend',
      'aberdeen',
      'bearsden',
      'silksworth',
    ]) {
      expect(HillsCatalog.findById(emptyId)!.webcams, isEmpty);
    }

    final weardale = HillsCatalog.findById('weardale')!;
    final yadMoss = HillsCatalog.findById('yad_moss')!;
    expect(
      weardale.roadAccess.trafficUrl,
      'https://www.durham.gov.uk/weathercameras',
    );
    expect(
      yadMoss.roadAccess.trafficUrl,
      'https://www.durham.gov.uk/weathercameras',
    );
    expect(
      weardale.webcams.first.pageUrl,
      'https://www.skiweardale.com/ski/current.aspx',
    );
    expect(yadMoss.webcams.first.pageUrl, 'https://yadmoss.co.uk/webcams');

    final cairngorm = HillsCatalog.findById('cairngorm')!;
    final glenshee = HillsCatalog.findById('glenshee')!;
    final glencoe = HillsCatalog.findById('glencoe')!;
    final nevis = HillsCatalog.findById('nevis_range')!;
    final lecht = HillsCatalog.findById('lecht')!;

    expect(cairngorm.webcams.where((c) => c.imageUrl != null).length, 10);
    expect(glencoe.webcams.where((c) => c.imageUrl != null).length, 12);
    expect(
      glenshee.webcams.first.pageUrl,
      'https://app.webcam-hd.com/ski-scotland/glenshee?lang=en',
    );
    expect(
      lecht.webcams.first.pageUrl,
      'https://app.webcam-hd.com/ski-scotland/the-lecht?lang=en',
    );
    expect(
      cairngorm.pisteMapUrl,
      'https://www.cairngormmountain.co.uk/wp-content/uploads/2023/10/CM-Piste-Map-2023.pdf',
    );
    expect(
      glencoe.pisteMapUrl,
      'https://www.glencoemountain.co.uk/wp-content/uploads/2026/11/A4-PisteMapdownload.pdf',
    );
    expect(
      nevis.pisteMapUrl,
      'https://www.nevisrange.co.uk/wp-content/uploads/2026/02/WhatsApp-Image-2026-02-07-at-15.02.38.jpeg',
    );
    expect(
      lecht.pisteMapUrl,
      'https://static.visitscotland.com/pdf/lecht-piste-map.pdf',
    );

    for (final hill in HillsCatalog.allHills.where((h) => h.category.isRealSnow)) {
      expect(hill.mwisUrl, startsWith('https://www.mwis.org.uk/forecasts/'));
    }

    final nonNullStillUrls = <String>[];
    for (final hill in HillsCatalog.allHills) {
      for (final cam in hill.webcams) {
        if (cam.imageUrl != null) {
          nonNullStillUrls.add(cam.imageUrl!);
        }
      }
    }
    expect(nonNullStillUrls.length, 24);
    expect(
      nonNullStillUrls,
      containsAll([
        'https://www.snowgatecameras.co.uk/braemar/image.jpg',
        'https://www.snowgatecameras.co.uk/strathdon/image.jpg',
      ]),
    );
  });

  test('RadarRepository enforces 2-hour max age on cached RainViewer manifest', () async {
    const sampleJson =
        '{"host":"https://tilecache.rainviewer.com","radar":{"past":[{"time":1700000000,"path":"/v2/radar/1700000000"}]}}';
    SharedPreferences.setMockInitialValues({});
    final prefs = PreferencesService(await SharedPreferences.getInstance());
    final repo = RadarRepository(
      rainViewerService: _FailingRainViewerService(),
      preferencesService: prefs,
    );

    // Fresh (< 2h) cache succeeds when offline.
    await prefs.saveRadarCache(
      rawJson: sampleJson,
      fetchedAt: DateTime.now().subtract(const Duration(minutes: 45)),
    );
    final fresh = await repo.loadRadar();
    expect(fresh.frames.length, 1);

    // Stale (> 2h) cache rethrows so stale 404 paths are not used.
    await prefs.saveRadarCache(
      rawJson: sampleJson,
      fetchedAt: DateTime.now().subtract(const Duration(hours: 3)),
    );
    await expectLater(repo.loadRadar(), throwsException);
  });
}
