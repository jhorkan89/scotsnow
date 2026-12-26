import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scotsnow/data/catalog/hills_catalog.dart';
import 'package:scotsnow/data/repositories/hills_repository.dart';
import 'package:scotsnow/data/services/lift_status_service.dart';
import 'package:scotsnow/data/services/local_cache_service.dart';
import 'package:scotsnow/data/services/open_meteo_service.dart';
import 'package:scotsnow/data/services/preferences_service.dart';
import 'package:scotsnow/data/services/sais_service.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/use_cases/custom_alert_evaluator.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

HillForecast _makeForecast({
  required String hillId,
  double snow72hCm = 14.0,
  double summitGustMph = 22.0,
  double summitTempC = -4.0,
  double baseTempC = -1.0,
  Past48hSummary? past48h,
  bool hasPrecipNext24h = false,
}) {
  final now = DateTime(2026, 2, 12, 10, 0);
  return HillForecast(
    hillId: hillId,
    fetchedAt: now,
    baseCurrent: ElevationWeatherSnapshot(
      tempC: baseTempC,
      feelsLikeC: baseTempC - 2,
      windMph: summitGustMph * 0.6,
      gustMph: summitGustMph,
      weatherCode: hasPrecipNext24h ? 73 : 2,
    ),
    summitCurrent: ElevationWeatherSnapshot(
      tempC: summitTempC,
      feelsLikeC: summitTempC - 4,
      windMph: summitGustMph * 0.6,
      gustMph: summitGustMph,
      weatherCode: hasPrecipNext24h ? 73 : 2,
    ),
    currentFreezingLevelM: 500,
    modelSnowDepthCm: 40,
    models: [
      ModelSnowTotals(
        modelId: 'ukmo',
        modelLabel: 'UK Met Office',
        next24hCm: snow72hCm / 2,
        next72hCm: snow72hCm,
        next7dCm: snow72hCm,
        dailyCm: const [5, 5, 4, 0, 0, 0, 0],
      ),
    ],
    daily: const [],
    past48h: past48h,
    hasPrecipNext24h: hasPrecipNext24h,
  );
}

class _FailingRefreshRepo extends HillsRepository {
  _FailingRefreshRepo(PreferencesService prefs, LocalCacheService cache)
      : super(
          openMeteoService: OpenMeteoService(),
          preferencesService: prefs,
          localCacheService: cache,
        );

  @override
  Future<HillsSnapshot?> loadCachedSnapshot() async {
    return HillsSnapshot(
      hills: HillsCatalog.allHills,
      coverageByHill: HillsCatalog.seedCoverage(),
      forecastsByHill: {
        'glenshee': _makeForecast(hillId: 'glenshee'),
      },
      fetchedAt: DateTime.now().subtract(const Duration(hours: 3)),
      isFromCache: true,
    );
  }

  @override
  Future<HillsSnapshot> loadAll({
    bool forceRefresh = false,
    void Function(HillsSnapshot)? onPartialUpdate,
  }) async {
    throw Exception('no signal');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LocalCacheService & Offline state', () {
    test('saves and loads forecast, SAIS, lift JSON, and rotates webcam snapshots',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('scotsnow_cache_test');
      addTearDown(() => tempDir.delete(recursive: true));

      final cache = LocalCacheService(baseDir: tempDir);
      final fetchedAt = DateTime.utc(2026, 2, 12, 8, 30);

      await cache.saveForecastJson(
        baseJson: '{"b":1}',
        summitJson: '{"s":2}',
        fetchedAt: fetchedAt,
      );
      final loadedFc = await cache.loadForecastJson();
      expect(loadedFc?.baseJson, '{"b":1}');
      expect(loadedFc?.summitJson, '{"s":2}');
      expect(loadedFc?.fetchedAt, fetchedAt);

      await cache.saveSaisJson(
        {
          'Southern Cairngorms': const SaisReport(
            regionName: 'Southern Cairngorms',
            level: SaisHazardLevel.moderate,
            summary: 'Moderate hazard',
            url: 'https://www.sais.gov.uk/southern-cairngorms/',
          ),
        },
        fetchedAt,
      );
      final loadedSais = await cache.loadSaisJson();
      expect(
        loadedSais?.reports['Southern Cairngorms']?.level,
        SaisHazardLevel.moderate,
      );

      await cache.saveLiftStatusJson('{"updatedAt":"2026-02-12T08:00:00Z"}', fetchedAt);
      final loadedLifts = await cache.loadLiftStatusJson();
      expect(loadedLifts?.rawJson, contains('2026-02-12T08:00:00Z'));

      // Day 1 snapshot -> today
      final day1 = DateTime(2026, 2, 11, 12, 0);
      await cache.saveWebcamSnapshot(
        'cairngorm',
        Uint8List.fromList([1, 2, 3]),
        now: day1,
      );
      var snaps = await cache.loadWebcamSnapshots('cairngorm');
      expect(snaps.todayBytes, [1, 2, 3]);
      expect(snaps.yesterdayBytes, isNull);

      // Day 2 snapshot -> rotates Day 1 to yesterday
      final day2 = DateTime(2026, 2, 12, 12, 0);
      await cache.saveWebcamSnapshot(
        'cairngorm',
        Uint8List.fromList([4, 5, 6]),
        now: day2,
      );
      snaps = await cache.loadWebcamSnapshots('cairngorm');
      expect(snaps.yesterdayBytes, [1, 2, 3]);
      expect(snaps.yesterdayDate, '2026-02-11');
      expect(snaps.todayBytes, [4, 5, 6]);
      expect(snaps.todayDate, '2026-02-12');
    });

