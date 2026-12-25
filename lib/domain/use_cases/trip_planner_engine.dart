import 'dart:math' as math;

import 'package:intl/intl.dart';

import '../../data/catalog/hills_catalog.dart';
import '../models/hill_forecast.dart';
import '../models/ski_hill.dart';
import '../models/travel_origin.dart';
import 'send_it_calculator.dart';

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
  });

  final DateTime thursday;
  final DateTime friday;
  final DateTime saturday;
  final DateTime sunday;
  final bool isLongRange;

  String get weekendStartIso => DateFormat('yyyy-MM-dd').format(saturday);
  String get weekendEndIso => DateFormat('yyyy-MM-dd').format(sunday);
  String get fridayIso => DateFormat('yyyy-MM-dd').format(friday);
  String get sundayIso => DateFormat('yyyy-MM-dd').format(sunday);

  String get dateRangeLabel {
    if (saturday.month == sunday.month) {
      return 'Sat ${saturday.day} – Sun ${DateFormat('d MMM').format(sunday)}';
    }
    return 'Sat ${DateFormat('d MMM').format(saturday)} – Sun ${DateFormat('d MMM').format(sunday)}';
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
  });

  final DateTime date;
  final String dayLabel;
  final double snowCm;
  final double? peakGustMph;
  final double? avgFreezeM;
  final SummitVisibility visibility;
  final List<HourlyForecastPoint> hourlyPoints;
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

  double get buildUp48hCm => weekBuildUpCm;
  double get totalSnowCm => weekBuildUpCm + weekendDaytimeSnowCm;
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
  }) {
    final modelTag = window.isLongRange
        ? 'Long-Range • ECMWF/GFS'
        : 'UKMO / ECMWF / GFS';

    if (forecast == null) {
      return TripResortEvaluation(
        hill: hill,
        window: window,
        verdict: TripVerdict.marginal,
        score: -1,
        weekBuildUpCm: 0,
        weekendDaytimeSnowCm: 0,
        peakDaytimeGustMph: null,
        avgDaytimeFreezeM: null,
        saturdayBreakdown: TripDayBreakdown(
          date: window.saturday,
          dayLabel: DateFormat('EEE d MMM').format(window.saturday),
          snowCm: 0,
          peakGustMph: null,
          avgFreezeM: null,
          visibility: SummitVisibility.unknown,
          hourlyPoints: const [],
        ),
        sundayBreakdown: TripDayBreakdown(
          date: window.sunday,
          dayLabel: DateFormat('EEE d MMM').format(window.sunday),
          snowCm: 0,
          peakGustMph: null,
          avgFreezeM: null,
          visibility: SummitVisibility.unknown,
          hourlyPoints: const [],
        ),
        routeEstimate: routeEstimate,
        modelTag: modelTag,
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

    // Pre-weekend retained snowpack across the 7 days leading into Saturday.
    final buildUpSnow = _computePreWeekendRetainedSnow(
      combinedHourly,
      weekendStart: window.saturday,
      longRangeOnly: window.isLongRange,
    );

    final satBreakdown = _buildDayBreakdown(
      hourly: forwardHourly,
      date: window.saturday,
      longRangeOnly: window.isLongRange,
    );
    final sunBreakdown = _buildDayBreakdown(
      hourly: forwardHourly,
      date: window.sunday,
      longRangeOnly: window.isLongRange,
    );

    final weekendDaySnow = satBreakdown.snowCm + sunBreakdown.snowCm;

    // Strictly 09:00–16:00 daytime peak gusts & freezing level.
    final gusts = [
      if (satBreakdown.peakGustMph != null) satBreakdown.peakGustMph!,
      if (sunBreakdown.peakGustMph != null) sunBreakdown.peakGustMph!,
    ];
    final peakGust = gusts.isNotEmpty ? gusts.reduce(math.max) : null;

    final freezes = [
      if (satBreakdown.avgFreezeM != null) satBreakdown.avgFreezeM!,
      if (sunBreakdown.avgFreezeM != null) sunBreakdown.avgFreezeM!,
    ];
    final avgFreeze = freezes.isNotEmpty
        ? freezes.reduce((a, b) => a + b) / freezes.length
        : null;

    // Check daytime precipitation when freezing level is high -> Thaw Risk.
    final daytimeHours = [
      ...satBreakdown.hourlyPoints,
      ...sunBreakdown.hourlyPoints,
    ];
    final hasDaytimePrecip = daytimeHours.any(
      (pt) => (pt.weatherCode != null && pt.weatherCode! >= 51) || pt.snowfallCm > 0,
    );
    final midElevM = (hill.baseElevationM + hill.summitElevationM) / 2.0;

    final profile = WindProfile.forHill(hill);
    final totalSnow = buildUpSnow + weekendDaySnow;

    final TripVerdict verdict;
    if (peakGust != null && peakGust >= profile.highMph) {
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
        (peakGust == null || peakGust < profile.moderateMph) &&
        (avgFreeze == null || avgFreeze <= midElevM + 150)) {
      verdict = TripVerdict.prime;
    } else if (totalSnow >= 4.0 &&
        (peakGust == null || peakGust < profile.highMph)) {
      verdict = TripVerdict.good;
    } else {
      verdict = TripVerdict.marginal;
    }

    var score = 45.0 + (totalSnow * 2.2).clamp(0.0, 40.0);
    if (peakGust != null) {
      if (peakGust >= profile.highMph) {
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

    return TripResortEvaluation(
      hill: hill,
      window: window,
      verdict: verdict,
      score: score.clamp(0.0, 100.0),
      weekBuildUpCm: buildUpSnow,
      weekendDaytimeSnowCm: weekendDaySnow,
      peakDaytimeGustMph: peakGust,
      avgDaytimeFreezeM: avgFreeze,
      saturdayBreakdown: satBreakdown,
      sundayBreakdown: sunBreakdown,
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

  static TripDayBreakdown _buildDayBreakdown({
    required List<HourlyForecastPoint> hourly,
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
        .map((pt) => pt.summitGustMph)
        .whereType<double>()
        .toList();
    final peakGust = gusts.isNotEmpty ? gusts.reduce(math.max) : null;

    final freezes = liftHours
        .map((pt) => pt.freezingLevelM)
        .whereType<double>()
        .toList();
    final avgFreeze = freezes.isNotEmpty
        ? freezes.reduce((a, b) => a + b) / freezes.length
        : null;

    final visVals = liftHours
        .map((pt) => pt.visibilityM)
        .whereType<double>()
        .toList();
    final cloudVals = liftHours
        .map((pt) => pt.cloudCoverLowPct)
        .whereType<double>()
        .toList();
    final visTier = SummitVisibility.classify(
      visibilityM: visVals.isNotEmpty
          ? visVals.reduce((a, b) => a + b) / visVals.length
          : null,
      cloudCoverLowPct: cloudVals.isNotEmpty
          ? cloudVals.reduce((a, b) => a + b) / cloudVals.length
          : null,
    );

    return TripDayBreakdown(
      date: date,
      dayLabel: DateFormat('EEE d MMM').format(date),
      snowCm: snow,
      peakGustMph: peakGust,
      avgFreezeM: avgFreeze,
      visibility: visTier,
      hourlyPoints: liftHours,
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
