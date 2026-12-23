import 'dart:math' as math;

import 'package:intl/intl.dart';

import '../models/hill_forecast.dart';
import '../models/ski_hill.dart';
import '../models/travel_origin.dart';
import 'scottish_intelligence.dart';
import 'send_it_calculator.dart';

/// Ranked weekend plan entry for one Scottish resort.
class WeekendResortPlan {
  const WeekendResortPlan({
    required this.hill,
    required this.score,
    required this.bestDayLabel,
    required this.bestWindowLabel,
    required this.leaveByLabel,
    required this.overnightCarParkTempC,
    required this.weekendSnowCm,
    required this.maxWindowGustMph,
    required this.surfaceLabel,
    this.routeEstimate,
  });

  final SkiHill hill;
  final double score;
  final String bestDayLabel;
  final String bestWindowLabel;
  final String? leaveByLabel;
  final double? overnightCarParkTempC;
  final double weekendSnowCm;
  final double? maxWindowGustMph;
  final String surfaceLabel;
  final RouteEstimate? routeEstimate;
}

/// Ranks the 5 main Scottish resorts for the upcoming Fri–Sun / Sat–Mon window.
class WeekendPlanner {
  const WeekendPlanner._();

  static List<DateTime> upcomingWeekendDates(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    if (now.weekday <= DateTime.friday) {
      final daysToFri = DateTime.friday - now.weekday;
      final fri = today.add(Duration(days: daysToFri));
      return [
        fri,
        fri.add(const Duration(days: 1)),
        fri.add(const Duration(days: 2)),
      ];
    }
    // Sat or Sun -> cover Sat..Mon
    final daysBackToSat = now.weekday - DateTime.saturday;
    final sat = today.subtract(Duration(days: daysBackToSat));
    return [
      sat,
      sat.add(const Duration(days: 1)),
      sat.add(const Duration(days: 2)),
    ];
  }

  static List<WeekendResortPlan> plan({
    required DateTime now,
    required List<SkiHill> hills,
    required Map<String, HillForecast> forecastsByHill,
    required RouteEstimate? Function(String hillId) routeForHill,
  }) {
    final weekendDates = upcomingWeekendDates(now);
    final big5 = hills
        .where((h) => h.category == HillCategory.scottishBig5)
        .toList();

    final plans = <WeekendResortPlan>[];
    for (final hill in big5) {
      final fc = forecastsByHill[hill.id];
      final route = routeForHill(hill.id);
      if (fc == null) {
        plans.add(
          WeekendResortPlan(
            hill: hill,
            score: -1,
            bestDayLabel: 'TBC',
            bestWindowLabel: 'Forecast pending',
            leaveByLabel: null,
            overnightCarParkTempC: null,
            weekendSnowCm: 0,
            maxWindowGustMph: null,
            surfaceLabel: 'Surface TBC',
            routeEstimate: route,
          ),
        );
        continue;
      }

      final surface = ScottishIntelligence.evaluateSurface(
        hill: hill,
        forecast: fc,
      );

      // Sum weekend snow across the target weekend dates from daily summaries.
      var weekendSnow = 0.0;
      for (final d in weekendDates) {
        final match = fc.daily.where(
          (s) =>
              s.date.year == d.year &&
              s.date.month == d.month &&
              s.date.day == d.day,
        );
        if (match.isNotEmpty) {
          weekendSnow += match.first.averageSnowCm;
        }
      }

      // Evaluate 4-hour daylight riding windows (start hour 9..12 -> 4h window).
      final best = _findBest4hWindow(
        hill: hill,
        fc: fc,
        weekendDates: weekendDates,
      );

      final windowStart = best.startTime;
      final windowEnd = windowStart.add(const Duration(hours: 4));
      final bestDayLabel = DateFormat('EEE d MMM').format(windowStart);
      final bestWindowLabel =
          '${DateFormat('HH:mm').format(windowStart)}–${DateFormat('HH:mm').format(windowEnd)}';

      String? leaveByLabel;
      if (route != null) {
        final leaveTime = windowStart.subtract(
          Duration(minutes: route.durationMinutes),
        );
        leaveByLabel = DateFormat('EEE HH:mm').format(leaveTime);
      }

      plans.add(
        WeekendResortPlan(
          hill: hill,
          score: best.score + weekendSnow * 1.5,
          bestDayLabel: bestDayLabel,
          bestWindowLabel: bestWindowLabel,
          leaveByLabel: leaveByLabel,
          overnightCarParkTempC: best.overnightBaseTempC,
          weekendSnowCm: weekendSnow,
          maxWindowGustMph: best.maxGustMph,
          surfaceLabel: surface.type.label,
          routeEstimate: route,
        ),
      );
    }

    plans.sort((a, b) => b.score.compareTo(a.score));
    return plans;
  }

