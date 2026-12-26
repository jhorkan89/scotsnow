import 'dart:math' as math;

import '../models/hill_forecast.dart';
import '../models/ski_hill.dart';
import 'send_it_calculator.dart';

/// Compass direction + leeward loading + resort-specific lift-hold assessment.
class WindLoadingAssessment {
  const WindLoadingAssessment({
    required this.compassDirection,
    required this.leewardAspect,
    required this.gustMph,
    required this.risk,
    required this.summaryLine,
  });

  final String? compassDirection;
  final String? leewardAspect;
  final double? gustMph;
  final WindHoldRisk risk;
  final String summaryLine;
}

/// Scottish-specific snow surface classification.
enum ScottishSurfaceType {
  coldPow('Cold Pow'),
  windPackedChalk('Wind-Packed Chalk'),
  wetCement('Wet Cement'),
  springCorn('Spring Corn'),
  bulletproofIce('Bulletproof Ice'),
  thinPatchy('Thin / Patchy'),
  unknown('Surface TBC');

  const ScottishSurfaceType(this.label);
  final String label;
}

class ScottishSurfaceAssessment {
  const ScottishSurfaceAssessment({
    required this.type,
    required this.gearCallout,
    required this.reason,
  });

  final ScottishSurfaceType type;
  final String gearCallout;
  final String reason;
}

/// Scottish-specific summit visibility and thermal inversion classification.
enum ScottishVisibilityState {
  bluebird('Bluebird'),
  clearBelow('Clear Below'),
  claggedIn('Clagged In (Low-Light Lens)'),
  inversionLikely('Inversion Likely'),
  unknown('Vis TBC');

  const ScottishVisibilityState(this.defaultLabel);
  final String defaultLabel;
}

class ScottishVisibilityAssessment {
  const ScottishVisibilityAssessment({
    required this.state,
    required this.shortLabel,
    required this.reason,
    this.cloudBaseM,
  });

  final ScottishVisibilityState state;
  final String shortLabel;
  final String reason;
  final int? cloudBaseM;
}

/// Rider-first light & cloud-inversion assessment built on the 4-state
/// [MountainLightState] engine.
class MountainLightAssessment {
  const MountainLightAssessment({
    required this.state,
    required this.isCloudInversion,
    required this.displayLabel,
    required this.shortLabel,
    required this.reason,
  });

  final MountainLightState state;
  final bool isCloudInversion;
  final String displayLabel;
  final String shortLabel;
  final String reason;
}

/// Pure, unit-tested Scottish mountain intelligence classifiers.
class ScottishIntelligence {
  const ScottishIntelligence._();

  static MountainLightAssessment evaluateLight({
    required SkiHill hill,
    required HillForecast forecast,
  }) {
    final summitState = forecast.currentSummitLightState;
    final inversion = forecast.isCloudInversion;
    final visM = forecast.summitCurrent.visibilityM;
    final lowCloud = forecast.summitCurrent.cloudCoverLowPct;
    final directRad = forecast.summitCurrent.directRadiationWm2;

    if (inversion) {
      return MountainLightAssessment(
        state: summitState,
        isCloudInversion: true,
        displayLabel: 'Cloud Inversion',
        shortLabel: 'Cloud Inversion',
        reason:
            'Valley clag or low cloud trapped near base (${hill.baseElevationM}m) while upper slopes (${hill.summitElevationM}m) sit in ${summitState.label}.',
      );
    }

    final reason = switch (summitState) {
      MountainLightState.bluebird =>
        'High direct sun${directRad != null ? ' (${directRad.round()} W/m²)' : ''} and clear skies — crisp snow definition.',
      MountainLightState.brightBroken =>
        'Mixed sun and cloud giving decent surface contrast across the hill.',
      MountainLightState.flatLight =>
        'Overcast diffuse sky with low direct sun — pack high-contrast amber/rose goggles.',
      MountainLightState.clagWhiteout =>
        'Dense low cloud${visM != null ? ' (~${visM.round()}m vis)' : ''}${lowCloud != null ? ' • ${lowCloud.round()}% low cloud' : ''} — inside the cloud.',
    };

    return MountainLightAssessment(
      state: summitState,
      isCloudInversion: false,
      displayLabel: summitState.label,
      shortLabel: summitState.shortLabel,
      reason: reason,
    );
  }

