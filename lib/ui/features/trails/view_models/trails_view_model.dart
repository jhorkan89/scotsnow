import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../../data/catalog/trails_catalog.dart';
import '../../../../data/services/preferences_service.dart';
import '../../../../data/services/trail_weather_service.dart';
import '../../../../domain/models/trail_models.dart';
import '../../../../domain/use_cases/gpx_parser.dart';
import '../../../../domain/use_cases/trail_trip_planner_engine.dart';
import '../../../../domain/use_cases/trail_weather_analytics.dart';

/// Isolated reactive state for Trails Mode, serving as the single source of
/// truth across `Trails`, `Map & POIs`, and `Mission Plan`.
class TrailsViewModel extends ChangeNotifier {
  TrailsViewModel({
    required this.preferencesService,
    TrailWeatherService? weatherService,
  }) : _weatherService = weatherService ??
            TrailWeatherService(preferencesService: preferencesService) {
    _loadPersistedState();
  }

  final PreferencesService preferencesService;
  final TrailWeatherService _weatherService;

  TrailCategory _filterCategory = TrailCategory.thruHike;
  List<TrailRoute> _customRoutes = const [];
  final Map<String, List<TrailTrackPoint>> _tracksByTrailId = {};
  final Map<String, TrailForecastBriefing> _briefingsByTrailId = {};
  final Map<String, TrailTripPlan> _plansByTrailId = {};

  String _activeTrailId = 'west_highland_way';
  String? _focusedPoiId;
  double _scrubFraction = 0.28;
  bool _postcodeNudgeDismissed = false;

  bool _isLoadingOverview = false;
  final Set<String> _loadingDetailIds = {};
  String? _errorMessage;
  bool _initialized = false;

  TrailCategory get filterCategory => _filterCategory;
  bool get isLoadingOverview => _isLoadingOverview;
  bool isLoadingDetail(String trailId) => _loadingDetailIds.contains(trailId);
  String? get errorMessage => _errorMessage;
  String get activeTrailId => _activeTrailId;
  String? get focusedPoiId => _focusedPoiId;
  double get scrubFraction => _scrubFraction;
  bool get postcodeNudgeDismissed => _postcodeNudgeDismissed;

  List<TrailRoute> get allRoutes => [
        ..._customRoutes,
        ...TrailsCatalog.bundledRoutes,
      ];

  List<TrailRoute> get customRoutes => List.unmodifiable(_customRoutes);

  List<TrailRoute> get filteredRoutes {
    switch (_filterCategory) {
      case TrailCategory.thruHike:
        return TrailsCatalog.bundledRoutes
            .where((r) => r.category == TrailCategory.thruHike)
            .toList();
      case TrailCategory.peak:
        return TrailsCatalog.bundledRoutes
            .where((r) => r.category == TrailCategory.peak)
            .toList();
      case TrailCategory.customGpx:
        return List.unmodifiable(_customRoutes);
    }
  }

  TrailRoute get activeRoute =>
      routeById(_activeTrailId) ?? TrailsCatalog.bundledRoutes.first;

  TrailRoute? routeById(String id) =>
      TrailsCatalog.findById(id, customRoutes: _customRoutes);

  List<TrailTrackPoint> trackFor(String trailId, {bool useHighVariant = false}) {
    final key = '${trailId}_${useHighVariant ? 'high' : 'low'}';
    return _tracksByTrailId[key] ??
        _tracksByTrailId[trailId] ??
        const <TrailTrackPoint>[];
  }

  TrailForecastBriefing? briefingFor(String trailId) =>
      _briefingsByTrailId[trailId];

  /// Single source of truth route summary shared across all 3 tabs.
  TrailRouteSummary summaryFor(String trailId, {bool useHighVariant = false}) {
    final route = routeById(trailId) ?? TrailsCatalog.bundledRoutes.first;
    return TrailWeatherAnalytics.computeRouteSummary(
      route: route,
      points: trackFor(trailId, useHighVariant: useHighVariant),
      briefing: _briefingsByTrailId[trailId],
    );
  }

  void _loadPersistedState() {
    final gpxRaw = preferencesService.getImportedGpxRoutesJson();
    if (gpxRaw != null && gpxRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(gpxRaw);
        if (decoded is List) {
          _customRoutes = decoded
              .whereType<Map<String, dynamic>>()
              .map(TrailRoute.fromCustomJson)
              .whereType<TrailRoute>()
              .toList();
        }
      } catch (_) {}
    }

