import 'package:flutter/foundation.dart';

import '../../../data/catalog/hills_catalog.dart';
import '../../../data/repositories/hills_repository.dart';
import '../../../data/services/home_widget_service.dart';
import '../../../data/services/offline_map_pack_service.dart';
import '../../../data/services/preferences_service.dart';
import '../../../domain/models/hill_coverage.dart';
import '../../../domain/models/hill_forecast.dart';
import '../../../domain/models/radar_and_news.dart';
import '../../../domain/models/ski_hill.dart';
import '../../../domain/use_cases/send_it_calculator.dart';

enum HillFilterMode {
  favourites('Favourites'),
  scottishBig5('Scottish Big 5'),
  clubHills('Club Hills'),
  drySlopes('Dry Slopes'),
  all('All (14)');

  const HillFilterMode(this.label);
  final String label;
}

enum HillSortMode {
  bestConditions('Best Conditions'),
  incomingSnow('Incoming Snow (72h)'),
  nearest('Nearest');

  const HillSortMode(this.label);
  final String label;
}

/// Combined view model item for a single hill.
class HillSummaryItem {
  const HillSummaryItem({
    required this.hill,
    required this.coverage,
    required this.forecast,
    required this.assessment,
    required this.isFavourite,
  });

  final SkiHill hill;
  final HillCoverage coverage;
  final HillForecast? forecast;
  final SendItAssessment assessment;
  final bool isFavourite;
}

/// Central reactive state for ScotSnow across all 4 tabs, offline pack,
/// home widget sync, and background alert rules.
class AppStateViewModel extends ChangeNotifier {
  AppStateViewModel({
    required this._hillsRepository,
    required this._preferencesService,
    this._newsRepository = const NewsRepository(),
    this._homeWidgetService = const HomeWidgetService(),
  }) {
    _favouriteIds = _preferencesService.getFavouriteIds().toSet();
    _homeHub = HomeHub.byName(_preferencesService.getHomeHubName());
    _isDarkMode = _preferencesService.getDarkMode();
    _newsItems = _newsRepository.loadSeedNews();
    final pack = _preferencesService.getOfflinePackStatus();
    _offlinePackSavedAt = pack?.savedAt;
    _offlinePackTileCount = pack?.tileCount ?? 0;
  }

  final HillsRepository _hillsRepository;
  final PreferencesService _preferencesService;
  final NewsRepository _newsRepository;
  final HomeWidgetService _homeWidgetService;

  List<SkiHill> _hills = HillsCatalog.allHills;
  Map<String, HillCoverage> _coverageByHill = HillsCatalog.seedCoverage();
  Map<String, HillForecast> _forecastsByHill = const {};
  List<NewsItem> _newsItems = const [];

  late Set<String> _favouriteIds;
  late HomeHub _homeHub;
  late bool _isDarkMode;

  HillFilterMode _filterMode = HillFilterMode.all;
  HillSortMode _sortMode = HillSortMode.bestConditions;

  bool _isLoading = false;
  bool _isDownloadingPack = false;
  bool _isFromCache = false;
  DateTime? _lastUpdated;
  DateTime? _offlinePackSavedAt;
  int _offlinePackTileCount = 0;
  String? _errorMessage;

  bool get isLoading => _isLoading;
  bool get isDownloadingPack => _isDownloadingPack;
  bool get isFromCache => _isFromCache;
  DateTime? get lastUpdated => _lastUpdated;
  DateTime? get offlinePackSavedAt => _offlinePackSavedAt;
  int get offlinePackTileCount => _offlinePackTileCount;
  String? get errorMessage => _errorMessage;
  bool get isDarkMode => _isDarkMode;
  HomeHub get homeHub => _homeHub;
  HillFilterMode get filterMode => _filterMode;
  HillSortMode get sortMode => _sortMode;
  List<NewsItem> get newsItems => _newsItems;
  List<SkiHill> get allHills => _hills;

