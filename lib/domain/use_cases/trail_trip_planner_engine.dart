import 'dart:math' as math;

import '../../data/catalog/trails_catalog.dart';
import '../models/trail_models.dart';
import '../models/travel_origin.dart';
import 'trail_weather_analytics.dart';

/// Isolated hiking trip planner engine (zero edits to ski `trip_planner_engine.dart`).
/// Computes Naismith moving times, smart curated-stop multi-day slicing,
/// `Wild | Site | Roof` overnight briefs, daylight / headtorch warnings,
/// and start/finish driving logistics.
class TrailTripPlannerEngine {
  const TrailTripPlannerEngine._();

  /// Naismith's Rule: `1 hour per 5 km + 1 hour per 600 m ascent`.
  static double naismithHours({
    required double distanceKm,
    required int ascentM,
  }) {
    final distHours = math.max(0.0, distanceKm) / 5.0;
    final climbHours = math.max(0, ascentM) / 600.0;
    return distHours + climbHours;
  }

  static String formatMovingTime(double hours) {
    final totalMins = (hours * 60.0).round().clamp(1, 2400);
    final h = totalMins ~/ 60;
    final m = totalMins % 60;
    if (h == 0) return '${m}m';
    return '${h}h ${m.toString().padLeft(2, '0')}m';
  }

  /// Builds a default plan for [route] with [days] (clamped 1..8) using smart
  /// curated-stop slicing via dynamic programming on Naismith effort.
  static TrailTripPlan buildDefaultPlan(
    TrailRoute route, {
    int? days,
    int startDayOffset = 0,
  }) {
    final targetDays = (days ?? route.defaultDays).clamp(1, 8);
    final selectedStops = sliceCuratedStops(
      route: route,
      targetDays: targetDays,
    );
    final stopIds = selectedStops.map((s) => s.id).toList();
    final stays = <int, TrailStayType>{};
    for (var day = 1; day < selectedStops.length; day++) {
      stays[day] = selectedStops[day].defaultStayType;
    }
    return TrailTripPlan(
      trailId: route.id,
      startDayOffset: startDayOffset.clamp(0, 6),
      numDays: (selectedStops.length - 1).clamp(1, 8),
      stopIds: stopIds,
      stayTypesByDay: stays,
      useHighVariant: false,
    );
  }

  /// Selects `targetDays + 1` stops (including start and finish) from [route.stops]
  /// minimizing variance in Naismith effort per day.
  static List<TrailStop> sliceCuratedStops({
    required TrailRoute route,
    required int targetDays,
  }) {
    final stops = route.stops;
    if (stops.length <= 2) return stops;

    final maxDays = math.min(targetDays.clamp(1, 8), stops.length - 1);
    if (maxDays == 1) {
      return [stops.first, stops.last];
    }
    if (maxDays == stops.length - 1) {
      return List<TrailStop>.from(stops);
    }

    final n = stops.length;
    final totalEffort = _segmentEffort(route, stops.first, stops.last);
    final idealPerDay = totalEffort / maxDays;

    // dp[d][i] = min squared error partitioning stops[0..i] into d days
    final dp = List.generate(
      maxDays + 1,
      (_) => List<double>.filled(n, double.infinity),
    );
    final parent = List.generate(
      maxDays + 1,
      (_) => List<int>.filled(n, -1),
    );
    dp[0][0] = 0.0;

    for (var d = 1; d <= maxDays; d++) {
      for (var i = d; i < n; i++) {
        for (var p = d - 1; p < i; p++) {
          if (dp[d - 1][p].isInfinite) continue;
          final eff = _segmentEffort(route, stops[p], stops[i]);
          final err = (eff - idealPerDay) * (eff - idealPerDay);
          final candidate = dp[d - 1][p] + err;
          if (candidate < dp[d][i]) {
            dp[d][i] = candidate;
            parent[d][i] = p;
          }
        }
      }
    }

    final indices = <int>[];
    var curr = n - 1;
    for (var d = maxDays; d >= 1; d--) {
      indices.add(curr);
      curr = parent[d][curr];
      if (curr < 0) break;
    }
    indices.add(0);
    final ordered = indices.reversed.toSet().toList()..sort();
    return ordered.map((idx) => stops[idx]).toList();
  }

  static double _segmentEffort(TrailRoute route, TrailStop a, TrailStop b) {
    final distKm = math.max(0.5, b.km - a.km);
    final frac = (distKm / math.max(1.0, route.distanceKm)).clamp(0.0, 1.0);
    final estAscent = (route.ascentM * frac).round();
    return naismithHours(distanceKm: distKm, ascentM: estAscent);
  }

