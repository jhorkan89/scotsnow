import 'dart:math' as math;

import 'package:intl/intl.dart';

import '../../data/catalog/hills_catalog.dart';
import '../models/hill_forecast.dart';
import '../models/ski_hill.dart';
import '../models/travel_origin.dart';
import 'send_it_calculator.dart';
import 'wind_direction_helper.dart';

enum TripVerdict {
  prime('Prime', 4),
  good('Good', 3),
  marginal('Marginal', 2),
  thawRisk('Thaw Risk', 1),
  windHold('Wind Hold', 0);

  const TripVerdict(this.label, this.rank);
  final String label;
  final int rank;

  static TripVerdict fromKey(String? raw) {
    if (raw == null || raw.isEmpty) return TripVerdict.marginal;
    return TripVerdict.values.firstWhere(
      (v) => v.name == raw || v.label.toLowerCase() == raw.toLowerCase(),
      orElse: () => TripVerdict.marginal,
    );
  }
}

class WeekendWindowSpec {
  const WeekendWindowSpec({
    required this.thursday,
    required this.friday,
    required this.saturday,
    required this.sunday,
    required this.isLongRange,
    this.ridingDays,
    this.isCustom = false,
    this.checkInDateOverride,
    this.checkOutDateOverride,
  });

  /// Builds a flexible 1–7 day custom trip within the 14-day forecast horizon.
  factory WeekendWindowSpec.customRange({
    required DateTime startDate,
    required DateTime endDate,
    DateTime? today,
  }) {
    final normStart = DateTime(startDate.year, startDate.month, startDate.day);
    var normEnd = DateTime(endDate.year, endDate.month, endDate.day);
    if (normEnd.isBefore(normStart)) {
      normEnd = normStart;
    }
    final rawDays = normEnd.difference(normStart).inDays + 1;
    final clampedDays = rawDays.clamp(1, 7);
    final days = List<DateTime>.generate(
      clampedDays,
      (i) => DateTime(normStart.year, normStart.month, normStart.day + i),
    );
    final first = days.first;
    final last = days.last;
    final refNow = today ?? DateTime.now();
    final refDate = DateTime(refNow.year, refNow.month, refNow.day);
    final isExtended = last.difference(refDate).inDays >= 7;

    return WeekendWindowSpec(
      thursday: first.subtract(const Duration(days: 2)),
      friday: first.subtract(const Duration(days: 1)),
      saturday: first,
      sunday: last,
      isLongRange: isExtended,
      ridingDays: days,
      isCustom: true,
      checkInDateOverride: first.subtract(const Duration(days: 1)),
      checkOutDateOverride: last,
    );
  }

  final DateTime thursday;
  final DateTime friday;
  final DateTime saturday;
  final DateTime sunday;
  final bool isLongRange;
  final List<DateTime>? ridingDays;
  final bool isCustom;
  final DateTime? checkInDateOverride;
  final DateTime? checkOutDateOverride;

  List<DateTime> get effectiveRidingDays =>
      (ridingDays != null && ridingDays!.isNotEmpty)
          ? ridingDays!
          : [saturday, sunday];

  DateTime get checkInDate =>
      checkInDateOverride ??
      effectiveRidingDays.first.subtract(const Duration(days: 1));

  DateTime get checkOutDate =>
      checkOutDateOverride ?? effectiveRidingDays.last;

  String get checkInIso => DateFormat('yyyy-MM-dd').format(checkInDate);
  String get checkOutIso => DateFormat('yyyy-MM-dd').format(checkOutDate);

  String get weekendStartIso =>
      DateFormat('yyyy-MM-dd').format(effectiveRidingDays.first);
  String get weekendEndIso =>
      DateFormat('yyyy-MM-dd').format(effectiveRidingDays.last);
  String get fridayIso => checkInIso;
  String get sundayIso => checkOutIso;

  String get dateRangeLabel {
    final days = effectiveRidingDays;
    final first = days.first;
    final last = days.last;
    if (days.length == 1 ||
        (first.year == last.year &&
            first.month == last.month &&
            first.day == last.day)) {
      return DateFormat('EEE d MMM').format(first);
    }
    if (first.month == last.month && first.year == last.year) {
      return '${DateFormat('EEE d').format(first)} – ${DateFormat('EEE d MMM').format(last)}';
    }
    return '${DateFormat('EEE d MMM').format(first)} – ${DateFormat('EEE d MMM').format(last)}';
  }
}