  Future<void> initialize() async {
    final cachedSnapshot = await _hillsRepository.loadCachedSnapshot();
    if (cachedSnapshot != null) {
      _hills = cachedSnapshot.hills;
      _coverageByHill = cachedSnapshot.coverageByHill;
      _forecastsByHill = cachedSnapshot.forecastsByHill;
      _lastUpdated = cachedSnapshot.fetchedAt;
      _isFromCache = true;
      notifyListeners();
      await _syncNativeWidgetAndAlerts(requestPermission: false);
    }
    await refresh(forceRefresh: false);
  }

  Future<void> refresh({bool forceRefresh = true}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final snapshot =
          await _hillsRepository.loadAll(forceRefresh: forceRefresh);
      _hills = snapshot.hills;
      _coverageByHill = snapshot.coverageByHill;
      _forecastsByHill = snapshot.forecastsByHill;
      _lastUpdated = snapshot.fetchedAt;
      _isFromCache = snapshot.isFromCache;
      await _syncNativeWidgetAndAlerts(requestPermission: false);
    } catch (e) {
      _errorMessage = _forecastsByHill.isEmpty
          ? 'Offline — showing hill directory & cached settings.'
          : 'Offline — showing last saved weather & mountain cache.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Downloads fresh 7-day multi-model forecasts + pre-caches Scotland &
  /// Pennines overview OSM map tiles so everything works in dead-zone passes.
  Future<({bool success, int tileCount})> downloadOfflinePack() async {
    _isDownloadingPack = true;
    notifyListeners();

    var forecastOk = false;
    var tiles = 0;

    try {
      final snapshot = await _hillsRepository.loadAll(forceRefresh: true);
      _hills = snapshot.hills;
      _coverageByHill = snapshot.coverageByHill;
      _forecastsByHill = snapshot.forecastsByHill;
      _lastUpdated = snapshot.fetchedAt;
      _isFromCache = false;
      _errorMessage = null;
      forecastOk = true;
    } catch (_) {
      forecastOk = _forecastsByHill.isNotEmpty;
    }

    try {
      tiles = await OfflineMapPackService.preWarmScotlandAndPenninesTiles();
    } catch (_) {
      tiles = 0;
    }

    if (forecastOk || tiles > 0) {
      final now = DateTime.now();
      _offlinePackSavedAt = now;
      _offlinePackTileCount = tiles;
      await _preferencesService.saveOfflinePackStatus(
        savedAt: now,
        tileCount: tiles,
      );
    }

    await _syncNativeWidgetAndAlerts(requestPermission: false);
    _isDownloadingPack = false;
    notifyListeners();
    return (success: forecastOk || tiles > 0, tileCount: tiles);
  }

  void setFilterMode(HillFilterMode mode) {
    _filterMode = mode;
    notifyListeners();
  }

  void setSortMode(HillSortMode mode) {
    _sortMode = mode;
    notifyListeners();
  }

  Future<void> setHomeHub(HomeHub hub) async {
    _homeHub = hub;
    await _preferencesService.setHomeHubName(hub.name);
    notifyListeners();
  }

  Future<void> toggleDarkMode() async {
    _isDarkMode = !_isDarkMode;
    await _preferencesService.setDarkMode(_isDarkMode);
    notifyListeners();
  }

  Future<void> toggleFavourite(String hillId) async {
    if (_favouriteIds.contains(hillId)) {
      _favouriteIds.remove(hillId);
    } else {
      _favouriteIds.add(hillId);
    }
    await _preferencesService.setFavouriteIds(_favouriteIds.toList());
    notifyListeners();
    await _syncNativeWidgetAndAlerts(requestPermission: false);
  }

  HillAlertPrefs getHillAlerts(String hillId) =>
      _preferencesService.getHillAlerts(hillId);

  Future<void> updateHillAlerts(String hillId, HillAlertPrefs prefs) async {
    await _preferencesService.setHillAlerts(hillId, prefs);
    notifyListeners();
    await _syncNativeWidgetAndAlerts(requestPermission: prefs.anyEnabled);
  }

  Future<bool> pinHomeWidget() async {
    await _syncNativeWidgetAndAlerts(requestPermission: false);
    return _homeWidgetService.requestPinWidget();
  }

  Future<bool> sendTestAlert(String hillName) {
    return _homeWidgetService.sendTestNotification(hillName: hillName);
  }

  Future<void> _syncNativeWidgetAndAlerts({
    required bool requestPermission,
  }) async {
    final starred = _hills
        .where((h) => _favouriteIds.contains(h.id))
        .map(_buildSummary)
        .toList();
    final topHills = starred.isNotEmpty
        ? starred
        : _hills.take(3).map(_buildSummary).toList();

    await _homeWidgetService.syncTopHills(
      topHills: topHills,
      updatedAt: _lastUpdated ?? DateTime.now(),
    );
    await _homeWidgetService.syncAlertRules(
      hills: _hills,
      getPrefs: _preferencesService.getHillAlerts,
      requestPermission: requestPermission,
    );
  }

  HillSummaryItem? getHillSummary(String hillId) {
    final hill = HillsCatalog.findById(hillId);
    if (hill == null) return null;
    return _buildSummary(hill);
  }

  List<HillSummaryItem> get filteredAndSortedHills {
    final filtered = _hills.where((hill) {
      switch (_filterMode) {
        case HillFilterMode.favourites:
          return _favouriteIds.contains(hill.id);
        case HillFilterMode.scottishBig5:
          return hill.category == HillCategory.scottishBig5;
        case HillFilterMode.clubHills:
          return hill.category == HillCategory.clubHills;
        case HillFilterMode.drySlopes:
          return hill.category == HillCategory.drySlopes;
        case HillFilterMode.all:
          return true;
      }
    }).map(_buildSummary).toList();

    filtered.sort((a, b) {
      switch (_sortMode) {
        case HillSortMode.bestConditions:
          final rankCmp = b.assessment.verdictRank.compareTo(
            a.assessment.verdictRank,
          );
          if (rankCmp != 0) return rankCmp;
          return b.assessment.score.compareTo(a.assessment.score);
        case HillSortMode.incomingSnow:
          final snowB = b.forecast?.consensus72hSnowCm ?? 0.0;
          final snowA = a.forecast?.consensus72hSnowCm ?? 0.0;
          return snowB.compareTo(snowA);
        case HillSortMode.nearest:
          return a.assessment.distanceMiles
              .compareTo(b.assessment.distanceMiles);
      }
    });

    return filtered;
  }

  /// All 10 natural-snow hills sorted by incoming snow for the Snow Tracker tab.
  List<HillSummaryItem> get realSnowHills {
    return _hills
        .where((h) => h.category.isRealSnow)
        .map(_buildSummary)
        .toList();
  }

  HillSummaryItem _buildSummary(SkiHill hill) {
    final coverage = _coverageByHill[hill.id] ??
        HillCoverage(
          hillId: hill.id,
          operationStatus: LiftOperationStatus.unknown,
          liftsOpen: 0,
          liftsTotal: hill.totalLifts,
          runsOpen: 0,
          runsTotal: hill.totalRuns,
          baseDepthCm: 0,
          upperDepthCm: 0,
          surfaceSummary: 'No report yet',
          reporterNote: '',
          roadStatus: RoadGateStatus.unknown,
          roadNote: '',
          updatedAt: DateTime.now(),
        );
    final forecast = _forecastsByHill[hill.id];
    final assessment = SendItCalculator.evaluate(
      hill: hill,
      coverage: coverage,
      forecast: forecast,
      hub: _homeHub,
    );
    return HillSummaryItem(
      hill: hill,
      coverage: coverage,
      forecast: forecast,
      assessment: assessment,
      isFavourite: _favouriteIds.contains(hill.id),
    );
  }
}
