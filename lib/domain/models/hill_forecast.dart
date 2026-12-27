import 'dart:math' as math;

import 'ski_hill.dart';

/// Elevation-relative snow/rain line classification for natural-snow venues.
enum SnowLineBand {
  snowToBase('Snow to base', 'Snow base'),
  mixedLowerSnowUpper('Mixed lower / snow upper', 'Mixed low'),
  rainLowerSnowTop('Rain lower / snow top', 'Snow top'),
  rainToSummit('Rain to summit', 'Rain top'),
  unknown('Snow line unknown', '—'),
  notApplicable('Not applicable', '');

  const SnowLineBand(this.label, this.shortLabel);

  final String label;
  final String shortLabel;
}

/// Pure snow/rain line assessment derived from freezing level and hill elevations.
class SnowLineAssessment {
  const SnowLineAssessment({
    required this.band,
    required this.estSnowLineM,
  });

  final SnowLineBand band;
  final int? estSnowLineM;

  static SnowLineAssessment evaluate({
    required num? freezingLevelM,
    required int baseElevationM,
    required int summitElevationM,
    bool isDrySlope = false,
  }) {
    if (isDrySlope) {
      return const SnowLineAssessment(
        band: SnowLineBand.notApplicable,
        estSnowLineM: null,
      );
    }
    if (freezingLevelM == null) {
      return const SnowLineAssessment(
        band: SnowLineBand.unknown,
        estSnowLineM: null,
      );
    }

    final estSnowLineM = (freezingLevelM - 200).round().clamp(0, 4000);
    final midElevationM = ((baseElevationM + summitElevationM) / 2).round();

    final SnowLineBand band;
    if (estSnowLineM <= baseElevationM + 50) {
      band = SnowLineBand.snowToBase;
    } else if (estSnowLineM <= midElevationM) {
      band = SnowLineBand.mixedLowerSnowUpper;
    } else if (estSnowLineM <= summitElevationM - 50) {
      band = SnowLineBand.rainLowerSnowTop;
    } else {
      band = SnowLineBand.rainToSummit;
    }

    return SnowLineAssessment(
      band: band,
      estSnowLineM: estSnowLineM,
    );
  }
}

/// Estimated surface condition hint derived from past-7-day NWP model snowfall & thaw hours.
enum SnowSurfaceHint {
  freshBuild('Fresh Build'),
  freezeThawRisk('Freeze-Thaw Risk'),
  thawCycle('Thaw Cycle'),
  coldDry('Cold / Dry'),
  thinPatchy('Thin / Patchy'),
  unknown('Unknown');

  const SnowSurfaceHint(this.label);

  final String label;

  static SnowSurfaceHint fromKey(String? raw) {
    if (raw == null || raw.isEmpty) return SnowSurfaceHint.unknown;
    return SnowSurfaceHint.values.firstWhere(
      (v) => v.name == raw,
      orElse: () => SnowSurfaceHint.unknown,
    );
  }
}

/// Past 168-hour (`< now`) model snowfall & thaw trend for a natural-snow hill.
class RecentSnowTrend {
  const RecentSnowTrend({
    required this.past7dSnowfallCm,
    required this.past7dThawHours,
    required this.daysSinceLastSnow,
    required this.surfaceHint,
  });

  final double? past7dSnowfallCm;
  final int? past7dThawHours;
  final int? daysSinceLastSnow;
  final SnowSurfaceHint surfaceHint;

  static SnowSurfaceHint classifySurfaceHint({
    required double? past7dSnowfallCm,
    required int? past7dThawHours,
    required double? currentTempC,
  }) {
    if (past7dSnowfallCm == null || past7dThawHours == null) {
      return SnowSurfaceHint.unknown;
    }
    if (past7dSnowfallCm >= 5.0 && past7dThawHours >= 18) {
      if (currentTempC == null) return SnowSurfaceHint.unknown;
      if (currentTempC <= 0.0) return SnowSurfaceHint.freezeThawRisk;
    }
    if (past7dSnowfallCm >= 10.0 && past7dThawHours < 18) {
      return SnowSurfaceHint.freshBuild;
    }
    if (past7dThawHours >= 24 && past7dSnowfallCm < 10.0) {
      return SnowSurfaceHint.thawCycle;
    }
    return SnowSurfaceHint.coldDry;
  }