class TripDayBreakdown {
  const TripDayBreakdown({
    required this.date,
    required this.dayLabel,
    required this.snowCm,
    required this.peakGustMph,
    required this.avgFreezeM,
    required this.visibility,
    required this.hourlyPoints,
    this.amPeakGustMph,
    this.pmPeakGustMph,
    this.lightState = MountainLightState.flatLight,
    this.liftWindRisk = LiftWindRisk.unknown,
    this.isExtendedOutlook = false,
    this.avgSlopesTempC,
    this.avgSlopesFeelsLikeC,
    this.windDirectionDeg,
  });

  final DateTime date;
  final String dayLabel;
  final double snowCm;
  final double? peakGustMph;
  final double? avgFreezeM;
  final SummitVisibility visibility;
  final List<HourlyForecastPoint> hourlyPoints;
  final double? amPeakGustMph;
  final double? pmPeakGustMph;
  final MountainLightState lightState;
  final LiftWindRisk liftWindRisk;
  final bool isExtendedOutlook;
  final double? avgSlopesTempC;
  final double? avgSlopesFeelsLikeC;
  final double? windDirectionDeg;

  String get windTrendLabel {
    if (amPeakGustMph != null && pmPeakGustMph != null) {
      return 'Wind ${amPeakGustMph!.round()} → ${pmPeakGustMph!.round()} mph';
    }
    if (peakGustMph != null) {
      return 'Wind ${peakGustMph!.round()} mph';
    }
    return 'Wind --';
  }

  String get compactWindTrendLabel {
    final dirSuffix = windDirectionDeg != null
        ? ' ${WindDirectionHelper.travelArrowGlyph(windDirectionDeg!)} ${WindDirectionHelper.cardinal8(windDirectionDeg!)}'
        : '';
    if (amPeakGustMph != null && pmPeakGustMph != null) {
      return '${amPeakGustMph!.round()}→${pmPeakGustMph!.round()} mph$dirSuffix';
    }
    if (peakGustMph != null) {
      return '${peakGustMph!.round()} mph$dirSuffix';
    }
    return 'Wind --';
  }
}

class TripResortEvaluation {
  const TripResortEvaluation({
    required this.hill,
    required this.window,
    required this.verdict,
    required this.score,
    required this.weekBuildUpCm,
    required this.weekendDaytimeSnowCm,
    required this.peakDaytimeGustMph,
    required this.avgDaytimeFreezeM,
    required this.saturdayBreakdown,
    required this.sundayBreakdown,
    required this.routeEstimate,
    required this.modelTag,
    this.dayBreakdowns = const [],
    this.dominantLightState = MountainLightState.flatLight,
    this.hasExtendedOutlookDays = false,
    this.avgSlopesTempC,
    this.tripPeriodSnowCm = 0.0,
  });

  final SkiHill hill;
  final WeekendWindowSpec window;
  final TripVerdict verdict;
  final double score;
  final double weekBuildUpCm;
  final double weekendDaytimeSnowCm;
  final double? peakDaytimeGustMph;
  final double? avgDaytimeFreezeM;
  final TripDayBreakdown saturdayBreakdown;
  final TripDayBreakdown sundayBreakdown;
  final RouteEstimate? routeEstimate;
  final String modelTag;
  final List<TripDayBreakdown> dayBreakdowns;
  final MountainLightState dominantLightState;
  final bool hasExtendedOutlookDays;
  final double? avgSlopesTempC;
  final double tripPeriodSnowCm;

  List<TripDayBreakdown> get effectiveDayBreakdowns =>
      dayBreakdowns.isNotEmpty
          ? dayBreakdowns
          : [saturdayBreakdown, sundayBreakdown];

  double get buildUp48hCm => weekBuildUpCm;
  double get totalSnowCm => weekBuildUpCm + weekendDaytimeSnowCm;
  double get expectedTripSnowCm => weekBuildUpCm + tripPeriodSnowCm;
}

/// Pure, unit-tested Scottish weekend Trip Planner engine.
class TripPlannerEngine {
  const TripPlannerEngine._();

