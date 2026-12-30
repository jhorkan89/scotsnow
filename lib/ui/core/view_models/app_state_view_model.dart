import 'dart:convert';
import 'package:flutter/foundation.dart';

import '../../../core/platform/platform_env.dart';
import '../../../data/catalog/hills_catalog.dart';
import '../../../data/repositories/hills_repository.dart';
import '../../../data/services/home_widget_service.dart';
import '../../../data/services/lift_status_service.dart';
import '../../../data/services/local_cache_service.dart';
import '../../../data/services/met_office_warnings_service.dart';
import '../../../data/services/offline_map_pack_service.dart';
import '../../../data/services/postcode_travel_service.dart';
import '../../../data/services/preferences_service.dart';
import '../../../data/services/sais_service.dart';
import '../../../data/services/snow_gate_service.dart';
import '../../../data/services/webcam_archive_service.dart';
import '../../../domain/models/hill_coverage.dart';
import '../../../domain/models/hill_forecast.dart';
import '../../../domain/models/radar_and_news.dart';
import '../../../domain/models/ski_hill.dart';
import '../../../domain/models/travel_origin.dart';
import '../../../domain/use_cases/custom_alert_evaluator.dart';
import '../../../domain/use_cases/send_it_calculator.dart';
import '../../../domain/use_cases/trip_planner_engine.dart';
import '../../../domain/use_cases/watched_weekend_evaluator.dart';

enum HillFilterMode {
  resorts('Resorts'),
  clubHills('Club Hills'),
  drySlopes('Dry Slopes');

  const HillFilterMode(this.label);
  final String label;
}

enum HillSortMode {
  bestConditions('Best Conditions'),
  incomingSnow('72h Snow'),
  shortestDrive('Drive Time'),
  lowestWind('Lowest Wind'),
  openLifts('Open Lifts'),
  customOrder('Custom Order');

  const HillSortMode(this.label);
  final String label;
}

/// Preferred travel mode shown first in Trip Sheet.
enum TravelModePreference {
  driving('driving', 'Driving'),
  publicTransit('publicTransit', 'Public Transit');

  const TravelModePreference(this.key, this.label);
  final String key;
  final String label;

  static TravelModePreference fromKey(String? raw) {
    return raw == 'publicTransit'
        ? TravelModePreference.publicTransit
        : TravelModePreference.driving;
  }
}

/// In-memory QA scenario presets for testing extreme mountain verdicts on device.
enum QaSimulationPreset {
  live('Live Data'),
  bigSnowDump('Big Snow Dump'),
  stormLockout('Storm Lockout'),
  brokenTelemetry('Broken Telemetry');

