import 'dart:math' as math;

import '../models/trail_models.dart';
import '../models/travel_origin.dart';
import '../../data/catalog/trails_catalog.dart';
import 'trail_weather_analytics.dart';

/// Isolated hiking trip planner engine (zero edits to ski `trip_planner_engine.dart`).
/// Computes Naismith moving times, smart curated-stop multi-day slicing,
/// pace-based day counts, unified underfoot/sky conditions, and `02:00 AM`
/// nighttime camp lows.
class TrailTripPlannerEngine {
  const TrailTripPlannerEngine._();

  /// Naismith's Rule: `1 hour per 5 km + 1 hour per 600 m ascent`.
  static double naismithHours({
    required double distanceKm,
    required int ascentM,
    TrailPace pace = TrailPace.standard,
  }) {
    final distHours = math.max(0.0, distanceKm) / 5.0;
    final climbHours = math.max(0, ascentM) / 600.0;
    return (distHours + climbHours) / pace.speedFactor;
  }

  static String formatMovingTime(double hours) {
    final totalMins = (hours * 60.0).round().clamp(1, 2400);
    final h = totalMins ~/ 60;
    final m = totalMins % 60;
    if (h == 0) return '${m}m';
    return '${h}h ${m.toString().padLeft(2, '0')}m';
  }

  /// Recommended day count for a route based on [pace].
  static int recommendedDaysForPace(TrailRoute route, TrailPace pace) {
    final maxStops = math.max(1, route.stops.length - 1);
    if (route.category == TrailCategory.peak || maxStops == 1) return 1;
    final base = route.defaultDays.clamp(1, 8);
    final adjusted = switch (pace) {
      TrailPace.fast => math.max(1, base - 1),
      TrailPace.standard => base,
      TrailPace.relaxed => math.min(8, base + 1),
    };
    return adjusted.clamp(1, math.min(8, maxStops));
  }

  static TrailTripPlan buildDefaultPlan(
    TrailRoute route, {
    int? days,
    int startDayOffset = 0,
    TrailPace pace = TrailPace.standard,
  }) {
    final targetDays = (days ?? recommendedDaysForPace(route, pace)).clamp(1, 8);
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
      pace: pace,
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

  /// Evaluates every day-by-day stage in [plan] using the same unified
  /// `TrailForecastBriefing` object as Tabs 1 and 2.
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

    // Total raw track ascent for proportional scaling to route.ascentM
    var totalTrackAscent = 0.0;
    for (var i = 1; i < points.length; i++) {
      final d = points[i].eleM - points[i - 1].eleM;
      if (d > 0) totalTrackAscent += d;
    }
    final ascentScale =
        totalTrackAscent > 100.0 ? (route.ascentM / totalTrackAscent) : 1.0;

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
        ascentScale: ascentScale,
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
        pace: plan.pace,
      );