  static String formatFreezingLevel(double? freezeM, {bool prefix = true}) {
    if (freezeM == null) return prefix ? 'Freeze --' : '--';
    if (freezeM < 50) return prefix ? 'Freeze Sea Level' : 'Sea Level';
    return prefix ? 'Freeze ${freezeM.round()}m' : '${freezeM.round()}m';
  }

  /// Resolves **This Weekend** and **Next Weekend** with auto-rollover
  /// after Sunday 16:00 local time.
  static ({WeekendWindowSpec thisWeekend, WeekendWindowSpec nextWeekend})
      resolveWeekends(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final bool rolledOver =
        now.weekday == DateTime.sunday && now.hour >= 16;

    final DateTime sat1;
    if (rolledOver) {
      // Advance to the upcoming Saturday (+6 days from Sunday).
      sat1 = today.add(const Duration(days: 6));
    } else if (now.weekday <= DateTime.saturday) {
      sat1 = today.add(Duration(days: DateTime.saturday - now.weekday));
    } else {
      // Sunday before 16:00 -> current weekend's Saturday was yesterday.
      sat1 = today.subtract(const Duration(days: 1));
    }

    final thisWeekend = WeekendWindowSpec(
      thursday: sat1.subtract(const Duration(days: 2)),
      friday: sat1.subtract(const Duration(days: 1)),
      saturday: sat1,
      sunday: sat1.add(const Duration(days: 1)),
      isLongRange: false,
    );

    final sat2 = sat1.add(const Duration(days: 7));
    final nextWeekend = WeekendWindowSpec(
      thursday: sat2.subtract(const Duration(days: 2)),
      friday: sat2.subtract(const Duration(days: 1)),
      saturday: sat2,
      sunday: sat2.add(const Duration(days: 1)),
      isLongRange: true,
    );

    return (thisWeekend: thisWeekend, nextWeekend: nextWeekend);
  }

  static List<TripResortEvaluation> evaluateAll({
    required List<SkiHill> hills,
    required Map<String, HillForecast> forecastsByHill,
    required WeekendWindowSpec window,
    required RouteEstimate? Function(String hillId) routeForHill,
  }) {
    final big5 = hills
        .where((h) => h.category == HillCategory.scottishBig5)
        .toList();

    final results = <TripResortEvaluation>[
      for (final hill in big5)
        evaluateResort(
          hill: hill,
          forecast: forecastsByHill[hill.id],
          window: window,
          routeEstimate: routeForHill(hill.id),
        ),
    ];

    results.sort((a, b) {
      final rankCmp = b.verdict.rank.compareTo(a.verdict.rank);
      if (rankCmp != 0) return rankCmp;
      return b.score.compareTo(a.score);
    });
    return results;
  }

