import 'package:flutter_test/flutter_test.dart';
import 'package:scotsnow/data/catalog/hills_catalog.dart';
import 'package:scotsnow/domain/models/hill_coverage.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/use_cases/send_it_calculator.dart';

HillForecast _makeForecast(
  String hillId, {
  double snow72hCm = 0.0,
  double summitGustMph = 15.0,
  double baseGustMph = 10.0,
}) {
  return HillForecast(
    hillId: hillId,
    fetchedAt: DateTime(2026, 12, 18, 6, 30),
    baseCurrent: ElevationWeatherSnapshot(
      tempC: 0,
      feelsLikeC: -4,
      windMph: baseGustMph * 0.65,
      gustMph: baseGustMph,
      weatherCode: 73,
    ),
    summitCurrent: ElevationWeatherSnapshot(
      tempC: -4,
      feelsLikeC: -11,
      windMph: summitGustMph * 0.65,
      gustMph: summitGustMph,
      weatherCode: 75,
    ),
    currentFreezingLevelM: 600,
    modelSnowDepthCm: 30,
    models: [
      ModelSnowTotals(
        modelId: 'ukmo',
        modelLabel: 'UK Met Office',
        next24hCm: snow72hCm / 2,
        next72hCm: snow72hCm,
        next7dCm: snow72hCm * 1.5,
        dailyCm: [snow72hCm / 2, snow72hCm / 4, snow72hCm / 4, 0, 0, 0, 0],
      ),
    ],
    daily: const [],
  );
}

HillCoverage _makeCoverage(
  String hillId, {
  required ScrapeFreshness freshness,
  required LiftOperationStatus operationStatus,
  required int liftsOpen,
  required int liftsTotal,
  RoadGateStatus roadStatus = RoadGateStatus.open,
  int baseDepthCm = 20,
  DateTime? updatedAt,
  DateTime? reportUpdatedAt,
}) {
  return HillCoverage(
    hillId: hillId,
    operationStatus: operationStatus,
    liftsOpen: liftsOpen,
    liftsTotal: liftsTotal,
    runsOpen: liftsOpen,
    runsTotal: liftsTotal,
    baseDepthCm: baseDepthCm,
    upperDepthCm: baseDepthCm + 15,
    surfaceSummary: 'Test coverage',
    reporterNote: '',
    roadStatus: roadStatus,
    roadNote: '',
    updatedAt: updatedAt ?? DateTime(2026, 12, 18, 6, 30),
    isSeedData: false,
    freshness: freshness,
    reportUpdatedAt: reportUpdatedAt,
  );
}

