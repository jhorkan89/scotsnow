import 'dart:math' as math;

import '../models/hill_coverage.dart';
import '../models/hill_forecast.dart';
import '../models/ski_hill.dart';

/// Wind-hold risk tier derived from summit wind gusts.
enum WindHoldRisk {
  low('Low Wind'),
  moderate('Gusty — Surface Tows'),
  high('High Wind-Hold Risk');

  const WindHoldRisk(this.label);

  final String label;
}

/// Named origin hubs for drive-distance sorting.
class HomeHub {
  const HomeHub({
    required this.name,
    required this.latitude,
    required this.longitude,
  });

  final String name;
  final double latitude;
  final double longitude;

  static const List<HomeHub> presets = [
    HomeHub(name: 'Newcastle', latitude: 54.9783, longitude: -1.6178),
    HomeHub(name: 'Edinburgh', latitude: 55.9533, longitude: -3.1883),
    HomeHub(name: 'Glasgow', latitude: 55.8642, longitude: -4.2518),
    HomeHub(name: 'Aberdeen', latitude: 57.1497, longitude: -2.0943),
  ];

  static HomeHub byName(String name) {
    return presets.firstWhere(
      (h) => h.name == name,
      orElse: () => presets.first,
    );
  }
}

/// Decision-support assessment for a single hill at 6:30 AM.
class SendItAssessment {
  const SendItAssessment({
    required this.score,
    required this.verdictLabel,
    required this.windRisk,
    required this.distanceMiles,
  });

  final int score;
  final String verdictLabel;
  final WindHoldRisk windRisk;
  final int distanceMiles;
}

/// Computes Send-It score, Wind-Hold risk, and Haversine distance.
class SendItCalculator {
  const SendItCalculator._();

  static WindHoldRisk classifyWindRisk(double summitGustMph) {
    if (summitGustMph >= 48) return WindHoldRisk.high;
    if (summitGustMph >= 35) return WindHoldRisk.moderate;
    return WindHoldRisk.low;
  }

  static SendItAssessment evaluate({
    required SkiHill hill,
    required HillCoverage coverage,
    required HillForecast? forecast,
    required HomeHub hub,
  }) {
    final gust = forecast?.summitCurrent.gustMph ?? 15.0;
    final windRisk = classifyWindRisk(gust);
    final distanceMiles = haversineMiles(
      hub.latitude,
      hub.longitude,
      hill.latitude,
      hill.longitude,
    );

    if (hill.category == HillCategory.drySlopes) {
      final score = coverage.operationStatus == LiftOperationStatus.open ? 65 : 30;
      return SendItAssessment(
        score: score,
        verdictLabel: 'DRY SLOPE SESSION',
        windRisk: windRisk,
        distanceMiles: distanceMiles,
      );
    }

    final snow72 = forecast?.consensus72hSnowCm ?? 0.0;
    final freezeM = forecast?.currentFreezingLevelM ?? 1500.0;
    final depthCm = forecast?.modelSnowDepthCm ?? 0.0;

    // Honest weather-only scoring until Phase 2 live lift scrapers are active.
    if (!coverage.hasLiveLiftData) {
      var score = 25.0;
      score += (snow72 * 2.5).clamp(0, 35);
      score += (depthCm * 0.4).clamp(0, 15);
      if (freezeM <= hill.baseElevationM) {
        score += 20;
      } else if (freezeM <= hill.summitElevationM) {
        score += 10;
      }
      if (windRisk == WindHoldRisk.high) score -= 35;
      if (windRisk == WindHoldRisk.moderate) score -= 12;

      final clamped = score.round().clamp(0, 100);
      String verdict;
      if (windRisk == WindHoldRisk.high) {
        verdict = 'WIND-HOLD RISK';
      } else if (snow72 >= 8.0) {
        verdict = 'POWDER WATCH';
      } else if (windRisk == WindHoldRisk.low &&
          freezeM <= hill.summitElevationM) {
        verdict = 'GOOD WEATHER WINDOW';
      } else {
        verdict = 'MILD / CHECK REPORT';
      }

      return SendItAssessment(
        score: clamped,
        verdictLabel: verdict,
        windRisk: windRisk,
        distanceMiles: distanceMiles,
      );
    }

    var score = 20.0;
    score += coverage.liftOpenFraction * 45.0;
    if (coverage.operationStatus == LiftOperationStatus.open) score += 15;
    if (coverage.operationStatus == LiftOperationStatus.partial) score += 8;

    score += (snow72 * 1.2).clamp(0, 25);

    if (coverage.roadStatus == RoadGateStatus.closed) score -= 30;
    if (windRisk == WindHoldRisk.high) score -= 35;
    if (windRisk == WindHoldRisk.moderate) score -= 12;

    final clamped = score.round().clamp(0, 100);

    String verdict;
    if (windRisk == WindHoldRisk.high ||
        coverage.operationStatus == LiftOperationStatus.windHold) {
      verdict = 'WIND-HOLD RISK';
    } else if (coverage.liftsOpen > 0 && clamped >= 68) {
      verdict = 'SEND IT';
    } else if (coverage.liftsOpen > 0) {
      verdict = 'WORTH A LOOK';
    } else if (snow72 >= 8.0) {
      verdict = 'WATCH THE DUMP';
    } else {
      verdict = 'CLOSED / NO COVER';
    }

    return SendItAssessment(
      score: clamped,
      verdictLabel: verdict,
      windRisk: windRisk,
      distanceMiles: distanceMiles,
    );
  }

  static int haversineMiles(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const earthRadiusMiles = 3958.8;
    final dLat = _toRadians(lat2 - lat1);
    final dLon = _toRadians(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRadians(lat1)) *
            math.cos(_toRadians(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return (earthRadiusMiles * c).round();
  }

  static double _toRadians(double deg) => deg * math.pi / 180.0;
}
