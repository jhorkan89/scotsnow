import 'dart:math' as math;

import '../models/hill_coverage.dart';
import '../models/hill_forecast.dart';
import '../models/ski_hill.dart';
import '../models/travel_origin.dart';

/// Wind-hold risk tier derived from summit wind gusts.
enum WindHoldRisk {
  low('Low Wind', 'Low Wind'),
  moderate('Gusty — Surface Tows', 'Gusty Tows'),
  high('High Wind-Hold Risk', 'High Wind Risk'),
  unknown('Wind Unknown', 'Wind Unknown');

  const WindHoldRisk(this.label, this.shortLabel);

  final String label;
  final String shortLabel;
}

/// Lift-infrastructure wind tolerance profile for a venue.
enum WindProfile {
  gondolaOrChair(moderateMph: 32, highMph: 45),
  mixed(moderateMph: 35, highMph: 48),
  surfaceOnly(moderateMph: 38, highMph: 50),
  drySlope(moderateMph: 40, highMph: 55);

  const WindProfile({
    required this.moderateMph,
    required this.highMph,
  });

  final double moderateMph;
  final double highMph;

  static WindProfile forHill(SkiHill hill) {
    if (hill.category == HillCategory.drySlopes) {
      return WindProfile.drySlope;
    }
    if (hill.category == HillCategory.clubHills) {
      return WindProfile.surfaceOnly;
    }
    if (hill.id == 'glencoe' || hill.id == 'nevis_range') {
      return WindProfile.gondolaOrChair;
    }
    return WindProfile.mixed;
  }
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
    this.durationMinutes,
    this.isDistanceApprox = false,
    this.verdictRank = 0,
    this.badges = const [],
  });

  final int score;
  final String verdictLabel;
  final WindHoldRisk windRisk;
  final int? distanceMiles;
  final int? durationMinutes;
  final bool isDistanceApprox;
  final int verdictRank;
  final List<String> badges;

  /// Compact 1–2 word verdict label for main feed pills so badges never clip.
  String get shortVerdictLabel {
    switch (verdictLabel) {
      case 'SEND IT':
        return 'SEND IT';
      case 'WORTH A LOOK':
        return 'WORTH A LOOK';
      case 'WATCH THE DUMP':
        return 'SNOW DUMP';
      case 'DRY SLOPE SESSION':
        return 'DRY SLOPE';
      case 'CHECK LIVE REPORT':
        return 'CHECK REPORT';
      case 'WIND-HOLD RISK':
        return 'HIGH WIND';
      case 'ROAD CLOSED':
        return 'ROAD CLOSED';
      case 'CLOSED / NO COVER':
        return 'NO COVER';
      case 'MILD / CHECK REPORT':
        return 'MARGINAL';
      default:
        return verdictLabel;
    }
  }
}

/// Weather-only 7-day daylight outlook summary (never a live Send-It verdict).
class BestDayOutlook {
  const BestDayOutlook({
    required this.dayIndex,
    required this.date,
    required this.dayLabel,
    required this.forecastSnowCm,
    required this.minSummitTempC,
    required this.maxSummitGustMph,
    required this.minFreezingLevelM,
    required this.visibility,
    this.disclaimer = '',
    this.lightState = MountainLightState.flatLight,
    this.dominantWeatherCode,
    this.windDirectionDeg,
    this.slopesTempC,
  });

  final int dayIndex;
  final DateTime date;
  final String dayLabel;
  final double forecastSnowCm;
  final double? minSummitTempC;
  final double? maxSummitGustMph;
  final double? minFreezingLevelM;
  final SummitVisibility visibility;
  final String disclaimer;
  final MountainLightState lightState;
  final int? dominantWeatherCode;
  final double? windDirectionDeg;
  final double? slopesTempC;