  String get lastSnowLabel {
    if (past7dSnowfallCm == null) return 'Last snow: --';
    final d = daysSinceLastSnow;
    if (d == null) return 'Last snow: 7d+ ago';
    if (d <= 0) return 'Last snow: Today';
    return 'Last snow: ${d}d ago';
  }

  Map<String, dynamic> toJson() {
    return {
      'past7dSnowfallCm': past7dSnowfallCm,
      'past7dThawHours': past7dThawHours,
      'daysSinceLastSnow': daysSinceLastSnow,
      'surfaceHint': surfaceHint.name,
    };
  }

  static RecentSnowTrend? fromJson(Map<String, dynamic>? json) {
    if (json == null) return null;
    final snowRaw = json['past7dSnowfallCm'];
    final thawRaw = json['past7dThawHours'];
    final daysRaw = json['daysSinceLastSnow'];
    final hintRaw = json['surfaceHint'];
    return RecentSnowTrend(
      past7dSnowfallCm: snowRaw is num ? snowRaw.toDouble() : null,
      past7dThawHours: thawRaw is num ? thawRaw.toInt() : null,
      daysSinceLastSnow: daysRaw is num ? daysRaw.toInt() : null,
      surfaceHint: SnowSurfaceHint.fromKey(hintRaw is String ? hintRaw : null),
    );
  }
}

/// 3-state NWP model agreement classification for a selected forecast window.
enum SnowModelAgreement {
  trace('Light / Trace'),
  agree('Models Agree'),
  spread('Models Split');

  const SnowModelAgreement(this.label);

  final String label;
}

/// 4 Rider-First Mountain Light States derived from Open-Meteo radiation,
/// sunshine, cloud cover, visibility, and WMO weather codes.
enum MountainLightState {
  bluebird('Bluebird', 'Bluebird'),
  brightBroken('Bright / Broken', 'Bright'),
  flatLight('Flat Light', 'Flat Light'),
  clagWhiteout('Clag / Whiteout', 'Clag');

  const MountainLightState(this.label, this.shortLabel);

  final String label;
  final String shortLabel;

  /// Classifies rider-facing light & contrast from Open-Meteo telemetry.
  /// Handles nighttime / pre-dawn low-irradiance hours and legacy caches cleanly.
  static MountainLightState classify({
    double? directRadiationWm2,
    double? diffuseRadiationWm2,
    double? sunshineDurationSec,
    double? cloudCoverLowPct,
    double? cloudCoverPct,
    double? visibilityM,
    int? weatherCode,
  }) {
    // 1. Clag / Whiteout: inside cloud (<500m vis), fog WMO 45/48, or dense low cloud
    final hasBrightBreak =
        (directRadiationWm2 ?? 0) >= 180 && (visibilityM ?? 0) >= 2000;
    if ((visibilityM != null && visibilityM < 500) ||
        weatherCode == 45 ||
        weatherCode == 48 ||
        (cloudCoverLowPct != null && cloudCoverLowPct >= 85 && !hasBrightBreak)) {
      return MountainLightState.clagWhiteout;
    }

    final totalRad = (directRadiationWm2 ?? 0) + (diffuseRadiationWm2 ?? 0);
    final hasDaylightRad = totalRad >= 15.0;

    if (hasDaylightRad) {
      final direct = directRadiationWm2 ?? 0;
      final directShare = totalRad > 0 ? direct / totalRad : 0.0;
      final clearWmo = weatherCode == null || weatherCode <= 1;
      final dryWmo = weatherCode == null || weatherCode < 51;

      if (((sunshineDurationSec != null && sunshineDurationSec >= 2400) ||
              direct >= 220 ||
              (directShare >= 0.60 && direct >= 100)) &&
          (cloudCoverPct == null || cloudCoverPct <= 35) &&
          clearWmo) {
        return MountainLightState.bluebird;
      }

      if (((sunshineDurationSec != null && sunshineDurationSec >= 900) ||
              direct >= 60 ||
              directShare >= 0.25) &&
          dryWmo) {
        return MountainLightState.brightBroken;
      }

      return MountainLightState.flatLight;
    }

    // Pre-dawn / nighttime / legacy-cache fallback without radiation telemetry.
    if ((weatherCode == 0 || weatherCode == 1) ||
        (cloudCoverPct != null &&
            cloudCoverPct <= 25 &&
            (cloudCoverLowPct ?? 0) <= 30)) {
      return MountainLightState.bluebird;
    }
    if (weatherCode == 2 ||
        (cloudCoverPct != null &&
            cloudCoverPct < 75 &&
            (weatherCode == null || weatherCode < 51))) {
      return MountainLightState.brightBroken;
    }
    return MountainLightState.flatLight;
  }
}