  static TripResortEvaluation evaluateResort({
    required SkiHill hill,
    required HillForecast? forecast,
    required WeekendWindowSpec window,
    required RouteEstimate? routeEstimate,
    DateTime? now,
  }) {
    final refNow = now ?? DateTime.now();
    final refDate = DateTime(refNow.year, refNow.month, refNow.day);
    final targetDays = window.effectiveRidingDays;
    final hasExtended = window.isLongRange ||
        targetDays.any((d) => d.difference(refDate).inDays >= 7);
    final modelTag = hasExtended
        ? 'Extended Outlook (ECMWF/GFS)'
        : 'UKMO / ECMWF / GFS';

    if (forecast == null) {
      final emptyBreakdowns = targetDays
          .map(
            (d) => TripDayBreakdown(
              date: d,
              dayLabel: DateFormat('EEE d MMM').format(d),
              snowCm: 0,
              peakGustMph: null,
              avgFreezeM: null,
              visibility: SummitVisibility.unknown,
              hourlyPoints: const [],
              isExtendedOutlook: d.difference(refDate).inDays >= 7,
            ),
          )
          .toList();
      return TripResortEvaluation(
        hill: hill,
        window: window,
        verdict: TripVerdict.marginal,
        score: -1,
        weekBuildUpCm: 0,
        weekendDaytimeSnowCm: 0,
        peakDaytimeGustMph: null,
        avgDaytimeFreezeM: null,
        saturdayBreakdown: emptyBreakdowns.first,
        sundayBreakdown: emptyBreakdowns.length > 1
            ? emptyBreakdowns[1]
            : emptyBreakdowns.first,
        dayBreakdowns: emptyBreakdowns,
        routeEstimate: routeEstimate,
        modelTag: modelTag,
        hasExtendedOutlookDays: hasExtended,
      );
    }

    final forwardHourly = forecast.next14dHourly.isNotEmpty
        ? forecast.next14dHourly
        : forecast.next7dHourly;
    final mergedByTime = <DateTime, HourlyForecastPoint>{
      for (final pt in forecast.past7dHourly) pt.time: pt,
      for (final pt in forwardHourly) pt.time: pt,
    };
    final combinedHourly = mergedByTime.values.toList()
      ..sort((a, b) => a.time.compareTo(b.time));

    // Pre-trip retained snowpack across the 7 days leading into the first riding day.
    final buildUpSnow = _computePreWeekendRetainedSnow(
      combinedHourly,
      weekendStart: targetDays.first,
      longRangeOnly: hasExtended,
    );

    final dailyList =
        forecast.daily14.isNotEmpty ? forecast.daily14 : forecast.daily;
    final breakdowns = <TripDayBreakdown>[
      for (final d in targetDays)
        _buildDayBreakdown(
          hill: hill,
          hourly: forwardHourly,
          dailySummaries: dailyList,
          date: d,
          longRangeOnly: d.difference(refDate).inDays >= 7,
        ),
    ];

    final weekendDaySnow =
        breakdowns.fold<double>(0.0, (acc, b) => acc + b.snowCm);
    final tripPeriodSnow = _computeTripPeriodSnow(
      hourly: forwardHourly,
      dailySummaries: dailyList,
      targetDays: targetDays,
      refDate: refDate,
      fallbackDaytimeSnow: weekendDaySnow,
    );

    // Strictly 09:00–16:00 daytime peak gusts & freezing level.
    final gusts = breakdowns
        .map((b) => b.peakGustMph)
        .whereType<double>()
        .toList();
    final peakGust = gusts.isNotEmpty ? gusts.reduce(math.max) : null;

    final freezes = breakdowns
        .map((b) => b.avgFreezeM)
        .whereType<double>()
        .toList();
    final avgFreeze = freezes.isNotEmpty
        ? freezes.reduce((a, b) => a + b) / freezes.length
        : null;

    final slopesTemps = breakdowns
        .map((b) => b.avgSlopesTempC)
        .whereType<double>()
        .toList();
    final avgSlopesTemp = slopesTemps.isNotEmpty
        ? slopesTemps.reduce((a, b) => a + b) / slopesTemps.length
        : null;

    // Check daytime precipitation when freezing level is high -> Thaw Risk.
    final daytimeHours = [
      for (final b in breakdowns) ...b.hourlyPoints,
    ];
    final hasDaytimePrecip = daytimeHours.any(
      (pt) => (pt.weatherCode != null && pt.weatherCode! >= 51) || pt.snowfallCm > 0,
    );
    final midElevM = hill.slopesElevationM.toDouble();

    final profile = WindProfile.forHill(hill);
    final highWindLimit = math.min(profile.highMph, hill.windHoldMph.toDouble());
    final totalSnow = buildUpSnow + tripPeriodSnow;

    // Dominant light state across selected riding days
    final lightCounts = <MountainLightState, int>{};
    for (final b in breakdowns) {
      lightCounts[b.lightState] = (lightCounts[b.lightState] ?? 0) + 1;
    }
    var dominantLight = breakdowns.first.lightState;
    var bestCount = -1;
    for (final entry in lightCounts.entries) {
      if (entry.value > bestCount) {
        bestCount = entry.value;
        dominantLight = entry.key;
      }
    }

    final anyHighLiftRisk =
        breakdowns.any((b) => b.liftWindRisk == LiftWindRisk.high);

    final TripVerdict verdict;
    if ((peakGust != null && peakGust >= highWindLimit) || anyHighLiftRisk) {
      verdict = TripVerdict.windHold;
    } else if (avgFreeze != null &&
        avgFreeze > hill.summitElevationM + 100 &&
        hasDaytimePrecip) {
      verdict = TripVerdict.thawRisk;
    } else if (avgFreeze != null &&
        avgFreeze > hill.summitElevationM + 250 &&
        totalSnow < 2.0) {
      verdict = TripVerdict.thawRisk;
    } else if (totalSnow >= 10.0 &&
        dominantLight != MountainLightState.clagWhiteout &&
        (peakGust == null || peakGust < 25.0) &&
        (avgFreeze == null || avgFreeze <= midElevM + 150)) {
      verdict = TripVerdict.prime;
    } else if (totalSnow >= 4.0 &&
        (peakGust == null || peakGust < highWindLimit)) {
      verdict = TripVerdict.good;
    } else {
      verdict = TripVerdict.marginal;
    }

    var score = 45.0 + (totalSnow * 2.2).clamp(0.0, 40.0);
    if (peakGust != null) {
      if (peakGust >= highWindLimit || anyHighLiftRisk) {
        score -= 40.0;
      } else if (peakGust >= profile.moderateMph) {
        score -= 16.0;
      } else {
        score += ((profile.moderateMph - peakGust) * 0.35).clamp(0.0, 12.0);
      }
    }
    if (avgFreeze != null) {
      if (avgFreeze <= hill.baseElevationM + 100) {
        score += 10.0;
      } else if (avgFreeze > hill.summitElevationM) {
        score -= 18.0;
      }
    }
    score += switch (dominantLight) {
      MountainLightState.bluebird => 8.0,
      MountainLightState.brightBroken => 3.0,
      MountainLightState.flatLight => -2.0,
      MountainLightState.clagWhiteout => -8.0,
    };

    return TripResortEvaluation(
      hill: hill,
      window: window,
      verdict: verdict,
      score: score.clamp(0.0, 100.0),
      weekBuildUpCm: buildUpSnow,
      weekendDaytimeSnowCm: weekendDaySnow,
      tripPeriodSnowCm: tripPeriodSnow,
      avgSlopesTempC: avgSlopesTemp,
      peakDaytimeGustMph: peakGust,
      avgDaytimeFreezeM: avgFreeze,
      saturdayBreakdown: breakdowns.first,
      sundayBreakdown:
          breakdowns.length > 1 ? breakdowns[1] : breakdowns.first,
      dayBreakdowns: breakdowns,
      dominantLightState: dominantLight,
      hasExtendedOutlookDays: hasExtended,
      routeEstimate: routeEstimate,
      modelTag: modelTag,
    );
  }

