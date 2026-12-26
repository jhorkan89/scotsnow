import '../../domain/models/hill_coverage.dart';
import '../../domain/models/hill_forecast.dart';
import '../../domain/models/radar_and_news.dart';
import '../../domain/models/ski_hill.dart';
import '../catalog/hills_catalog.dart';
import '../services/local_cache_service.dart';
import '../services/open_meteo_service.dart';
import '../services/preferences_service.dart';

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
/// Stores large combined JSON payloads strictly in file-based [LocalCacheService].
class HillsRepository {
  HillsRepository({
    required this._openMeteoService,
    required this._preferencesService,
    LocalCacheService? localCacheService,
  }) : _localCacheService = localCacheService ?? LocalCacheService();

  final OpenMeteoService _openMeteoService;
  final PreferencesService _preferencesService;
  final LocalCacheService _localCacheService;

  static const Duration _cacheTtl = Duration(minutes: 30);

  /// Reads the last saved forecast cache immediately for 0ms startup in weak signal.
  Future<HillsSnapshot?> loadCachedSnapshot() async {
    final v2Cached = await _localCacheService.loadCombinedForecastJson();
    if (v2Cached != null) {
      final parsed = await _openMeteoService.parseCombinedBatch(
        combinedJson: v2Cached.combinedJson,
        hillIds: v2Cached.hillIds,
        slotsPerHill: v2Cached.slotsPerHill,
        fetchedAt: v2Cached.fetchedAt,
      );
      return HillsSnapshot(
        hills: HillsCatalog.allHills,
        coverageByHill: HillsCatalog.seedCoverage(),
        forecastsByHill: _mergeCachedTrends(
          parsed,
          _preferencesService.getCachedRecentTrends(),
        ),
        fetchedAt: v2Cached.fetchedAt,
        isFromCache: true,
      );
    }

    // Legacy fallback (v1 file or SharedPreferences)
    final prefCached = _preferencesService.getCachedForecasts();
    final fileCached = prefCached == null
        ? await _localCacheService.loadForecastJson()
        : null;
    final baseJson = prefCached?.baseJson ?? fileCached?.baseJson;
    final summitJson = prefCached?.summitJson ?? fileCached?.summitJson;
    final fetchedAt = prefCached?.fetchedAt ?? fileCached?.fetchedAt;
    if (baseJson == null || summitJson == null || fetchedAt == null) {
      return null;
    }

    final parsed = await _openMeteoService.parseBatches(
      baseJson: baseJson,
      summitJson: summitJson,
      hills: HillsCatalog.allHills,
      fetchedAt: fetchedAt,
    );
    return HillsSnapshot(
      hills: HillsCatalog.allHills,
      coverageByHill: HillsCatalog.seedCoverage(),
      forecastsByHill: _mergeCachedTrends(parsed, prefCached?.recentTrends),
      fetchedAt: fetchedAt,
      isFromCache: true,
    );
  }

