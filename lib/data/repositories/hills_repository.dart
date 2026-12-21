import '../../domain/models/hill_coverage.dart';
import '../../domain/models/hill_forecast.dart';
import '../../domain/models/radar_and_news.dart';
import '../../domain/models/ski_hill.dart';
import '../catalog/hills_catalog.dart';
import '../services/open_meteo_service.dart';
import '../services/preferences_service.dart';
import '../services/rainviewer_service.dart';

/// Snapshot returned by [HillsRepository] containing hills, coverage, and forecasts.
class HillsSnapshot {
  const HillsSnapshot({
    required this.hills,
    required this.coverageByHill,
    required this.forecastsByHill,
    required this.fetchedAt,
    required this.isFromCache,
  });

  final List<SkiHill> hills;
  final Map<String, HillCoverage> coverageByHill;
  final Map<String, HillForecast> forecastsByHill;
  final DateTime fetchedAt;
  final bool isFromCache;
}

/// Single source of truth for all 14 hills, coverage, and Open-Meteo forecasts.
class HillsRepository {
  HillsRepository({
    required this._openMeteoService,
    required this._preferencesService,
  });

  final OpenMeteoService _openMeteoService;
  final PreferencesService _preferencesService;

  static const Duration _cacheTtl = Duration(minutes: 30);

  /// Reads the last saved forecast cache immediately for 0ms startup in weak signal.
  Future<HillsSnapshot?> loadCachedSnapshot() async {
    final cached = _preferencesService.getCachedForecasts();
    if (cached == null) return null;

    final parsed = await _openMeteoService.parseBatches(
      baseJson: cached.baseJson,
      summitJson: cached.summitJson,
      hills: HillsCatalog.allHills,
      fetchedAt: cached.fetchedAt,
    );
    return HillsSnapshot(
      hills: HillsCatalog.allHills,
      coverageByHill: HillsCatalog.seedCoverage(),
      forecastsByHill: parsed,
      fetchedAt: cached.fetchedAt,
      isFromCache: true,
    );
  }

  Future<HillsSnapshot> loadAll({bool forceRefresh = false}) async {
    final hills = HillsCatalog.allHills;
    final coverage = HillsCatalog.seedCoverage();
    final cached = _preferencesService.getCachedForecasts();

    final cacheFresh = cached != null &&
        DateTime.now().difference(cached.fetchedAt) < _cacheTtl;

    if (!forceRefresh && cacheFresh) {
      final parsed = await _openMeteoService.parseBatches(
        baseJson: cached.baseJson,
        summitJson: cached.summitJson,
        hills: hills,
        fetchedAt: cached.fetchedAt,
      );
      return HillsSnapshot(
        hills: hills,
        coverageByHill: coverage,
        forecastsByHill: parsed,
        fetchedAt: cached.fetchedAt,
        isFromCache: true,
      );
    }

    try {
      final raw = await _openMeteoService.fetchRawBatches(hills);
      final now = DateTime.now();
      await _preferencesService.saveForecastCache(
        baseJson: raw.baseJson,
        summitJson: raw.summitJson,
        fetchedAt: now,
      );
      final parsed = await _openMeteoService.parseBatches(
        baseJson: raw.baseJson,
        summitJson: raw.summitJson,
        hills: hills,
        fetchedAt: now,
      );
      return HillsSnapshot(
        hills: hills,
        coverageByHill: coverage,
        forecastsByHill: parsed,
        fetchedAt: now,
        isFromCache: false,
      );
    } catch (_) {
      if (cached != null) {
        final parsed = await _openMeteoService.parseBatches(
          baseJson: cached.baseJson,
          summitJson: cached.summitJson,
          hills: hills,
          fetchedAt: cached.fetchedAt,
        );
        return HillsSnapshot(
          hills: hills,
          coverageByHill: coverage,
          forecastsByHill: parsed,
          fetchedAt: cached.fetchedAt,
          isFromCache: true,
        );
      }
      rethrow;
    }
  }
}

/// Repository for live RainViewer past-2-hour radar frames with offline manifest fallback.
class RadarRepository {
  RadarRepository({
    required this._rainViewerService,
    this._preferencesService,
  });

  static const Duration _maxRadarCacheAge = Duration(hours: 2);

  final RainViewerService _rainViewerService;
  final PreferencesService? _preferencesService;

  Future<({String host, List<RadarFrame> frames})> loadRadar() async {
    try {
      final rawJson = await _rainViewerService.fetchRawRadarJson();
      await _preferencesService?.saveRadarCache(
        rawJson: rawJson,
        fetchedAt: DateTime.now(),
      );
      return _rainViewerService.parseRadarJson(rawJson);
    } catch (_) {
      final cached = _preferencesService?.getCachedRadarJson();
      if (cached != null &&
          DateTime.now().difference(cached.fetchedAt) <= _maxRadarCacheAge) {
        return _rainViewerService.parseRadarJson(cached.rawJson);
      }
      rethrow;
    }
  }
}

/// Repository for resort & club hill news updates.
class NewsRepository {
  const NewsRepository();

  List<NewsItem> loadSeedNews() => HillsCatalog.seedNews();
}