  static const _compassPoints = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];

  static String compassFromDegrees(double deg) {
    final normalized = ((deg % 360) + 360) % 360;
    final idx = ((normalized + 22.5) ~/ 45) % 8;
    return _compassPoints[idx];
  }

  static String leewardAspect(double deg) {
    return compassFromDegrees((deg + 180) % 360);
  }

  static WindLoadingAssessment evaluateWindLoading({
    required SkiHill hill,
    required HillForecast forecast,
  }) {
    final deg = forecast.summitCurrent.windDirectionDeg;
    final gust = forecast.summitCurrent.gustMph;
    final risk = SendItCalculator.classifyWindRisk(
      gust,
      profile: WindProfile.forHill(hill),
    );

    if (deg == null || gust == null) {
      return WindLoadingAssessment(
        compassDirection: deg != null ? compassFromDegrees(deg) : null,
        leewardAspect: deg != null ? leewardAspect(deg) : null,
        gustMph: gust,
        risk: risk,
        summaryLine: 'Wind direction unavailable • ${risk.label}',
      );
    }

    final from = compassFromDegrees(deg);
    final lee = leewardAspect(deg);
    final riskNote = switch (risk) {
      WindHoldRisk.low => 'Low lift-hold risk',
      WindHoldRisk.moderate => 'Moderate lift-hold risk',
      WindHoldRisk.high => _highWindExposureNote(hill.id, from),
      WindHoldRisk.unknown => 'Wind unknown',
    };

    return WindLoadingAssessment(
      compassDirection: from,
      leewardAspect: lee,
      gustMph: gust,
      risk: risk,
      summaryLine:
          '$from ${gust.round()} mph → loading $lee gullies • $riskNote',
    );
  }

  static String _highWindExposureNote(String hillId, String fromDir) {
    switch (hillId) {
      case 'glencoe':
        return 'Access chair & summit exposed ($fromDir)';
      case 'nevis_range':
        return 'Gondola / Back Corries high wind-hold risk';
      case 'cairngorm':
        return 'Funicular & top tows exposed ($fromDir)';
      case 'glenshee':
        return 'Upper Cairnwell & Glas Maol wind-hold risk';
      case 'lecht':
        return 'Ridge tows exposed ($fromDir)';
      default:
        return 'High lift-hold risk';
    }
  }

  static ScottishSurfaceAssessment evaluateSurface({
    required SkiHill hill,
    required HillForecast forecast,
    bool hasOpenPistes = false,
  }) {
    final modelDepth = forecast.modelSnowDepthCm;
    if (hill.category.isRealSnow &&
        modelDepth != null &&
        modelDepth < 3.0 &&
        !hasOpenPistes) {
      return ScottishSurfaceAssessment(
        type: ScottishSurfaceType.thinPatchy,
        gearCallout: 'Rock skis / early-season care — bare heather & rock exposed.',
        reason:
            'Model snowpack depth is only ~${modelDepth.toStringAsFixed(0)} cm with no open pistes reported.',
      );
    }

    final summitTemp = forecast.summitCurrent.tempC;
    final baseTemp = forecast.baseCurrent.tempC;
    final gust = forecast.summitCurrent.gustMph;
    if (summitTemp == null && baseTemp == null) {
      return const ScottishSurfaceAssessment(
        type: ScottishSurfaceType.unknown,
        gearCallout: 'Telemetry unavailable',
        reason: 'Current summit and base temperatures are missing.',
      );
    }

    final sTemp = summitTemp ?? baseTemp!;
    final bTemp = baseTemp ?? sTemp;
    final past = forecast.past48h;
    final recentSnow =
        (past?.snowfallCm ?? 0.0) + math.min(6.0, forecast.consensus24hSnowCm);
    final thawHours = past?.thawHours ?? 0;
    final hadRain = past?.hadRainOrSleet ?? false;
    final minPastSummit = past?.minSummitTempC ?? sTemp;
    final windSpeed = gust ?? forecast.summitCurrent.windMph ?? 15.0;

    // 1. Cold Pow: cold summit + meaningful fresh snow + calmer wind.
    if (sTemp <= -1.0 && recentSnow >= 5.0 && windSpeed < 30.0) {
      return ScottishSurfaceAssessment(
        type: ScottishSurfaceType.coldPow,
        gearCallout: 'Fresh dry powder — wider skis/board shine.',
        reason:
            'Summit ${sTemp.toStringAsFixed(1)}°C with ~${recentSnow.toStringAsFixed(0)} cm recent/incoming snow and lighter gusts (${windSpeed.round()} mph).',
      );
    }

    // 2. Wind-Packed Chalk: cold summit + snow + strong Scottish winds.
    if (sTemp <= 0.0 && recentSnow >= 3.0 && windSpeed >= 30.0) {
      return ScottishSurfaceAssessment(
        type: ScottishSurfaceType.windPackedChalk,
        gearCallout: 'Wind-scoured ridges & firm chalk in leeward gullies.',
        reason:
            'Summit ${sTemp.toStringAsFixed(1)}°C with ${windSpeed.round()} mph gusts redistributing ~${recentSnow.toStringAsFixed(0)} cm snow.',
      );
    }

    // 3. Bulletproof Ice: prior thaw or rain refrozen hard at summit.
    if (sTemp <= -1.0 && (thawHours >= 6 || hadRain) && recentSnow < 3.0) {
      return ScottishSurfaceAssessment(
        type: ScottishSurfaceType.bulletproofIce,
        gearCallout: 'Refrozen crust — sharp edges essential.',
        reason:
            'Summit refroze to ${sTemp.toStringAsFixed(1)}°C after ${thawHours}h above +1°C${hadRain ? ' and rain' : ''} with minimal fresh cover.',
      );
    }

    // 4. Wet Cement: warm base/summit with active wet snow or rain/sleet.
    if (bTemp > 1.0 &&
        sTemp > -0.5 &&
        (forecast.isPrecipitationForecast || recentSnow >= 2.0)) {
      return ScottishSurfaceAssessment(
        type: ScottishSurfaceType.wetCement,
        gearCallout: 'Heavy wet snow lower down — wax for warm conditions.',
        reason:
            'Base ${bTemp.toStringAsFixed(1)}°C / summit ${sTemp.toStringAsFixed(1)}°C with active precipitation.',
      );
    }

    // 5. Spring Corn: sub-zero overnight followed by gentle daytime soften.
    if (sTemp >= 0.5 && minPastSummit <= -0.5 && !forecast.isPrecipitationForecast) {
      return ScottishSurfaceAssessment(
        type: ScottishSurfaceType.springCorn,
        gearCallout: 'Softening spring corn — best riding late morning.',
        reason:
            'Overnight freeze (${minPastSummit.toStringAsFixed(1)}°C) softening to ${sTemp.toStringAsFixed(1)}°C under dry skies.',
      );
    }

    // 6. Cold & dry fallback.
    if (sTemp <= 0.0) {
      return ScottishSurfaceAssessment(
        type: ScottishSurfaceType.windPackedChalk,
        gearCallout: 'Firm cold piste — check leeward hollows for softer drift.',
        reason:
            'Cold summit (${sTemp.toStringAsFixed(1)}°C) with low recent snowfall (${recentSnow.toStringAsFixed(1)} cm).',
      );
    }

    return ScottishSurfaceAssessment(
      type: ScottishSurfaceType.wetCement,
      gearCallout: 'Soft, damp snowpack — stick to main groomed runs.',
      reason:
          'Positive summit (${sTemp.toStringAsFixed(1)}°C) and base (${bTemp.toStringAsFixed(1)}°C) temperatures.',
    );
  }

  static ScottishVisibilityAssessment evaluateVisibility({
    required SkiHill hill,
    required HillForecast forecast,
  }) {
    final visM = forecast.summitCurrent.visibilityM;
    final lowCloud = forecast.summitCurrent.cloudCoverLowPct;
    final totalCloud = forecast.summitCurrent.cloudCoverPct;
    final baseTemp = forecast.baseCurrent.tempC;
    final summitTemp = forecast.summitCurrent.tempC;

    if (visM == null && lowCloud == null && totalCloud == null) {
      return const ScottishVisibilityAssessment(
        state: ScottishVisibilityState.unknown,
        shortLabel: 'Vis TBC',
        reason: 'Visibility and cloud-cover telemetry unavailable.',
      );
    }

    final summitClear =
        (visM != null && visM >= 8000) || (totalCloud != null && totalCloud < 35);
    final thermalInversion =
        summitTemp != null && baseTemp != null && summitTemp > baseTemp + 0.3;
    final valleyFog = lowCloud != null && lowCloud >= 65 && summitClear;

    if (summitClear && (thermalInversion || valleyFog)) {
      return ScottishVisibilityAssessment(
        state: ScottishVisibilityState.inversionLikely,
        shortLabel: 'Inversion Likely',
        reason: thermalInversion
            ? 'Summit (${summitTemp.toStringAsFixed(1)}°C) is warmer than base (${baseTemp.toStringAsFixed(1)}°C) with clear upper visibility.'
            : 'Valley low cloud (${lowCloud!.round()}%) trapped below clear upper slopes.',
      );
    }

    if ((visM != null && visM < 1500) ||
        ((lowCloud ?? 0) >= 80 && (totalCloud ?? 80) >= 80)) {
      return ScottishVisibilityAssessment(
        state: ScottishVisibilityState.claggedIn,
        shortLabel: 'Clagged In (Low-Light Lens)',
        reason:
            'Dense cloud/fog at summit${visM != null ? ' (~${(visM / 1000).toStringAsFixed(1)} km vis)' : ''}. Pack amber/rose goggles.',
      );
    }

    if ((totalCloud != null && totalCloud <= 30) &&
        (visM == null || visM >= 8000)) {
      return const ScottishVisibilityAssessment(
        state: ScottishVisibilityState.bluebird,
        shortLabel: 'Bluebird',
        reason: 'Clear skies and crisp long-range mountain visibility.',
      );
    }

    // Estimate cloud base inside resort vertical band.
    final cloudFrac = ((lowCloud ?? totalCloud ?? 50) / 100.0).clamp(0.0, 1.0);
    final rawBase = hill.summitElevationM -
        cloudFrac * (hill.summitElevationM - hill.baseElevationM) * 0.85;
    final cloudBaseM = ((rawBase / 50).round() * 50)
        .clamp(hill.baseElevationM, hill.summitElevationM);

    return ScottishVisibilityAssessment(
      state: ScottishVisibilityState.clearBelow,
      shortLabel: 'Clear Below ${cloudBaseM}m',
      cloudBaseM: cloudBaseM,
      reason:
          'Patchy low cloud (~${(lowCloud ?? totalCloud ?? 50).round()}%) clipping upper terrain above ~${cloudBaseM}m.',
    );
  }
}