  static double _pointSnow(
    HourlyForecastPoint pt, {
    required bool longRangeOnly,
  }) {
    if (longRangeOnly) {
      final vals = [
        if (pt.ecmwfSnowCm != null) pt.ecmwfSnowCm!,
        if (pt.gfsSnowCm != null) pt.gfsSnowCm!,
      ];
      if (vals.isNotEmpty) {
        return vals.reduce((a, b) => a + b) / vals.length;
      }
    }
    return pt.snowfallCm;
  }

  static double _computePreWeekendRetainedSnow(
    List<HourlyForecastPoint> hourly, {
    required DateTime weekendStart,
    required bool longRangeOnly,
  }) {
    final start = DateTime(
      weekendStart.year,
      weekendStart.month,
      weekendStart.day,
    ).subtract(const Duration(days: 7));
    final end = DateTime(
      weekendStart.year,
      weekendStart.month,
      weekendStart.day,
    );
    var retained = 0.0;
    for (final pt in hourly) {
      if (pt.time.isBefore(start) || !pt.time.isBefore(end)) continue;
      retained += _pointSnow(pt, longRangeOnly: longRangeOnly);
      if (retained <= 0) continue;

      final code = pt.weatherCode;
      final isRainCode = code != null &&
          ((code >= 51 && code <= 67) || (code >= 80 && code <= 82));
      final hasHeavyRain = (pt.rainMm != null && pt.rainMm! > 1.0) ||
          (pt.rainMm == null &&
              isRainCode &&
              (pt.summitTempC ?? 2.0) > 1.0);
      if (hasHeavyRain) {
        retained -= math.max(0.6, (pt.rainMm ?? 2.0) * 0.45);
      } else if (pt.summitTempC != null && pt.summitTempC! > 1.0) {
        retained -= (pt.summitTempC! - 1.0) * 0.25;
      }
      retained = math.max(0.0, retained);
    }
    return retained;
  }

