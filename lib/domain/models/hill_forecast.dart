import 'dart:math' as math;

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

/// Current weather conditions at a single elevation (Base or Summit).
class ElevationWeatherSnapshot {
  const ElevationWeatherSnapshot({
    required this.tempC,
    required this.feelsLikeC,
    required this.windMph,
    required this.gustMph,
    required this.weatherCode,
    this.visibilityM,
    this.cloudCoverLowPct,
    this.cloudCoverPct,
    this.visibilityTier = SummitVisibility.unknown,
  });

  final double? tempC;
  final double? feelsLikeC;
  final double? windMph;
  final double? gustMph;
  final int? weatherCode;
  final double? visibilityM;
  final double? cloudCoverLowPct;
  final double? cloudCoverPct;
  final SummitVisibility visibilityTier;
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
    this.visibility = SummitVisibility.unknown,
  });

  final DateTime date;
  final double ukmoSnowCm;
  final double ecmwfSnowCm;
  final double gfsSnowCm;
  final double? minSummitTempC;
  final double? maxSummitGustMph;
  final double? minFreezingLevelM;
  final SummitVisibility visibility;

  double get averageSnowCm => (ukmoSnowCm + ecmwfSnowCm + gfsSnowCm) / 3.0;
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
  });

  final String hillId;
  final DateTime fetchedAt;
  final ElevationWeatherSnapshot baseCurrent;
  final ElevationWeatherSnapshot summitCurrent;
  final double? currentFreezingLevelM;
  final double? modelSnowDepthCm;
  final List<ModelSnowTotals> models;
  final List<DailyMountainSummary> daily;

  double get consensus24hSnowCm => _average((m) => m.next24hCm);

  double get consensus72hSnowCm => _average((m) => m.next72hCm);

  double get consensus7dSnowCm => _average((m) => m.next7dCm);

  double get modelSpread7dCm {
    if (models.isEmpty) return 0;
    final values = models.map((m) => m.next7dCm).toList();
    return values.reduce(math.max) - values.reduce(math.min);
  }

  /// True when all 3 models agree on a meaningful snowfall (>5cm) or tight spread (<40%).
  bool get modelsAgreeOnDump {
    if (models.length < 2) return false;
    final values = models.map((m) => m.next72hCm).toList();
    final minVal = values.reduce(math.min);
    final maxVal = values.reduce(math.max);
    if (maxVal < 3.0) return false;
    if (minVal >= 5.0) return true;
    return (maxVal - minVal) <= maxVal * 0.4;
  }

  double _average(double Function(ModelSnowTotals) selector) {
    if (models.isEmpty) return 0;
    final sum = models.fold<double>(0, (acc, m) => acc + selector(m));
    return sum / models.length;
  }
}
