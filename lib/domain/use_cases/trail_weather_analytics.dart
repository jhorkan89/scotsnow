import 'dart:math' as math;

import '../models/trail_models.dart';

/// Unified meteorological, underfoot, pack-call, and terrain analytics
/// shared as a single source of truth across all 3 Trails tabs.
class TrailWeatherAnalytics {
  const TrailWeatherAnalytics._();

  /// Standard environmental lapse rate: -0.65 °C per 100m.
  static double lapseAdjustTempC({
    required double baseTempC,
    required double baseEleM,
    required double targetEleM,
  }) {
    return baseTempC - 0.0065 * (targetEleM - baseEleM);
  }

  /// Wind chill / Feels Like (°C).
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

  /// Segment-level Underfoot State combining prior 72h rain, segment surface
  /// drainage modifier, and upcoming 24h precipitation.
  static UnderfootState classifyUnderfoot({
    required double past72hRainMm,
    required double next24hRainMm,
    TrailSurfaceType surface = TrailSurfaceType.hillPath,
  }) {
    final effectiveLoad =
        (past72hRainMm + next24hRainMm * 0.45) * surface.drainageModifier;
    if (effectiveLoad < 6.5) return UnderfootState.firm;
    if (effectiveLoad < 18.0) return UnderfootState.damp;
    if (effectiveLoad < 36.0) return UnderfootState.boggy;
    return UnderfootState.peatSoup;
  }

  /// Maps WMO `weather_code` + `mm/h` rate + lapse-adjusted temperature to
  /// crisp sky condition, overriding to Sleet/Snow at `<= 1.0°C`.
  static TrailSkyCondition classifySky({
    required int? wmoCode,
    required double precipMmH,
    required double lapseTempC,
    double snowfallCmH = 0.0,
  }) {
    if (lapseTempC <= 1.0 && (precipMmH > 0.05 || snowfallCmH > 0.02)) {
      if (lapseTempC <= 0.0 || snowfallCmH >= 0.1) {
        return TrailSkyCondition.snow;
      }
      return TrailSkyCondition.sleet;
    }
    if (precipMmH > 6.0) return TrailSkyCondition.heavyRain;
    if (precipMmH >= 2.0) return TrailSkyCondition.moderateRain;
    if (precipMmH >= 0.5) return TrailSkyCondition.lightRain;
    if (precipMmH > 0.05) return TrailSkyCondition.drizzle;

    if (wmoCode != null) {
      if (wmoCode >= 71 && wmoCode <= 77 || wmoCode == 85 || wmoCode == 86) {
        return lapseTempC <= 1.0
            ? TrailSkyCondition.snow
            : TrailSkyCondition.lightRain;
      }
      if (wmoCode >= 65 || wmoCode == 82 || wmoCode >= 95) {
        return TrailSkyCondition.heavyRain;
      }
      if (wmoCode == 63 || wmoCode == 81) {
        return TrailSkyCondition.moderateRain;
      }
      if (wmoCode == 61 || wmoCode == 80) {
        return TrailSkyCondition.lightRain;
      }
      if (wmoCode >= 51 && wmoCode <= 57) {
        return TrailSkyCondition.drizzle;
      }
      if (wmoCode == 3 || wmoCode == 45 || wmoCode == 48) {
        return TrailSkyCondition.cloudy;
      }
    }
    return TrailSkyCondition.dry;
  }

  static String compassFromDegrees(double deg) {
    const dirs = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    final norm = ((deg % 360.0) + 360.0) % 360.0;
    return dirs[((norm + 22.5) / 45.0).floor() % 8];
  }

  /// Civil twilight offset (35–45 min) scaled by UK latitude (51°N..58°N).
  static Duration civilTwilightOffsetForLat(double lat) {
    final t = ((lat - 51.0) / 7.0).clamp(0.0, 1.0);
    return Duration(minutes: (35 + (t * 10)).round());
  }