  static ({
    DateTime startTime,
    double score,
    double? maxGustMph,
    double? overnightBaseTempC,
  }) _findBest4hWindow({
    required SkiHill hill,
    required HillForecast fc,
    required List<DateTime> weekendDates,
  }) {
    final profile = WindProfile.forHill(hill);
    final hourly = fc.next7dHourly;

    DateTime? bestStart;
    var bestScore = double.negativeInfinity;
    double? bestMaxGust;
    double? bestOvernightTemp;

    for (final day in weekendDates) {
      final dayHours = hourly
          .where(
            (pt) =>
                pt.time.year == day.year &&
                pt.time.month == day.month &&
                pt.time.day == day.day,
          )
          .toList();

      if (dayHours.isNotEmpty) {
        final overnightTemps = dayHours
            .where((pt) => pt.time.hour >= 0 && pt.time.hour <= 7)
            .map((pt) => pt.baseTempC)
            .whereType<double>()
            .toList();
        final overnightMin = overnightTemps.isNotEmpty
            ? overnightTemps.reduce(math.min)
            : null;

        for (var startHour = 9; startHour <= 12; startHour++) {
          final slice = dayHours
              .where((pt) => pt.time.hour >= startHour && pt.time.hour < startHour + 4)
              .toList();
          if (slice.isEmpty) continue;

          final snow = slice.fold<double>(0.0, (sum, pt) => sum + pt.snowfallCm);
          final gusts = slice
              .map((pt) => pt.summitGustMph)
              .whereType<double>()
              .toList();
          final maxGust = gusts.isNotEmpty ? gusts.reduce(math.max) : null;
          final temps = slice
              .map((pt) => pt.summitTempC)
              .whereType<double>()
              .toList();
          final avgTemp = temps.isNotEmpty
              ? temps.reduce((a, b) => a + b) / temps.length
              : null;

          var score = 50.0 + snow * 4.0;
          if (maxGust != null) {
            if (maxGust >= profile.highMph) {
              score -= 40.0;
            } else if (maxGust >= profile.moderateMph) {
              score -= 18.0;
            } else {
              score += (profile.moderateMph - maxGust) * 0.4;
            }
          }
          if (avgTemp != null) {
            if (avgTemp <= -1.0) {
              score += 10.0;
            } else if (avgTemp > 2.0) {
              score -= 12.0;
            }
          }

          if (score > bestScore) {
            bestScore = score;
            bestStart = DateTime(day.year, day.month, day.day, startHour);
            bestMaxGust = maxGust;
            bestOvernightTemp = overnightMin;
          }
        }
      }
    }

    if (bestStart != null) {
      return (
        startTime: bestStart,
        score: bestScore,
        maxGustMph: bestMaxGust,
        overnightBaseTempC: bestOvernightTemp,
      );
    }

    // Fallback to daily summaries if hourly slice was empty for those dates.
    var fallbackDay = weekendDates.first;
    var fallbackScore = double.negativeInfinity;
    double? fallbackGust;

    for (final d in weekendDates) {
      final match = fc.daily.where(
        (s) =>
            s.date.year == d.year &&
            s.date.month == d.month &&
            s.date.day == d.day,
      );
      if (match.isEmpty) continue;
      final summary = match.first;
      var s = 50.0 + summary.averageSnowCm * 3.0;
      if (summary.maxSummitGustMph != null) {
        if (summary.maxSummitGustMph! >= profile.highMph) {
          s -= 35.0;
        } else if (summary.maxSummitGustMph! >= profile.moderateMph) {
          s -= 15.0;
        }
      }
      if (s > fallbackScore) {
        fallbackScore = s;
        fallbackDay = d;
        fallbackGust = summary.maxSummitGustMph;
      }
    }

    return (
      startTime: DateTime(fallbackDay.year, fallbackDay.month, fallbackDay.day, 9),
      score: fallbackScore.isFinite ? fallbackScore : 40.0,
      maxGustMph: fallbackGust,
      overnightBaseTempC: fc.baseCurrent.tempC,
    );
  }
}