  /// Evaluates every day-by-day stage in [plan] against [points] and [briefing].
  static List<TrailPlannedStage> evaluatePlan({
    required TrailRoute route,
    required TrailTripPlan plan,
    required List<TrailTrackPoint> points,
    required TrailForecastBriefing? briefing,
    DateTime? now,
  }) {
    final refNow = now ?? DateTime.now();
    final allStops = <String, TrailStop>{
      for (final s in route.stops) s.id: s,
      for (final s in plan.customStops) s.id: s,
    };

    final resolvedStops = <TrailStop>[];
    for (final id in plan.stopIds) {
      final found = allStops[id];
      if (found != null) resolvedStops.add(found);
    }
    if (resolvedStops.length < 2) {
      return const [];
    }

    final stages = <TrailPlannedStage>[];
    for (var dayIdx = 0; dayIdx < resolvedStops.length - 1; dayIdx++) {
      final dayNumber = dayIdx + 1;
      final startStop = resolvedStops[dayIdx];
      final endStop = resolvedStops[dayIdx + 1];
      final forecastDayOffset = (plan.startDayOffset + dayIdx).clamp(0, 6);
      final stageDate = DateTime(
        refNow.year,
        refNow.month,
        refNow.day + forecastDayOffset,
      );
      final dateIso =
          '${stageDate.year.toString().padLeft(4, '0')}-${stageDate.month.toString().padLeft(2, '0')}-${stageDate.day.toString().padLeft(2, '0')}';

      final segStats = _computeSegmentStats(
        route: route,
        points: points,
        startKm: startStop.km,
        endKm: endStop.km,
      );

      final variant = route.variant;
      final supportsVariant = variant != null &&
          startStop.km <=
              (allStops[variant.startStopId]?.km ?? double.infinity) + 15.0 &&
          endStop.km >=
              (allStops[variant.endStopId]?.km ?? 0.0) - 15.0 &&
          endStop.km > (allStops[variant.startStopId]?.km ?? 0.0);

      final extraKm = (supportsVariant && plan.useHighVariant)
          ? variant.highExtraKm
          : 0.0;
      final extraAscent = (supportsVariant && plan.useHighVariant)
          ? variant.highExtraAscentM
          : 0;
      final stageDistKm = math.max(0.5, segStats.distanceKm + extraKm);
      final stageAscentM = segStats.ascentM + extraAscent;
      final movingHrs = naismithHours(
        distanceKm: stageDistKm,
        ascentM: stageAscentM,
      );

      final midLat = (startStop.lat + endStop.lat) * 0.5;
      final midLon = (startStop.lon + endStop.lon) * 0.5;

      final anchor = _nearestAnchor(briefing, midLat, midLon);
      final endAnchor = _nearestAnchor(briefing, endStop.lat, endStop.lon);
      final dayData = (anchor != null && forecastDayOffset < anchor.daily.length)
          ? anchor.daily[forecastDayOffset]
          : null;
      final endDayData =
          (endAnchor != null && forecastDayOffset < endAnchor.daily.length)
              ? endAnchor.daily[forecastDayOffset]
              : dayData;

      final daylight = TrailWeatherAnalytics.parseDaylightWindow(
        sunriseIso: dayData?.sunriseIso,
        sunsetIso: dayData?.sunsetIso,
        lat: midLat,
        date: stageDate,
      );
      // Flag Headtorch Risk if moving time + 15% breaks approaches/exceeds daylight
      final headtorchRisk =
          (movingHrs * 1.15) >= (daylight.daylightHours - 0.5);

      final dayTempC = dayData != null
          ? TrailWeatherAnalytics.lapseAdjustTempC(
              baseTempC: (dayData.maxTempC + dayData.minTempC) * 0.5,
              baseEleM: (anchor?.eleM ?? 100).toDouble(),
              targetEleM: math.max(startStop.eleM, endStop.eleM).toDouble(),
            )
          : 9.0;
      final dayMaxGust = dayData?.dayMaxGustMph ?? 18.0;
      final ukmoRain = dayData?.ukmoRainMm ?? 0.0;
      final ecmwfRain = dayData?.ecmwfRainMm ?? 0.0;
      final gfsRain = dayData?.gfsRainMm ?? 0.0;
      final spread = TrailWeatherAnalytics.hasModelSpread(
        ukmoRainMm: ukmoRain,
        ecmwfRainMm: ecmwfRain,
        gfsRainMm: gfsRain,
        dayOffset: forecastDayOffset,
      );

      String? variantNudge;
      if (supportsVariant) {
        final clag = dayData != null
            ? TrailWeatherAnalytics.computeClagAltitudeM(
                anchorEleM: (anchor?.eleM ?? 100).toDouble(),
                tempC: dayData.maxTempC,
                dewPointC: dayData.dayDewPointC,
              )
            : 600.0;
        if (dayMaxGust >= 35.0 || clag < variant.highPointEleM) {
          variantNudge =
              'High Route reaches ${variant.highPointEleM}m — gusts ${dayMaxGust.round()} mph / clag ${clag.round()}m favour Low Route.';
        }
      }

      // Overnight brief at endStop
      final stayType = plan.stayTypesByDay[dayNumber] ?? endStop.defaultStayType;
      final camp02Temp = endDayData != null
          ? TrailWeatherAnalytics.lapseAdjustTempC(
              baseTempC: endDayData.camp02TempC,
              baseEleM: (endAnchor?.eleM ?? 100).toDouble(),
              targetEleM: endStop.eleM.toDouble(),
            )
          : 4.0;
      final campWind = endDayData?.camp02WindMph ?? 8.0;
      final campGust = endDayData?.camp02GustMph ?? 14.0;
      final campFeels = TrailWeatherAnalytics.computeFeelsLikeC(
        tempC: camp02Temp,
        windMph: campWind,
      );
      final bog = TrailWeatherAnalytics.classifyBogFactor(
        endAnchor?.past72hRainMm ?? 8.0,
      );
      final shelter = campGust >= 32.0 || endStop.eleM >= 450
          ? 'Exposed'
          : (campGust >= 18.0 || endStop.eleM >= 200 ? 'Moderate' : 'Sheltered');
      final midge = stayType == TrailStayType.roof
          ? null
          : TrailWeatherAnalytics.computeSeasonalMidgeRisk(
              date: stageDate,
              tempC: camp02Temp,
              windMph: campWind,
              bogFactor: bog,
              recentRainMm: endDayData?.consensusRainMm ?? 0.0,
            );

      stages.add(
        TrailPlannedStage(
          dayNumber: dayNumber,
          dateIso: dateIso,
          startStop: startStop,
          endStop: endStop,
          distanceKm: stageDistKm,
          ascentM: stageAscentM,
          naismithHours: movingHrs,
          sunriseLabel: daylight.sunriseLabel,
          sunsetLabel: daylight.sunsetLabel,
          twilightLabel: daylight.twilightLabel,
          daylightHours: daylight.daylightHours,
          hasHeadtorchRisk: headtorchRisk,
          dayTempC: dayTempC,
          dayMaxGustMph: dayMaxGust,
          ukmoRainMm: ukmoRain,
          ecmwfRainMm: ecmwfRain,
          gfsRainMm: gfsRain,
          hasModelSpread: spread,
          midLat: midLat,
          midLon: midLon,
          supportsHighVariant: supportsVariant,
          usingHighVariant: supportsVariant && plan.useHighVariant,
          highVariantNudge: variantNudge,
          overnight: TrailOvernightBrief(
            stayType: stayType,
            stopName: endStop.name,
            elevationM: endStop.eleM,
            camp02TempC: camp02Temp,
            camp02FeelsLikeC: campFeels,
            pitchGustMph: campGust,
            shelterRating: shelter,
            bogFactor: bog,
            midgeRisk: midge,
          ),
        ),
      );
    }

    return stages;
  }