void main() {
  final hub = HomeHub.byName('Newcastle');
  final now = DateTime(2026, 12, 18, 10, 30);

  // T01 (preserved)
  test('T01 SendItCalculator flags high wind-hold risk at >= 48 mph gusts', () {
    final glenshee = HillsCatalog.findById('glenshee')!;
    final coverage = HillsCatalog.seedCoverage()['glenshee']!;
    final windyForecast = HillForecast(
      hillId: glenshee.id,
      fetchedAt: DateTime.now(),
      baseCurrent: const ElevationWeatherSnapshot(
        tempC: 0,
        feelsLikeC: -5,
        windMph: 25,
        gustMph: 36,
        weatherCode: 73,
      ),
      summitCurrent: const ElevationWeatherSnapshot(
        tempC: -4,
        feelsLikeC: -13,
        windMph: 38,
        gustMph: 55,
        weatherCode: 75,
      ),
      currentFreezingLevelM: 600,
      modelSnowDepthCm: 30,
      models: const [
        ModelSnowTotals(
          modelId: 'ukmo',
          modelLabel: 'UK Met Office',
          next24hCm: 8,
          next72hCm: 14,
          next7dCm: 20,
          dailyCm: [8, 4, 2, 2, 2, 1, 1],
        ),
      ],
      daily: const [],
    );

    final assessment = SendItCalculator.evaluate(
      hill: glenshee,
      coverage: coverage,
      forecast: windyForecast,
      hub: hub,
    );

    expect(assessment.windRisk, WindHoldRisk.high);
    expect(assessment.verdictLabel, 'WIND-HOLD RISK');
    expect(assessment.distanceMiles, greaterThan(100));
  });

  // T02 (preserved)
  test('T02 SendItCalculator returns DRY SLOPE SESSION for dry slopes', () {
    final silksworth = HillsCatalog.findById('silksworth')!;
    final coverage = HillsCatalog.seedCoverage()['silksworth']!;
    final assessment = SendItCalculator.evaluate(
      hill: silksworth,
      coverage: coverage,
      forecast: null,
      hub: hub,
    );

    expect(assessment.verdictLabel, 'DRY SLOPE SESSION');
    expect(assessment.distanceMiles, lessThan(20));
  });

  // T03 (preserved)
  test('T03 Haversine distance from Newcastle to Weardale is ~25-35 miles', () {
    final weardale = HillsCatalog.findById('weardale')!;
    final miles = SendItCalculator.haversineMiles(
      hub.latitude,
      hub.longitude,
      weardale.latitude,
      weardale.longitude,
    );
    expect(miles, inInclusiveRange(20, 40));
  });

  // T04
  test('T04 dry slope open with 58/45 gusts -> DRY SLOPE SESSION, High Wind Advisory', () {
    final hill = HillsCatalog.findById('hillend')!;
    final cov = HillsCatalog.seedCoverage()['hillend']!;
    final fc = _makeForecast(hill.id, summitGustMph: 58, baseGustMph: 45);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'DRY SLOPE SESSION');
    expect(res.verdictRank, 1);
    expect(res.windRisk, WindHoldRisk.high);
    expect(res.score, 65);
    expect(res.badges, contains('High Wind Advisory'));
  });

  // T05
  test('T05 glenshee fresh 14/22 open, 6cm, 48/28 -> WIND-HOLD RISK, LOWER LIFTS POSSIBLE', () {
    final hill = HillsCatalog.findById('glenshee')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.fresh, operationStatus: LiftOperationStatus.open, liftsOpen: 14, liftsTotal: 22);
    final fc = _makeForecast(hill.id, snow72hCm: 6, summitGustMph: 48, baseGustMph: 28);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'WIND-HOLD RISK');
    expect(res.windRisk, WindHoldRisk.high);
    expect(res.score, lessThanOrEqualTo(45));
    expect(res.badges, contains('LOWER LIFTS POSSIBLE'));
  });

  // T06
  test('T06 glencoe fresh 4/8 partial, 8cm, 45/26 -> WIND-HOLD RISK, LOWER LIFTS POSSIBLE', () {
    final hill = HillsCatalog.findById('glencoe')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.fresh, operationStatus: LiftOperationStatus.partial, liftsOpen: 4, liftsTotal: 8);
    final fc = _makeForecast(hill.id, snow72hCm: 8, summitGustMph: 45, baseGustMph: 26);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'WIND-HOLD RISK');
    expect(res.windRisk, WindHoldRisk.high);
    expect(res.score, lessThanOrEqualTo(45));
    expect(res.badges, contains('LOWER LIFTS POSSIBLE'));
  });

  // T07
  test('T07 weardale manualLinkOnly, 4cm, 49/32 -> CHECK LIVE REPORT, moderate, Gusty', () {
    final hill = HillsCatalog.findById('weardale')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.manualLinkOnly, operationStatus: LiftOperationStatus.unverified, liftsOpen: 0, liftsTotal: 2);
    final fc = _makeForecast(hill.id, snow72hCm: 4, summitGustMph: 49, baseGustMph: 32);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'CHECK LIVE REPORT');
    expect(res.windRisk, WindHoldRisk.moderate);
    expect(res.score, lessThanOrEqualTo(49));
    expect(res.badges, containsAll(['Check Club FB', 'Gusty']));
  });

  // T08
  test('T08 glenshee fresh 18/22 open, forecast null -> WORTH A LOOK, 67, Wind Telemetry Missing', () {
    final hill = HillsCatalog.findById('glenshee')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.fresh, operationStatus: LiftOperationStatus.open, liftsOpen: 18, liftsTotal: 22);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: null, hub: hub);
    expect(res.verdictLabel, 'WORTH A LOOK');
    expect(res.windRisk, WindHoldRisk.unknown);
    expect(res.score, 67);
    expect(res.badges, contains('Wind Telemetry Missing'));
  });

  // T09
  test('T09 glenshee fresh 22/22 open, road closed -> ROAD CLOSED, 25', () {
    final hill = HillsCatalog.findById('glenshee')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.fresh, operationStatus: LiftOperationStatus.open, liftsOpen: 22, liftsTotal: 22, roadStatus: RoadGateStatus.closed);
    final fc = _makeForecast(hill.id, snow72hCm: 20, summitGustMph: 15, baseGustMph: 10);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'ROAD CLOSED');
    expect(res.windRisk, WindHoldRisk.low);
    expect(res.score, 25);
    expect(res.badges, contains('Lifts Running / Road Shut'));
  });

  // T10
  test('T10 glenshee fresh 0/22 closed, road closed, 14cm -> ROAD CLOSED <=15', () {
    final hill = HillsCatalog.findById('glenshee')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.fresh, operationStatus: LiftOperationStatus.closed, liftsOpen: 0, liftsTotal: 22, roadStatus: RoadGateStatus.closed);
    final fc = _makeForecast(hill.id, snow72hCm: 14, summitGustMph: 20, baseGustMph: 12);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'ROAD CLOSED');
    expect(res.windRisk, WindHoldRisk.low);
    expect(res.score, lessThanOrEqualTo(15));
    expect(res.badges, containsAll(['Dump Incoming', 'Check Reopen']));
  });

  // T11
  test('T11 glenshee fresh 0/22 closed, road closed, 2cm, 55/38 -> ROAD CLOSED <=15', () {
    final hill = HillsCatalog.findById('glenshee')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.fresh, operationStatus: LiftOperationStatus.closed, liftsOpen: 0, liftsTotal: 22, roadStatus: RoadGateStatus.closed);
    final fc = _makeForecast(hill.id, snow72hCm: 2, summitGustMph: 55, baseGustMph: 38);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'ROAD CLOSED');
    expect(res.windRisk, WindHoldRisk.high);
    expect(res.score, lessThanOrEqualTo(15));
    expect(res.badges, containsAll(['No Cover', 'High Wind']));
  });

  // T12
  test('T12 lecht awaitingUpdate, road closed, 12cm -> ROAD CLOSED <=25', () {
    final hill = HillsCatalog.findById('lecht')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.awaitingUpdate, operationStatus: LiftOperationStatus.unknown, liftsOpen: 0, liftsTotal: 14, roadStatus: RoadGateStatus.closed);
    final fc = _makeForecast(hill.id, snow72hCm: 12, summitGustMph: 22, baseGustMph: 14);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'ROAD CLOSED');
    expect(res.windRisk, WindHoldRisk.low);
    expect(res.score, lessThanOrEqualTo(25));
    expect(res.badges, containsAll(['Dump Incoming', 'Check Reopen']));
  });

  // T13
  test('T13 glencoe stale 5h, road closed -> ROAD CLOSED <=20', () {
    final hill = HillsCatalog.findById('glencoe')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.stale, operationStatus: LiftOperationStatus.unknown, liftsOpen: 0, liftsTotal: 8, roadStatus: RoadGateStatus.closed, reportUpdatedAt: now.subtract(const Duration(hours: 5)));
    final fc = _makeForecast(hill.id, snow72hCm: 5, summitGustMph: 30, baseGustMph: 18);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub, now: now);
    expect(res.verdictLabel, 'ROAD CLOSED');
    expect(res.windRisk, WindHoldRisk.low);
    expect(res.score, lessThanOrEqualTo(20));
    expect(res.badges, containsAll(['Stale Report', 'Road Shut']));
  });

  // T14
  test('T14 weardale manualLinkOnly, road closed -> ROAD CLOSED <=20', () {
    final hill = HillsCatalog.findById('weardale')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.manualLinkOnly, operationStatus: LiftOperationStatus.unverified, liftsOpen: 0, liftsTotal: 2, roadStatus: RoadGateStatus.closed);
    final fc = _makeForecast(hill.id, snow72hCm: 4, summitGustMph: 18, baseGustMph: 12);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'ROAD CLOSED');
    expect(res.windRisk, WindHoldRisk.low);
    expect(res.score, lessThanOrEqualTo(20));
    expect(res.badges, containsAll(['Check Club FB', 'Road Shut']));
  });

  // T15
  test('T15 glenshee fresh 0/22 closed, road open, 2cm, baseDepth 0, 55/38 -> CLOSED / NO COVER', () {
    final hill = HillsCatalog.findById('glenshee')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.fresh, operationStatus: LiftOperationStatus.closed, liftsOpen: 0, liftsTotal: 22, baseDepthCm: 0);
    final fc = _makeForecast(hill.id, snow72hCm: 2, summitGustMph: 55, baseGustMph: 38);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'CLOSED / NO COVER');
    expect(res.windRisk, WindHoldRisk.high);
    expect(res.score, lessThanOrEqualTo(20));
    expect(res.badges, contains('High Wind'));
  });

  // T16
  test('T16 glencoe fresh 0/8 closed, road open, 8cm, 28/16 -> WATCH THE DUMP', () {
    final hill = HillsCatalog.findById('glencoe')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.fresh, operationStatus: LiftOperationStatus.closed, liftsOpen: 0, liftsTotal: 8);
    final fc = _makeForecast(hill.id, snow72hCm: 8, summitGustMph: 28, baseGustMph: 16);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'WATCH THE DUMP');
    expect(res.windRisk, WindHoldRisk.low);
    expect(res.score, lessThanOrEqualTo(55));
    expect(res.badges, contains('Incoming Snow'));
  });

  // T16b
  test('T16b glencoe fresh 0/8 closed, road open, 12cm, 52/36 -> WATCH THE DUMP + High Wind', () {
    final hill = HillsCatalog.findById('glencoe')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.fresh, operationStatus: LiftOperationStatus.closed, liftsOpen: 0, liftsTotal: 8);
    final fc = _makeForecast(hill.id, snow72hCm: 12, summitGustMph: 52, baseGustMph: 36);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'WATCH THE DUMP');
    expect(res.windRisk, WindHoldRisk.high);
    expect(res.score, lessThanOrEqualTo(55));
    expect(res.badges, containsAll(['Incoming Snow', 'High Wind']));
  });

  // T17
  test('T17 nevis_range fresh 0/12 windHold, road open, 6cm, 40/26 -> WIND-HOLD RISK', () {
    final hill = HillsCatalog.findById('nevis_range')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.fresh, operationStatus: LiftOperationStatus.windHold, liftsOpen: 0, liftsTotal: 12);
    final fc = _makeForecast(hill.id, snow72hCm: 6, summitGustMph: 40, baseGustMph: 26);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'WIND-HOLD RISK');
    expect(res.windRisk, WindHoldRisk.moderate);
    expect(res.score, lessThanOrEqualTo(45));
    expect(res.badges, contains('Lift Hold Active'));
  });

  // T18
  test('T18 cairngorm awaitingUpdate, road unknown, 10cm, 25/14 -> WATCH THE DUMP', () {
    final hill = HillsCatalog.findById('cairngorm')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.awaitingUpdate, operationStatus: LiftOperationStatus.unknown, liftsOpen: 0, liftsTotal: 11, roadStatus: RoadGateStatus.unknown);
    final fc = _makeForecast(hill.id, snow72hCm: 10, summitGustMph: 25, baseGustMph: 14);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'WATCH THE DUMP');
    expect(res.windRisk, WindHoldRisk.low);
    expect(res.score, lessThanOrEqualTo(55));
    expect(res.badges, containsAll(['Pre-Open', 'Verify Road Gate']));
  });

  // T19
  test('T19 cairngorm awaitingUpdate, road open, 12cm, 50/32 -> WIND-HOLD RISK', () {
    final hill = HillsCatalog.findById('cairngorm')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.awaitingUpdate, operationStatus: LiftOperationStatus.unknown, liftsOpen: 0, liftsTotal: 11);
    final fc = _makeForecast(hill.id, snow72hCm: 12, summitGustMph: 50, baseGustMph: 32);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'WIND-HOLD RISK');
    expect(res.windRisk, WindHoldRisk.high);
    expect(res.score, lessThanOrEqualTo(45));
    expect(res.badges, containsAll(['Pre-Open', 'High Wind']));
  });

  // T20
  test('T20 glenshee awaitingUpdate, road open, 9.9cm, 18/10 -> CHECK LIVE REPORT', () {
    final hill = HillsCatalog.findById('glenshee')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.awaitingUpdate, operationStatus: LiftOperationStatus.unknown, liftsOpen: 0, liftsTotal: 22);
    final fc = _makeForecast(hill.id, snow72hCm: 9.9, summitGustMph: 18, baseGustMph: 10);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'CHECK LIVE REPORT');
    expect(res.windRisk, WindHoldRisk.low);
    expect(res.score, lessThanOrEqualTo(49));
    expect(res.badges, contains("Awaiting Today's Report"));
  });

  // T21
  test('T21 lecht stale (4h), road open, 14cm -> CHECK LIVE REPORT <=35, Last Verified 4h Ago', () {
    final hill = HillsCatalog.findById('lecht')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.stale, operationStatus: LiftOperationStatus.unknown, liftsOpen: 0, liftsTotal: 14, reportUpdatedAt: now.subtract(const Duration(hours: 4)));
    final fc = _makeForecast(hill.id, snow72hCm: 14, summitGustMph: 20, baseGustMph: 12);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub, now: now);
    expect(res.verdictLabel, 'CHECK LIVE REPORT');
    expect(res.windRisk, WindHoldRisk.low);
    expect(res.score, lessThanOrEqualTo(35));
    expect(res.badges, contains('Last Verified 4h Ago'));
  });

  // T22
  test('T22 cairngorm unavailable, caution, 6cm -> CHECK LIVE REPORT <=32', () {
    final hill = HillsCatalog.findById('cairngorm')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.unavailable, operationStatus: LiftOperationStatus.unknown, liftsOpen: 0, liftsTotal: 11, roadStatus: RoadGateStatus.caution);
    final fc = _makeForecast(hill.id, snow72hCm: 6, summitGustMph: 20, baseGustMph: 12);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'CHECK LIVE REPORT');
    expect(res.windRisk, WindHoldRisk.low);
    expect(res.score, lessThanOrEqualTo(32));
    expect(res.badges, containsAll(['Report Down', 'Road Caution']));
  });

  // T23
  test('T23 glenshee stale, road unknown, 0cm -> CHECK LIVE REPORT <=28', () {
    final hill = HillsCatalog.findById('glenshee')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.stale, operationStatus: LiftOperationStatus.unknown, liftsOpen: 0, liftsTotal: 22, roadStatus: RoadGateStatus.unknown);
    final fc = _makeForecast(hill.id, snow72hCm: 0, summitGustMph: 20, baseGustMph: 12);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'CHECK LIVE REPORT');
    expect(res.windRisk, WindHoldRisk.low);
    expect(res.score, lessThanOrEqualTo(28));
    expect(res.badges, containsAll(['Stale', 'Verify Road Gate']));
  });

  // T24
  test('T24 yad_moss manualLinkOnly, caution, 4cm -> CHECK LIVE REPORT <=45', () {
    final hill = HillsCatalog.findById('yad_moss')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.manualLinkOnly, operationStatus: LiftOperationStatus.unverified, liftsOpen: 0, liftsTotal: 1, roadStatus: RoadGateStatus.caution);
    final fc = _makeForecast(hill.id, snow72hCm: 4, summitGustMph: 18, baseGustMph: 12);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'CHECK LIVE REPORT');
    expect(res.windRisk, WindHoldRisk.low);
    expect(res.score, lessThanOrEqualTo(45));
    expect(res.badges, containsAll(['Check Club FB', 'Road Caution']));
  });

  // T25
  test('T25 weardale manualLinkOnly, unknown, 4cm -> CHECK LIVE REPORT <=40', () {
    final hill = HillsCatalog.findById('weardale')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.manualLinkOnly, operationStatus: LiftOperationStatus.unverified, liftsOpen: 0, liftsTotal: 2, roadStatus: RoadGateStatus.unknown);
    final fc = _makeForecast(hill.id, snow72hCm: 4, summitGustMph: 18, baseGustMph: 12);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'CHECK LIVE REPORT');
    expect(res.windRisk, WindHoldRisk.low);
    expect(res.score, lessThanOrEqualTo(40));
    expect(res.badges, containsAll(['Check Club FB', 'Verify Gate']));
  });

  // T26
  test('T26 glenshee fresh 18/22 open, open, 0cm -> SEND IT 72, empty badges', () {
    final hill = HillsCatalog.findById('glenshee')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.fresh, operationStatus: LiftOperationStatus.open, liftsOpen: 18, liftsTotal: 22);
    final fc = _makeForecast(hill.id, snow72hCm: 0, summitGustMph: 18, baseGustMph: 10);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'SEND IT');
    expect(res.windRisk, WindHoldRisk.low);
    expect(res.score, 72);
    expect(res.badges, isEmpty);
  });

  // T27
  test('T27 glenshee fresh 12/22 open, open, 4cm, 35/22 -> WORTH A LOOK 52', () {
    final hill = HillsCatalog.findById('glenshee')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.fresh, operationStatus: LiftOperationStatus.open, liftsOpen: 12, liftsTotal: 22);
    final fc = _makeForecast(hill.id, snow72hCm: 4, summitGustMph: 35, baseGustMph: 22);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'WORTH A LOOK');
    expect(res.windRisk, WindHoldRisk.moderate);
    expect(res.score, 52);
    expect(res.badges, contains('Gusty — Surface Tows'));
  });

  // T28
  test('T28 glenshee fresh 18/22 open, caution, 12cm -> SEND IT 76, Road Caution', () {
    final hill = HillsCatalog.findById('glenshee')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.fresh, operationStatus: LiftOperationStatus.open, liftsOpen: 18, liftsTotal: 22, roadStatus: RoadGateStatus.caution);
    final fc = _makeForecast(hill.id, snow72hCm: 12, summitGustMph: 15, baseGustMph: 10);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'SEND IT');
    expect(res.windRisk, WindHoldRisk.low);
    expect(res.score, 76);
    expect(res.badges, contains('Road Caution'));
  });

  // T29
  test('T29 glenshee fresh 18/22 open, caution, 10cm -> WORTH A LOOK 74, Road Caution', () {
    final hill = HillsCatalog.findById('glenshee')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.fresh, operationStatus: LiftOperationStatus.open, liftsOpen: 18, liftsTotal: 22, roadStatus: RoadGateStatus.caution);
    final fc = _makeForecast(hill.id, snow72hCm: 10, summitGustMph: 15, baseGustMph: 10);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'WORTH A LOOK');
    expect(res.windRisk, WindHoldRisk.low);
    expect(res.score, 74);
    expect(res.badges, contains('Road Caution'));
  });

  // T30
  test('T30 cairngorm fresh 11/11 open, unknown, 20cm -> WORTH A LOOK 67, Verify Road Gate', () {
    final hill = HillsCatalog.findById('cairngorm')!;
    final cov = _makeCoverage(hill.id, freshness: ScrapeFreshness.fresh, operationStatus: LiftOperationStatus.open, liftsOpen: 11, liftsTotal: 11, roadStatus: RoadGateStatus.unknown);
    final fc = _makeForecast(hill.id, snow72hCm: 20, summitGustMph: 12, baseGustMph: 8);
    final res = SendItCalculator.evaluate(hill: hill, coverage: cov, forecast: fc, hub: hub);
    expect(res.verdictLabel, 'WORTH A LOOK');
    expect(res.windRisk, WindHoldRisk.low);
    expect(res.score, 67);
    expect(res.badges, contains('Verify Road Gate'));
  });

  // T31
  test('T31 RoadGateStatus.fromKey fails safe to unknown', () {
    expect(RoadGateStatus.fromKey('unknown'), RoadGateStatus.unknown);
    expect(RoadGateStatus.fromKey('typo'), RoadGateStatus.unknown);
    expect(RoadGateStatus.fromKey(''), RoadGateStatus.unknown);
    expect(RoadGateStatus.fromKey(null), RoadGateStatus.unknown);
  });

  // T32
  test('T32 LiftOperationStatus.fromKey fails safe to unknown', () {
    expect(LiftOperationStatus.fromKey('typo'), LiftOperationStatus.unknown);
    expect(LiftOperationStatus.fromKey(''), LiftOperationStatus.unknown);
    expect(LiftOperationStatus.fromKey(null), LiftOperationStatus.unknown);
  });

  // Sort check: verdictRank outranks raw score
  test('bestConditions sorting orders T26 (rank 6, score 72) above T29 (rank 5, score 74)', () {
    final hill = HillsCatalog.findById('glenshee')!;
    final t26 = SendItCalculator.evaluate(
      hill: hill,
      coverage: _makeCoverage(hill.id, freshness: ScrapeFreshness.fresh, operationStatus: LiftOperationStatus.open, liftsOpen: 18, liftsTotal: 22),
      forecast: _makeForecast(hill.id, snow72hCm: 0, summitGustMph: 18, baseGustMph: 10),
      hub: hub,
    );
    final t29 = SendItCalculator.evaluate(
      hill: hill,
      coverage: _makeCoverage(hill.id, freshness: ScrapeFreshness.fresh, operationStatus: LiftOperationStatus.open, liftsOpen: 18, liftsTotal: 22, roadStatus: RoadGateStatus.caution),
      forecast: _makeForecast(hill.id, snow72hCm: 10, summitGustMph: 15, baseGustMph: 10),
      hub: hub,
    );

    final list = [t29, t26]..sort((a, b) {
        final rankCmp = b.verdictRank.compareTo(a.verdictRank);
        return rankCmp != 0 ? rankCmp : b.score.compareTo(a.score);
      });

    expect(list.first.verdictLabel, 'SEND IT');
    expect(list.first.score, 72);
    expect(list.last.verdictLabel, 'WORTH A LOOK');
    expect(list.last.score, 74);
  });

  test('bestDayOutlook picks clearest snowy daylight day & includes disclaimer', () {
    final hill = HillsCatalog.findById('glenshee')!;
    final fc = HillForecast(
      hillId: hill.id,
      fetchedAt: DateTime(2026, 12, 18, 6, 30), // Friday
      baseCurrent: const ElevationWeatherSnapshot(
        tempC: 1,
        feelsLikeC: -2,
        windMph: 12,
        gustMph: 20,
        weatherCode: 3,
      ),
      summitCurrent: const ElevationWeatherSnapshot(
        tempC: -4,
        feelsLikeC: -10,
        windMph: 30,
        gustMph: 50,
        weatherCode: 73,
      ),
      currentFreezingLevelM: 700,
      modelSnowDepthCm: 25,
      models: const [],
      daily: [
        DailyMountainSummary(
          date: DateTime(2026, 12, 18), // Fri - stormy
          ukmoSnowCm: 2,
          ecmwfSnowCm: 2,
          gfsSnowCm: 2,
          minSummitTempC: -3,
          maxSummitGustMph: 55,
          minFreezingLevelM: 800,
          visibility: SummitVisibility.poor,
        ),
        DailyMountainSummary(
          date: DateTime(2026, 12, 21), // Mon - prime weather day
          ukmoSnowCm: 12,
          ecmwfSnowCm: 12,
          gfsSnowCm: 12,
          minSummitTempC: -5,
          maxSummitGustMph: 18,
          minFreezingLevelM: 550,
          visibility: SummitVisibility.good,
        ),
      ],
    );

    final outlook = SendItCalculator.bestDayOutlook(hill: hill, forecast: fc);
    expect(outlook, isNotNull);
    expect(outlook!.dayLabel, 'Mon');
    expect(outlook.disclaimer, 'Road & lifts TBC');
    expect(outlook.bannerSummary, contains('Mon'));
    expect(outlook.bannerSummary, contains('~12 cm'));
    expect(outlook.bannerSummary, contains('-5°C'));
    expect(outlook.bannerSummary, contains('~18 mph gusts'));
    expect(outlook.bannerSummary, contains('Road & lifts TBC'));
    expect(outlook.bannerSummary, isNot(contains('SEND IT')));
  });

  test('bestDayOutlook demotes Day 0 when live coverage is ROAD CLOSED', () {
    final hill = HillsCatalog.findById('glenshee')!;
    final cov = _makeCoverage(
      hill.id,
      freshness: ScrapeFreshness.fresh,
      operationStatus: LiftOperationStatus.closed,
      liftsOpen: 0,
      liftsTotal: 22,
      roadStatus: RoadGateStatus.closed,
    );
    final fc = HillForecast(
      hillId: hill.id,
      fetchedAt: DateTime(2026, 12, 18, 6, 30),
      baseCurrent: const ElevationWeatherSnapshot(
        tempC: 0,
        feelsLikeC: -3,
        windMph: 10,
        gustMph: 15,
        weatherCode: 73,
      ),
      summitCurrent: const ElevationWeatherSnapshot(
        tempC: -4,
        feelsLikeC: -8,
        windMph: 12,
        gustMph: 18,
        weatherCode: 73,
      ),
      currentFreezingLevelM: 600,
      modelSnowDepthCm: 20,
      models: const [],
      daily: [
        DailyMountainSummary(
          date: DateTime(2026, 12, 18), // Fri - good weather but ROAD CLOSED
          ukmoSnowCm: 15,
          ecmwfSnowCm: 15,
          gfsSnowCm: 15,
          minSummitTempC: -5,
          maxSummitGustMph: 15,
          minFreezingLevelM: 500,
          visibility: SummitVisibility.good,
        ),
        DailyMountainSummary(
          date: DateTime(2026, 12, 19), // Sat - decent upcoming day
          ukmoSnowCm: 6,
          ecmwfSnowCm: 6,
          gfsSnowCm: 6,
          minSummitTempC: -3,
          maxSummitGustMph: 20,
          minFreezingLevelM: 650,
          visibility: SummitVisibility.patchy,
        ),
      ],
    );

    final outlook = SendItCalculator.bestDayOutlook(
      hill: hill,
      forecast: fc,
      coverage: cov,
    );
    expect(outlook, isNotNull);
    expect(outlook!.dayIndex, 1);
    expect(outlook.dayLabel, 'Sat');
  });

  test('dry slope verdictRank 1 sorts below CHECK LIVE REPORT (2) and above ROAD CLOSED (0)', () {
    final dry = HillsCatalog.findById('silksworth')!;
    final natural = HillsCatalog.findById('glenshee')!;
    final seed = HillsCatalog.seedCoverage();

    final dryRes = SendItCalculator.evaluate(
      hill: dry,
      coverage: seed[dry.id]!,
      forecast: null,
      hub: hub,
    );
    final checkLiveRes = SendItCalculator.evaluate(
      hill: natural,
      coverage: seed[natural.id]!,
      forecast: null,
      hub: hub,
    );
    final closedRes = SendItCalculator.evaluate(
      hill: natural,
      coverage: _makeCoverage(
        natural.id,
        freshness: ScrapeFreshness.fresh,
        operationStatus: LiftOperationStatus.closed,
        liftsOpen: 0,
        liftsTotal: 22,
        roadStatus: RoadGateStatus.closed,
      ),
      forecast: null,
      hub: hub,
    );

    expect(checkLiveRes.verdictRank, 2);
    expect(dryRes.verdictRank, 1);
    expect(closedRes.verdictRank, 0);

    final ordered = [closedRes, dryRes, checkLiveRes]..sort((a, b) {
        final cmp = b.verdictRank.compareTo(a.verdictRank);
        return cmp != 0 ? cmp : b.score.compareTo(a.score);
      });
    expect(
      ordered.map((e) => e.verdictLabel).toList(),
      ['CHECK LIVE REPORT', 'DRY SLOPE SESSION', 'ROAD CLOSED'],
    );
  });

  test('HillForecast SnowModelAgreement classifies trace, agree, and spread per window', () {
    const snap = ElevationWeatherSnapshot(
      tempC: -3,
      feelsLikeC: -8,
      windMph: 15,
      gustMph: 22,
      weatherCode: 73,
    );
    final fc = HillForecast(
      hillId: 'cairngorm',
      fetchedAt: DateTime(2026, 12, 21, 8, 0),
      baseCurrent: snap,
      summitCurrent: snap,
      currentFreezingLevelM: 600,
      modelSnowDepthCm: 20,
      models: const [
        ModelSnowTotals(
          modelId: 'ukmo',
          modelLabel: 'UK Met Office',
          next24hCm: 1.5, // max < 3 -> trace
          next72hCm: 8.0, // all >= 5 -> agree
          next7dCm: 2.0, // min < 5 and spread (18 - 2 = 16 > 18*0.4) -> spread
          dailyCm: [1.5, 6.5, 0, 0, 0, 0, 0],
        ),
        ModelSnowTotals(
          modelId: 'ecmwf',
          modelLabel: 'ECMWF',
          next24hCm: 2.2,
          next72hCm: 6.0,
          next7dCm: 18.0,
          dailyCm: [2.2, 3.8, 12.0, 0, 0, 0, 0],
        ),
        ModelSnowTotals(
          modelId: 'gfs',
          modelLabel: 'NOAA GFS',
          next24hCm: 0.8,
          next72hCm: 12.0,
          next7dCm: 4.0,
          dailyCm: [0.8, 11.2, 0, 0, 0, 0, 0],
        ),
      ],
      daily: const [],
    );

    expect(fc.agreement24h, SnowModelAgreement.trace);
    expect(fc.agreement72h, SnowModelAgreement.agree);
    expect(fc.agreement7d, SnowModelAgreement.spread);
  });
}
