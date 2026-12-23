import '../models/hill_forecast.dart';
import '../models/ski_hill.dart';
import 'scottish_intelligence.dart';

/// Per-resort custom snow & wind alert rule stored locally.
class CustomHillAlertRule {
  const CustomHillAlertRule({
    this.enabled = false,
    this.minSnow72hCm = 10,
    this.maxGustMph = 40,
    this.onlyGoodSurface = true,
  });

  final bool enabled;
  final int minSnow72hCm;
  final int maxGustMph;
  final bool onlyGoodSurface;

  static const List<int> snowThresholdOptions = [5, 10, 15, 20];
  static const List<int> gustThresholdOptions = [30, 40, 50];

  CustomHillAlertRule copyWith({
    bool? enabled,
    int? minSnow72hCm,
    int? maxGustMph,
    bool? onlyGoodSurface,
  }) {
    return CustomHillAlertRule(
      enabled: enabled ?? this.enabled,
      minSnow72hCm: minSnow72hCm ?? this.minSnow72hCm,
      maxGustMph: maxGustMph ?? this.maxGustMph,
      onlyGoodSurface: onlyGoodSurface ?? this.onlyGoodSurface,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'minSnow72hCm': minSnow72hCm,
        'maxGustMph': maxGustMph,
        'onlyGoodSurface': onlyGoodSurface,
      };

  static CustomHillAlertRule fromJson(Map<String, dynamic> json) {
    return CustomHillAlertRule(
      enabled: json['enabled'] as bool? ?? false,
      minSnow72hCm: (json['minSnow72hCm'] as num?)?.toInt() ?? 10,
      maxGustMph: (json['maxGustMph'] as num?)?.toInt() ?? 40,
      onlyGoodSurface: json['onlyGoodSurface'] as bool? ?? true,
    );
  }
}

/// Pure evaluator for per-resort custom snow alert rules, Quiet Hours,
/// and 24-hour per-resort cooldowns.
class CustomAlertEvaluator {
  const CustomAlertEvaluator._();

  static bool isInQuietHours(
    DateTime now, {
    required bool quietHoursEnabled,
  }) {
    if (!quietHoursEnabled) return false;
    return now.hour >= 22 || now.hour < 7;
  }

  static bool isInCooldown(DateTime now, DateTime? lastSentAt) {
    if (lastSentAt == null) return false;
    return now.difference(lastSentAt) < const Duration(hours: 24);
  }

  static bool shouldTrigger({
    required SkiHill hill,
    required CustomHillAlertRule rule,
    required HillForecast forecast,
    required DateTime now,
    required bool quietHoursEnabled,
    DateTime? lastSentAt,
  }) {
    if (!rule.enabled) return false;
    if (isInQuietHours(now, quietHoursEnabled: quietHoursEnabled)) return false;
    if (isInCooldown(now, lastSentAt)) return false;

    if (forecast.consensus72hSnowCm < rule.minSnow72hCm) return false;

    final gust = forecast.summitCurrent.gustMph;
    if (gust == null || gust > rule.maxGustMph) return false;

    if (rule.onlyGoodSurface) {
      final surface = ScottishIntelligence.evaluateSurface(
        hill: hill,
        forecast: forecast,
      );
      if (surface.type == ScottishSurfaceType.wetCement ||
          surface.type == ScottishSurfaceType.bulletproofIce) {
        return false;
      }
    }

    return true;
  }
}