  String get conditionPillLabel {
    final gust = maxSummitGustMph ?? 20.0;
    if (forecastSnowCm >= 5.0 && gust < 25.0) {
      return 'Fresh Snow • Light Wind';
    }
    if (forecastSnowCm >= 5.0) return 'Fresh Snow';
    if (lightState == MountainLightState.bluebird && gust < 25.0) {
      return 'Bluebird • Light Wind';
    }
    if (lightState == MountainLightState.bluebird) return 'Bluebird';
    if (lightState == MountainLightState.brightBroken && gust < 25.0) {
      return 'Bright • Calm';
    }
    return lightState.label;
  }

  String get bannerSummary {
    final parts = <String>[
      dayLabel,
      '~${forecastSnowCm.round()} cm',
      if (minSummitTempC != null) '${minSummitTempC!.round()}°C',
      if (maxSummitGustMph != null) '~${maxSummitGustMph!.round()} mph gusts',
      if (disclaimer.isNotEmpty) disclaimer,
    ];
    return parts.join(' • ');
  }
}

/// Computes Send-It score, Wind-Hold risk, verdict rank, and Haversine distance.
class SendItCalculator {
  const SendItCalculator._();

  static WindHoldRisk classifyWindRisk(
    double? summitGustMph, {
    WindProfile profile = WindProfile.mixed,
  }) {
    if (summitGustMph == null) return WindHoldRisk.unknown;
    if (summitGustMph >= profile.highMph) return WindHoldRisk.high;
    if (summitGustMph >= profile.moderateMph) return WindHoldRisk.moderate;
    return WindHoldRisk.low;
  }