  static ({
    String sunriseLabel,
    String sunsetLabel,
    double daylightHours,
  }) parseDaylightWindow({
    required String? sunriseIso,
    required String? sunsetIso,
    required DateTime date,
  }) {
    final sr = sunriseIso != null ? DateTime.tryParse(sunriseIso) : null;
    final ss = sunsetIso != null ? DateTime.tryParse(sunsetIso) : null;
    if (sr == null || ss == null || !ss.isAfter(sr)) {
      final winter = date.month <= 2 || date.month >= 11;
      return winter
          ? (sunriseLabel: '08:30', sunsetLabel: '16:00', daylightHours: 7.5)
          : (sunriseLabel: '05:30', sunsetLabel: '21:10', daylightHours: 15.7);
    }
    final hours = ss.difference(sr).inMinutes / 60.0;
    return (
      sunriseLabel: _hhmm(sr),
      sunsetLabel: _hhmm(ss),
      daylightHours: hours,
    );
  }

  static String _hhmm(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  /// Single source of truth route summary read by Tab 1 (`Trails`),
  /// Tab 2 (`Map & POIs`), and Tab 3 (`Mission Plan`).
  static TrailRouteSummary computeRouteSummary({
    required TrailRoute route,
    required List<TrailTrackPoint> points,
    required TrailForecastBriefing? briefing,
  }) {
    if (briefing == null || briefing.anchors.isEmpty) {
      const underfoot = UnderfootState.damp;
      return TrailRouteSummary(
        underfoot: underfoot,
        past72hRainMm: 0.0,
        next72hRainMm: 0.0,
        maxGustMph: 0.0,
        dominantSky: TrailSkyCondition.cloudy,
        worstCamp02TempC: 4.0,
        wetDaysCount: 0,
        isForecastUncertain: false,
        packCall: buildPackCall(
          underfoot: underfoot,
          rain72hMm: 0.0,
          wetDaysCount: 0,
          worstCamp02TempC: 4.0,
        ),
      );
    }

    final anchors = briefing.anchors;
    final avgPast72 = anchors.map((a) => a.past72hRainMm).reduce((a, b) => a + b) /
        anchors.length;
    final avgNext24 = anchors.map((a) => a.next24hRainMm).reduce((a, b) => a + b) /
        anchors.length;
    final avgNext72 = anchors.map((a) => a.next72hRainMm).reduce((a, b) => a + b) /
        anchors.length;

    // Dominant underfoot state across actual track segments (or hillPath fallback)
    UnderfootState dominantUnderfoot;
    if (points.isNotEmpty) {
      final segStates = segmentUnderfootList(points, briefing);
      final counts = <UnderfootState, int>{};
      for (final s in segStates) {
        counts[s] = (counts[s] ?? 0) + 1;
      }
      // If >= 25% of route is Boggy/Peat Soup, reflect the worst realistic conditions
      final peatCount = counts[UnderfootState.peatSoup] ?? 0;
      final boggyCount = counts[UnderfootState.boggy] ?? 0;
      if (peatCount >= (points.length * 0.22).ceil()) {
        dominantUnderfoot = UnderfootState.peatSoup;
      } else if ((peatCount + boggyCount) >= (points.length * 0.25).ceil()) {
        dominantUnderfoot = UnderfootState.boggy;
      } else {
        dominantUnderfoot = classifyUnderfoot(
          past72hRainMm: avgPast72,
          next24hRainMm: avgNext24,
          surface: TrailSurfaceType.hillPath,
        );
      }
    } else {
      dominantUnderfoot = classifyUnderfoot(
        past72hRainMm: avgPast72,
        next24hRainMm: avgNext24,
      );
    }

    final high = briefing.highAnchor ?? anchors.first;
    var maxGust = high.currentGustMph;
    var wetDays = 0;
    var worstCampLow = 20.0;
    final uncertain = anchors.any((a) => a.isForecastUncertain);

    for (final d in high.daily.take(3)) {
      if (d.dayMaxGustMph > maxGust) maxGust = d.dayMaxGustMph;
      if (d.precipMm >= 4.0) wetDays++;
      final lapsedCamp = lapseAdjustTempC(
        baseTempC: d.camp02TempC,
        baseEleM: high.eleM.toDouble(),
        targetEleM: math.max(120, (route.highPointM * 0.45).round()).toDouble(),
      );
      if (lapsedCamp < worstCampLow) worstCampLow = lapsedCamp;
    }
    if (high.daily.isEmpty) {
      worstCampLow = high.currentTempC - 3.0;
    }

    final highTemp = lapseAdjustTempC(
      baseTempC: high.currentTempC,
      baseEleM: high.eleM.toDouble(),
      targetEleM: route.highPointM.toDouble(),
    );
    final sky = classifySky(
      wmoCode: high.currentWeatherCode,
      precipMmH: avgNext72 >= 18.0
          ? 2.2
          : (avgNext72 >= 6.0 ? 0.8 : high.currentPrecipMmH),
      lapseTempC: highTemp,
      snowfallCmH: high.currentSnowCmH,
    );

    return TrailRouteSummary(
      underfoot: dominantUnderfoot,
      past72hRainMm: avgPast72,
      next72hRainMm: avgNext72,
      maxGustMph: maxGust,
      dominantSky: sky,
      worstCamp02TempC: worstCampLow,
      wetDaysCount: wetDays,
      isForecastUncertain: uncertain,
      packCall: buildPackCall(
        underfoot: dominantUnderfoot,
        rain72hMm: avgNext72,
        wetDaysCount: wetDays,
        worstCamp02TempC: worstCampLow,
      ),
    );
  }

  /// Auto-generates the 2-part "Before You Board The Train" Pack Call.
  static TrailPackCall buildPackCall({
    required UnderfootState underfoot,
    required double rain72hMm,
    required int wetDaysCount,
    required double worstCamp02TempC,
  }) {
    final String footTitle;
    final String footDetail;
    final String footPill;
    switch (underfoot) {
      case UnderfootState.firm:
        footTitle = 'Trail runners & normal socks OK';
        footDetail = 'Dry, firm underfoot — light mesh trail shoes drain fast.';
        footPill = 'Trail runners OK';
        break;
      case UnderfootState.damp:
        footTitle = 'Trail runners OK · spare dry socks';
        footDetail = 'Damp grass & surface puddles; quick-dry socks recommended.';
        footPill = 'Runners + spare socks';
        break;
      case UnderfootState.boggy:
        footTitle = 'Waterproof boots / SealSkinz + gaiters';
        footDetail = 'Boggy moorland & wet turf — keep ankles dry & blister-free.';
        footPill = 'Waterproof boots / SealSkinz';
        break;
      case UnderfootState.peatSoup:
        footTitle = 'Full waterproof boots + gaiters essential';
        footDetail = 'Saturated peat & standing water — avoid non-waterproof mesh.';
        footPill = 'Boots + gaiters essential';
        break;
    }

    final String shellTitle;
    if (rain72hMm >= 18.0 || wetDaysCount >= 2) {
      shellTitle = 'Shell lives on your back · pack drybags';
    } else if (rain72hMm >= 5.0) {
      shellTitle = 'Keep waterproof shell handy in top lid';
    } else {
      shellTitle = 'Shell stays packed · windproof enough';
    }

    final String bagCue;
    if (worstCamp02TempC <= 0.0) {
      bagCue = '02:00 AM ~${worstCamp02TempC.round()}°C — pack 4-season / -5°C bag + insulated mat.';
    } else if (worstCamp02TempC <= 5.0) {
      bagCue = '02:00 AM ~${worstCamp02TempC.round()}°C — 3-season 0°C bag + synthetic midlayer.';
    } else {
      bagCue = '02:00 AM ~${worstCamp02TempC.round()}°C — light 2/3-season sleep system OK.';
    }

    return TrailPackCall(
      footwearTitle: footTitle,
      footwearDetail: footDetail,
      footwearShortPill: footPill,
      shellAndCampTitle: shellTitle,
      shellAndCampDetail: bagCue,
    );
  }

  /// Computes per-point UnderfootState along [points] by interpolating
  /// between surrounding anchors and applying each point's `surfaceType`.
  static List<UnderfootState> segmentUnderfootList(
    List<TrailTrackPoint> points,
    TrailForecastBriefing? briefing,
  ) {
    if (points.isEmpty) return const [];
    if (briefing == null || briefing.anchors.isEmpty) {
      return points
          .map(
            (p) => classifyUnderfoot(
              past72hRainMm: 8.0,
              next24hRainMm: 2.0,
              surface: p.surfaceType,
            ),
          )
          .toList();
    }
    return points.map((p) {
      final anchor = interpolateAnchor(briefing.anchors, p.cumulativeKm);
      return classifyUnderfoot(
        past72hRainMm: anchor.past72hRainMm,
        next24hRainMm: anchor.next24hRainMm,
        surface: p.surfaceType,
      );
    }).toList();
  }

  /// Smoothly interpolates an anchor snapshot at [distanceKm] between the two
  /// nearest route anchors along the track.
  static TrailAnchorSnapshot interpolateAnchor(
    List<TrailAnchorSnapshot> anchors,
    double distanceKm,
  ) {
    if (anchors.length == 1 || distanceKm <= anchors.first.km) {
      return anchors.first;
    }
    if (distanceKm >= anchors.last.km) {
      return anchors.last;
    }
    for (var i = 1; i < anchors.length; i++) {
      final a = anchors[i - 1];
      final b = anchors[i];
      if (b.km >= distanceKm) {
        final span = math.max(1e-6, b.km - a.km);
        final t = ((distanceKm - a.km) / span).clamp(0.0, 1.0);
        return TrailAnchorSnapshot(
          km: distanceKm,
          lat: a.lat + (b.lat - a.lat) * t,
          lon: a.lon + (b.lon - a.lon) * t,
          eleM: (a.eleM + (b.eleM - a.eleM) * t).round(),
          currentTempC: a.currentTempC + (b.currentTempC - a.currentTempC) * t,
          currentDewPointC:
              a.currentDewPointC + (b.currentDewPointC - a.currentDewPointC) * t,
          currentFeelsLikeC:
              a.currentFeelsLikeC + (b.currentFeelsLikeC - a.currentFeelsLikeC) * t,
          currentWindMph:
              a.currentWindMph + (b.currentWindMph - a.currentWindMph) * t,
          currentGustMph:
              a.currentGustMph + (b.currentGustMph - a.currentGustMph) * t,
          currentWindDirDeg: t < 0.5 ? a.currentWindDirDeg : b.currentWindDirDeg,
          currentFreezingLevelM: (a.currentFreezingLevelM != null &&
                  b.currentFreezingLevelM != null)
              ? a.currentFreezingLevelM! +
                  (b.currentFreezingLevelM! - a.currentFreezingLevelM!) * t
              : (a.currentFreezingLevelM ?? b.currentFreezingLevelM),
          currentPrecipMmH:
              a.currentPrecipMmH + (b.currentPrecipMmH - a.currentPrecipMmH) * t,
          currentSnowCmH:
              a.currentSnowCmH + (b.currentSnowCmH - a.currentSnowCmH) * t,
          currentWeatherCode: t < 0.5 ? a.currentWeatherCode : b.currentWeatherCode,
          past72hRainMm:
              a.past72hRainMm + (b.past72hRainMm - a.past72hRainMm) * t,
          next24hRainMm:
              a.next24hRainMm + (b.next24hRainMm - a.next24hRainMm) * t,
          next72hRainMm:
              a.next72hRainMm + (b.next72hRainMm - a.next72hRainMm) * t,
          snow72hCm: a.snow72hCm + (b.snow72hCm - a.snow72hCm) * t,
          isForecastUncertain: a.isForecastUncertain || b.isForecastUncertain,
          daily: t < 0.5 ? a.daily : b.daily,
        );
      }
    }
    return anchors.last;
  }

  /// Elevation-aware live weather & underfoot telemetry at any scrubbed
  /// [distanceKm] along [points].
  static TrailPointTelemetry telemetryAtDistance({
    required TrailRoute route,
    required List<TrailTrackPoint> points,
    required double distanceKm,
    required TrailForecastBriefing? briefing,
  }) {
    final pt = interpolateTrackPoint(points, distanceKm) ??
        TrailTrackPoint(
          lat: route.startPoint.lat,
          lon: route.startPoint.lon,
          eleM: route.highPointM.toDouble(),
          cumulativeKm: 0.0,
        );

    if (briefing == null || briefing.anchors.isEmpty) {
      final tempC = lapseAdjustTempC(
        baseTempC: 8.0,
        baseEleM: 100.0,
        targetEleM: pt.eleM,
      );
      return TrailPointTelemetry(
        distanceKm: pt.cumulativeKm,
        eleM: pt.eleM,
        lat: pt.lat,
        lon: pt.lon,
        tempC: tempC,
        feelsLikeC: computeFeelsLikeC(tempC: tempC, windMph: 14.0),
        windMph: 14.0,
        gustMph: 21.0,
        windDirDeg: 235.0,
        windCompass: compassFromDegrees(235.0),
        precipMmH: 0.0,
        skyCondition: TrailSkyCondition.cloudy,
        underfootState: classifyUnderfoot(
          past72hRainMm: 8.0,
          next24hRainMm: 2.0,
          surface: pt.surfaceType,
        ),
        clagAltitudeM: 850.0,
        freezingLevelM: 1300.0,
      );
    }

    final anchor = interpolateAnchor(briefing.anchors, pt.cumulativeKm);
    final tempC = lapseAdjustTempC(
      baseTempC: anchor.currentTempC,
      baseEleM: anchor.eleM.toDouble(),
      targetEleM: pt.eleM,
    );
    final windFactor = pt.eleM > anchor.eleM
        ? (1.0 + ((pt.eleM - anchor.eleM) / 1000.0) * 0.22).clamp(1.0, 1.30)
        : 1.0;
    final windMph = anchor.currentWindMph * windFactor;
    final gustMph = anchor.currentGustMph * windFactor;
    final feelsLike = computeFeelsLikeC(tempC: tempC, windMph: windMph);
    final clagM = computeClagAltitudeM(
      anchorEleM: anchor.eleM.toDouble(),
      tempC: anchor.currentTempC,
      dewPointC: anchor.currentDewPointC,
    );
    final freezeM = anchor.currentFreezingLevelM ??
        math.max(0.0, pt.eleM + (tempC / 0.0065));

    final sky = classifySky(
      wmoCode: anchor.currentWeatherCode,
      precipMmH: anchor.currentPrecipMmH,
      lapseTempC: tempC,
      snowfallCmH: anchor.currentSnowCmH,
    );
    final underfoot = classifyUnderfoot(
      past72hRainMm: anchor.past72hRainMm,
      next24hRainMm: anchor.next24hRainMm,
      surface: pt.surfaceType,
    );

    return TrailPointTelemetry(
      distanceKm: pt.cumulativeKm,
      eleM: pt.eleM,
      lat: pt.lat,
      lon: pt.lon,
      tempC: tempC,
      feelsLikeC: feelsLike,
      windMph: windMph,
      gustMph: gustMph,
      windDirDeg: anchor.currentWindDirDeg,
      windCompass: compassFromDegrees(anchor.currentWindDirDeg),
      precipMmH: anchor.currentPrecipMmH,
      skyCondition: sky,
      underfootState: underfoot,
      clagAltitudeM: clagM,
      freezingLevelM: freezeM,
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
          surfaceType: t < 0.5 ? a.surfaceType : b.surfaceType,
        );
      }
    }
    return points.last;
  }
}