    test('AppStateViewModel formats Offline • Updated Xh ago when refresh fails',
        () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('uk.co.scotsnow/home_widget'),
        (call) async => null,
      );
      SharedPreferences.setMockInitialValues({'has_completed_onboarding': true});
      final prefs = PreferencesService(await SharedPreferences.getInstance());
      final tempDir = await Directory.systemTemp.createTemp('scotsnow_vm_test');
      addTearDown(() => tempDir.delete(recursive: true));
      final cache = LocalCacheService(baseDir: tempDir);

      final vm = AppStateViewModel(
        hillsRepository: _FailingRefreshRepo(prefs, cache),
        preferencesService: prefs,
        localCacheService: cache,
      );
      await vm.initialize();

      expect(vm.isOffline, isTrue);
      expect(vm.offlineStatusLabel, 'Offline • Updated 3h ago');
    });
  });

  group('CustomAlertEvaluator', () {
    final glenshee =
        HillsCatalog.allHills.firstWhere((h) => h.id == 'glenshee');

    test('triggers when enabled, thresholds met, good surface, outside quiet hours & cooldown',
        () {
      const rule = CustomHillAlertRule(
        enabled: true,
        minSnow72hCm: 10,
        maxGustMph: 40,
        onlyGoodSurface: true,
      );
      final fc = _makeForecast(
        hillId: 'glenshee',
        snow72hCm: 15,
        summitGustMph: 22,
        summitTempC: -4,
        hasPrecipNext24h: true,
      );
      expect(
        CustomAlertEvaluator.shouldTrigger(
          hill: glenshee,
          rule: rule,
          forecast: fc,
          now: DateTime(2026, 2, 12, 10, 0),
          quietHoursEnabled: true,
        ),
        isTrue,
      );
    });

    test('suppresses during Quiet Hours (22:00–07:00)', () {
      const rule = CustomHillAlertRule(enabled: true);
      final fc = _makeForecast(hillId: 'glenshee', snow72hCm: 18);

      expect(
        CustomAlertEvaluator.shouldTrigger(
          hill: glenshee,
          rule: rule,
          forecast: fc,
          now: DateTime(2026, 2, 12, 23, 30),
          quietHoursEnabled: true,
        ),
        isFalse,
      );
      expect(
        CustomAlertEvaluator.shouldTrigger(
          hill: glenshee,
          rule: rule,
          forecast: fc,
          now: DateTime(2026, 2, 12, 23, 30),
          quietHoursEnabled: false,
        ),
        isTrue,
      );
    });

    test('enforces 24h cooldown and onlyGoodSurface filter', () {
      const rule = CustomHillAlertRule(
        enabled: true,
        minSnow72hCm: 10,
        maxGustMph: 40,
        onlyGoodSurface: true,
      );
      final goodFc = _makeForecast(hillId: 'glenshee', snow72hCm: 15);
      final now = DateTime(2026, 2, 12, 10, 0);

      // Inside 24h cooldown -> suppressed
      expect(
        CustomAlertEvaluator.shouldTrigger(
          hill: glenshee,
          rule: rule,
          forecast: goodFc,
          now: now,
          quietHoursEnabled: true,
          lastSentAt: now.subtract(const Duration(hours: 12)),
        ),
        isFalse,
      );

      // Wet Cement surface -> suppressed when onlyGoodSurface is true
      final wetFc = _makeForecast(
        hillId: 'glenshee',
        snow72hCm: 15,
        baseTempC: 3.5,
        summitTempC: 0.8,
        hasPrecipNext24h: true,
      );
      expect(
        CustomAlertEvaluator.shouldTrigger(
          hill: glenshee,
          rule: rule,
          forecast: wetFc,
          now: now,
          quietHoursEnabled: true,
        ),
        isFalse,
      );
    });
  });

  group('LiftStatusService', () {
    test('parses valid feed, hides >24h stale feed, and falls back to cache offline',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('scotsnow_lift_test');
      addTearDown(() => tempDir.delete(recursive: true));
      final cache = LocalCacheService(baseDir: tempDir);

      final now = DateTime.utc(2026, 2, 12, 10, 0);
      final freshJson = '''
      {
        "updatedAt": "${now.subtract(const Duration(hours: 1)).toIso8601String()}",
        "resorts": {
          "glenshee": { "liftsOpen": 14, "liftsTotal": 22, "runsOpen": 19, "status": "Partial", "note": "" },
          "cairngorm": { "liftsOpen": 0, "liftsTotal": 11, "runsOpen": 0, "status": "Closed", "note": "High winds" }
        }
      }
      ''';

      final service = LiftStatusService(
        client: MockClient((_) async => http.Response(freshJson, 200)),
        localCache: cache,
      );
      final feed = await service.fetchLatest(now: now);
      expect(feed, isNotNull);
      expect(feed!.resorts['glenshee']?.badgeLabel, '14/22 Lifts');
      expect(feed.resorts['cairngorm']?.badgeLabel, 'Closed');

      // Offline fallback uses cached JSON
      final offlineService = LiftStatusService(
        client: MockClient((_) async => throw Exception('offline')),
        localCache: cache,
      );
      final cachedFeed = await offlineService.fetchLatest(now: now);
      expect(cachedFeed?.resorts['glenshee']?.badgeLabel, '14/22 Lifts');

      // >24h stale -> returns null
      final staleCheck = await offlineService.fetchLatest(
        now: now.add(const Duration(hours: 25)),
      );
      expect(staleCheck, isNull);
    });
  });
}