  static ({double distanceKm, int ascentM}) _computeSegmentStats({
    required TrailRoute route,
    required List<TrailTrackPoint> points,
    required double startKm,
    required double endKm,
  }) {
    final distKm = math.max(0.5, endKm - startKm);
    if (points.length < 2) {
      final frac = (distKm / math.max(1.0, route.distanceKm)).clamp(0.0, 1.0);
      return (distanceKm: distKm, ascentM: (route.ascentM * frac).round());
    }
    var ascent = 0.0;
    double? prevEle;
    for (final p in points) {
      if (p.cumulativeKm >= startKm - 0.5 && p.cumulativeKm <= endKm + 0.5) {
        if (prevEle != null && p.eleM > prevEle) {
          ascent += (p.eleM - prevEle);
        }
        prevEle = p.eleM;
      }
    }
    if (ascent <= 0) {
      final frac = (distKm / math.max(1.0, route.distanceKm)).clamp(0.0, 1.0);
      ascent = route.ascentM * frac;
    }
    return (distanceKm: distKm, ascentM: ascent.round());
  }

  static TrailAnchorSnapshot? _nearestAnchor(
    TrailForecastBriefing? briefing,
    double lat,
    double lon,
  ) {
    if (briefing == null || briefing.anchors.isEmpty) return null;
    var best = briefing.anchors.first;
    var bestDist = double.infinity;
    for (final a in briefing.anchors) {
      final d = TrailsCatalog.haversineKm(lat, lon, a.lat, a.lon);
      if (d < bestDist) {
        bestDist = d;
        best = a;
      }
    }
    return best;
  }

  /// Offline-safe Haversine road estimate (1.25x UK road factor, 42 mph avg).
  static ({int distanceMiles, String etaLabel}) estimateDriveToEndpoint(
    TravelOrigin origin,
    TrailEndpoint endpoint,
  ) {
    final straightKm = TrailsCatalog.haversineKm(
      origin.latitude,
      origin.longitude,
      endpoint.lat,
      endpoint.lon,
    );
    final roadMiles =
        (TrailUnits.kmToMiles(straightKm) * 1.25).round().clamp(1, 9999);
    final mins = ((roadMiles / 42.0) * 60.0).round().clamp(5, 9999);
    final h = mins ~/ 60;
    final m = mins % 60;
    final eta = h == 0 ? '${m}m' : '${h}h ${m.toString().padLeft(2, '0')}m';
    return (distanceMiles: roadMiles, etaLabel: eta);
  }
}