/// 09:00–16:00 riding-window lift wind risk tiers.
enum LiftWindRisk {
  low('Low Lift Risk'),
  moderate('Moderate Lift Risk'),
  high('High Lift Risk'),
  unknown('Wind TBC');

  const LiftWindRisk(this.label);

  final String label;

  static LiftWindRisk classify(
    double? peakGustMph, {
    int? windHoldMph,
    bool isExposedDirection = false,
  }) {
    if (peakGustMph == null) return LiftWindRisk.unknown;
    if (windHoldMph != null) {
      final effectiveHigh = isExposedDirection
          ? (windHoldMph - 3).toDouble()
          : windHoldMph.toDouble();
      final effectiveMod =
          math.min(effectiveHigh - 8.0, math.max(25.0, effectiveHigh * 0.72));
      if (peakGustMph >= effectiveHigh) return LiftWindRisk.high;
      if (peakGustMph >= effectiveMod) return LiftWindRisk.moderate;
      return LiftWindRisk.low;
    }
    if (peakGustMph >= 35.0) return LiftWindRisk.high;
    if (peakGustMph >= 25.0) return LiftWindRisk.moderate;
    return LiftWindRisk.low;
  }
}

/// Coarse 3-tier + unknown summit visibility classification.
enum SummitVisibility {
  good('Good', 'Clearer summit spells expected'),
  patchy('Patchy', 'Patchy cloud & variable visibility'),
  poor('Poor', 'Low cloud & reduced visibility expected'),
  unknown('Unknown', 'Visibility telemetry unavailable');

  const SummitVisibility(this.label, this.description);

  final String label;
  final String description;

  /// Classifies summit visibility from Open-Meteo `visibility` (metres) and
  /// `cloud_cover_low` (%). Returns [unknown] when both inputs are missing.
  static SummitVisibility classify({
    required double? visibilityM,
    required double? cloudCoverLowPct,
  }) {
    if (visibilityM == null && cloudCoverLowPct == null) {
      return SummitVisibility.unknown;
    }
    if (visibilityM != null && visibilityM < 1000) {
      return SummitVisibility.poor;
    }
    if ((visibilityM != null && visibilityM <= 5000) ||
        (cloudCoverLowPct != null && cloudCoverLowPct >= 50)) {
      return SummitVisibility.patchy;
    }
    return SummitVisibility.good;
  }
}

/// Coarse WMO weather condition mapped from Open-Meteo `weather_code`.
enum WmoWeatherCondition {
  clear('Clear'),
  partlyCloudy('Partly Cloudy'),
  overcast('Overcast'),
  fog('Fog'),
  rain('Rain'),
  sleet('Sleet'),
  snow('Snow'),
  unknown('Unknown');

  const WmoWeatherCondition(this.label);

  final String label;

  static WmoWeatherCondition fromCode(int? code) {
    if (code == null) return WmoWeatherCondition.unknown;
    switch (code) {
      case 0:
      case 1:
        return WmoWeatherCondition.clear;
      case 2:
        return WmoWeatherCondition.partlyCloudy;
      case 3:
        return WmoWeatherCondition.overcast;
      case 45:
      case 48:
        return WmoWeatherCondition.fog;
      case 56:
      case 57:
      case 66:
      case 67:
        return WmoWeatherCondition.sleet;
      case 71:
      case 73:
      case 75:
      case 77:
      case 85:
      case 86:
        return WmoWeatherCondition.snow;
      case 51:
      case 53:
      case 55:
      case 61:
      case 63:
      case 65:
      case 80:
      case 81:
      case 82:
      case 95:
      case 96:
      case 99:
        return WmoWeatherCondition.rain;
      default:
        return WmoWeatherCondition.unknown;
    }
  }
}

