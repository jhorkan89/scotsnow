import 'package:flutter_test/flutter_test.dart';
import 'package:scotsnow/data/catalog/hills_catalog.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/use_cases/send_it_calculator.dart';

void main() {
  test('SendItCalculator flags high wind-hold risk at >= 48 mph gusts', () {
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
      hub: HomeHub.byName('Newcastle'),
    );

    expect(assessment.windRisk, WindHoldRisk.high);
    expect(assessment.verdictLabel, 'WIND-HOLD RISK');
    expect(assessment.distanceMiles, greaterThan(100));
  });

  test('SendItCalculator returns POWDER WATCH for unverified hill with >=8cm snow and low wind', () {
    final glenshee = HillsCatalog.findById('glenshee')!;
    final coverage = HillsCatalog.seedCoverage()['glenshee']!;
    final snowyForecast = HillForecast(
      hillId: glenshee.id,
      fetchedAt: DateTime.now(),
      baseCurrent: const ElevationWeatherSnapshot(
        tempC: -1,
        feelsLikeC: -4,
        windMph: 10,
        gustMph: 18,
        weatherCode: 73,
      ),
      summitCurrent: const ElevationWeatherSnapshot(
        tempC: -5,
        feelsLikeC: -10,
        windMph: 16,
        gustMph: 24,
        weatherCode: 75,
      ),
      currentFreezingLevelM: 500,
      modelSnowDepthCm: 25,
      models: const [
        ModelSnowTotals(
          modelId: 'ukmo',
          modelLabel: 'UK Met Office',
          next24hCm: 6,
          next72hCm: 14,
          next7dCm: 22,
          dailyCm: [6, 5, 3, 2, 2, 2, 2],
        ),
      ],
      daily: const [],
    );

    final assessment = SendItCalculator.evaluate(
      hill: glenshee,
      coverage: coverage,
      forecast: snowyForecast,
      hub: HomeHub.byName('Newcastle'),
    );

    expect(assessment.windRisk, WindHoldRisk.low);
    expect(assessment.verdictLabel, 'POWDER WATCH');
  });

  test('SendItCalculator returns DRY SLOPE SESSION for dry slopes', () {
    final silksworth = HillsCatalog.findById('silksworth')!;
    final coverage = HillsCatalog.seedCoverage()['silksworth']!;
    final assessment = SendItCalculator.evaluate(
      hill: silksworth,
      coverage: coverage,
      forecast: null,
      hub: HomeHub.byName('Newcastle'),
    );

    expect(assessment.verdictLabel, 'DRY SLOPE SESSION');
    expect(assessment.distanceMiles, lessThan(20));
  });

  test('Haversine distance from Newcastle to Weardale is ~25-35 miles', () {
    final weardale = HillsCatalog.findById('weardale')!;
    final newcastle = HomeHub.byName('Newcastle');
    final miles = SendItCalculator.haversineMiles(
      newcastle.latitude,
      newcastle.longitude,
      weardale.latitude,
      weardale.longitude,
    );
    expect(miles, inInclusiveRange(20, 40));
  });
}