  static double _computeTripPeriodSnow({
    required List<HourlyForecastPoint> hourly,
    required List<DailyMountainSummary> dailySummaries,
    required List<DateTime> targetDays,
    required DateTime refDate,
    required double fallbackDaytimeSnow,
  }) {
    var total = 0.0;
    for (final d in targetDays) {
      final longRange = d.difference(refDate).inDays >= 7;
      final dayHours = hourly.where(
        (pt) =>
            pt.time.year == d.year &&
            pt.time.month == d.month &&
            pt.time.day == d.day,
      );
      if (dayHours.isNotEmpty) {
        total += dayHours.fold<double>(
          0.0,
          (acc, pt) => acc + _pointSnow(pt, longRangeOnly: longRange),
        );
      } else {
        final match = dailySummaries.where(
          (s) =>
              s.date.year == d.year &&
              s.date.month == d.month &&
              s.date.day == d.day,
        );
        if (match.isNotEmpty) {
          total += match.first.averageSnowCm;
        }
      }
    }
    return math.max(total, fallbackDaytimeSnow);
  }

  static double _windChillC(double tempC, double windMph) {
    if (tempC > 10.0 || windMph < 3.0) return tempC;
    final kmh = windMph * 1.60934;
    final v016 = math.pow(kmh, 0.16);
    return 13.12 + 0.6215 * tempC - 11.37 * v016 + 0.3965 * tempC * v016;
  }