  static SendItAssessment evaluate({
    required SkiHill hill,
    required HillCoverage coverage,
    required HillForecast? forecast,
    HomeHub? hub,
    TravelOrigin? origin,
    RouteEstimate? routeEstimate,
    WindProfile? windProfile,
    DateTime? now,
  }) {
    final profile = windProfile ?? WindProfile.forHill(hill);
    final windRisk = classifyWindRisk(
      forecast?.summitCurrent.gustMph,
      profile: profile,
    );
    final int? distanceMiles = routeEstimate?.distanceMiles ??
        (origin != null
            ? haversineMiles(
                origin.latitude,
                origin.longitude,
                hill.latitude,
                hill.longitude,
              )
            : (hub != null
                ? haversineMiles(
                    hub.latitude,
                    hub.longitude,
                    hill.latitude,
                    hill.longitude,
                  )
                : null));
    final int? durationMinutes = routeEstimate?.durationMinutes;
    final bool isDistanceApprox =
        routeEstimate?.isApprox ?? (origin != null || hub != null);

    // 1. Dry slopes
    if (hill.category == HillCategory.drySlopes) {
      final score = coverage.operationStatus == LiftOperationStatus.open ? 65 : 30;
      return SendItAssessment(
        score: score,
        verdictLabel: 'DRY SLOPE SESSION',
        windRisk: windRisk,
        distanceMiles: distanceMiles,
        durationMinutes: durationMinutes,
        isDistanceApprox: isDistanceApprox,
        verdictRank: 1,
        badges: windRisk == WindHoldRisk.high ? const ['High Wind Advisory'] : const [],
      );
    }

    final snow72 = forecast?.consensus72hSnowCm ?? 0.0;
    final rawScore = _computeRawScore(
      coverage: coverage,
      snow72: snow72,
      windRisk: windRisk,
    );

    // 2. Hard access blocker
    if (coverage.roadStatus == RoadGateStatus.closed) {
      final base = _evaluateRoadClosed(
        coverage: coverage,
        snow72: snow72,
        windRisk: windRisk,
        rawScore: rawScore,
        distanceMiles: distanceMiles,
      );
      return SendItAssessment(
        score: base.score,
        verdictLabel: base.verdictLabel,
        windRisk: base.windRisk,
        distanceMiles: base.distanceMiles,
        durationMinutes: durationMinutes,
        isDistanceApprox: isDistanceApprox,
        verdictRank: base.verdictRank,
        badges: base.badges,
      );
    }

    // 3. Confirmed no cover
    if (coverage.freshness == ScrapeFreshness.fresh &&
        coverage.liftsOpen == 0 &&
        coverage.operationStatus != LiftOperationStatus.windHold &&
        snow72 < 8) {
      return SendItAssessment(
        score: math.min(rawScore, 20),
        verdictLabel: 'CLOSED / NO COVER',
        windRisk: windRisk,
        distanceMiles: distanceMiles,
        durationMinutes: durationMinutes,
        isDistanceApprox: isDistanceApprox,
        verdictRank: 0,
        badges: windRisk == WindHoldRisk.high ? const ['High Wind'] : const [],
      );
    }

    // 4. Storm watch
    final isFreshStormWatch = coverage.freshness == ScrapeFreshness.fresh &&
        coverage.liftsOpen == 0 &&
        coverage.operationStatus != LiftOperationStatus.windHold &&
        snow72 >= 8;
    final isAwaitingStormWatch =
        coverage.freshness == ScrapeFreshness.awaitingUpdate &&
            snow72 >= 10 &&
            windRisk != WindHoldRisk.high;
    if (isFreshStormWatch || isAwaitingStormWatch) {
      final badges = <String>[
        if (coverage.freshness == ScrapeFreshness.fresh) 'Incoming Snow',
        if (coverage.freshness == ScrapeFreshness.awaitingUpdate) 'Pre-Open',
        if (windRisk == WindHoldRisk.high) 'High Wind',
        if (coverage.roadStatus == RoadGateStatus.unknown) 'Verify Road Gate',
        if (coverage.roadStatus == RoadGateStatus.caution) 'Road Caution',
      ];
      return SendItAssessment(
        score: math.min(rawScore, 55),
        verdictLabel: 'WATCH THE DUMP',
        windRisk: windRisk,
        distanceMiles: distanceMiles,
        durationMinutes: durationMinutes,
        isDistanceApprox: isDistanceApprox,
        verdictRank: 4,
        badges: badges,
      );
    }

    // 5. Active wind hold
    final isWindHold = coverage.operationStatus == LiftOperationStatus.windHold ||
        (windRisk == WindHoldRisk.high &&
            (coverage.liftsOpen > 0 ||
                coverage.freshness != ScrapeFreshness.fresh ||
                coverage.baseDepthCm > 0));
    if (isWindHold) {
      final badges = <String>[
        if (coverage.operationStatus == LiftOperationStatus.windHold)
          'Lift Hold Active',
        if (coverage.freshness == ScrapeFreshness.awaitingUpdate) 'Pre-Open',
      ];
      if (windRisk == WindHoldRisk.high) {
        final baseGust = forecast?.baseCurrent.gustMph;
        if (coverage.freshness == ScrapeFreshness.fresh &&
            coverage.liftsOpen > 0 &&
            baseGust != null &&
            baseGust < 35) {
          badges.add('LOWER LIFTS POSSIBLE');
        } else {
          badges.add('High Wind');
        }
      }
      return SendItAssessment(
        score: math.min(rawScore, 45),
        verdictLabel: 'WIND-HOLD RISK',
        windRisk: windRisk,
        distanceMiles: distanceMiles,
        durationMinutes: durationMinutes,
        isDistanceApprox: isDistanceApprox,
        verdictRank: 1,
        badges: badges,
      );
    }

    // 6. Unverified / stale / club-only
    if (coverage.freshness != ScrapeFreshness.fresh) {
      final base = _evaluateUnverified(
        coverage: coverage,
        windRisk: windRisk,
        rawScore: rawScore,
        distanceMiles: distanceMiles,
        now: now ?? DateTime.now(),
      );
      return SendItAssessment(
        score: base.score,
        verdictLabel: base.verdictLabel,
        windRisk: base.windRisk,
        distanceMiles: base.distanceMiles,
        durationMinutes: durationMinutes,
        isDistanceApprox: isDistanceApprox,
        verdictRank: base.verdictRank,
        badges: base.badges,
      );
    }

    // 7. Live open coverage (freshness == fresh && liftsOpen > 0)
    if (windRisk == WindHoldRisk.unknown) {
      return SendItAssessment(
        score: math.min(rawScore, 67),
        verdictLabel: 'WORTH A LOOK',
        windRisk: windRisk,
        distanceMiles: distanceMiles,
        durationMinutes: durationMinutes,
        isDistanceApprox: isDistanceApprox,
        verdictRank: 5,
        badges: const ['Wind Telemetry Missing'],
      );
    }

    if (coverage.roadStatus == RoadGateStatus.open) {
      if (rawScore >= 68) {
        return SendItAssessment(
          score: rawScore,
          verdictLabel: 'SEND IT',
          windRisk: windRisk,
          distanceMiles: distanceMiles,
          durationMinutes: durationMinutes,
          isDistanceApprox: isDistanceApprox,
          verdictRank: 6,
        );
      }
      return SendItAssessment(
        score: rawScore,
        verdictLabel: 'WORTH A LOOK',
        windRisk: windRisk,
        distanceMiles: distanceMiles,
        durationMinutes: durationMinutes,
        isDistanceApprox: isDistanceApprox,
        verdictRank: 5,
        badges: windRisk == WindHoldRisk.moderate
            ? const ['Gusty — Surface Tows']
            : const [],
      );
    }

    if (coverage.roadStatus == RoadGateStatus.caution) {
      final isSendIt = rawScore >= 75;
      return SendItAssessment(
        score: rawScore,
        verdictLabel: isSendIt ? 'SEND IT' : 'WORTH A LOOK',
        windRisk: windRisk,
        distanceMiles: distanceMiles,
        durationMinutes: durationMinutes,
        isDistanceApprox: isDistanceApprox,
        verdictRank: isSendIt ? 6 : 5,
        badges: const ['Road Caution'],
      );
    }

    // roadStatus == RoadGateStatus.unknown
    return SendItAssessment(
      score: math.min(rawScore, 67),
      verdictLabel: 'WORTH A LOOK',
      windRisk: windRisk,
      distanceMiles: distanceMiles,
      durationMinutes: durationMinutes,
      isDistanceApprox: isDistanceApprox,
      verdictRank: 5,
      badges: const ['Verify Road Gate'],
    );
  }