/// Directional base-temperature trend comparing current temperature with +6h/+12h.
enum TempMicroTrend {
  warming('↑', 'Warming'),
  cooling('↓', 'Cooling'),
  steady('→', 'Steady'),
  unknown('', 'Unknown');

  const TempMicroTrend(this.symbol, this.label);

  final String symbol;
  final String label;

  static TempMicroTrend evaluate({
    required double? currentTempC,
    double? plus6hTempC,
    double? plus12hTempC,
    double thresholdC = 0.8,
  }) {
    final double? future;
    if (plus6hTempC != null && plus12hTempC != null) {
      future = (plus6hTempC + plus12hTempC) / 2.0;
    } else {
      future = plus6hTempC ?? plus12hTempC;
    }
    if (currentTempC == null || future == null) {
      return TempMicroTrend.unknown;
    }
    final delta = future - currentTempC;
    if (delta >= thresholdC) return TempMicroTrend.warming;
    if (delta <= -thresholdC) return TempMicroTrend.cooling;
    return TempMicroTrend.steady;
  }
}

/// Single hourly point in the forward forecast window.
class HourlyForecastPoint {
  const HourlyForecastPoint({
    required this.time,
    required this.baseTempC,
    required this.summitTempC,
    required this.freezingLevelM,
    required this.summitGustMph,
    required this.snowfallCm,
    this.weatherCode,
    this.windDirectionDeg,
    this.ukmoSnowCm,
    this.ecmwfSnowCm,
    this.gfsSnowCm,
    this.visibilityM,
    this.cloudCoverLowPct,
    this.rainMm,
    this.cloudCoverPct,
    this.directRadiationWm2,
    this.diffuseRadiationWm2,
    this.sunshineDurationSec,
    this.baseVisibilityM,
    this.baseCloudCoverLowPct,
    this.baseCloudCoverPct,
    this.baseDirectRadiationWm2,
    this.baseDiffuseRadiationWm2,
    this.baseSunshineDurationSec,
    this.baseWeatherCode,
    this.midTempC,
    this.midFeelsLikeC,
    this.midGustMph,
    this.midWindMph,
    this.midWindDirectionDeg,
    this.snowDepthCm,
    this.ukmoSnowDepthCm,
    this.ecmwfSnowDepthCm,
    this.gfsSnowDepthCm,
    this.baseRainMm,
  });

  final DateTime time;
  final double? baseTempC;
  final double? summitTempC;
  final double? freezingLevelM;
  final double? summitGustMph;
  final double snowfallCm;
  final int? weatherCode;
  final double? windDirectionDeg;
  final double? ukmoSnowCm;
  final double? ecmwfSnowCm;
  final double? gfsSnowCm;
  final double? visibilityM;
  final double? cloudCoverLowPct;
  final double? rainMm;
  final double? cloudCoverPct;
  final double? directRadiationWm2;
  final double? diffuseRadiationWm2;
  final double? sunshineDurationSec;
  final double? baseVisibilityM;
  final double? baseCloudCoverLowPct;
  final double? baseCloudCoverPct;
  final double? baseDirectRadiationWm2;
  final double? baseDiffuseRadiationWm2;
  final double? baseSunshineDurationSec;
  final int? baseWeatherCode;
  final double? midTempC;
  final double? midFeelsLikeC;
  final double? midGustMph;
  final double? midWindMph;
  final double? midWindDirectionDeg;
  final double? snowDepthCm;
  final double? ukmoSnowDepthCm;
  final double? ecmwfSnowDepthCm;
  final double? gfsSnowDepthCm;
  final double? baseRainMm;

  double? get slopesTempC => midTempC ?? summitTempC ?? baseTempC;
  double? get slopesFeelsLikeC => midFeelsLikeC;
  double? get slopesGustMph => midGustMph ?? summitGustMph;
  double? get slopesWindDirDeg => midWindDirectionDeg ?? windDirectionDeg;