  static TripDayBreakdown _buildDayBreakdown({
    required SkiHill hill,
    required List<HourlyForecastPoint> hourly,
    required List<DailyMountainSummary> dailySummaries,
    required DateTime date,
    required bool longRangeOnly,
  }) {
    // Strictly 09:00–16:00 local lift hours.
    final liftHours = hourly
        .where(
          (pt) =>
              pt.time.year == date.year &&
              pt.time.month == date.month &&
              pt.time.day == date.day &&
              pt.time.hour >= 9 &&
              pt.time.hour <= 16,
        )
        .toList();

    final snow = liftHours.fold<double>(
      0.0,
      (acc, pt) => acc + _pointSnow(pt, longRangeOnly: longRangeOnly),
    );
    final gusts = liftHours
        .map((pt) => pt.slopesGustMph)
        .whereType<double>()
        .toList();
    final peakGust = gusts.isNotEmpty ? gusts.reduce(math.max) : null;

    final amGusts = liftHours
        .where((pt) => pt.time.hour <= 12)
        .map((pt) => pt.slopesGustMph)
        .whereType<double>()
        .toList();
    final amPeakGust = amGusts.isNotEmpty ? amGusts.reduce(math.max) : null;

    final pmGusts = liftHours
        .where((pt) => pt.time.hour >= 13)
        .map((pt) => pt.slopesGustMph)
        .whereType<double>()
        .toList();
    final pmPeakGust = pmGusts.isNotEmpty ? pmGusts.reduce(math.max) : null;

    final freezes = liftHours
        .map((pt) => pt.freezingLevelM)
        .whereType<double>()
        .toList();
    final avgFreeze = freezes.isNotEmpty
        ? freezes.reduce((a, b) => a + b) / freezes.length
        : null;

    final slopesTemps = liftHours
        .map((pt) => pt.slopesTempC)
        .whereType<double>()
        .toList();
    final avgSlopesTemp = slopesTemps.isNotEmpty
        ? slopesTemps.reduce((a, b) => a + b) / slopesTemps.length
        : null;

    final feelsVals = <double>[];
    for (final pt in liftHours) {
      if (pt.slopesFeelsLikeC != null) {
        feelsVals.add(pt.slopesFeelsLikeC!);
      } else if (pt.slopesTempC != null) {
        final w = pt.midWindMph ?? (pt.slopesGustMph != null ? pt.slopesGustMph! * 0.65 : 10.0);
        feelsVals.add(_windChillC(pt.slopesTempC!, w));
      }
    }
    final avgFeels = feelsVals.isNotEmpty
        ? feelsVals.reduce((a, b) => a + b) / feelsVals.length
        : null;

    final windDirs = liftHours
        .map((pt) => pt.slopesWindDirDeg)
        .whereType<double>()
        .toList();
    final meanWindDir = WindDirectionHelper.circularMeanDegrees(windDirs);

    final visVals = liftHours
        .map((pt) => pt.visibilityM)
        .whereType<double>()
        .toList();
    final cloudVals = liftHours
        .map((pt) => pt.cloudCoverLowPct)
        .whereType<double>()
        .toList();
    final totalCloudVals = liftHours
        .map((pt) => pt.cloudCoverPct)
        .whereType<double>()
        .toList();
    final directRadVals = liftHours
        .map((pt) => pt.directRadiationWm2)
        .whereType<double>()
        .toList();
    final diffuseRadVals = liftHours
        .map((pt) => pt.diffuseRadiationWm2)
        .whereType<double>()
        .toList();
    final sunshineVals = liftHours
        .map((pt) => pt.sunshineDurationSec)
        .whereType<double>()
        .toList();
    final codes = liftHours
        .map((pt) => pt.weatherCode)
        .whereType<int>()
        .toList();

    final avgVis = visVals.isNotEmpty
        ? visVals.reduce((a, b) => a + b) / visVals.length
        : null;
    final avgLowCloud = cloudVals.isNotEmpty
        ? cloudVals.reduce((a, b) => a + b) / cloudVals.length
        : null;
    final avgTotalCloud = totalCloudVals.isNotEmpty
        ? totalCloudVals.reduce((a, b) => a + b) / totalCloudVals.length
        : null;
    final avgDirectRad = directRadVals.isNotEmpty
        ? directRadVals.reduce((a, b) => a + b) / directRadVals.length
        : null;
    final avgDiffuseRad = diffuseRadVals.isNotEmpty
        ? diffuseRadVals.reduce((a, b) => a + b) / diffuseRadVals.length
        : null;
    final avgSunshine = sunshineVals.isNotEmpty
        ? sunshineVals.reduce((a, b) => a + b) / sunshineVals.length
        : null;

    final visTier = SummitVisibility.classify(
      visibilityM: avgVis,
      cloudCoverLowPct: avgLowCloud,
    );

    final matchingDaily = dailySummaries.where(
      (d) =>
          d.date.year == date.year &&
          d.date.month == date.month &&
          d.date.day == date.day,
    );
    final lightState = liftHours.isNotEmpty
        ? MountainLightState.classify(
            directRadiationWm2: avgDirectRad,
            diffuseRadiationWm2: avgDiffuseRad,
            sunshineDurationSec: avgSunshine,
            cloudCoverLowPct: avgLowCloud,
            cloudCoverPct: avgTotalCloud,
            visibilityM: avgVis,
            weatherCode: codes.isNotEmpty ? codes[codes.length ~/ 2] : null,
          )
        : (matchingDaily.isNotEmpty
            ? matchingDaily.first.lightState
            : MountainLightState.flatLight);

    final resolvedWindDir = meanWindDir ??
        (matchingDaily.isNotEmpty
            ? matchingDaily.first.dominantWindDirectionDeg
            : null);
    final isExposed = WindDirectionHelper.isExposedDirection(
      resolvedWindDir,
      hill.exposedDirections,
    );

    return TripDayBreakdown(
      date: date,
      dayLabel: DateFormat('EEE d MMM').format(date),
      snowCm: snow,
      peakGustMph: peakGust,
      avgFreezeM: avgFreeze,
      visibility: visTier,
      hourlyPoints: liftHours,
      amPeakGustMph: amPeakGust,
      pmPeakGustMph: pmPeakGust,
      lightState: lightState,
      liftWindRisk: LiftWindRisk.classify(
        peakGust,
        windHoldMph: hill.windHoldMph,
        isExposedDirection: isExposed,
      ),
      isExtendedOutlook: longRangeOnly,
      avgSlopesTempC: avgSlopesTemp ??
          (matchingDaily.isNotEmpty
              ? matchingDaily.first.slopesMinTempC
              : null),
      avgSlopesFeelsLikeC: avgFeels,
      windDirectionDeg: resolvedWindDir,
    );
  }

  static String? formatDriveBadge(
    SkiHill hill,
    RouteEstimate? route,
  ) {
    if (route == null) return null;
    final road = hill.primaryRoadLabel ??
        HillsCatalog.findById(hill.id)?.primaryRoadLabel;
    final via = road != null ? ' via $road' : '';
    return '${route.formattedDuration} (${route.distanceMiles} mi)$via';
  }
}
