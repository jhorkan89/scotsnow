import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/data/catalog/hills_catalog.dart';
import 'package:scotsnow/data/repositories/hills_repository.dart';
import 'package:scotsnow/data/services/open_meteo_service.dart';
import 'package:scotsnow/data/services/postcode_travel_service.dart';
import 'package:scotsnow/data/services/preferences_service.dart';
import 'package:scotsnow/domain/models/travel_origin.dart';
import 'package:scotsnow/ui/core/utils/external_launcher.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/features/about/views/about_screen.dart';
import 'package:scotsnow/ui/features/onboarding/views/postcode_onboarding_screen.dart';
import 'package:scotsnow/ui/features/onboarding/views/startup_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('uk.co.scotsnow/home_widget'),
      (call) async => null,
    );
  });

  test('UK postcode normalisation and validation handles valid & invalid forms',
      () {
    expect(TravelOrigin.normalizePostcode('  ne65xx '), 'NE6 5XX');
    expect(TravelOrigin.normalizePostcode('eh1 1aa'), 'EH1 1AA');
    expect(TravelOrigin.isValidUkPostcode('ne65xx'), isTrue);
    expect(TravelOrigin.isValidUkPostcode('EH1 1AA'), isTrue);
    expect(TravelOrigin.isValidUkPostcode('IV22 2AA'), isTrue);
    expect(TravelOrigin.isValidUkPostcode('INVALID'), isFalse);
    expect(TravelOrigin.isValidUkPostcode('12345'), isFalse);
  });

  test('postcodes.io lookup distinguishes 200 success, 404 not found, and offline error',
      () async {
    final okClient = MockClient((request) async {
      expect(request.url.path, '/postcodes/NE65XX');
      return http.Response(
        jsonEncode({
          'status': 200,
          'result': {
            'postcode': 'NE6 5XX',
            'latitude': 54.9783,
            'longitude': -1.585,
          },
        }),
        200,
      );
    });

    final serviceOk = PostcodeTravelService(client: okClient);
    final resOk = await serviceOk.lookupPostcode('ne65xx');
    expect(resOk.isSuccess, isTrue);
    expect(resOk.origin!.postcode, 'NE6 5XX');
    expect(resOk.origin!.latitude, closeTo(54.9783, 0.0001));

    final notFoundClient = MockClient((_) async => http.Response('Not found', 404));
    final service404 = PostcodeTravelService(client: notFoundClient);
    final res404 = await service404.lookupPostcode('NE99 9ZZ');
    expect(res404.isSuccess, isFalse);
    expect(res404.error, PostcodeLookupError.notFound);
    expect(res404.errorMessage, 'Postcode not found');

    final offlineClient = MockClient((_) async => throw Exception('No network'));
    final serviceOffline = PostcodeTravelService(client: offlineClient);
    final resOffline = await serviceOffline.lookupPostcode('NE6 5XX');
    expect(resOffline.isSuccess, isFalse);
    expect(resOffline.error, PostcodeLookupError.networkError);
  });

  test('OSRM Table API parses single-request matrix, caches routes, and falls back to Haversine',
      () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = PreferencesService(await SharedPreferences.getInstance());
    final hills = HillsCatalog.allHills.take(2).toList();
    const origin = TravelOrigin(
      postcode: 'NE6 5XX',
      latitude: 54.9783,
      longitude: -1.585,
    );

    var requestCount = 0;
    final osrmClient = MockClient((request) async {
      requestCount++;
      expect(request.url.host, 'router.project-osrm.org');
      expect(request.url.queryParameters['sources'], '0');
      expect(request.url.queryParameters['annotations'], 'duration,distance');
      return http.Response(
        jsonEncode({
          'code': 'Ok',
          'durations': [
            [0.0, 12600.0, 11400.0],
          ],
          'distances': [
            [0.0, 225308.0, 193121.0],
          ],
        }),
        200,
      );
    });

    final service = PostcodeTravelService(
      client: osrmClient,
      preferencesService: prefs,
    );

    final routes = await service.getRoutesForOrigin(origin, hills);
    expect(requestCount, 1);
    expect(routes[hills[0].id]!.distanceMiles, 140);
    expect(routes[hills[0].id]!.durationMinutes, 210);
    expect(routes[hills[0].id]!.isApprox, isFalse);

    // Second call uses local cache without hitting OSRM again.
    final cachedRoutes = await service.getRoutesForOrigin(origin, hills);
    expect(requestCount, 1);
    expect(cachedRoutes[hills[1].id]!.distanceMiles, 120);

    // Offline OSRM falls back to Haversine marked ~approx.
    final failingOsrm = MockClient((_) async => throw Exception('offline'));
    final fallbackService = PostcodeTravelService(client: failingOsrm);
    final approxRoutes = await fallbackService.getRoutesForOrigin(
      origin,
      hills,
      persistCache: false,
    );
    expect(approxRoutes[hills[0].id]!.isApprox, isTrue);
    expect(approxRoutes[hills[0].id]!.distanceMiles, greaterThan(50));
    expect(approxRoutes[hills[0].id]!.formattedSummary, contains('~approx'));
  });

  test('Navigation handover generates expected Google Maps and Waze URIs', () {
    expect(
      ExternalLauncher.googleMapsNavigationUri(56.8872, -3.415).toString(),
      'google.navigation:q=56.8872,-3.415',
    );
    expect(
      ExternalLauncher.googleMapsWebFallbackUri(56.8872, -3.415).toString(),
      'https://www.google.com/maps/dir/?api=1&destination=56.8872,-3.415',
    );
    expect(
      ExternalLauncher.wazeNavigationUri(56.8872, -3.415).toString(),
      'waze://?ll=56.8872,-3.415&navigate=yes',
    );
    expect(
      ExternalLauncher.wazeWebFallbackUri(56.8872, -3.415).toString(),
      'https://waze.com/ul?ll=56.8872,-3.415&navigate=yes',
    );
  });

  testWidgets('StartupGate routes first-launch, returning user, and skipped onboarding cleanly',
      (tester) async {
    // 1. First launch (async check shows plain Alpine backdrop then onboarding)
    SharedPreferences.setMockInitialValues({});
    final prefs1 = PreferencesService(await SharedPreferences.getInstance());
    final vm1 = AppStateViewModel(
      hillsRepository: HillsRepository(
        openMeteoService: OpenMeteoService(),
        preferencesService: prefs1,
      ),
      preferencesService: prefs1,
    );
    final completer = Completer<bool>();
    await tester.pumpWidget(
      MaterialApp(
        home: StartupGate(
          viewModel: vm1,
          readStartupReady: () => completer.future,
          homeChild: const Scaffold(body: Text('HOME_READY')),
        ),
      ),
    );
    expect(find.text('HOME_READY'), findsNothing);
    expect(find.byType(PostcodeOnboardingScreen), findsNothing);

    completer.complete(true);
    await tester.pumpAndSettle();
    expect(find.byType(PostcodeOnboardingScreen), findsOneWidget);
    expect(find.text('HOME_READY'), findsNothing);

    // 2. Returning user with saved postcode goes straight to homeChild.
    SharedPreferences.setMockInitialValues({
      'has_completed_onboarding': true,
      'origin_postcode': 'EH1 1AA',
      'origin_postcode_lat': 55.9533,
      'origin_postcode_lon': -3.1883,
    });
    final prefs2 = PreferencesService(await SharedPreferences.getInstance());
    final vm2 = AppStateViewModel(
      hillsRepository: HillsRepository(
        openMeteoService: OpenMeteoService(),
        preferencesService: prefs2,
      ),
      preferencesService: prefs2,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: StartupGate(
          viewModel: vm2,
          homeChild: const Scaffold(body: Text('HOME_READY')),
        ),
      ),
    );
    expect(find.text('HOME_READY'), findsOneWidget);
    expect(vm2.originLabel, 'EH1 1AA');

    // 3. Skipped onboarding goes straight to homeChild with Set Postcode.
    SharedPreferences.setMockInitialValues({
      'has_completed_onboarding': true,
    });
    final prefs3 = PreferencesService(await SharedPreferences.getInstance());
    final vm3 = AppStateViewModel(
      hillsRepository: HillsRepository(
        openMeteoService: OpenMeteoService(),
        preferencesService: prefs3,
      ),
      preferencesService: prefs3,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: StartupGate(
          viewModel: vm3,
          homeChild: const Scaffold(body: Text('HOME_READY')),
        ),
      ),
    );
    expect(find.text('HOME_READY'), findsOneWidget);
    expect(vm3.originLabel, 'Set Postcode');
  });

  testWidgets(
      'QA Test First-Time Postcode Setup preserves active preset, never mutates SharedPreferences, and Exit restores real postcode',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'has_completed_onboarding': true,
      'origin_postcode': 'EH1 1AA',
      'origin_postcode_lat': 55.9533,
      'origin_postcode_lon': -3.1883,
    });
    final prefs = PreferencesService(await SharedPreferences.getInstance());
    final mockClient = MockClient((request) async {
      if (request.url.host == 'api.postcodes.io') {
        return http.Response(
          jsonEncode({
            'status': 200,
            'result': {
              'postcode': 'AB10 1AA',
              'latitude': 57.1497,
              'longitude': -2.0943,
            },
          }),
          200,
        );
      }
      return http.Response('err', 500);
    });
    final vm = AppStateViewModel(
      hillsRepository: HillsRepository(
        openMeteoService: OpenMeteoService(),
        preferencesService: prefs,
      ),
      preferencesService: prefs,
      postcodeTravelService: PostcodeTravelService(
        client: mockClient,
        preferencesService: prefs,
      ),
    );

    vm.setQaPreset(QaSimulationPreset.bigSnowDump);

    await tester.pumpWidget(
      MaterialApp(
        home: StartupGate(
          viewModel: vm,
          homeChild: AboutScreen(viewModel: vm),
        ),
      ),
    );

    expect(find.text('Test First-Time Postcode Setup'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('qa_test_onboarding_button')));
    await tester.pumpAndSettle();

    // Preserves active weather preset and enters onboarding.
    expect(vm.qaPreset, QaSimulationPreset.bigSnowDump);
    expect(vm.qaForceFirstTimeSetup, isTrue);
    expect(find.byType(PostcodeOnboardingScreen), findsOneWidget);

    // Enter a simulated postcode and save.
    await tester.enterText(
      find.byKey(const ValueKey('onboarding_postcode_field')),
      'AB10 1AA',
    );
    await tester.tap(find.byKey(const ValueKey('onboarding_save_button')));
    await tester.pumpAndSettle();

    // In-memory origin updated, real SharedPreferences untouched.
    expect(vm.originLabel, 'AB10 1AA');
    expect(prefs.getOriginPostcode()!.postcode, 'EH1 1AA');
    expect(vm.qaPreset, QaSimulationPreset.bigSnowDump);

    // Exit QA mode restores real persisted postcode and live preset.
    await tester.tap(find.text('Exit'));
    await tester.pumpAndSettle();
    expect(vm.isSimulating, isFalse);
    expect(vm.qaPreset, QaSimulationPreset.live);
    expect(vm.originLabel, 'EH1 1AA');
  });
}