  MountainLightState get summitLightState => MountainLightState.classify(
        directRadiationWm2: directRadiationWm2,
        diffuseRadiationWm2: diffuseRadiationWm2,
        sunshineDurationSec: sunshineDurationSec,
        cloudCoverLowPct: cloudCoverLowPct,
        cloudCoverPct: cloudCoverPct,
        visibilityM: visibilityM,
        weatherCode: weatherCode,
      );

  bool get isExtendedOutlook =>
      ukmoSnowCm == null && (ecmwfSnowCm != null || gfsSnowCm != null);
}

/// Past 48-hour (`< now`) weather summary for surface condition classification.
class Past48hSummary {
  const Past48hSummary({
    required this.snowfallCm,
    required this.thawHours,
    required this.minSummitTempC,
    required this.maxSummitTempC,
    required this.hadRainOrSleet,
  });

  final double? snowfallCm;
  final int? thawHours;
  final double? minSummitTempC;
  final double? maxSummitTempC;
  final bool hadRainOrSleet;
}

/// Current weather conditions at a single elevation (Base or Summit).
class ElevationWeatherSnapshot {
  const ElevationWeatherSnapshot({
    required this.tempC,
    required this.feelsLikeC,
    required this.windMph,
    required this.gustMph,
    required this.weatherCode,
    this.windDirectionDeg,
    this.visibilityM,
    this.cloudCoverLowPct,
    this.cloudCoverPct,
    this.visibilityTier = SummitVisibility.unknown,
    this.directRadiationWm2,
    this.diffuseRadiationWm2,
    this.sunshineDurationSec,
    this.lightState,
  });

  final double? tempC;
  final double? feelsLikeC;
  final double? windMph;
  final double? gustMph;
  final int? weatherCode;
  final double? windDirectionDeg;
  final double? visibilityM;
  final double? cloudCoverLowPct;
  final double? cloudCoverPct;
  final SummitVisibility visibilityTier;
  final double? directRadiationWm2;
  final double? diffuseRadiationWm2;
  final double? sunshineDurationSec;
  final MountainLightState? lightState;

  MountainLightState get resolvedLightState =>
      lightState ??
      MountainLightState.classify(
        directRadiationWm2: directRadiationWm2,
        diffuseRadiationWm2: diffuseRadiationWm2,
        sunshineDurationSec: sunshineDurationSec,
        cloudCoverLowPct: cloudCoverLowPct,
        cloudCoverPct: cloudCoverPct,
        visibilityM: visibilityM,
        weatherCode: weatherCode,
      );
}

/// 7-day snowfall totals from a single NWP weather model.
class ModelSnowTotals {
  const ModelSnowTotals({
    required this.modelId,
    required this.modelLabel,
    required this.next24hCm,
    required this.next72hCm,
    required this.next7dCm,
    required this.dailyCm,
  });

  final String modelId;
  final String modelLabel;
  final double next24hCm;
  final double next72hCm;
  final double next7dCm;
  final List<double> dailyCm;
}

/// Daily mountain summary combining all 3 NWP models + daylight summit metrics.
class DailyMountainSummary {
  const DailyMountainSummary({
    required this.date,
    required this.ukmoSnowCm,
    required this.ecmwfSnowCm,
    required this.gfsSnowCm,
    required this.minSummitTempC,
    required this.maxSummitGustMph,
    required this.minFreezingLevelM,
    this.daylightFreezingLevelM,
    this.visibility = SummitVisibility.unknown,
    this.lightState = MountainLightState.flatLight,
    this.dominantWeatherCode,
    this.amPeakGustMph,
    this.pmPeakGustMph,
    this.isExtendedOutlook = false,
    this.minMidTempC,
    this.maxMidGustMph,
    this.dominantWindDirectionDeg,
  });

  final DateTime date;
  final double ukmoSnowCm;
  final double ecmwfSnowCm;
  final double gfsSnowCm;
  final double? minSummitTempC;
  final double? maxSummitGustMph;
  final double? minFreezingLevelM;
  final double? daylightFreezingLevelM;
  final SummitVisibility visibility;
  final MountainLightState lightState;
  final int? dominantWeatherCode;
  final double? amPeakGustMph;
  final double? pmPeakGustMph;
  final bool isExtendedOutlook;
  final double? minMidTempC;
  final double? maxMidGustMph;
  final double? dominantWindDirectionDeg;