    final plansRaw = preferencesService.getTrailPlansJson();
    if (plansRaw != null && plansRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(plansRaw);
        if (decoded is Map<String, dynamic>) {
          for (final entry in decoded.entries) {
            if (entry.value is Map<String, dynamic>) {
              final plan =
                  TrailTripPlan.fromJson(entry.value as Map<String, dynamic>);
              if (plan != null) {
                _plansByTrailId[entry.key] = plan;
              }
            }
          }
        }
      } catch (_) {}
    }

    for (final route in allRoutes) {
      final cached = _weatherService.loadCachedBriefing(route.id);
      if (cached != null) {
        _briefingsByTrailId[route.id] = cached;
      }
    }
  }

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    await Future.wait(
      allRoutes.map((r) => ensureTrackLoaded(r)),
    );
    await refreshOverview(forceRefresh: false);
  }

  Future<List<TrailTrackPoint>> ensureTrackLoaded(
    TrailRoute route, {
    bool useHighVariant = false,
  }) async {
    final key = '${route.id}_${useHighVariant ? 'high' : 'low'}';
    final existing = _tracksByTrailId[key];
    if (existing != null && existing.isNotEmpty) return existing;

    final pts = await TrailsCatalog.loadTrackPoints(
      route,
      useHighVariant: useHighVariant,
    );
    if (pts.isNotEmpty) {
      _tracksByTrailId[key] = pts;
      _tracksByTrailId.putIfAbsent(route.id, () => pts);
      notifyListeners();
    }
    return pts;
  }

  Future<void> refreshOverview({bool forceRefresh = true}) async {
    if (_isLoadingOverview) return;
    final routes = allRoutes;
    if (!forceRefresh) {
      final allCachedAndFresh = routes.every((r) {
        final b = _briefingsByTrailId[r.id];
        return b != null && !b.isStaleAt(DateTime.now());
      });
      if (allCachedAndFresh) return;
    }

    _isLoadingOverview = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final fetched = await _weatherService.fetchOverviewBatch(routes);
      for (final entry in fetched.entries) {
        final existing = _briefingsByTrailId[entry.key];
        if (forceRefresh || existing == null || existing.isOverviewOnly) {
          _briefingsByTrailId[entry.key] = entry.value;
          await _weatherService.saveCachedBriefing(entry.value);
        }
      }
    } catch (_) {
      _errorMessage = 'Offline — showing cached route briefings.';
    } finally {
      _isLoadingOverview = false;
      notifyListeners();
    }
  }

  Future<void> loadRouteDetail(
    String trailId, {
    bool forceRefresh = false,
    bool useHighVariant = false,
  }) async {
    final route = routeById(trailId);
    if (route == null) return;

    final pts = await ensureTrackLoaded(route, useHighVariant: useHighVariant);
    final existing = _briefingsByTrailId[trailId];
    if (!forceRefresh &&
        existing != null &&
        !existing.isOverviewOnly &&
        !existing.isStaleAt(DateTime.now())) {
      return;
    }

    if (_loadingDetailIds.contains(trailId)) return;
    _loadingDetailIds.add(trailId);
    notifyListeners();

    try {
      final briefing = await _weatherService.fetchRouteBriefing(route, pts);
      _briefingsByTrailId[trailId] = briefing;
      _errorMessage = null;
    } catch (_) {
      _errorMessage = 'Offline — showing last saved route cache.';
    } finally {
      _loadingDetailIds.remove(trailId);
      notifyListeners();
    }
  }

  void setFilterCategory(TrailCategory category) {
    if (_filterCategory == category) return;
    _filterCategory = category;
    notifyListeners();
  }

  void selectActiveTrail(
    String trailId, {
    String? focusPoiId,
    double? scrubKm,
  }) {
    final route = routeById(trailId);
    if (route == null) return;
    final changed = _activeTrailId != trailId;
    _activeTrailId = trailId;
    _focusedPoiId = focusPoiId;
    if (scrubKm != null && route.distanceKm > 0) {
      _scrubFraction = (scrubKm / route.distanceKm).clamp(0.0, 1.0);
    } else if (changed) {
      _scrubFraction = 0.28;
    }
    notifyListeners();
    loadRouteDetail(trailId, forceRefresh: false);
  }

  void setFocusedPoi(String? poiId) {
    _focusedPoiId = poiId;
    notifyListeners();
  }

  void setScrubFraction(double fraction) {
    final clamped = fraction.clamp(0.0, 1.0);
    if ((_scrubFraction - clamped).abs() < 0.002) return;
    _scrubFraction = clamped;
    notifyListeners();
  }

  void dismissPostcodeNudge() {
    _postcodeNudgeDismissed = true;
    notifyListeners();
  }

  /// Imports a GPX XML string, persists it locally, and switches to `My GPX`.
  Future<TrailRoute> importGpxXml(String xml, {String? fileName}) async {
    final route = GpxParser.parseGpxToTrailRoute(xml, fallbackName: fileName);
    _customRoutes = [route, ..._customRoutes];
    if (route.inlinePoints != null) {
      _tracksByTrailId[route.id] = route.inlinePoints!;
    }
    _filterCategory = TrailCategory.customGpx;
    await _persistCustomRoutes();
    notifyListeners();
    loadRouteDetail(route.id, forceRefresh: true);
    return route;
  }

  Future<void> deleteImportedRoute(String trailId) async {
    _customRoutes = _customRoutes.where((r) => r.id != trailId).toList();
    _tracksByTrailId.remove(trailId);
    _briefingsByTrailId.remove(trailId);
    _plansByTrailId.remove(trailId);
    if (_activeTrailId == trailId) {
      _activeTrailId = 'west_highland_way';
    }
    await _persistCustomRoutes();
    await _persistPlans();
    notifyListeners();
  }

  Future<void> _persistCustomRoutes() async {
    final encoded =
        jsonEncode(_customRoutes.map((r) => r.toCustomJson()).toList());
    await preferencesService.saveImportedGpxRoutesJson(encoded);
  }

  // --- Mission Plan State ---

  TrailTripPlan planFor(String trailId) {
    final existing = _plansByTrailId[trailId];
    if (existing != null) return existing;
    final route = routeById(trailId) ?? TrailsCatalog.bundledRoutes.first;
    return TrailTripPlannerEngine.buildDefaultPlan(route);
  }

  Future<void> changePlanStartDay(String trailId, int startDayOffset) async {
    final plan = planFor(trailId).copyWith(
      startDayOffset: startDayOffset.clamp(0, 6),
    );
    _plansByTrailId[trailId] = plan;
    await _persistPlans();
    notifyListeners();
  }

  Future<void> changePlanPace(String trailId, TrailPace pace) async {
    final route = routeById(trailId);
    if (route == null) return;
    final current = planFor(trailId);
    final days = TrailTripPlannerEngine.recommendedDaysForPace(route, pace);
    final updated = TrailTripPlannerEngine.buildDefaultPlan(
      route,
      days: days,
      startDayOffset: current.startDayOffset,
      pace: pace,
    ).copyWith(useHighVariant: current.useHighVariant);
    _plansByTrailId[trailId] = updated;
    await _persistPlans();
    notifyListeners();
  }

  Future<void> changePlanDays(String trailId, int days) async {
    final route = routeById(trailId);
    if (route == null) return;
    final current = planFor(trailId);
    final updated = TrailTripPlannerEngine.buildDefaultPlan(
      route,
      days: days,
      startDayOffset: current.startDayOffset,
      pace: current.pace,
    ).copyWith(useHighVariant: current.useHighVariant);
    _plansByTrailId[trailId] = updated;
    await _persistPlans();
    notifyListeners();
  }

  Future<void> changeStageStop({
    required String trailId,
    required int dayNumber,
    required TrailStop newStop,
  }) async {
    final current = planFor(trailId);
    if (dayNumber < 1 || dayNumber >= current.stopIds.length) return;
    final updatedStopIds = List<String>.from(current.stopIds);
    updatedStopIds[dayNumber] = newStop.id;

    final updatedCustom = List<TrailStop>.from(current.customStops);
    if (newStop.isCustomPin && !updatedCustom.any((s) => s.id == newStop.id)) {
      updatedCustom.add(newStop);
    }
    final updatedStays = Map<int, TrailStayType>.from(current.stayTypesByDay);
    updatedStays[dayNumber] = newStop.defaultStayType;

    _plansByTrailId[trailId] = current.copyWith(
      stopIds: updatedStopIds,
      customStops: updatedCustom,
      stayTypesByDay: updatedStays,
    );
    await _persistPlans();
    notifyListeners();
  }

  Future<void> cycleStageStayType(String trailId, int dayNumber) async {
    final current = planFor(trailId);
    final route = routeById(trailId);
    final currentStay = current.stayTypesByDay[dayNumber] ??
        route?.stops
            .where((s) =>
                dayNumber < current.stopIds.length &&
                s.id == current.stopIds[dayNumber])
            .firstOrNull
            ?.defaultStayType ??
        TrailStayType.wild;
    final updatedStays = Map<int, TrailStayType>.from(current.stayTypesByDay);
    updatedStays[dayNumber] = currentStay.next;
    _plansByTrailId[trailId] = current.copyWith(stayTypesByDay: updatedStays);
    await _persistPlans();
    notifyListeners();
  }

  Future<void> togglePlanHighVariant(String trailId) async {
    final current = planFor(trailId);
    final nextVal = !current.useHighVariant;
    _plansByTrailId[trailId] = current.copyWith(useHighVariant: nextVal);
    final route = routeById(trailId);
    if (route != null) {
      await ensureTrackLoaded(route, useHighVariant: nextVal);
    }
    await _persistPlans();
    notifyListeners();
  }

  Future<void> _persistPlans() async {
    final encoded = jsonEncode({
      for (final e in _plansByTrailId.entries) e.key: e.value.toJson(),
    });
    await preferencesService.saveTrailPlansJson(encoded);
  }
}
