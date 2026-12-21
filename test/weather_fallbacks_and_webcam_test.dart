import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/data/catalog/hills_catalog.dart';
import 'package:scotsnow/data/repositories/hills_repository.dart';
import 'package:scotsnow/data/services/open_meteo_service.dart';
import 'package:scotsnow/data/services/preferences_service.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/features/hills/views/hill_detail_screen.dart';
import 'package:scotsnow/ui/features/snow_tracker/views/snow_tracker_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SnapshotHillsRepository extends HillsRepository {
  _SnapshotHillsRepository(
    PreferencesService prefs, {
    this.forecasts = const {},
  }) : super(
         openMeteoService: OpenMeteoService(),
         preferencesService: prefs,
       );

  final Map<String, HillForecast> forecasts;

  @override
  Future<HillsSnapshot> loadAll({bool forceRefresh = false}) async {
    return HillsSnapshot(
      hills: HillsCatalog.allHills,
      coverageByHill: HillsCatalog.seedCoverage(),
      forecastsByHill: forecasts,
      fetchedAt: DateTime(2026, 12, 21),
      isFromCache: true,
    );
  }
}

Future<AppStateViewModel> _makeViewModel({
  Map<String, HillForecast> forecasts = const {},
}) async {
  SharedPreferences.setMockInitialValues({});
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('uk.co.scotsnow/home_widget'),
    (call) async => null,
  );
  final prefs = PreferencesService(await SharedPreferences.getInstance());
  final viewModel = AppStateViewModel(
    hillsRepository: _SnapshotHillsRepository(prefs, forecasts: forecasts),
    preferencesService: prefs,
  );
  await viewModel.initialize();
  return viewModel;
}

HillForecast _nullWeatherForecast() {
  return HillForecast(
    hillId: 'glencoe',
    fetchedAt: DateTime(2026, 12, 21),
    baseCurrent: ElevationWeatherSnapshot(
      tempC: null,
      feelsLikeC: null,
      windMph: null,
      gustMph: null,
      weatherCode: null,
    ),
    summitCurrent: ElevationWeatherSnapshot(
      tempC: null,
      feelsLikeC: null,
      windMph: null,
      gustMph: null,
      weatherCode: null,
    ),
    currentFreezingLevelM: null,
    modelSnowDepthCm: null,
    models: [],
    daily: [],
  );
}

void main() {
  testWidgets('offline null weather uses safe forecast placeholders', (
    tester,
  ) async {
    final viewModel = await _makeViewModel(
      forecasts: {'glencoe': _nullWeatherForecast()},
    );
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: HillDetailScreen(hillId: 'glencoe', viewModel: viewModel),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Freezing Level: —'), findsOneWidget);
    expect(
      find.textContaining('Est. Snow Line — • Snow line unknown'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Unknown — Visibility telemetry unavailable'),
      findsOneWidget,
    );
    expect(find.text('0°C'), findsNothing);
    expect(find.textContaining('900 m'), findsNothing);
  });

  testWidgets('uncached snow tracker weather shows placeholders, not zero totals', (
    tester,
  ) async {
    final viewModel = await _makeViewModel();
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(
      MaterialApp(home: SnowTrackerScreen(viewModel: viewModel)),
    );
    await tester.pumpAndSettle();

    expect(find.text('—'), findsWidgets);
    expect(find.text('0.0 cm'), findsNothing);
  });

  testWidgets('Reload Cams changes the webcam image cache-buster', (
    tester,
  ) async {
    final viewModel = await _makeViewModel();
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: HillDetailScreen(hillId: 'glencoe', viewModel: viewModel),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cams & Roads'));
    await tester.pump();

    String cacheBuster() {
      final image = tester
          .widgetList<Image>(find.byType(Image))
          .firstWhere((image) => image.image is NetworkImage);
      final networkImage = image.image as NetworkImage;
      return Uri.parse(networkImage.url).queryParameters['t']!;
    }

    final originalCacheBuster = cacheBuster();
    await tester.tap(find.text('Reload Cams'));
    await tester.pump();

    expect(cacheBuster(), isNot(originalCacheBuster));
  });
}