  double? get slopesMinTempC => minMidTempC ?? minSummitTempC;
  double? get slopesMaxGustMph => maxMidGustMph ?? maxSummitGustMph;

  double get averageSnowCm => isExtendedOutlook
      ? (ecmwfSnowCm + gfsSnowCm) / 2.0
      : (ukmoSnowCm + ecmwfSnowCm + gfsSnowCm) / 3.0;

  SnowLineAssessment snowLineForHill(SkiHill hill) {
    return SnowLineAssessment.evaluate(
      freezingLevelM: daylightFreezingLevelM ?? minFreezingLevelM,
      baseElevationM: hill.baseElevationM,
      summitElevationM: hill.summitElevationM,
      isDrySlope: hill.category == HillCategory.drySlopes,
    );
  }
}

/// Complete Base + Summit multi-model forecast for one ski hill.
class HillForecast {
  const HillForecast({
    required this.hillId,
    required this.fetchedAt,
    required this.baseCurrent,
    required this.summitCurrent,
    required this.currentFreezingLevelM,
    required this.modelSnowDepthCm,
    required this.models,
    required this.daily,
    this.daily14 = const [],
    this.next24Hours = const [],
    this.next7dHourly = const [],
    this.next14dHourly = const [],
    this.past7dHourly = const [],
    this.recentSnowTrend,
    this.past48h,
    this.hasPrecipNext24h = false,
    this.midCurrent,
    this.baseSnowDepthCm,
    this.summitSnowDepthCm,
  });

  final String hillId;
  final DateTime fetchedAt;
  final ElevationWeatherSnapshot baseCurrent;
  final ElevationWeatherSnapshot summitCurrent;
  final double? currentFreezingLevelM;
  final double? modelSnowDepthCm;
  final List<ModelSnowTotals> models;
  final List<DailyMountainSummary> daily;
  final List<DailyMountainSummary> daily14;
  final List<HourlyForecastPoint> next24Hours;
  final List<HourlyForecastPoint> next7dHourly;
  final List<HourlyForecastPoint> next14dHourly;
  final List<HourlyForecastPoint> past7dHourly;
  final RecentSnowTrend? recentSnowTrend;
  final Past48hSummary? past48h;
  final bool hasPrecipNext24h;
  final ElevationWeatherSnapshot? midCurrent;
  final double? baseSnowDepthCm;
  final double? summitSnowDepthCm;

  ElevationWeatherSnapshot get slopesCurrent => midCurrent ?? summitCurrent;

  MountainLightState get currentSummitLightState =>
      summitCurrent.resolvedLightState;

  MountainLightState get currentSlopesLightState =>
      slopesCurrent.resolvedLightState;

  MountainLightState get currentBaseLightState =>
      baseCurrent.resolvedLightState;

  WmoWeatherCondition get currentSlopesCondition =>
      WmoWeatherCondition.fromCode(
        slopesCurrent.weatherCode ??
            summitCurrent.weatherCode ??
            baseCurrent.weatherCode,
      );

  bool get isCloudInversion {
    final summitClearOrBright =
        currentSummitLightState == MountainLightState.bluebird ||
            currentSummitLightState == MountainLightState.brightBroken;
    if (!summitClearOrBright) return false;
    final baseClagged =
        currentBaseLightState == MountainLightState.clagWhiteout ||
            currentBaseLightState == MountainLightState.flatLight ||
            (baseCurrent.cloudCoverLowPct ?? 0) >= 65;
    final thermalInversion = summitCurrent.tempC != null &&
        baseCurrent.tempC != null &&
        summitCurrent.tempC! > baseCurrent.tempC! + 0.3;
    return baseClagged || thermalInversion;
  }

  WmoWeatherCondition get currentCondition => WmoWeatherCondition.fromCode(
        summitCurrent.weatherCode ?? baseCurrent.weatherCode,
      );

  TempMicroTrend get baseTempTrend {
    final plus6h = next24Hours.length > 6 ? next24Hours[6].baseTempC : null;
    final plus12h = next24Hours.length > 12 ? next24Hours[12].baseTempC : null;
    return TempMicroTrend.evaluate(
      currentTempC: baseCurrent.tempC,
      plus6hTempC: plus6h,
      plus12hTempC: plus12h,
    );
  }