      final midKm = (startStop.km + endStop.km) * 0.5;
      final anchor = (briefing != null && briefing.anchors.isNotEmpty)
          ? TrailWeatherAnalytics.interpolateAnchor(briefing.anchors, midKm)
          : null;
      final endAnchor = (briefing != null && briefing.anchors.isNotEmpty)
          ? TrailWeatherAnalytics.interpolateAnchor(briefing.anchors, endStop.km)
          : anchor;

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
        date: stageDate,
      );
      final headtorchRisk = (movingHrs * 1.15) >= (daylight.daylightHours - 0.35);

      final stageHighEle = math.max(startStop.eleM, endStop.eleM).toDouble();
      final dayTempC = dayData != null
          ? TrailWeatherAnalytics.lapseAdjustTempC(
              baseTempC: dayData.dayMeanTempC,
              baseEleM: (anchor?.eleM ?? 100).toDouble(),
              targetEleM: stageHighEle,
            )
          : 9.0;
      final dayMaxGust = dayData?.dayMaxGustMph ?? 18.0;
      final windCompass = TrailWeatherAnalytics.compassFromDegrees(
        dayData?.dayWindDirDeg ?? 235.0,
      );
      final precipMm = dayData?.precipMm ?? 0.0;
      final sky = TrailWeatherAnalytics.classifySky(
        wmoCode: dayData?.weatherCode,
        precipMmH: dayData?.maxPrecipRateMmH ?? (precipMm >= 10 ? 2.2 : (precipMm >= 2 ? 0.8 : 0.0)),
        lapseTempC: dayTempC,
        snowfallCmH: (dayData?.snowCm ?? 0.0) / 6.0,
      );

      final underfoot = TrailWeatherAnalytics.classifyUnderfoot(
        past72hRainMm: anchor?.past72hRainMm ?? 8.0,
        next24hRainMm: precipMm,
        surface: segStats.dominantSurface,
      );

      // Strictly 00:00–04:00 nighttime camp low lapsed to endStop elevation
      final camp02Temp = endDayData != null
          ? TrailWeatherAnalytics.lapseAdjustTempC(
              baseTempC: endDayData.camp02TempC,
              baseEleM: (endAnchor?.eleM ?? 100).toDouble(),
              targetEleM: endStop.eleM.toDouble(),
            )
          : 4.0;

      String? variantNudge;
      if (supportsVariant) {
        final clag = dayData != null
            ? TrailWeatherAnalytics.computeClagAltitudeM(
                anchorEleM: (anchor?.eleM ?? 100).toDouble(),
                tempC: dayData.dayHighTempC,
                dewPointC: dayData.dayDewPointC,
              )
            : 600.0;
        if (dayMaxGust >= 35.0 || clag < variant.highPointEleM) {
          variantNudge =
              'High Route reaches ${variant.highPointEleM}m — gusts ${dayMaxGust.round()} mph / clag ${clag.round()}m favour Low Route.';
        }
      }

      final stayType = plan.stayTypesByDay[dayNumber] ?? endStop.defaultStayType;
      final stopPois = route.pois
          .where((p) => (p.km - endStop.km).abs() <= 4.0)
          .toList();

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
          daylightHours: daylight.daylightHours,
          hasHeadtorchRisk: headtorchRisk,
          dayTempC: dayTempC,
          dayMaxGustMph: dayMaxGust,
          windCompass: windCompass,
          skyCondition: sky,
          underfootState: underfoot,
          precipMm: precipMm,
          camp02TempC: camp02Temp,
          stayType: stayType,
          endStopPois: stopPois,
          isForecastUncertain: dayData?.isUncertain ?? false,
          supportsHighVariant: supportsVariant,
          usingHighVariant: supportsVariant && plan.useHighVariant,
          highVariantNudge: variantNudge,
        ),
      );
    }

    return stages;
  }

  static ({
    double distanceKm,
    int ascentM,
    TrailSurfaceType dominantSurface,
  }) _computeSegmentStats({
    required TrailRoute route,
    required List<TrailTrackPoint> points,
    required double startKm,
    required double endKm,
    required double ascentScale,
  }) {
    final distKm = math.max(0.5, endKm - startKm);
    if (points.length < 2) {
      final frac = (distKm / math.max(1.0, route.distanceKm)).clamp(0.0, 1.0);
      return (
        distanceKm: distKm,
        ascentM: (route.ascentM * frac).round(),
        dominantSurface: TrailSurfaceType.hillPath,
      );
    }
    var ascent = 0.0;
    double? prevEle;
    final surfCounts = <TrailSurfaceType, int>{};
    for (final p in points) {
      if (p.cumulativeKm >= startKm && p.cumulativeKm <= endKm) {
        if (prevEle != null && p.eleM > prevEle) {
          ascent += (p.eleM - prevEle);
        }
        prevEle = p.eleM;
        surfCounts[p.surfaceType] = (surfCounts[p.surfaceType] ?? 0) + 1;
      }
    }
    if (surfCounts.isEmpty) {
      final midKm = (startKm + endKm) * 0.5;
      var bestDist = double.infinity;
      var bestSurf = TrailSurfaceType.hillPath;
      for (final p in points) {
        final d = (p.cumulativeKm - midKm).abs();
        if (d < bestDist) {
          bestDist = d;
          bestSurf = p.surfaceType;
        }
      }
      surfCounts[bestSurf] = 1;
    }
    final scaledAscent = math.max(0, (ascent * ascentScale).round());
    var dominant = TrailSurfaceType.hillPath;
    var bestCount = -1;
    for (final e in surfCounts.entries) {
      if (e.value > bestCount) {
        bestCount = e.value;
        dominant = e.key;
      }
    }
    return (
      distanceKm: distKm,
      ascentM: scaledAscent,
      dominantSurface: dominant,
    );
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