  const QaSimulationPreset(this.label);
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
    PostcodeTravelService? postcodeTravelService,
    SaisService? saisService,
    LiftStatusService? liftStatusService,
    MetOfficeWarningsService? metOfficeWarningsService,
    TrafficScotlandSnowGateService? snowGateService,
    LocalCacheService? localCacheService,
    WebcamArchiveService? webcamArchiveService,
  })  : _postcodeTravelService = postcodeTravelService ??
            PostcodeTravelService(preferencesService: _preferencesService),
        _saisService = saisService,
        _hasExplicitSaisService = saisService != null,
        _localCacheService = localCacheService ?? LocalCacheService(),
        _liftStatusService = liftStatusService,
        _hasExplicitLiftStatusService = liftStatusService != null,
        _metOfficeWarningsService = metOfficeWarningsService,
        _hasExplicitMetOfficeService = metOfficeWarningsService != null,
        _snowGateService = snowGateService,
        _hasExplicitSnowGateService = snowGateService != null,
        _webcamArchiveService = webcamArchiveService ?? WebcamArchiveService() {
    _favouriteIds = _preferencesService.getFavouriteIds().toSet();
    _customHillOrder = _preferencesService.getCustomHillOrder();
    _persistedOrigin = _preferencesService.getOriginPostcode();
    _persistedOnboardingCompleted =
        _preferencesService.getHasCompletedOnboarding();
    if (_persistedOrigin != null) {
      _routeEstimates =
          _preferencesService.getCachedRoutes(_persistedOrigin!.postcode) ??
              const {};
    }
    _isDarkMode = _preferencesService.getDarkMode();
    _isTrailsMode = _preferencesService.getTrailsModeEnabled();
    _newsItems = _newsRepository.loadSeedNews();
    final pack = _preferencesService.getOfflinePackStatus();
    _offlinePackSavedAt = pack?.savedAt;
    _offlinePackTileCount = pack?.tileCount ?? 0;
    _loadPersistedWatchedWeekends();
  }

  final HillsRepository _hillsRepository;
  final PreferencesService _preferencesService;
  final NewsRepository _newsRepository;
  final HomeWidgetService _homeWidgetService;
  final PostcodeTravelService _postcodeTravelService;
  final SaisService? _saisService;
  final bool _hasExplicitSaisService;
  final LocalCacheService _localCacheService;
  final LiftStatusService? _liftStatusService;
  final bool _hasExplicitLiftStatusService;
  final MetOfficeWarningsService? _metOfficeWarningsService;
  final bool _hasExplicitMetOfficeService;
  final TrafficScotlandSnowGateService? _snowGateService;
  final bool _hasExplicitSnowGateService;
  final WebcamArchiveService _webcamArchiveService;

  List<SkiHill> _hills = HillsCatalog.allHills;
  Map<String, HillCoverage> _coverageByHill = HillsCatalog.seedCoverage();
  Map<String, HillForecast> _forecastsByHill = const {};
  Map<String, SaisReport> _saisReportsByRegion = const {};
  Map<String, List<MetOfficeWarning>> _metOfficeWarningsByRegion = const {};
  Map<String, String> _snowGatesByName = const {};
  LiftStatusFeed? _liftStatusFeed;
  List<NewsItem> _newsItems = const [];
  List<WatchedWeekend> _watchedWeekends = const [];

  late Set<String> _favouriteIds;
  late List<String> _customHillOrder;
  TravelOrigin? _persistedOrigin;
  bool _persistedOnboardingCompleted = false;
  Map<String, RouteEstimate> _routeEstimates = const {};

  // Strictly in-memory QA overrides (never persisted to SharedPreferences).
  bool _qaForceFirstTimeSetup = false;
  TravelOrigin? _qaOriginOverride;
  bool _qaClearedOrigin = false;
  Map<String, RouteEstimate> _qaRouteOverrides = const {};

  late bool _isDarkMode;
  late bool _isTrailsMode;

  HillFilterMode _filterMode = HillFilterMode.resorts;
  HillSortMode _sortMode = HillSortMode.incomingSnow;
  QaSimulationPreset _qaPreset = QaSimulationPreset.live;
  DateTime? _pendingTripDate;

  bool _isLoading = false;
  bool _isDownloadingPack = false;
  bool _isFromCache = false;
  bool _isOffline = false;
  DateTime? _lastUpdated;
  DateTime? _offlinePackSavedAt;
  int _offlinePackTileCount = 0;
  String? _errorMessage;

  bool get isLoading => _isLoading;
  bool get isDownloadingPack => _isDownloadingPack;
  bool get isFromCache => _isFromCache;
  bool get isOffline => _isOffline;
  LocalCacheService get localCacheService => _localCacheService;
  PreferencesService get preferencesService => _preferencesService;
  WebcamArchiveService get webcamArchiveService => _webcamArchiveService;
  bool get isTrailsMode => _isTrailsMode;
  String? get offlineStatusLabel {
    if (!_isOffline) return null;
    final updated = _lastUpdated;
    if (updated == null) return 'Offline • No cached forecast';
    final hours = DateTime.now().difference(updated).inHours;
    return hours < 1
        ? 'Offline • Updated <1h ago'
        : 'Offline • Updated ${hours}h ago';
  }
  DateTime? get lastUpdated => _lastUpdated;
  DateTime? get offlinePackSavedAt => _offlinePackSavedAt;
  int get offlinePackTileCount => _offlinePackTileCount;
  String? get errorMessage => _errorMessage;
  bool get isDarkMode => _isDarkMode;
  TravelOrigin? get origin =>
      _qaClearedOrigin ? null : (_qaOriginOverride ?? _persistedOrigin);
  String get originLabel => origin?.postcode ?? 'Set Postcode';
  bool get hasCompletedOnboarding => _persistedOnboardingCompleted;
  bool get qaForceFirstTimeSetup => _qaForceFirstTimeSetup;
  bool get shouldShowOnboarding =>
      _qaForceFirstTimeSetup || !_persistedOnboardingCompleted;
  HillFilterMode get filterMode => _filterMode;
  HillSortMode get sortMode => _sortMode;
  QaSimulationPreset get qaPreset => _qaPreset;
  DateTime? get pendingTripDate => _pendingTripDate;

  void openTripPlannerForDate(DateTime date) {
    _pendingTripDate = DateTime(date.year, date.month, date.day);
    notifyListeners();
  }

  void clearPendingTripDate() {
    _pendingTripDate = null;
  }
  bool get isSimulating =>
      _qaPreset != QaSimulationPreset.live ||
      _qaForceFirstTimeSetup ||
      _qaOriginOverride != null ||
      _qaClearedOrigin;
  List<NewsItem> get newsItems => _newsItems;
  List<SkiHill> get allHills => _hills;

  RouteEstimate? routeEstimateFor(String hillId) {
    if (_qaClearedOrigin) return null;
    if (_qaOriginOverride != null) return _qaRouteOverrides[hillId];
    return _routeEstimates[hillId];
  }

  ResortLiftStatus? liveLiftStatusFor(String hillId) {
    if (_qaPreset == QaSimulationPreset.bigSnowDump) {
      return switch (hillId) {
        'glenshee' => const ResortLiftStatus(
            hillId: 'glenshee',
            liftsOpen: 20,
            liftsTotal: 22,
            runsOpen: 32,
            status: 'Open',
          ),
        'cairngorm' => const ResortLiftStatus(
            hillId: 'cairngorm',
            liftsOpen: 9,
            liftsTotal: 13,
            runsOpen: 22,
            status: 'Partial',
          ),
        'glencoe' => const ResortLiftStatus(
            hillId: 'glencoe',
            liftsOpen: 4,
            liftsTotal: 8,
            runsOpen: 10,
            status: 'Partial',
          ),
        'nevis_range' => const ResortLiftStatus(
            hillId: 'nevis_range',
            liftsOpen: 8,
            liftsTotal: 12,
            runsOpen: 20,
            status: 'Partial',
          ),
        'lecht' => const ResortLiftStatus(
            hillId: 'lecht',
            liftsOpen: 14,
            liftsTotal: 14,
            runsOpen: 20,
            status: 'Open',
          ),
        _ => null,
      };
    }
    if (_qaPreset == QaSimulationPreset.stormLockout) {
      if (hillId == 'cairngorm') {
        return const ResortLiftStatus(
          hillId: 'cairngorm',
          liftsOpen: 0,
          liftsTotal: 13,
          runsOpen: 0,
          status: 'Closed',
        );
      }
      return null;
    }
    if (_qaPreset == QaSimulationPreset.brokenTelemetry) {
      return null;
    }
    final feed = _liftStatusFeed;
    if (feed == null || feed.isStaleAt(DateTime.now())) return null;
    return feed.resorts[hillId];
  }

  SaisReport? saisReportFor(SkiHill hill) {
    final region = hill.saisRegionName;
    if (region == null) return null;
    if (_qaPreset == QaSimulationPreset.bigSnowDump) {
      return SaisReport(
        regionName: region,
        level: SaisHazardLevel.moderate,
        summary: 'SIMULATED: Moderate avalanche hazard on wind-loaded NE aspects.',
        url: hill.saisUrl ?? SaisService.regionUrls[region] ?? 'https://www.sais.gov.uk/',
      );
    }
    if (_qaPreset == QaSimulationPreset.stormLockout) {
      return SaisReport(
        regionName: region,
        level: SaisHazardLevel.considerable,
        summary: 'SIMULATED: Considerable avalanche hazard due to heavy drifting.',
        url: hill.saisUrl ?? SaisService.regionUrls[region] ?? 'https://www.sais.gov.uk/',
      );
    }
    if (_qaPreset == QaSimulationPreset.brokenTelemetry) {
      return null;
    }
    return _saisReportsByRegion[region];
  }

  List<MetOfficeWarning> metOfficeWarningsFor(SkiHill hill) {
    final regionCode = MetOfficeWarningsService.regionCodeForHill(hill.id);
    if (regionCode == null) return const [];
    if (_qaPreset == QaSimulationPreset.stormLockout) {
      final regionName =
          MetOfficeWarningsService.regionNameForCode(regionCode) ?? 'Scotland';
      return [
        MetOfficeWarning(
          title: 'Amber Warning of Snow & Wind ($regionName)',
          summary:
              'SIMULATED: Frequent snow showers and severe gales causing drifting over mountain passes.',
          severity: MetOfficeSeverity.amber,
          regionCode: regionCode,
          regionName: regionName,
          url: MetOfficeWarningsService.regionUrls[regionCode]!,
        ),
      ];
    }
    if (_qaPreset == QaSimulationPreset.brokenTelemetry) {
      return const [];
    }
    return _metOfficeWarningsByRegion[regionCode] ?? const [];
  }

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
    final cachedSais = await _localCacheService.loadSaisJson();
    if (cachedSais != null && cachedSais.reports.isNotEmpty) {
      _saisReportsByRegion = cachedSais.reports;
      notifyListeners();
    }
    final cachedLifts = await _localCacheService.loadLiftStatusJson();
    if (cachedLifts != null) {
      final parsed = LiftStatusService.parseFeedJson(cachedLifts.rawJson);
      if (parsed != null && !parsed.isStaleAt(DateTime.now())) {
        _liftStatusFeed = parsed;
        notifyListeners();
      }
    }
    if (_watchedWeekends.isEmpty) {
      final fileWatches = await _localCacheService.loadWatchedWeekendsJson();
      if (fileWatches != null) {
        _parseAndPruneWatchedWeekends(fileWatches);
        notifyListeners();
      }
    }
    if (_persistedOrigin != null && _routeEstimates.isEmpty) {
      _loadPersistedRoutes(_persistedOrigin!);
    }
    await refresh(forceRefresh: false);
  }

  Future<void> _loadPersistedRoutes(TravelOrigin targetOrigin) async {
    final routes = await _postcodeTravelService.getRoutesForOrigin(
      targetOrigin,
      _hills,
      persistCache: true,
    );
    if (_persistedOrigin?.postcode == targetOrigin.postcode) {
      _routeEstimates = routes;
      notifyListeners();
    }
  }

  Future<void> refresh({bool forceRefresh = true}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final snapshot = await _hillsRepository.loadAll(
        forceRefresh: forceRefresh,
        onPartialUpdate: (partial) {
          _hills = partial.hills;
          _coverageByHill = partial.coverageByHill;
          _forecastsByHill = {
            ..._forecastsByHill,
            ...partial.forecastsByHill,
          };
          _lastUpdated = partial.fetchedAt;
          _isFromCache = partial.isFromCache;
          _isOffline = false;
          notifyListeners();
        },
      );
      _hills = snapshot.hills;
      _coverageByHill = snapshot.coverageByHill;
      _forecastsByHill = snapshot.forecastsByHill;
      _lastUpdated = snapshot.fetchedAt;
      _isFromCache = snapshot.isFromCache;
      _isOffline = false;
      await Future.wait([
        _refreshSaisReports(),
        _refreshLiftStatus(),
        _refreshMetOfficeWarnings(),
        _refreshSnowGates(),
      ]);
      await _syncNativeWidgetAndAlerts(requestPermission: false);
    } catch (e) {
      _isOffline = true;
      _errorMessage = _forecastsByHill.isEmpty
          ? 'Offline — showing hill directory & cached settings.'
          : 'Offline — showing last saved weather & mountain cache.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _refreshSaisReports() async {
    final inFlutterTest = isFlutterTestEnv;
    if (inFlutterTest && !_hasExplicitSaisService) return;
    try {
      final service = _saisService ?? SaisService();
      final reports = await service.fetchAll();
      if (reports.isNotEmpty) {
        _saisReportsByRegion = reports;
        await _localCacheService.saveSaisJson(reports, DateTime.now());
      }
    } catch (_) {
      // SAIS is strictly best-effort; never fail refresh.
    }
  }

  Future<void> _refreshLiftStatus() async {
    final inFlutterTest = isFlutterTestEnv;
    if (inFlutterTest && !_hasExplicitLiftStatusService) return;
    try {
      final service =
          _liftStatusService ?? LiftStatusService(localCache: _localCacheService);
      final feed = await service.fetchLatest();
      _liftStatusFeed = feed;
    } catch (_) {
      // Lift status is strictly best-effort; never fail refresh.
    }
  }

  Future<void> _refreshMetOfficeWarnings() async {
    final inFlutterTest = isFlutterTestEnv;
    if (inFlutterTest && !_hasExplicitMetOfficeService) return;
    try {
      final service = _metOfficeWarningsService ?? MetOfficeWarningsService();
      final warnings = await service.fetchAll();
      if (warnings.isNotEmpty) {
        _metOfficeWarningsByRegion = warnings;
      }
    } catch (_) {
      // Met Office RSS is strictly best-effort; never fail refresh.
    }
  }

  Future<void> _refreshSnowGates() async {
    final inFlutterTest = isFlutterTestEnv;
    if (inFlutterTest && !_hasExplicitSnowGateService) return;
    try {
      final service = _snowGateService ?? TrafficScotlandSnowGateService();
      final gates = await service.fetchAll();
      if (gates.isNotEmpty) {
        _snowGatesByName = gates;
      }
    } catch (_) {
      // Traffic Scotland snowgates are strictly best-effort.
    }
  }

  /// Downloads fresh 7-day multi-model forecasts + pre-caches Scotland &
  /// Pennines overview OSM map tiles so everything works in dead-zone passes.
  Future<({bool success, int tileCount})> downloadOfflinePack() async {
    _isDownloadingPack = true;
    notifyListeners();

    var forecastOk = false;
    var totalCached = 0;
    var newlyDownloaded = 0;

    try {
      final snapshot = await _hillsRepository.loadAll(forceRefresh: true);
      _hills = snapshot.hills;
      _coverageByHill = snapshot.coverageByHill;
      _forecastsByHill = snapshot.forecastsByHill;
      _lastUpdated = snapshot.fetchedAt;
      _isFromCache = snapshot.isFromCache;
      if (!snapshot.isFromCache) {
        _errorMessage = null;
      }
      forecastOk = !snapshot.isFromCache;
    } catch (_) {
      forecastOk = false;
    }

    try {
      final tileResult =
          await OfflineMapPackService.preWarmScotlandAndPenninesTiles();
      totalCached = tileResult.totalCached;
      newlyDownloaded = tileResult.newlyDownloaded;
    } catch (_) {
      totalCached = 0;
      newlyDownloaded = 0;
    }

    final didFreshDownload = forecastOk || newlyDownloaded > 0;
    if (didFreshDownload) {
      final now = DateTime.now();
      _offlinePackSavedAt = now;
      _offlinePackTileCount = totalCached;
      await _preferencesService.saveOfflinePackStatus(
        savedAt: now,
        tileCount: totalCached,
      );
    }

    await _syncNativeWidgetAndAlerts(requestPermission: false);
    _isDownloadingPack = false;
    notifyListeners();
    return (success: didFreshDownload, tileCount: totalCached);
  }

  void setFilterMode(HillFilterMode mode) {
    _filterMode = mode;
    notifyListeners();
  }

  void setSortMode(HillSortMode mode) {
    _sortMode = mode;
    notifyListeners();
  }

  /// Switches the strictly in-memory QA scenario preset without touching disk caches
  /// or syncing mock data to native home-screen widgets / background alerts.
  void setQaPreset(QaSimulationPreset preset) {
    if (_qaPreset == preset) return;
    _qaPreset = preset;
    notifyListeners();
  }

  /// Launches the first-time postcode onboarding flow strictly in memory
  /// without resetting [_qaPreset] or mutating SharedPreferences.
  void startQaFirstTimeSetup() {
    _qaForceFirstTimeSetup = true;
    notifyListeners();
  }

  /// Clears all in-memory QA overrides (weather preset + postcode/onboarding)
  /// and restores the user's real persisted state untouched.
  void exitQaMode() {
    _qaPreset = QaSimulationPreset.live;
    _qaForceFirstTimeSetup = false;
    _qaOriginOverride = null;
    _qaClearedOrigin = false;
    _qaRouteOverrides = const {};
    notifyListeners();
  }

  Future<PostcodeLookupResult> lookupPostcode(String rawPostcode) {
    return _postcodeTravelService.lookupPostcode(rawPostcode);
  }

  Future<void> completeOnboardingWithOrigin(TravelOrigin newOrigin) async {
    final inQa = _qaForceFirstTimeSetup;
    final routes = await _postcodeTravelService.getRoutesForOrigin(
      newOrigin,
      _hills,
      persistCache: !inQa,
    );
    if (inQa) {
      _qaOriginOverride = newOrigin;
      _qaRouteOverrides = routes;
      _qaClearedOrigin = false;
      _qaForceFirstTimeSetup = false;
    } else {
      _persistedOrigin = newOrigin;
      _routeEstimates = routes;
      _persistedOnboardingCompleted = true;
      await _preferencesService.saveOriginPostcode(newOrigin);
      await _preferencesService.setHasCompletedOnboarding(true);
    }
    notifyListeners();
  }

  Future<void> skipOnboarding() async {
    if (_qaForceFirstTimeSetup) {
      _qaOriginOverride = null;
      _qaRouteOverrides = const {};
      _qaClearedOrigin = true;
      _qaForceFirstTimeSetup = false;
    } else {
      _persistedOnboardingCompleted = true;
      await _preferencesService.setHasCompletedOnboarding(true);
    }
    notifyListeners();
  }

  Future<void> updateOriginPostcode(TravelOrigin newOrigin) async {
    final inQa = isSimulating;
    final routes = await _postcodeTravelService.getRoutesForOrigin(
      newOrigin,
      _hills,
      persistCache: !inQa,
    );
    if (inQa) {
      _qaOriginOverride = newOrigin;
      _qaRouteOverrides = routes;
      _qaClearedOrigin = false;
    } else {
      _persistedOrigin = newOrigin;
      _routeEstimates = routes;
      await _preferencesService.saveOriginPostcode(newOrigin);
    }
    notifyListeners();
  }

  Future<void> toggleDarkMode() async {
    _isDarkMode = !_isDarkMode;
    await _preferencesService.setDarkMode(_isDarkMode);
    notifyListeners();
  }

  Future<void> setTrailsMode(bool enabled) async {
    if (_isTrailsMode == enabled) return;
    _isTrailsMode = enabled;
    await _preferencesService.setTrailsModeEnabled(enabled);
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

  bool get quietHoursEnabled => _preferencesService.getQuietHoursEnabled();

  Future<void> setQuietHoursEnabled(bool value) async {
    await _preferencesService.setQuietHoursEnabled(value);
    notifyListeners();
    await _syncNativeWidgetAndAlerts(requestPermission: false);
  }

  TravelModePreference get travelMode =>
      TravelModePreference.fromKey(_preferencesService.getTravelMode());

  Future<void> setTravelMode(TravelModePreference mode) async {
    await _preferencesService.setTravelMode(mode.key);
    notifyListeners();
  }

  bool get globalAlertsEnabled => _preferencesService.getGlobalAlertsEnabled();

  Future<void> setGlobalAlertsEnabled(bool value) async {
    await _preferencesService.setGlobalAlertsEnabled(value);
    notifyListeners();
    await _syncNativeWidgetAndAlerts(requestPermission: value);
  }

  int get defaultMinSnowCm => _preferencesService.getDefaultMinSnowCm();

  Future<void> setDefaultMinSnowCm(int cm) async {
    await _preferencesService.setDefaultMinSnowCm(cm);
    notifyListeners();
  }

  int get defaultMaxGustMph => _preferencesService.getDefaultMaxGustMph();

  Future<void> setDefaultMaxGustMph(int mph) async {
    await _preferencesService.setDefaultMaxGustMph(mph);
    notifyListeners();
  }

  List<WatchedWeekend> get watchedWeekends =>
      List.unmodifiable(_watchedWeekends);

  bool isWatchingWeekend(String hillId, String weekendStartIso) {
    final key = '${hillId}_$weekendStartIso';
    return _watchedWeekends.any((w) => w.key == key);
  }

  Future<void> toggleWatchWeekend(TripResortEvaluation evaluation) async {
    final key = '${evaluation.hill.id}_${evaluation.window.weekendStartIso}';
    final existingIdx = _watchedWeekends.indexWhere((w) => w.key == key);
    if (existingIdx >= 0) {
      _watchedWeekends = List<WatchedWeekend>.from(_watchedWeekends)
        ..removeAt(existingIdx);
    } else {
      final watch = WatchedWeekend(
        hillId: evaluation.hill.id,
        hillName: evaluation.hill.name,
        weekendStartIso: evaluation.window.weekendStartIso,
        weekendEndIso: evaluation.window.weekendEndIso,
        snapshotVerdict: evaluation.verdict.name,
        snapshotTotalSnowCm: evaluation.totalSnowCm,
        snapshotPeakDaytimeGustMph: evaluation.peakDaytimeGustMph,
        createdAtMs: DateTime.now().millisecondsSinceEpoch,
      );
      _watchedWeekends = [..._watchedWeekends, watch];
    }
    await _persistWatchedWeekends();
    notifyListeners();
    await _syncNativeWidgetAndAlerts(
      requestPermission: existingIdx < 0,
    );
  }

  Future<void> unwatchWeekend(String key) async {
    _watchedWeekends =
        _watchedWeekends.where((w) => w.key != key).toList();
    await _persistWatchedWeekends();
    notifyListeners();
    await _syncNativeWidgetAndAlerts(requestPermission: false);
  }

  void _loadPersistedWatchedWeekends() {
    final raw = _preferencesService.getWatchedWeekendsJson();
    if (raw != null && raw.isNotEmpty) {
      _parseAndPruneWatchedWeekends(raw);
    }
  }

  void _parseAndPruneWatchedWeekends(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List<dynamic>) return;
      final now = DateTime.now();
      _watchedWeekends = decoded
          .whereType<Map<String, dynamic>>()
          .map(WatchedWeekend.fromJson)
          .whereType<WatchedWeekend>()
          .where((w) => !w.isExpired(now))
          .toList();
    } catch (_) {}
  }

  Future<void> _persistWatchedWeekends() async {
    final raw = jsonEncode(_watchedWeekends.map((w) => w.toJson()).toList());
    await _preferencesService.saveWatchedWeekendsJson(raw);
    await _localCacheService.saveWatchedWeekendsJson(raw);
  }

  CustomHillAlertRule getCustomAlertRule(String hillId) =>
      _preferencesService.getCustomAlertRule(hillId);

  Future<void> updateCustomAlertRule(
    String hillId,
    CustomHillAlertRule rule,
  ) async {
    await _preferencesService.setCustomAlertRule(hillId, rule);
    notifyListeners();
    await _syncNativeWidgetAndAlerts(requestPermission: rule.enabled);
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
    if (kIsWeb || isSimulating) return;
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
      getCustomRule: _preferencesService.getCustomAlertRule,
      getLiftsOpen: (id) =>
          liveLiftStatusFor(id)?.liftsOpen ?? _coverageByHill[id]?.liftsOpen ?? -1,
      getModelSnowDepthCm: (id) => _forecastsByHill[id]?.modelSnowDepthCm,
      watchedWeekends: _watchedWeekends,
      globalAlertsEnabled: globalAlertsEnabled,
      quietHoursEnabled: quietHoursEnabled,
      requestPermission: requestPermission,
    );
  }

  HillSummaryItem? getHillSummary(String hillId) {
    final hill = HillsCatalog.findById(hillId);
    if (hill == null) return null;
    return _buildSummary(hill);
  }

  Future<void> reorderVisibleHills(
    int oldIndex,
    int newIndex, {
    bool adjustForRemoval = true,
  }) async {
    final visible = filteredAndSortedHills.map((e) => e.hill.id).toList();
    if (oldIndex < 0 ||
        oldIndex >= visible.length ||
        newIndex < 0 ||
        newIndex > visible.length) {
      return;
    }
    var targetIndex = newIndex;
    if (adjustForRemoval && oldIndex < targetIndex) {
      targetIndex -= 1;
    }
    if (targetIndex >= visible.length) {
      targetIndex = visible.length - 1;
    }
    final moved = visible.removeAt(oldIndex);
    visible.insert(targetIndex, moved);

    final baseOrder = _customHillOrder.isNotEmpty
        ? List<String>.from(_customHillOrder)
        : _hills.map((h) => h.id).toList();
    for (final id in _hills.map((h) => h.id)) {
      if (!baseOrder.contains(id)) {
        baseOrder.add(id);
      }
    }
    final visibleSet = visible.toSet();
    var visibleCursor = 0;
    final updated = <String>[];
    for (final id in baseOrder) {
      if (visibleSet.contains(id)) {
        updated.add(visible[visibleCursor++]);
      } else {
        updated.add(id);
      }
    }
    _customHillOrder = updated;
    await _preferencesService.setCustomHillOrder(_customHillOrder);
    notifyListeners();
  }

  List<HillSummaryItem> get filteredAndSortedHills {
    final filtered = _hills.where((hill) {
      switch (_filterMode) {
        case HillFilterMode.resorts:
          return hill.category == HillCategory.scottishBig5;
        case HillFilterMode.clubHills:
          return hill.category == HillCategory.clubHills;
        case HillFilterMode.drySlopes:
          return hill.category == HillCategory.drySlopes;
      }
    }).map(_buildSummary).toList();

    if (_sortMode == HillSortMode.customOrder) {
      final orderMap = <String, int>{
        for (var i = 0; i < _customHillOrder.length; i++) _customHillOrder[i]: i,
      };
      final catalogOrder = <String, int>{
        for (var i = 0; i < _hills.length; i++) _hills[i].id: i,
      };
      filtered.sort((a, b) {
        final idxA = orderMap[a.hill.id];
        final idxB = orderMap[b.hill.id];
        if (idxA != null && idxB != null) return idxA.compareTo(idxB);
        if (idxA != null) return -1;
        if (idxB != null) return 1;
        return (catalogOrder[a.hill.id] ?? 0)
            .compareTo(catalogOrder[b.hill.id] ?? 0);
      });
      return filtered;
    }

    filtered.sort((a, b) {
      // Pin to Top: starred hills always float to the top of their current tab.
      if (a.isFavourite != b.isFavourite) {
        return a.isFavourite ? -1 : 1;
      }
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
        case HillSortMode.shortestDrive:
          final minsA = routeEstimateFor(a.hill.id)?.durationMinutes ??
              ((a.assessment.distanceMiles ?? 999999) * 2);
          final minsB = routeEstimateFor(b.hill.id)?.durationMinutes ??
              ((b.assessment.distanceMiles ?? 999999) * 2);
          return minsA.compareTo(minsB);
        case HillSortMode.lowestWind:
          final windA = a.forecast?.slopesCurrent.gustMph ??
              a.forecast?.slopesCurrent.windMph ??
              999.0;
          final windB = b.forecast?.slopesCurrent.gustMph ??
              b.forecast?.slopesCurrent.windMph ??
              999.0;
          return windA.compareTo(windB);
        case HillSortMode.openLifts:
          final liftsA =
              liveLiftStatusFor(a.hill.id)?.liftsOpen ?? a.coverage.liftsOpen;
          final liftsB =
              liveLiftStatusFor(b.hill.id)?.liftsOpen ?? b.coverage.liftsOpen;
          final cmp = liftsB.compareTo(liftsA);
          if (cmp != 0) return cmp;
          final snowB = b.forecast?.consensus72hSnowCm ?? 0.0;
          final snowA = a.forecast?.consensus72hSnowCm ?? 0.0;
          return snowB.compareTo(snowA);
        case HillSortMode.customOrder:
          return 0;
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
    final resolved = _resolveHillData(hill);
    final coverage = resolved.coverage;
    final forecast = resolved.forecast;
    final assessment = SendItCalculator.evaluate(
      hill: hill,
      coverage: coverage,
      forecast: forecast,
      origin: origin,
      routeEstimate: routeEstimateFor(hill.id),
    );
    return HillSummaryItem(
      hill: hill,
      coverage: coverage,
      forecast: forecast,
      assessment: assessment,
      isFavourite: _favouriteIds.contains(hill.id),
    );
  }

  ({HillCoverage coverage, HillForecast? forecast}) _resolveHillData(
    SkiHill hill,
  ) {
    final liveCoverage = _coverageByHill[hill.id] ??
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
    final liveForecast = _forecastsByHill[hill.id];

    switch (_qaPreset) {
      case QaSimulationPreset.live:
        var effectiveCoverage = liveCoverage;
        final liveLift = liveLiftStatusFor(hill.id);
        final resolvedGate = _resolveLiveRoadGate(hill.id, liveLift);
        if (liveLift != null || resolvedGate != null) {
          final opStatus = liveLift == null
              ? effectiveCoverage.operationStatus
              : (liveLift.isWindHold
                  ? LiftOperationStatus.windHold
                  : (liveLift.isClosed
                      ? LiftOperationStatus.closed
                      : (liveLift.liftsOpen >= liveLift.liftsTotal
                          ? LiftOperationStatus.open
                          : LiftOperationStatus.partial)));
          effectiveCoverage = HillCoverage(
            hillId: effectiveCoverage.hillId,
            operationStatus: opStatus,
            liftsOpen: liveLift?.liftsOpen ?? effectiveCoverage.liftsOpen,
            liftsTotal: liveLift?.liftsTotal ?? effectiveCoverage.liftsTotal,
            runsOpen: liveLift?.runsOpen ?? effectiveCoverage.runsOpen,
            runsTotal: effectiveCoverage.runsTotal,
            baseDepthCm: effectiveCoverage.baseDepthCm,
            upperDepthCm: effectiveCoverage.upperDepthCm,
            surfaceSummary: effectiveCoverage.surfaceSummary,
            reporterNote: (liveLift?.effectiveOpsNote.isNotEmpty ?? false)
                ? liveLift!.effectiveOpsNote
                : effectiveCoverage.reporterNote,
            roadStatus: resolvedGate ?? effectiveCoverage.roadStatus,
            roadNote: (liveLift?.roadGates.isNotEmpty ?? false)
                ? liveLift!.roadGates.join(' • ')
                : effectiveCoverage.roadNote,
            updatedAt: liveLift?.fetchedAt ?? effectiveCoverage.updatedAt,
            isSeedData: liveLift == null && effectiveCoverage.isSeedData,
            freshness: liveLift == null
                ? effectiveCoverage.freshness
                : (liveLift.staleWarning
                    ? ScrapeFreshness.stale
                    : ScrapeFreshness.fresh),
            reportUpdatedAt: liveLift?.fetchedAt ?? effectiveCoverage.reportUpdatedAt,
          );
        }
        return (coverage: effectiveCoverage, forecast: liveForecast);
      case QaSimulationPreset.bigSnowDump:
        return _simulateBigSnowDump(hill, liveCoverage);
      case QaSimulationPreset.stormLockout:
        return _simulateStormLockout(hill, liveCoverage);
      case QaSimulationPreset.brokenTelemetry:
        return _simulateBrokenTelemetry(hill, liveCoverage);
    }
  }

  RoadGateStatus? _resolveLiveRoadGate(
    String hillId,
    ResortLiftStatus? liveLift,
  ) {
    if (_snowGatesByName.isNotEmpty) {
      final direct = TrafficScotlandSnowGateService.resolveRoadStatusForHill(
        hillId,
        _snowGatesByName,
      );
      if (direct != RoadGateStatus.unknown) return direct;
    }
    final feedGates = _liftStatusFeed?.snowGates;
    if (feedGates != null && feedGates.isNotEmpty) {
      final fromFeed = TrafficScotlandSnowGateService.resolveRoadStatusForHill(
        hillId,
        feedGates,
      );
      if (fromFeed != RoadGateStatus.unknown) return fromFeed;
    }
    if (liveLift?.roadGateStatus != null &&
        liveLift!.roadGateStatus != RoadGateStatus.unknown) {
      return liveLift.roadGateStatus;
    }
    return null;
  }

  ({HillCoverage coverage, HillForecast? forecast}) _simulateBigSnowDump(
    SkiHill hill,
    HillCoverage fallbackCoverage,
  ) {
    final now = DateTime.now();
    if (hill.category == HillCategory.drySlopes) {
      return (
        coverage: fallbackCoverage,
        forecast: _buildSimulatedForecast(
          hillId: hill.id,
          now: now,
          snow72hCm: 2.0,
          baseTempC: 2.0,
          summitTempC: 1.0,
          baseGustMph: 14.0,
          summitGustMph: 18.0,
          freezingLevelM: 450.0,
          visibility: SummitVisibility.good,
        ),
      );
    }

    switch (hill.id) {
      case 'glenshee':
        return (
          coverage: HillCoverage(
            hillId: hill.id,
            operationStatus: LiftOperationStatus.open,
            liftsOpen: 20,
            liftsTotal: hill.totalLifts,
            runsOpen: 32,
            runsTotal: hill.totalRuns,
            baseDepthCm: 45,
            upperDepthCm: 85,
            surfaceSummary: 'SIMULATED: Fresh packed powder across all 4 valleys.',
            reporterNote: 'QA Simulator preset: Big Snow Dump.',
            roadStatus: RoadGateStatus.open,
            roadNote: 'A93 ploughed and open.',
            updatedAt: now,
            isSeedData: false,
            freshness: ScrapeFreshness.fresh,
            reportUpdatedAt: now.subtract(const Duration(minutes: 25)),
          ),
          forecast: _buildSimulatedForecast(
            hillId: hill.id,
            now: now,
            snow72hCm: 24.0,
            baseTempC: -2.0,
            summitTempC: -6.0,
            baseGustMph: 12.0,
            summitGustMph: 18.0,
            freezingLevelM: 450.0,
            visibility: SummitVisibility.good,
          ),
        );
      case 'cairngorm':
        return (
          coverage: HillCoverage(
            hillId: hill.id,
            operationStatus: LiftOperationStatus.unverified,
            liftsOpen: 0,
            liftsTotal: hill.totalLifts,
            runsOpen: 0,
            runsTotal: hill.totalRuns,
            baseDepthCm: 35,
            upperDepthCm: 70,
            surfaceSummary: 'SIMULATED: Heavy overnight dump — awaiting morning report.',
            reporterNote: 'QA Simulator preset: Big Snow Dump.',
            roadStatus: RoadGateStatus.open,
            roadNote: 'Ski road open.',
            updatedAt: now,
            isSeedData: false,
            freshness: ScrapeFreshness.awaitingUpdate,
          ),
          forecast: _buildSimulatedForecast(
            hillId: hill.id,
            now: now,
            snow72hCm: 18.0,
            baseTempC: -2.0,
            summitTempC: -7.0,
            baseGustMph: 14.0,
            summitGustMph: 24.0,
            freezingLevelM: 480.0,
            visibility: SummitVisibility.patchy,
          ),
        );
      case 'glencoe':
        return (
          coverage: HillCoverage(
            hillId: hill.id,
            operationStatus: LiftOperationStatus.partial,
            liftsOpen: 4,
            liftsTotal: hill.totalLifts,
            runsOpen: 10,
            runsTotal: hill.totalRuns,
            baseDepthCm: 30,
            upperDepthCm: 65,
            surfaceSummary: 'SIMULATED: Upper summit exposed; sheltered lower runs open.',
            reporterNote: 'QA Simulator preset: Big Snow Dump.',
            roadStatus: RoadGateStatus.open,
            roadNote: 'A82 passable with winter tyres.',
            updatedAt: now,
            isSeedData: false,
            freshness: ScrapeFreshness.fresh,
            reportUpdatedAt: now.subtract(const Duration(minutes: 20)),
          ),
          forecast: _buildSimulatedForecast(
            hillId: hill.id,
            now: now,
            snow72hCm: 12.0,
            baseTempC: 0.0,
            summitTempC: -5.0,
            baseGustMph: 28.0,
            summitGustMph: 50.0,
            freezingLevelM: 520.0,
            visibility: SummitVisibility.poor,
            past7dSnowfallCm: 14.0,
            past7dThawHours: 22,
            daysSinceLastSnow: 1,
          ),
        );
      default:
        final isClub = hill.category == HillCategory.clubHills;
        return (
          coverage: HillCoverage(
            hillId: hill.id,
            operationStatus:
                isClub ? LiftOperationStatus.unverified : LiftOperationStatus.partial,
            liftsOpen: isClub ? 0 : (hill.totalLifts ~/ 2),
            liftsTotal: hill.totalLifts,
            runsOpen: isClub ? 0 : (hill.totalRuns ~/ 2),
            runsTotal: hill.totalRuns,
            baseDepthCm: 25,
            upperDepthCm: 50,
            surfaceSummary: 'SIMULATED: Fresh snow accumulation.',
            reporterNote: 'QA Simulator preset: Big Snow Dump.',
            roadStatus: isClub ? RoadGateStatus.caution : RoadGateStatus.open,
            roadNote: 'Check winter conditions.',
            updatedAt: now,
            isSeedData: false,
            freshness:
                isClub ? ScrapeFreshness.manualLinkOnly : ScrapeFreshness.fresh,
          ),
          forecast: _buildSimulatedForecast(
            hillId: hill.id,
            now: now,
            snow72hCm: 14.0,
            baseTempC: -1.0,
            summitTempC: -5.0,
            baseGustMph: 16.0,
            summitGustMph: 26.0,
            freezingLevelM: 500.0,
            visibility: SummitVisibility.good,
          ),
        );
    }
  }

  ({HillCoverage coverage, HillForecast? forecast}) _simulateStormLockout(
    SkiHill hill,
    HillCoverage fallbackCoverage,
  ) {
    final now = DateTime.now();
    if (hill.category == HillCategory.drySlopes) {
      return (
        coverage: fallbackCoverage,
        forecast: _buildSimulatedForecast(
          hillId: hill.id,
          now: now,
          snow72hCm: 4.0,
          baseTempC: 1.0,
          summitTempC: 0.0,
          baseGustMph: 42.0,
          summitGustMph: 58.0,
          freezingLevelM: 350.0,
          visibility: SummitVisibility.poor,
        ),
      );
    }

    switch (hill.id) {
      case 'glenshee':
        return (
          coverage: HillCoverage(
            hillId: hill.id,
            operationStatus: LiftOperationStatus.open,
            liftsOpen: 22,
            liftsTotal: hill.totalLifts,
            runsOpen: 36,
            runsTotal: hill.totalRuns,
            baseDepthCm: 55,
            upperDepthCm: 95,
            surfaceSummary: 'SIMULATED: Lifts ready, A93 snow gates closed by drifting.',
            reporterNote: 'QA Simulator preset: Storm Lockout.',
            roadStatus: RoadGateStatus.closed,
            roadNote: 'A93 Spittal & Braemar snow gates CLOSED.',
            updatedAt: now,
            isSeedData: false,
            freshness: ScrapeFreshness.fresh,
            reportUpdatedAt: now.subtract(const Duration(minutes: 15)),
          ),
          forecast: _buildSimulatedForecast(
            hillId: hill.id,
            now: now,
            snow72hCm: 16.0,
            baseTempC: -2.0,
            summitTempC: -6.0,
            baseGustMph: 14.0,
            summitGustMph: 22.0,
            freezingLevelM: 450.0,
            visibility: SummitVisibility.patchy,
          ),
        );
      case 'lecht':
        return (
          coverage: HillCoverage(
            hillId: hill.id,
            operationStatus: LiftOperationStatus.partial,
            liftsOpen: 6,
            liftsTotal: hill.totalLifts,
            runsOpen: 9,
            runsTotal: hill.totalRuns,
            baseDepthCm: 40,
            upperDepthCm: 65,
            surfaceSummary: 'SIMULATED: Blowing snow — lower surface tows operating.',
            reporterNote: 'QA Simulator preset: Storm Lockout.',
            roadStatus: RoadGateStatus.caution,
            roadNote: 'A939 open with heavy winter caution.',
            updatedAt: now,
            isSeedData: false,
            freshness: ScrapeFreshness.fresh,
          ),
          forecast: _buildSimulatedForecast(
            hillId: hill.id,
            now: now,
            snow72hCm: 15.0,
            baseTempC: -3.0,
            summitTempC: -6.0,
            baseGustMph: 26.0,
            summitGustMph: 40.0,
            freezingLevelM: 420.0,
            visibility: SummitVisibility.poor,
          ),
        );
      case 'cairngorm':
        return (
          coverage: HillCoverage(
            hillId: hill.id,
            operationStatus: LiftOperationStatus.windHold,
            liftsOpen: 0,
            liftsTotal: hill.totalLifts,
            runsOpen: 0,
            runsTotal: hill.totalRuns,
            baseDepthCm: 45,
            upperDepthCm: 80,
            surfaceSummary: 'SIMULATED: Storm-force gusts — lifts on wind hold.',
            reporterNote: 'QA Simulator preset: Storm Lockout.',
            roadStatus: RoadGateStatus.unknown,
            roadNote: 'Verify Glenmore gate before travel.',
            updatedAt: now,
            isSeedData: false,
            freshness: ScrapeFreshness.fresh,
          ),
          forecast: _buildSimulatedForecast(
            hillId: hill.id,
            now: now,
            snow72hCm: 20.0,
            baseTempC: -3.0,
            summitTempC: -8.0,
            baseGustMph: 42.0,
            summitGustMph: 64.0,
            freezingLevelM: 400.0,
            visibility: SummitVisibility.poor,
          ),
        );
      default:
        return (
          coverage: HillCoverage(
            hillId: hill.id,
            operationStatus: LiftOperationStatus.closed,
            liftsOpen: 0,
            liftsTotal: hill.totalLifts,
            runsOpen: 0,
            runsTotal: hill.totalRuns,
            baseDepthCm: 20,
            upperDepthCm: 40,
            surfaceSummary: 'SIMULATED: Severe gale lockout.',
            reporterNote: 'QA Simulator preset: Storm Lockout.',
            roadStatus: RoadGateStatus.closed,
            roadNote: 'Pass closed due to severe drifting.',
            updatedAt: now,
            isSeedData: false,
            freshness: ScrapeFreshness.fresh,
          ),
          forecast: _buildSimulatedForecast(
            hillId: hill.id,
            now: now,
            snow72hCm: 10.0,
            baseTempC: -1.0,
            summitTempC: -5.0,
            baseGustMph: 38.0,
            summitGustMph: 58.0,
            freezingLevelM: 450.0,
            visibility: SummitVisibility.poor,
          ),
        );
    }
  }

  ({HillCoverage coverage, HillForecast? forecast}) _simulateBrokenTelemetry(
    SkiHill hill,
    HillCoverage fallbackCoverage,
  ) {
    final now = DateTime.now();
    final fiveHoursAgo = now.subtract(const Duration(hours: 5));
    if (hill.category == HillCategory.drySlopes) {
      return (coverage: fallbackCoverage, forecast: null);
    }

    final useStale = hill.id == 'glenshee' ||
        hill.id == 'cairngorm' ||
        hill.id == 'lecht';
    final hasNullTelemetryForecast =
        hill.id == 'glenshee' || hill.id == 'cairngorm';

    return (
      coverage: HillCoverage(
        hillId: hill.id,
        operationStatus: LiftOperationStatus.unknown,
        liftsOpen: 0,
        liftsTotal: hill.totalLifts,
        runsOpen: 0,
        runsTotal: hill.totalRuns,
        baseDepthCm: 0,
        upperDepthCm: 0,
        surfaceSummary: 'SIMULATED: Telemetry feed stale or unreachable.',
        reporterNote: 'QA Simulator preset: Broken Telemetry.',
        roadStatus:
            hill.id == 'cairngorm' ? RoadGateStatus.open : RoadGateStatus.unknown,
        roadNote: 'Verify road gate manually.',
        updatedAt: fiveHoursAgo,
        isSeedData: false,
        freshness: useStale ? ScrapeFreshness.stale : ScrapeFreshness.unavailable,
        reportUpdatedAt: fiveHoursAgo,
      ),
      forecast: hasNullTelemetryForecast
          ? _buildNullTelemetryForecast(hillId: hill.id, now: now)
          : null,
    );
  }

  static HillForecast _buildSimulatedForecast({
    required String hillId,
    required DateTime now,
    required double snow72hCm,
    required double baseTempC,
    required double summitTempC,
    required double baseGustMph,
    required double summitGustMph,
    required double freezingLevelM,
    required SummitVisibility visibility,
    double? past7dSnowfallCm,
    int? past7dThawHours,
    int? daysSinceLastSnow,
  }) {
    final dailyPerDay = snow72hCm / 3.0;
    List<double> makeDaily(double factor) => [
          dailyPerDay * factor,
          dailyPerDay * factor,
          dailyPerDay * factor,
          1.5 * factor,
          1.0 * factor,
          0.0,
          0.0,
        ];

    ModelSnowTotals makeModel(String id, String label, double factor) {
      final d = makeDaily(factor);
      return ModelSnowTotals(
        modelId: id,
        modelLabel: label,
        next24hCm: d[0],
        next72hCm: d[0] + d[1] + d[2],
        next7dCm: d.fold<double>(0, (a, b) => a + b),
        dailyCm: d,
      );
    }

    final ukmo = makeModel('ukmo', 'UK Met Office', 1.05);
    final ecmwf = makeModel('ecmwf', 'ECMWF', 1.0);
    final gfs = makeModel('gfs', 'NOAA GFS', 0.95);

    final startDay = DateTime(now.year, now.month, now.day);
    final daily14 = List<DailyMountainSummary>.generate(14, (i) {
      final calmFuture = i == 2;
      final dayVis = calmFuture ? SummitVisibility.good : visibility;
      final dayLight = switch (dayVis) {
        SummitVisibility.good => MountainLightState.bluebird,
        SummitVisibility.patchy => MountainLightState.brightBroken,
        SummitVisibility.poor => MountainLightState.clagWhiteout,
        SummitVisibility.unknown => MountainLightState.flatLight,
      };
      return DailyMountainSummary(
        date: startDay.add(Duration(days: i)),
        ukmoSnowCm: i < 7 ? ukmo.dailyCm[i] : 0.0,
        ecmwfSnowCm: i < 7 ? ecmwf.dailyCm[i] : 1.0,
        gfsSnowCm: i < 7 ? gfs.dailyCm[i] : 1.0,
        minSummitTempC: summitTempC - (calmFuture ? 1.0 : 0.0),
        minMidTempC: ((baseTempC + summitTempC) / 2.0) - (calmFuture ? 1.0 : 0.0),
        maxSummitGustMph: calmFuture ? 16.0 : summitGustMph,
        maxMidGustMph: calmFuture ? 14.0 : (summitGustMph * 0.85),
        dominantWindDirectionDeg: hillId == 'cairngorm' ? 270.0 : 225.0,
        minFreezingLevelM: freezingLevelM,
        daylightFreezingLevelM: freezingLevelM,
        visibility: dayVis,
        lightState: dayLight,
        dominantWeatherCode: calmFuture ? 1 : (snow72hCm >= 5.0 ? 75 : 2),
        amPeakGustMph: calmFuture ? 16.0 : summitGustMph,
        pmPeakGustMph: calmFuture ? 14.0 : (summitGustMph - 3).clamp(5.0, 95.0),
        isExtendedOutlook: i >= 7,
      );
    });
    final daily = daily14.sublist(0, 7);

    final resolvedPastSnow = past7dSnowfallCm ?? (snow72hCm * 1.15);
    final resolvedThawHrs = past7dThawHours ?? (summitTempC > 0 ? 28 : 4);
    final resolvedDaysSince =
        daysSinceLastSnow ?? (resolvedPastSnow >= 2.0 ? 0 : null);
    final trend = RecentSnowTrend(
      past7dSnowfallCm: resolvedPastSnow,
      past7dThawHours: resolvedThawHrs,
      daysSinceLastSnow: resolvedDaysSince,
      surfaceHint: RecentSnowTrend.classifySurfaceHint(
        past7dSnowfallCm: resolvedPastSnow,
        past7dThawHours: resolvedThawHrs,
        currentTempC: summitTempC,
      ),
    );

    final baseHour = DateTime(now.year, now.month, now.day, now.hour);
    final windDir = hillId == 'cairngorm' ? 270.0 : 225.0;
    final next14dHourly = List<HourlyForecastPoint>.generate(336, (h) {
      final coolingOffset = snow72hCm >= 5.0
          ? -((h % 24) / 24.0) * 2.2
          : (h % 24 <= 12
              ? ((h % 24) / 12.0) * 0.4
              : ((24 - (h % 24)) / 12.0) * 0.4);
      final gustWave = ((h % 6) - 2.5) * 1.6;
      final snowPulse = snow72hCm > 0 && (h % 24) >= 2 && (h % 24) <= 14
          ? (dailyPerDay / 13.0)
          : 0.0;
      return HourlyForecastPoint(
        time: baseHour.add(Duration(hours: h)),
        baseTempC: baseTempC + coolingOffset,
        summitTempC: summitTempC + coolingOffset,
        midTempC: ((baseTempC + summitTempC) / 2.0) + coolingOffset,
        midFeelsLikeC: ((baseTempC + summitTempC) / 2.0) + coolingOffset - 4.5,
        midGustMph: ((summitGustMph * 0.85) + gustWave).clamp(5.0, 95.0),
        midWindMph: ((summitGustMph * 0.55) + gustWave * 0.6).clamp(3.0, 70.0),
        midWindDirectionDeg: (windDir + ((h % 3) - 1) * 10.0) % 360.0,
        freezingLevelM:
            (freezingLevelM + coolingOffset * 110.0).clamp(150.0, 2800.0),
        summitGustMph: (summitGustMph + gustWave).clamp(5.0, 95.0),
        snowfallCm: snowPulse,
        weatherCode: snow72hCm >= 5.0 ? 75 : (snow72hCm > 0 ? 71 : 2),
        windDirectionDeg: (windDir + ((h % 3) - 1) * 10.0) % 360.0,
        ukmoSnowCm: h < 144 ? snowPulse * 1.05 : null,
        ecmwfSnowCm: snowPulse,
        gfsSnowCm: snowPulse * 0.95,
        visibilityM: visibility == SummitVisibility.good ? 18000.0 : 3500.0,
        cloudCoverLowPct: visibility == SummitVisibility.good ? 15.0 : 60.0,
        directRadiationWm2: visibility == SummitVisibility.good ? 260.0 : 45.0,
        diffuseRadiationWm2: visibility == SummitVisibility.good ? 60.0 : 120.0,
        sunshineDurationSec: visibility == SummitVisibility.good ? 3000.0 : 600.0,
      );
    });
    final next7dHourly = next14dHourly.sublist(0, 168);
    final next24Hours = next14dHourly.sublist(0, 24);

    final midTempC = (baseTempC + summitTempC) / 2.0;
    final midGustMph = (baseGustMph + summitGustMph) / 2.0;

    return HillForecast(
      hillId: hillId,
      fetchedAt: now,
      baseCurrent: ElevationWeatherSnapshot(
        tempC: baseTempC,
        feelsLikeC: baseTempC - 3.0,
        windMph: baseGustMph * 0.65,
        gustMph: baseGustMph,
        weatherCode: 73,
        windDirectionDeg: windDir,
        visibilityM: visibility == SummitVisibility.good ? 15000.0 : 2500.0,
        cloudCoverLowPct: visibility == SummitVisibility.good ? 20.0 : 70.0,
        cloudCoverPct: visibility == SummitVisibility.good ? 25.0 : 80.0,
        directRadiationWm2: visibility == SummitVisibility.good ? 240.0 : 35.0,
        diffuseRadiationWm2: visibility == SummitVisibility.good ? 70.0 : 110.0,
        sunshineDurationSec: visibility == SummitVisibility.good ? 2700.0 : 400.0,
      ),
      midCurrent: ElevationWeatherSnapshot(
        tempC: midTempC,
        feelsLikeC: midTempC - 4.5,
        windMph: midGustMph * 0.65,
        gustMph: midGustMph,
        weatherCode: 75,
        windDirectionDeg: windDir,
        visibilityM: visibility == SummitVisibility.good ? 18000.0 : 3500.0,
        cloudCoverLowPct: visibility == SummitVisibility.good ? 15.0 : 55.0,
        cloudCoverPct: visibility == SummitVisibility.good ? 20.0 : 60.0,
        visibilityTier: visibility,
        directRadiationWm2: visibility == SummitVisibility.good ? 270.0 : 90.0,
        diffuseRadiationWm2: visibility == SummitVisibility.good ? 60.0 : 110.0,
        sunshineDurationSec: visibility == SummitVisibility.good ? 3000.0 : 1000.0,
        lightState: switch (visibility) {
          SummitVisibility.good => MountainLightState.bluebird,
          SummitVisibility.patchy => MountainLightState.brightBroken,
          SummitVisibility.poor => MountainLightState.clagWhiteout,
          SummitVisibility.unknown => MountainLightState.flatLight,
        },
      ),
      summitCurrent: ElevationWeatherSnapshot(
        tempC: summitTempC,
        feelsLikeC: summitTempC - 6.0,
        windMph: summitGustMph * 0.65,
        gustMph: summitGustMph,
        weatherCode: 75,
        windDirectionDeg: windDir,
        visibilityM: switch (visibility) {
          SummitVisibility.good => 18000.0,
          SummitVisibility.patchy => 3500.0,
          SummitVisibility.poor => 600.0,
          SummitVisibility.unknown => null,
        },
        cloudCoverLowPct: switch (visibility) {
          SummitVisibility.good => 15.0,
          SummitVisibility.patchy => 55.0,
          SummitVisibility.poor => 90.0,
          SummitVisibility.unknown => null,
        },
        cloudCoverPct: switch (visibility) {
          SummitVisibility.good => 20.0,
          SummitVisibility.patchy => 60.0,
          SummitVisibility.poor => 95.0,
          SummitVisibility.unknown => null,
        },
        visibilityTier: visibility,
        directRadiationWm2: switch (visibility) {
          SummitVisibility.good => 280.0,
          SummitVisibility.patchy => 95.0,
          SummitVisibility.poor => 15.0,
          SummitVisibility.unknown => null,
        },
        diffuseRadiationWm2: switch (visibility) {
          SummitVisibility.good => 60.0,
          SummitVisibility.patchy => 110.0,
          SummitVisibility.poor => 85.0,
          SummitVisibility.unknown => null,
        },
        sunshineDurationSec: switch (visibility) {
          SummitVisibility.good => 3200.0,
          SummitVisibility.patchy => 1200.0,
          SummitVisibility.poor => 0.0,
          SummitVisibility.unknown => null,
        },
        lightState: switch (visibility) {
          SummitVisibility.good => MountainLightState.bluebird,
          SummitVisibility.patchy => MountainLightState.brightBroken,
          SummitVisibility.poor => MountainLightState.clagWhiteout,
          SummitVisibility.unknown => MountainLightState.flatLight,
        },
      ),
      currentFreezingLevelM: freezingLevelM,
      modelSnowDepthCm: 40.0,
      baseSnowDepthCm: 18.0,
      summitSnowDepthCm: 62.0,
      models: [ukmo, ecmwf, gfs],
      daily: daily,
      daily14: daily14,
      next24Hours: next24Hours,
      next7dHourly: next7dHourly,
      next14dHourly: next14dHourly,
      recentSnowTrend: trend,
      past48h: Past48hSummary(
        snowfallCm: snow72hCm * 0.5,
        thawHours: summitTempC > 0 ? 12 : 0,
        minSummitTempC: summitTempC - 2.0,
        maxSummitTempC: summitTempC + 1.0,
        hadRainOrSleet: false,
      ),
      hasPrecipNext24h: snow72hCm > 0,
    );
  }

  static HillForecast _buildNullTelemetryForecast({
    required String hillId,
    required DateTime now,
  }) {
    const emptySnap = ElevationWeatherSnapshot(
      tempC: null,
      feelsLikeC: null,
      windMph: null,
      gustMph: null,
      weatherCode: null,
      visibilityTier: SummitVisibility.unknown,
    );
    const zeroModels = [
      ModelSnowTotals(
        modelId: 'ukmo',
        modelLabel: 'UK Met Office',
        next24hCm: 0,
        next72hCm: 0,
        next7dCm: 0,
        dailyCm: [0, 0, 0, 0, 0, 0, 0],
      ),
      ModelSnowTotals(
        modelId: 'ecmwf',
        modelLabel: 'ECMWF',
        next24hCm: 0,
        next72hCm: 0,
        next7dCm: 0,
        dailyCm: [0, 0, 0, 0, 0, 0, 0],
      ),
      ModelSnowTotals(
        modelId: 'gfs',
        modelLabel: 'NOAA GFS',
        next24hCm: 0,
        next72hCm: 0,
        next7dCm: 0,
        dailyCm: [0, 0, 0, 0, 0, 0, 0],
      ),
    ];
    final startDay = DateTime(now.year, now.month, now.day);
    final daily = List<DailyMountainSummary>.generate(
      7,
      (i) => DailyMountainSummary(
        date: startDay.add(Duration(days: i)),
        ukmoSnowCm: 0,
        ecmwfSnowCm: 0,
        gfsSnowCm: 0,
        minSummitTempC: null,
        maxSummitGustMph: null,
        minFreezingLevelM: null,
        visibility: SummitVisibility.unknown,
      ),
    );
    return HillForecast(
      hillId: hillId,
      fetchedAt: now,
      baseCurrent: emptySnap,
      summitCurrent: emptySnap,
      currentFreezingLevelM: null,
      modelSnowDepthCm: null,
      models: zeroModels,
      daily: daily,
      recentSnowTrend: const RecentSnowTrend(
        past7dSnowfallCm: null,
        past7dThawHours: null,
        daysSinceLastSnow: null,
        surfaceHint: SnowSurfaceHint.unknown,
      ),
    );
  }
}