  static int _computeRawScore({
    required HillCoverage coverage,
    required double snow72,
    required WindHoldRisk windRisk,
  }) {
    var score = 20.0;
    score += coverage.liftOpenFraction * 45.0;
    if (coverage.operationStatus == LiftOperationStatus.open) {
      score += 15.0;
    } else if (coverage.operationStatus == LiftOperationStatus.partial) {
      score += 8.0;
    }
    score += (snow72 * 1.2).clamp(0.0, 25.0);

    switch (coverage.roadStatus) {
      case RoadGateStatus.closed:
        score -= 30.0;
      case RoadGateStatus.caution:
        score -= 10.0;
      case RoadGateStatus.unknown:
        score -= 15.0;
      case RoadGateStatus.open:
        break;
    }

    switch (windRisk) {
      case WindHoldRisk.high:
        score -= 35.0;
      case WindHoldRisk.moderate:
        score -= 12.0;
      case WindHoldRisk.low:
      case WindHoldRisk.unknown:
        break;
    }

    return score.round().clamp(0, 100);
  }

  static SendItAssessment _evaluateRoadClosed({
    required HillCoverage coverage,
    required double snow72,
    required WindHoldRisk windRisk,
    required int rawScore,
    required int? distanceMiles,
  }) {
    late final int cap;
    final badges = <String>[];

    switch (coverage.freshness) {
      case ScrapeFreshness.fresh:
        if (coverage.liftsOpen > 0) {
          cap = 25;
          badges.add('Lifts Running / Road Shut');
        } else {
          cap = 15;
          if (snow72 >= 8) {
            badges.addAll(['Dump Incoming', 'Check Reopen']);
          } else {
            badges.add('No Cover');
          }
        }
      case ScrapeFreshness.awaitingUpdate:
        cap = 25;
        if (snow72 >= 8) badges.add('Dump Incoming');
        badges.add('Check Reopen');
      case ScrapeFreshness.stale:
        cap = 20;
        badges.addAll(['Stale Report', 'Road Shut']);
      case ScrapeFreshness.unavailable:
        cap = 20;
        badges.addAll(['Report Down', 'Road Shut']);
      case ScrapeFreshness.manualLinkOnly:
        cap = 20;
        badges.addAll(['Check Club FB', 'Road Shut']);
    }

    if (windRisk == WindHoldRisk.high) {
      badges.add('High Wind');
    }

    return SendItAssessment(
      score: math.min(rawScore, cap),
      verdictLabel: 'ROAD CLOSED',
      windRisk: windRisk,
      distanceMiles: distanceMiles,
      verdictRank: 0,
      badges: badges,
    );
  }

