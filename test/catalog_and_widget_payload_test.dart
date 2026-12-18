import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:scotsnow/data/catalog/hills_catalog.dart';
import 'package:scotsnow/data/services/home_widget_service.dart';
import 'package:scotsnow/data/services/preferences_service.dart';
import 'package:scotsnow/domain/models/hill_coverage.dart';
import 'package:scotsnow/domain/use_cases/send_it_calculator.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';

void main() {
  test('All 10 natural-snow hills report honest unverified lift status', () {
    final seed = HillsCatalog.seedCoverage();
    for (final hill in HillsCatalog.allHills) {
      final cov = seed[hill.id]!;
      if (hill.category.isRealSnow) {
        expect(cov.operationStatus, LiftOperationStatus.unverified);
        expect(cov.hasLiveLiftData, isFalse);
        expect(cov.liftsOpen, 0);
      } else {
        expect(cov.operationStatus, LiftOperationStatus.open);
        expect(cov.hasLiveLiftData, isTrue);
      }
    }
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
}
