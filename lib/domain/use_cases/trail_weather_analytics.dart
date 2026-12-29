import 'dart:math' as math;

import '../../data/catalog/trails_catalog.dart';
import '../models/trail_models.dart';
import 'os_grid_ref.dart';

/// Pure-Dart meteorological & terrain analytics for UK trails and peaks.
/// All internal calculations are metric (`km`, `m`, `°C`, `mm`), with wind
/// speeds in `mph` matching Open-Meteo `&wind_speed_unit=mph`.
class TrailWeatherAnalytics {
  const TrailWeatherAnalytics._();

  /// Standard moist-adiabatic / environmental lapse rate: -0.65 °C per 100m.
  static double lapseAdjustTempC({
    required double baseTempC,
    required double baseEleM,
    required double targetEleM,
  }) {
    return baseTempC - 0.0065 * (targetEleM - baseEleM);
  }

  /// Wind chill / Feels Like (°C) using Environment Canada / UK Met formula.
  static double computeFeelsLikeC({
    required double tempC,
    required double windMph,
  }) {
    if (tempC <= 10.0 && windMph >= 3.0) {
      final vKmh = windMph * 1.609344;
      final vPow = math.pow(vKmh, 0.16);
      return 13.12 + 0.6215 * tempC - 11.37 * vPow + 0.3965 * tempC * vPow;
    }
    return tempC;
  }

  /// Cloud Base / Clag altitude (m ASL): `anchorEleM + 125 * (T - Td)`.
  static double computeClagAltitudeM({
    required double anchorEleM,
    required double tempC,
    required double dewPointC,
  }) {
    final spread = math.max(0.0, tempC - dewPointC);
    return (anchorEleM + 125.0 * spread).clamp(0.0, 4000.0);
  }

  /// Bog Factor classification from 72h prior rainfall (`past_days=3`).
  static BogFactor classifyBogFactor(double past72hRainMm) {
    if (past72hRainMm < 5.0) return BogFactor.firm;
    if (past72hRainMm < 18.0) return BogFactor.damp;
    if (past72hRainMm < 35.0) return BogFactor.boggy;
    return BogFactor.saturated;
  }

  /// Seasonal Midge Risk heuristic:
  /// - Hidden (`null`) outside May–September.
  /// - Active May–Sep when temp >= 10°C, wind < 7 mph, and damp/wet conditions.
  static MidgeRisk? computeSeasonalMidgeRisk({
    required DateTime date,
    required double tempC,
    required double windMph,
    required BogFactor bogFactor,
    double recentRainMm = 0.0,
  }) {
    if (date.month < 5 || date.month > 9) return null;
    final isDamp = bogFactor != BogFactor.firm || recentRainMm >= 1.5;
    if (!isDamp || tempC < 10.0 || windMph >= 7.0) {
      return MidgeRisk.low;
    }
    if (tempC >= 11.0 && windMph < 5.0) {
      return MidgeRisk.high;
    }
    return MidgeRisk.moderate;
  }

  /// Civil twilight offset (35–45 min) scaled by UK latitude (51°N..58°N).
  static Duration civilTwilightOffsetForLat(double lat) {
    final t = ((lat - 51.0) / 7.0).clamp(0.0, 1.0);
    final mins = (35 + (t * 10)).round();
    return Duration(minutes: mins);
  }

  /// Parses `sunriseIso` / `sunsetIso` and returns formatted labels + daylight hours.
  static ({
    String sunriseLabel,
    String sunsetLabel,
    String twilightLabel,
    double daylightHours,
  }) parseDaylightWindow({
    required String? sunriseIso,
    required String? sunsetIso,
    required double lat,
    required DateTime date,
  }) {
    final sr = sunriseIso != null ? DateTime.tryParse(sunriseIso) : null;
    final ss = sunsetIso != null ? DateTime.tryParse(sunsetIso) : null;
    if (sr == null || ss == null || !ss.isAfter(sr)) {
      // Fallback seasonal UK estimate if API omitted daily sunrise/sunset.
      final winter = date.month <= 2 || date.month >= 11;
      return winter
          ? (
              sunriseLabel: '08:25',
              sunsetLabel: '16:05',
              twilightLabel: '07:45–16:45',
              daylightHours: 7.7,
            )
          : (
              sunriseLabel: '05:30',
              sunsetLabel: '21:10',
              twilightLabel: '04:50–21:50',
              daylightHours: 15.7,
            );
    }
    final offset = civilTwilightOffsetForLat(lat);
    final twStart = sr.subtract(offset);
    final twEnd = ss.add(offset);
    final hours = ss.difference(sr).inMinutes / 60.0;
    return (
      sunriseLabel: _hhmm(sr),
      sunsetLabel: _hhmm(ss),
      twilightLabel: '${_hhmm(twStart)}–${_hhmm(twEnd)}',
      daylightHours: hours,
    );
  }

