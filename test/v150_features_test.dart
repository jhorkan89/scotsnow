import 'dart:convert';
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
import 'package:scotsnow/domain/models/ski_hill.dart';
import 'package:scotsnow/domain/use_cases/alert_notification_formatter.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/status_badges.dart';
import 'package:scotsnow/ui/features/snow_tracker/views/snow_tracker_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  test('Unified filter defaults to Resorts (5 Scottish resorts)', () async {
    SharedPreferences.setMockInitialValues({'has_completed_onboarding': true});
    final prefs = PreferencesService(await SharedPreferences.getInstance());
    final vm = AppStateViewModel(
      hillsRepository: HillsRepository(
        openMeteoService: OpenMeteoService(),
        preferencesService: prefs,
      ),
      preferencesService: prefs,
    );

    expect(vm.filterMode, HillFilterMode.resorts);
    final items = vm.filteredAndSortedHills;
    expect(items.length, 5);
    expect(
      items.every((i) => i.hill.category == HillCategory.scottishBig5),
      isTrue,
    );
  });

  testWidgets('Snow Forecast tab defaults to Resorts ranked best snow to worst',
      (tester) async {
    SharedPreferences.setMockInitialValues({'has_completed_onboarding': true});
    final prefs = PreferencesService(await SharedPreferences.getInstance());
    final vm = AppStateViewModel(
      hillsRepository: HillsRepository(
        openMeteoService: OpenMeteoService(),
        preferencesService: prefs,
      ),
      preferencesService: prefs,
    );
    vm.setQaPreset(QaSimulationPreset.bigSnowDump);

    await tester.pumpWidget(
      MaterialApp(
        home: SnowTrackerScreen(viewModel: vm),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Snow Forecast'), findsOneWidget);
    expect(find.text('Resorts'), findsOneWidget);
    expect(find.text('Club Hills'), findsOneWidget);
    expect(find.text('Dry Slopes'), findsOneWidget);
    // Glenshee has 24cm (rank 1) > Cairngorm 18cm > Glencoe 12cm.
    expect(find.text('Glenshee Ski Centre'), findsOneWidget);
    expect(find.text('Weardale Ski Club'), findsNothing);
  });

  test('WMO weather_code maps to expected conditions and icons', () {
    expect(WmoWeatherCondition.fromCode(0), WmoWeatherCondition.clear);
    expect(WmoWeatherCondition.fromCode(1), WmoWeatherCondition.clear);
    expect(WmoWeatherCondition.fromCode(2), WmoWeatherCondition.partlyCloudy);
    expect(WmoWeatherCondition.fromCode(3), WmoWeatherCondition.overcast);
    expect(WmoWeatherCondition.fromCode(45), WmoWeatherCondition.fog);
    expect(WmoWeatherCondition.fromCode(48), WmoWeatherCondition.fog);
    expect(WmoWeatherCondition.fromCode(56), WmoWeatherCondition.sleet);
    expect(WmoWeatherCondition.fromCode(67), WmoWeatherCondition.sleet);
    expect(WmoWeatherCondition.fromCode(61), WmoWeatherCondition.rain);
    expect(WmoWeatherCondition.fromCode(80), WmoWeatherCondition.rain);
    expect(WmoWeatherCondition.fromCode(95), WmoWeatherCondition.rain);
    expect(WmoWeatherCondition.fromCode(71), WmoWeatherCondition.snow);
    expect(WmoWeatherCondition.fromCode(75), WmoWeatherCondition.snow);
    expect(WmoWeatherCondition.fromCode(85), WmoWeatherCondition.snow);
    expect(WmoWeatherCondition.fromCode(null), WmoWeatherCondition.unknown);

    expect(
      StatusPill.iconForWmoCondition(WmoWeatherCondition.snow),
      Icons.ac_unit_rounded,
    );
    expect(
      StatusPill.iconForWmoCondition(WmoWeatherCondition.clear),
      Icons.wb_sunny_rounded,
    );
  });

  test('Base temp micro-trend evaluates warming, cooling, steady, and unknown',
      () {
    expect(
      TempMicroTrend.evaluate(
        currentTempC: -2.0,
        plus6hTempC: 0.5,
        plus12hTempC: 1.5,
      ),
      TempMicroTrend.warming,
    );
    expect(
      TempMicroTrend.evaluate(
        currentTempC: 2.0,
        plus6hTempC: 0.0,
        plus12hTempC: -1.5,
      ),
      TempMicroTrend.cooling,
    );
    expect(
      TempMicroTrend.evaluate(
        currentTempC: 1.0,
        plus6hTempC: 1.2,
        plus12hTempC: 1.4,
      ),
      TempMicroTrend.steady,
    );
    expect(
      TempMicroTrend.evaluate(
        currentTempC: null,
        plus6hTempC: 1.0,
      ),
      TempMicroTrend.unknown,
    );
  });

  test('Open-Meteo parser extracts 24h hourly series & QA presets populate safely',
      () async {
    final now = DateTime.utc(2026, 12, 23, 10, 0);
    final times = List<String>.generate(
      48,
      (i) => now.add(Duration(hours: i)).toIso8601String(),
    );
    final baseTemps = List<double>.generate(48, (i) => 2.0 - i * 0.25);
    final summitTemps = List<double>.generate(48, (i) => -1.0 - i * 0.25);
    final gusts = List<double>.generate(48, (i) => 18.0 + i * 0.5);
    final freeze = List<double>.generate(48, (i) => 900.0 - i * 15.0);
    final snow = List<double>.filled(48, 0.4);

    final baseJson = jsonEncode([
      {
        'hourly': {
          'time': times,
          'temperature_2m_ukmo_seamless': baseTemps,
          'apparent_temperature_ukmo_seamless': baseTemps,
          'wind_speed_10m_ukmo_seamless': List<double>.filled(48, 12.0),
          'wind_gusts_10m_ukmo_seamless': gusts,
          'weather_code_ukmo_seamless': List<int>.filled(48, 73),
        },
      },
    ]);
    final summitJson = jsonEncode([
      {
        'hourly': {
          'time': times,
          'temperature_2m_ukmo_seamless': summitTemps,
          'apparent_temperature_ukmo_seamless': summitTemps,
          'wind_speed_10m_ukmo_seamless': List<double>.filled(48, 22.0),
          'wind_gusts_10m_ukmo_seamless': gusts,
          'freezing_level_height_gfs_seamless': freeze,
          'snowfall_ukmo_seamless': snow,
          'snowfall_ecmwf_ifs025': snow,
          'snowfall_gfs_seamless': snow,
          'weather_code_ukmo_seamless': List<int>.filled(48, 75),
        },
      },
    ]);

    final parsed = parseOpenMeteoBatches(
      OpenMeteoParsePayload(
        baseJson: baseJson,
        summitJson: summitJson,
        hillIds: const ['glenshee'],
        fetchedAtIso: now.toIso8601String(),
      ),
    );

    final fc = parsed['glenshee']!;
    expect(fc.next24Hours.length, 24);
    expect(fc.next24Hours.first.baseTempC, closeTo(2.0, 0.01));
    expect(fc.next24Hours[12].baseTempC, closeTo(-1.0, 0.01));
    expect(fc.next24Hours.first.freezingLevelM, closeTo(900.0, 0.01));
    expect(fc.next24Hours.first.snowfallCm, closeTo(0.4, 0.01));
    expect(fc.baseTempTrend, TempMicroTrend.cooling);
    expect(fc.currentCondition, WmoWeatherCondition.snow);

    // QA Simulator preset populates 24h points while brokenTelemetry stays empty.
    SharedPreferences.setMockInitialValues({'has_completed_onboarding': true});
    final prefs = PreferencesService(await SharedPreferences.getInstance());
    final vm = AppStateViewModel(
      hillsRepository: HillsRepository(
        openMeteoService: OpenMeteoService(),
        preferencesService: prefs,
      ),
      preferencesService: prefs,
    );
    vm.setQaPreset(QaSimulationPreset.bigSnowDump);
    expect(vm.getHillSummary('glenshee')!.forecast!.next24Hours.length, 24);
    vm.setQaPreset(QaSimulationPreset.brokenTelemetry);
    expect(vm.getHillSummary('glenshee')!.forecast!.next24Hours, isEmpty);
  });

  test('Notification title formatter puts short resort name first and ic_stat_scotsnow exists',
      () {
    expect(
      AlertNotificationFormatter.formatTitle(
        resortName: 'Cairngorm Mountain',
        status: 'Good Weather Window',
      ),
      'Cairngorm: Good Weather Window',
    );
    expect(
      AlertNotificationFormatter.formatTitle(
        resortName: 'Glenshee Ski Centre',
        status: 'Incoming Powder',
      ),
      'Glenshee: Incoming Powder',
    );
    expect(
      AlertNotificationFormatter.formatTitle(
        resortName: 'Lake District Ski Club (Raise)',
        status: 'Incoming Powder',
      ),
      'Raise: Incoming Powder',
    );

    for (final hill in HillsCatalog.allHills) {
      final short = AlertNotificationFormatter.shortResortName(hill.name);
      expect(short.length, lessThanOrEqualTo(14));
      expect(
        AlertNotificationFormatter.formatTitle(
          resortName: hill.name,
          status: 'Incoming Powder',
        ),
        startsWith('$short: '),
      );
    }

    expect(
      File('android/app/src/main/res/drawable/ic_stat_scotsnow.png')
          .existsSync(),
      isTrue,
    );
  });
}