  static SendItAssessment _evaluateUnverified({
    required HillCoverage coverage,
    required WindHoldRisk windRisk,
    required int rawScore,
    required int? distanceMiles,
    required DateTime now,
  }) {
    late final int cap;
    final badges = <String>[];
    final road = coverage.roadStatus;

    switch (coverage.freshness) {
      case ScrapeFreshness.awaitingUpdate:
        badges.add("Awaiting Today's Report");
        if (road == RoadGateStatus.caution) {
          cap = 45;
          badges.add('Road Caution');
        } else if (road == RoadGateStatus.unknown) {
          cap = 42;
          badges.add('Verify Road Gate');
        } else {
          cap = 49;
        }
      case ScrapeFreshness.stale:
        if (road == RoadGateStatus.caution) {
          cap = 32;
          badges.addAll(['Stale', 'Road Caution']);
        } else if (road == RoadGateStatus.unknown) {
          cap = 28;
          badges.addAll(['Stale', 'Verify Road Gate']);
        } else {
          cap = 35;
          final ref = coverage.reportUpdatedAt ?? coverage.updatedAt;
          final hours = now.difference(ref).inHours;
          badges.add(hours > 0 ? 'Last Verified ${hours}h Ago' : 'Stale');
        }
      case ScrapeFreshness.unavailable:
        badges.add('Report Down');
        if (road == RoadGateStatus.caution) {
          cap = 32;
          badges.add('Road Caution');
        } else if (road == RoadGateStatus.unknown) {
          cap = 28;
          badges.add('Verify Road Gate');
        } else {
          cap = 35;
        }
      case ScrapeFreshness.manualLinkOnly:
        badges.add('Check Club FB');
        if (road == RoadGateStatus.caution) {
          cap = 45;
          badges.add('Road Caution');
        } else if (road == RoadGateStatus.unknown) {
          cap = 40;
          badges.add('Verify Gate');
        } else {
          cap = 49;
        }
        if (windRisk == WindHoldRisk.moderate) {
          badges.add('Gusty');
        }
      case ScrapeFreshness.fresh:
        cap = 49;
    }

    return SendItAssessment(
      score: math.min(rawScore, cap),
      verdictLabel: 'CHECK LIVE REPORT',
      windRisk: windRisk,
      distanceMiles: distanceMiles,
      verdictRank: 2,
      badges: badges,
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

  /// Ranks the 7 daily summaries by weather suitability ONLY (daylight 09–16h).
  /// Never outputs a Send-It verdict and demotes Day 0 if live coverage is
  /// confirmed ROAD CLOSED or CLOSED / NO COVER.
  static BestDayOutlook? bestDayOutlook({
    required SkiHill hill,
    required HillForecast? forecast,
    HillCoverage? coverage,
    SendItAssessment? liveAssessment,
    WindProfile? windProfile,
  }) {
    if (forecast == null || forecast.daily.isEmpty) return null;
    if (hill.category == HillCategory.drySlopes) return null;

    final profile = windProfile ?? WindProfile.forHill(hill);
    final demoteDay0 = _shouldDemoteDay0(
      coverage: coverage,
      liveAssessment: liveAssessment,
    );

    int? bestIdx;
    var bestSuitability = double.negativeInfinity;

    for (var i = 0; i < forecast.daily.length; i++) {
      final suitability = _weatherSuitability(
        day: forecast.daily[i],
        hill: hill,
        profile: profile,
        demoted: i == 0 && demoteDay0,
      );
      if (suitability > bestSuitability) {
        bestSuitability = suitability;
        bestIdx = i;
      }
    }

    if (bestIdx == null) return null;
    final best = forecast.daily[bestIdx];
    return BestDayOutlook(
      dayIndex: bestIdx,
      date: best.date,
      dayLabel: _weekdayShort(best.date.weekday),
      forecastSnowCm: best.averageSnowCm,
      minSummitTempC: best.minSummitTempC,
      slopesTempC: best.slopesMinTempC,
      maxSummitGustMph: best.slopesMaxGustMph,
      minFreezingLevelM: best.minFreezingLevelM,
      visibility: best.visibility,
      lightState: best.lightState,
      dominantWeatherCode: best.dominantWeatherCode,
      windDirectionDeg: best.dominantWindDirectionDeg,
    );
  }

  static bool _shouldDemoteDay0({
    HillCoverage? coverage,
    SendItAssessment? liveAssessment,
  }) {
    if (liveAssessment != null &&
        (liveAssessment.verdictLabel == 'ROAD CLOSED' ||
            liveAssessment.verdictLabel == 'CLOSED / NO COVER')) {
      return true;
    }
    if (coverage == null) return false;
    if (coverage.roadStatus == RoadGateStatus.closed) return true;
    if (coverage.freshness == ScrapeFreshness.fresh &&
        coverage.liftsOpen == 0 &&
        coverage.operationStatus != LiftOperationStatus.windHold) {
      return true;
    }
    return false;
  }

  static double _weatherSuitability({
    required DailyMountainSummary day,
    required SkiHill hill,
    required WindProfile profile,
    required bool demoted,
  }) {
    var suitability = (day.averageSnowCm * 2.0).clamp(0.0, 30.0);

    final gust = day.maxSummitGustMph;
    if (gust == null) {
      suitability -= 8.0;
    } else if (gust >= profile.highMph) {
      suitability -= 60.0;
    } else if (gust >= profile.moderateMph) {
      suitability -= 20.0;
    } else {
      suitability += 25.0 - (gust * 0.3);
    }

    final freeze = day.minFreezingLevelM;
    if (freeze != null) {
      if (freeze <= hill.baseElevationM) {
        suitability += 15.0;
      } else if (freeze <= hill.summitElevationM) {
        suitability += 8.0;
      } else {
        suitability -= 15.0;
      }
    }

    final temp = day.minSummitTempC;
    if (temp != null && temp <= 0) {
      suitability += 5.0;
    }

    switch (day.visibility) {
      case SummitVisibility.good:
        suitability += 15.0;
      case SummitVisibility.patchy:
        suitability += 5.0;
      case SummitVisibility.poor:
        suitability -= 10.0;
      case SummitVisibility.unknown:
        break;
    }

    if (demoted) {
      suitability -= 200.0;
    }
    return suitability;
  }

  static String _weekdayShort(int weekday) {
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    if (weekday < 1 || weekday > 7) return 'Day';
    return names[weekday - 1];
  }
}