  static String _hhmm(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  /// Classifies segment wind exposure for 2D map polyline colouring.
  static TrailExposureTier classifySegmentExposure({
    required double eleM,
    required double gustMph,
    required double segmentBearingDeg,
    required double windDirDeg,
  }) {
    final diff = ((segmentBearingDeg - windDirDeg + 540.0) % 360.0) - 180.0;
    // Crosswind (perpendicular to ridge/track) feels more exposed.
    final crossFactor = math.sin(diff * math.pi / 180.0).abs();
    final elevBoost = eleM >= 600
        ? 1.22
        : (eleM >= 350 ? 1.10 : 1.0);
    final effectiveGust = gustMph * elevBoost * (0.85 + 0.25 * crossFactor);

    if (effectiveGust >= 48.0) return TrailExposureTier.severe;
    if (effectiveGust >= 34.0) return TrailExposureTier.exposed;
    if (effectiveGust >= 20.0) return TrailExposureTier.breezy;
    return TrailExposureTier.sheltered;
  }

  /// Evaluates overall route conditions verdict for cards & Route Forecast.
  static TrailVerdict evaluateRouteVerdict({
    required TrailRoute route,
    required TrailForecastBriefing? briefing,
  }) {
    if (briefing == null || briefing.anchors.isEmpty) {
      return TrailVerdict.breezyShowery;
    }
    final high = briefing.highAnchor ?? briefing.anchors.first;
    final bog = classifyBogFactor(high.past72hRainMm);
    final gust = high.currentGustMph;
    final rain72 = high.rain72hConsensus;

    if (gust >= 38.0 ||
        bog == BogFactor.saturated ||
        (bog == BogFactor.boggy && rain72 >= 25.0)) {
      return TrailVerdict.boggyExposed;
    }
    if (gust >= 24.0 || rain72 >= 12.0 || bog == BogFactor.boggy) {
      return TrailVerdict.breezyShowery;
    }
    return TrailVerdict.goodWindow;
  }

  /// Finds the best day label in the next 72h (lowest rain + lowest gusts).
  static String bestDayLabel72h(TrailForecastBriefing? briefing) {
    if (briefing == null || briefing.anchors.isEmpty) return 'Forecast pending';
    final anchor = briefing.highAnchor ?? briefing.anchors.first;
    if (anchor.daily.isEmpty) return 'Today';
    final days = anchor.daily.take(3).toList();
    var bestIdx = 0;
    var bestScore = double.infinity;
    for (var i = 0; i < days.length; i++) {
      final d = days[i];
      final score = d.consensusRainMm * 2.0 + d.dayMaxGustMph * 0.45;
      if (score < bestScore) {
        bestScore = score;
        bestIdx = i;
      }
    }
    if (bestIdx == 0) return 'Today';
    if (bestIdx == 1) return 'Tomorrow';
    final dt = DateTime.tryParse(days[bestIdx].dateIso);
    if (dt == null) return 'Day ${bestIdx + 1}';
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return weekdays[(dt.weekday - 1).clamp(0, 6)];
  }

  /// Checks whether UKMO / ECMWF / GFS rainfall diverges significantly (>= 6mm)
  /// or whether the forecast window is Day 4+ (extended horizon).
  static bool hasModelSpread({
    required double ukmoRainMm,
    required double ecmwfRainMm,
    required double gfsRainMm,
    int dayOffset = 0,
  }) {
    if (dayOffset >= 3) return true;
    final maxR = math.max(ukmoRainMm, math.max(ecmwfRainMm, gfsRainMm));
    final minR = math.min(ukmoRainMm, math.min(ecmwfRainMm, gfsRainMm));
    return (maxR - minR) >= 6.0;
  }

  /// Interpolates live telemetry at any [distanceKm] along [points] using
  /// the nearest anchor(s) in [briefing] and lapse rate `-0.65°C / 100m`.
  static TrailPointTelemetry telemetryAtDistance({
    required TrailRoute route,
    required List<TrailTrackPoint> points,
    required double distanceKm,
    required TrailForecastBriefing? briefing,
    DateTime? now,
  }) {
    final pt = interpolateTrackPoint(points, distanceKm) ??
        TrailTrackPoint(
          lat: route.startPoint.lat,
          lon: route.startPoint.lon,
          eleM: route.highPointM.toDouble(),
          cumulativeKm: 0.0,
        );
    final osRef = OsGridRef.toSixFigure(pt.lat, pt.lon);

    if (briefing == null || briefing.anchors.isEmpty) {
      final fallbackTemp = lapseAdjustTempC(
        baseTempC: 8.0,
        baseEleM: 100.0,
        targetEleM: pt.eleM,
      );
      return TrailPointTelemetry(
        distanceKm: pt.cumulativeKm,
        eleM: pt.eleM,
        lat: pt.lat,
        lon: pt.lon,
        osGridRef: osRef,
        tempC: fallbackTemp,
        feelsLikeC: computeFeelsLikeC(tempC: fallbackTemp, windMph: 15.0),
        windMph: 15.0,
        gustMph: 22.0,
        windDirDeg: 235.0,
        clagAltitudeM: 850.0,
        freezingLevelM: 1300.0,
        exposureTier: pt.eleM >= 600
            ? TrailExposureTier.exposed
            : TrailExposureTier.breezy,
        midgeRisk: computeSeasonalMidgeRisk(
          date: now ?? DateTime.now(),
          tempC: fallbackTemp,
          windMph: 15.0,
          bogFactor: BogFactor.damp,
        ),
      );
    }

    // Nearest anchor by distance along route
    var nearest = briefing.anchors.first;
    var bestDist = double.infinity;
    for (final a in briefing.anchors) {
      final d = TrailsCatalog.haversineKm(pt.lat, pt.lon, a.lat, a.lon);
      if (d < bestDist) {
        bestDist = d;
        nearest = a;
      }
    }

    final tempC = lapseAdjustTempC(
      baseTempC: nearest.currentTempC,
      baseEleM: nearest.eleM.toDouble(),
      targetEleM: pt.eleM,
    );
    final windFactor = pt.eleM > nearest.eleM
        ? (1.0 + ((pt.eleM - nearest.eleM) / 1000.0) * 0.25).clamp(1.0, 1.35)
        : 1.0;
    final windMph = nearest.currentWindMph * windFactor;
    final gustMph = nearest.currentGustMph * windFactor;
    final feelsLike = computeFeelsLikeC(tempC: tempC, windMph: windMph);
    final clagM = computeClagAltitudeM(
      anchorEleM: nearest.eleM.toDouble(),
      tempC: nearest.currentTempC,
      dewPointC: nearest.currentDewPointC,
    );
    final freezeM = nearest.currentFreezingLevelM ??
        math.max(0.0, pt.eleM + (tempC / 0.0065));

    final bog = classifyBogFactor(nearest.past72hRainMm);
    final midge = computeSeasonalMidgeRisk(
      date: now ?? DateTime.now(),
      tempC: tempC,
      windMph: windMph,
      bogFactor: bog,
      recentRainMm: nearest.rain24hConsensus,
    );

    final exposure = classifySegmentExposure(
      eleM: pt.eleM,
      gustMph: gustMph,
      segmentBearingDeg: 45.0,
      windDirDeg: nearest.currentWindDirDeg,
    );

    return TrailPointTelemetry(
      distanceKm: pt.cumulativeKm,
      eleM: pt.eleM,
      lat: pt.lat,
      lon: pt.lon,
      osGridRef: osRef,
      tempC: tempC,
      feelsLikeC: feelsLike,
      windMph: windMph,
      gustMph: gustMph,
      windDirDeg: nearest.currentWindDirDeg,
      clagAltitudeM: clagM,
      freezingLevelM: freezeM,
      exposureTier: exposure,
      midgeRisk: midge,
    );
  }

  /// Linearly interpolates a [TrailTrackPoint] at [distanceKm] along [points].
  static TrailTrackPoint? interpolateTrackPoint(
    List<TrailTrackPoint> points,
    double distanceKm,
  ) {
    if (points.isEmpty) return null;
    if (points.length == 1 || distanceKm <= points.first.cumulativeKm) {
      return points.first;
    }
    if (distanceKm >= points.last.cumulativeKm) {
      return points.last;
    }
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1];
      final b = points[i];
      if (b.cumulativeKm >= distanceKm) {
        final span = math.max(1e-6, b.cumulativeKm - a.cumulativeKm);
        final t = ((distanceKm - a.cumulativeKm) / span).clamp(0.0, 1.0);
        return TrailTrackPoint(
          lat: a.lat + (b.lat - a.lat) * t,
          lon: a.lon + (b.lon - a.lon) * t,
          eleM: a.eleM + (b.eleM - a.eleM) * t,
          cumulativeKm: distanceKm,
        );
      }
    }
    return points.last;
  }

  /// Computes bearing in degrees (0..360) from point A to point B.
  static double bearingDeg(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    final p1 = lat1 * math.pi / 180.0;
    final p2 = lat2 * math.pi / 180.0;
    final dl = (lon2 - lon1) * math.pi / 180.0;
    final y = math.sin(dl) * math.cos(p2);
    final x = math.cos(p1) * math.sin(p2) -
        math.sin(p1) * math.cos(p2) * math.cos(dl);
    final brng = math.atan2(y, x) * 180.0 / math.pi;
    return (brng + 360.0) % 360.0;
  }
}