  Future<HillsSnapshot> loadAll({
    bool forceRefresh = false,
    void Function(HillsSnapshot partial)? onPartialUpdate,
  }) async {
    final hills = HillsCatalog.allHills;
    final coverage = HillsCatalog.seedCoverage();

    if (!forceRefresh) {
      final v2Cached = await _localCacheService.loadCombinedForecastJson();
      if (v2Cached != null &&
          DateTime.now().difference(v2Cached.fetchedAt) < _cacheTtl) {
        final parsed = await _openMeteoService.parseCombinedBatch(
          combinedJson: v2Cached.combinedJson,
          hillIds: v2Cached.hillIds,
          slotsPerHill: v2Cached.slotsPerHill,
          fetchedAt: v2Cached.fetchedAt,
        );
        return HillsSnapshot(
          hills: hills,
          coverageByHill: coverage,
          forecastsByHill: _mergeCachedTrends(
            parsed,
            _preferencesService.getCachedRecentTrends(),
          ),
          fetchedAt: v2Cached.fetchedAt,
          isFromCache: true,
        );
      }
    }

    try {
      // Fast Big 5 first so Home loads immediately on patchy mobile signal.
      final big5 =
          hills.where((h) => h.category == HillCategory.scottishBig5).toList();
      final rest =
          hills.where((h) => h.category != HillCategory.scottishBig5).toList();

      final big5Raw = await _openMeteoService.fetchRawCombinedBatch(big5);
      final now = DateTime.now();
      final big5Parsed = await _openMeteoService.parseCombinedBatch(
        combinedJson: big5Raw.combinedJson,
        hillIds: big5Raw.hillIds,
        slotsPerHill: big5Raw.slotsPerHill,
        fetchedAt: now,
      );

      if (rest.isEmpty) {
        await _localCacheService.saveCombinedForecastJson(
          combinedJson: big5Raw.combinedJson,
          hillIds: big5Raw.hillIds,
          slotsPerHill: big5Raw.slotsPerHill,
          fetchedAt: now,
        );
        return HillsSnapshot(
          hills: hills,
          coverageByHill: coverage,
          forecastsByHill: big5Parsed,
          fetchedAt: now,
          isFromCache: false,
        );
      }

      onPartialUpdate?.call(
        HillsSnapshot(
          hills: hills,
          coverageByHill: coverage,
          forecastsByHill: big5Parsed,
          fetchedAt: now,
          isFromCache: false,
        ),
      );

      try {
        final restRaw = await _openMeteoService.fetchRawCombinedBatch(rest);
        final restParsed = await _openMeteoService.parseCombinedBatch(
          combinedJson: restRaw.combinedJson,
          hillIds: restRaw.hillIds,
          slotsPerHill: restRaw.slotsPerHill,
          fetchedAt: now,
        );

        final mergedForecasts = <String, HillForecast>{
          ...big5Parsed,
          ...restParsed,
        };
        final mergedJson = _spliceJsonArrays(
          big5Raw.combinedJson,
          restRaw.combinedJson,
        );
        final mergedHillIds = [...big5Raw.hillIds, ...restRaw.hillIds];
        final mergedSlots = [...big5Raw.slotsPerHill, ...restRaw.slotsPerHill];

        await _localCacheService.saveCombinedForecastJson(
          combinedJson: mergedJson,
          hillIds: mergedHillIds,
          slotsPerHill: mergedSlots,
          fetchedAt: now,
        );

        return HillsSnapshot(
          hills: hills,
          coverageByHill: coverage,
          forecastsByHill: mergedForecasts,
          fetchedAt: now,
          isFromCache: false,
        );
      } catch (_) {
        // Club hills / dry slopes fetch failed on patchy signal — still keep Big 5 live!
        await _localCacheService.saveCombinedForecastJson(
          combinedJson: big5Raw.combinedJson,
          hillIds: big5Raw.hillIds,
          slotsPerHill: big5Raw.slotsPerHill,
          fetchedAt: now,
        );
        return HillsSnapshot(
          hills: hills,
          coverageByHill: coverage,
          forecastsByHill: big5Parsed,
          fetchedAt: now,
          isFromCache: false,
        );
      }
    } catch (_) {
      final cached = await loadCachedSnapshot();
      if (cached != null) return cached;
      rethrow;
    }
  }

  static String _spliceJsonArrays(String firstArrayJson, String secondArrayJson) {
    final a = firstArrayJson.trim();
    final b = secondArrayJson.trim();
    if (a.startsWith('[') &&
        a.endsWith(']') &&
        b.startsWith('[') &&
        b.endsWith(']')) {
      final innerA = a.substring(1, a.length - 1).trim();
      final innerB = b.substring(1, b.length - 1).trim();
      if (innerA.isEmpty) return b;
      if (innerB.isEmpty) return a;
      return '[$innerA,$innerB]';
    }
    return a;
  }

  static Map<String, HillForecast> _mergeCachedTrends(
    Map<String, HillForecast> parsed,
    Map<String, RecentSnowTrend>? cachedTrends,
  ) {
    if (cachedTrends == null || cachedTrends.isEmpty) return parsed;
    return {
      for (final entry in parsed.entries)
        entry.key: entry.value.recentSnowTrend == null &&
                cachedTrends.containsKey(entry.key)
            ? entry.value.copyWith(recentSnowTrend: cachedTrends[entry.key])
            : entry.value,
    };
  }
}

/// Repository for resort & club hill news updates.
class NewsRepository {
  const NewsRepository();

  List<NewsItem> loadSeedNews() => HillsCatalog.seedNews();
}
