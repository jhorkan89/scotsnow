import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/data/repositories/hills_repository.dart';
import 'package:scotsnow/data/services/open_meteo_service.dart';
import 'package:scotsnow/data/services/preferences_service.dart';
import 'package:scotsnow/domain/models/hill_coverage.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/use_cases/send_it_calculator.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/features/about/views/about_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
      'QA Simulator presets produce SEND IT, ROAD CLOSED, LOWER LIFTS POSSIBLE, '
      'broken telemetry, and restore live state without persisting or syncing widgets',
      () async {
    var widgetSyncCalls = 0;
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('uk.co.scotsnow/home_widget'),
      (call) async {
        widgetSyncCalls++;
        return null;
      },
    );

    SharedPreferences.setMockInitialValues({});
    final prefs = PreferencesService(await SharedPreferences.getInstance());
    final vm = AppStateViewModel(
      hillsRepository: HillsRepository(
        openMeteoService: OpenMeteoService(),
        preferencesService: prefs,
      ),
      preferencesService: prefs,
    );

    expect(vm.qaPreset, QaSimulationPreset.live);
    expect(vm.isSimulating, isFalse);
    expect(
      vm.getHillSummary('glenshee')!.assessment.verdictLabel,
      'CHECK LIVE REPORT',
    );

    // 1. bigSnowDump
    vm.setQaPreset(QaSimulationPreset.bigSnowDump);
    expect(vm.isSimulating, isTrue);

    final glensheeDump = vm.getHillSummary('glenshee')!;
    expect(glensheeDump.assessment.verdictLabel, 'SEND IT');
    expect(
      glensheeDump.forecast!.summitCurrent.visibilityTier,
      SummitVisibility.good,
    );

    final cairngormDump = vm.getHillSummary('cairngorm')!;
    expect(cairngormDump.assessment.verdictLabel, 'WATCH THE DUMP');

    final glencoeDump = vm.getHillSummary('glencoe')!;
    expect(glencoeDump.assessment.verdictLabel, 'WIND-HOLD RISK');
    expect(glencoeDump.assessment.badges, contains('LOWER LIFTS POSSIBLE'));

    // Toggling favourite while simulating must NOT push mock data to home widget.
    widgetSyncCalls = 0;
    await vm.toggleFavourite('glenshee');
    expect(widgetSyncCalls, 0);

    // 2. stormLockout
    vm.setQaPreset(QaSimulationPreset.stormLockout);
    final glensheeStorm = vm.getHillSummary('glenshee')!;
    expect(glensheeStorm.coverage.roadStatus, RoadGateStatus.closed);
    expect(glensheeStorm.assessment.verdictLabel, 'ROAD CLOSED');
    expect(
      glensheeStorm.assessment.badges,
      contains('Lifts Running / Road Shut'),
    );
    expect(
      vm.getHillSummary('lecht')!.coverage.roadStatus,
      RoadGateStatus.caution,
    );
    expect(
      vm.getHillSummary('cairngorm')!.coverage.roadStatus,
      RoadGateStatus.unknown,
    );

    // 3. brokenTelemetry
    vm.setQaPreset(QaSimulationPreset.brokenTelemetry);
    final glensheeBroken = vm.getHillSummary('glenshee')!;
    expect(glensheeBroken.forecast!.summitCurrent.tempC, isNull);
    expect(glensheeBroken.forecast!.summitCurrent.gustMph, isNull);
    expect(
      glensheeBroken.forecast!.summitCurrent.visibilityTier,
      SummitVisibility.unknown,
    );
    expect(glensheeBroken.assessment.windRisk, WindHoldRisk.unknown);
    for (final item in vm.realSnowHills) {
      expect(item.assessment.verdictLabel, isNot('SEND IT'));
    }

    // 4. Restore live
    vm.setQaPreset(QaSimulationPreset.live);
    expect(vm.isSimulating, isFalse);
    expect(
      vm.getHillSummary('glenshee')!.assessment.verdictLabel,
      'CHECK LIVE REPORT',
    );
    expect(prefs.getCachedForecasts(), isNull);
  });

  testWidgets(
      'AboutScreen 7-tap trigger unlocks QA Scenario Simulator and Exit banner resets',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = PreferencesService(await SharedPreferences.getInstance());
    final vm = AppStateViewModel(
      hillsRepository: HillsRepository(
        openMeteoService: OpenMeteoService(),
        preferencesService: prefs,
      ),
      preferencesService: prefs,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: AboutScreen(viewModel: vm),
      ),
    );

    expect(find.text('QA Scenario Simulator'), findsNothing);

    final disclaimer = find.byKey(const ValueKey('about_disclaimer_card'));
    for (var i = 0; i < 6; i++) {
      await tester.tap(disclaimer);
      await tester.pump();
    }
    expect(find.text('QA Scenario Simulator'), findsNothing);

    // 7th tap unlocks the simulator card.
    await tester.tap(disclaimer);
    await tester.pumpAndSettle();
    expect(find.text('QA Scenario Simulator'), findsOneWidget);

    // Select Big Snow Dump -> pinned warning banner appears.
    await tester.tap(find.text('Big Snow Dump'));
    await tester.pumpAndSettle();
    expect(vm.qaPreset, QaSimulationPreset.bigSnowDump);
    expect(find.textContaining('SIMULATED DATA — NOT LIVE'), findsOneWidget);

    // One-tap Exit returns to Live Data and hides the banner.
    await tester.tap(find.text('Exit'));
    await tester.pumpAndSettle();
    expect(vm.qaPreset, QaSimulationPreset.live);
    expect(find.textContaining('SIMULATED DATA — NOT LIVE'), findsNothing);
  });
}