  SnowLineAssessment snowLineForHill(SkiHill hill) {
    return SnowLineAssessment.evaluate(
      freezingLevelM: currentFreezingLevelM,
      baseElevationM: hill.baseElevationM,
      summitElevationM: hill.summitElevationM,
      isDrySlope: hill.category == HillCategory.drySlopes,
    );
  }

  /// True when current WMO weather codes (>= 51) or next-24h series indicate precipitation.
  bool get isPrecipitationForecast {
    if (hasPrecipNext24h) return true;
    final summitCode = summitCurrent.weatherCode;
    final baseCode = baseCurrent.weatherCode;
    if (summitCode != null && summitCode >= 51) return true;
    if (baseCode != null && baseCode >= 51) return true;
    return consensus24hSnowCm > 0.0;
  }

  HillForecast copyWith({
    RecentSnowTrend? recentSnowTrend,
    Past48hSummary? past48h,
  }) {
    return HillForecast(
      hillId: hillId,
      fetchedAt: fetchedAt,
      baseCurrent: baseCurrent,
      summitCurrent: summitCurrent,
      midCurrent: midCurrent,
      currentFreezingLevelM: currentFreezingLevelM,
      modelSnowDepthCm: modelSnowDepthCm,
      baseSnowDepthCm: baseSnowDepthCm,
      summitSnowDepthCm: summitSnowDepthCm,
      models: models,
      daily: daily,
      daily14: daily14,
      next24Hours: next24Hours,
      next7dHourly: next7dHourly,
      next14dHourly: next14dHourly,
      past7dHourly: past7dHourly,
      recentSnowTrend: recentSnowTrend ?? this.recentSnowTrend,
      past48h: past48h ?? this.past48h,
      hasPrecipNext24h: hasPrecipNext24h,
    );
  }

  double get consensus24hSnowCm => _average((m) => m.next24hCm);

  double get consensus72hSnowCm => _average((m) => m.next72hCm);

  double get consensus7dSnowCm => _average((m) => m.next7dCm);

  double get modelSpread7dCm {
    if (models.isEmpty) return 0;
    final values = models.map((m) => m.next7dCm).toList();
    return values.reduce(math.max) - values.reduce(math.min);
  }

  /// True when significant snowfall (> 10 cm) coincides with strong gusts (>= 35 mph).
  static bool hasWindScourRisk({
    required double snowCm,
    required double? gustMph,
  }) {
    return snowCm > 10.0 && gustMph != null && gustMph >= 35.0;
  }

  /// Window-aware 3-state model snowfall agreement (`trace` / `agree` / `spread`).
  SnowModelAgreement snowAgreementFor(
    double Function(ModelSnowTotals) selector,
  ) {
    if (models.isEmpty) return SnowModelAgreement.trace;
    final values = models.map(selector).toList();
    final maxVal = values.reduce(math.max);
    if (maxVal < 3.0) return SnowModelAgreement.trace;
    if (models.length < 2) return SnowModelAgreement.agree;
    final minVal = values.reduce(math.min);
    final spread = maxVal - minVal;
    if (spread > 8.0 && spread > maxVal * 0.40) {
      return SnowModelAgreement.spread;
    }
    if (minVal >= 5.0 || spread <= maxVal * 0.40) {
      return SnowModelAgreement.agree;
    }
    return SnowModelAgreement.spread;
  }

  SnowModelAgreement get agreement24h => snowAgreementFor((m) => m.next24hCm);

  SnowModelAgreement get agreement72h => snowAgreementFor((m) => m.next72hCm);

  SnowModelAgreement get agreement7d => snowAgreementFor((m) => m.next7dCm);

  /// True when all 3 models agree on a meaningful 72h snowfall (>5cm or <=40% spread).
  bool get modelsAgreeOnDump => agreement72h == SnowModelAgreement.agree;

  double _average(double Function(ModelSnowTotals) selector) {
    if (models.isEmpty) return 0;
    final sum = models.fold<double>(0, (acc, m) => acc + selector(m));
    return sum / models.length;
  }
}
