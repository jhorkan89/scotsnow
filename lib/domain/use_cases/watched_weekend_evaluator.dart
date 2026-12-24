import 'custom_alert_evaluator.dart';
import 'trip_planner_engine.dart';

/// Persisted "Watch Weekend" snapshot for detecting material model shifts.
class WatchedWeekend {
  const WatchedWeekend({
    required this.hillId,
    required this.hillName,
    required this.weekendStartIso,
    required this.weekendEndIso,
    required this.snapshotVerdict,
    required this.snapshotTotalSnowCm,
    required this.snapshotPeakDaytimeGustMph,
    required this.createdAtMs,
    this.lastNotifiedAtMs,
  });

  final String hillId;
  final String hillName;
  final String weekendStartIso; // Saturday yyyy-MM-dd
  final String weekendEndIso; // Sunday yyyy-MM-dd
  final String snapshotVerdict; // TripVerdict.name
  final double snapshotTotalSnowCm;
  final double? snapshotPeakDaytimeGustMph;
  final int createdAtMs;
  final int? lastNotifiedAtMs;

  String get key => '${hillId}_$weekendStartIso';

  TripVerdict get verdict => TripVerdict.fromKey(snapshotVerdict);

  /// Auto-expires after Sunday 15:00 local time.
  bool isExpired(DateTime now) {
    final sun = DateTime.tryParse(weekendEndIso);
    if (sun == null) return false;
    final cutoff = DateTime(sun.year, sun.month, sun.day, 15, 0);
    return !now.isBefore(cutoff);
  }

  WatchedWeekend copyWith({
    String? snapshotVerdict,
    double? snapshotTotalSnowCm,
    double? snapshotPeakDaytimeGustMph,
    int? lastNotifiedAtMs,
  }) {
    return WatchedWeekend(
      hillId: hillId,
      hillName: hillName,
      weekendStartIso: weekendStartIso,
      weekendEndIso: weekendEndIso,
      snapshotVerdict: snapshotVerdict ?? this.snapshotVerdict,
      snapshotTotalSnowCm: snapshotTotalSnowCm ?? this.snapshotTotalSnowCm,
      snapshotPeakDaytimeGustMph:
          snapshotPeakDaytimeGustMph ?? this.snapshotPeakDaytimeGustMph,
      createdAtMs: createdAtMs,
      lastNotifiedAtMs: lastNotifiedAtMs ?? this.lastNotifiedAtMs,
    );
  }

  Map<String, dynamic> toJson() => {
        'hillId': hillId,
        'hillName': hillName,
        'weekendStartIso': weekendStartIso,
        'weekendEndIso': weekendEndIso,
        'snapshotVerdict': snapshotVerdict,
        'snapshotTotalSnowCm': snapshotTotalSnowCm,
        'snapshotPeakDaytimeGustMph': snapshotPeakDaytimeGustMph,
        'createdAtMs': createdAtMs,
        'lastNotifiedAtMs': lastNotifiedAtMs,
      };

  static WatchedWeekend? fromJson(Map<String, dynamic> json) {
    final hillId = json['hillId'] as String?;
    final hillName = json['hillName'] as String?;
    final startIso = json['weekendStartIso'] as String?;
    final endIso = json['weekendEndIso'] as String?;
    final verdict = json['snapshotVerdict'] as String?;
    final snow = (json['snapshotTotalSnowCm'] as num?)?.toDouble();
    final created = (json['createdAtMs'] as num?)?.toInt();
    if (hillId == null ||
        hillName == null ||
        startIso == null ||
        endIso == null ||
        verdict == null ||
        snow == null ||
        created == null) {
      return null;
    }
    return WatchedWeekend(
      hillId: hillId,
      hillName: hillName,
      weekendStartIso: startIso,
      weekendEndIso: endIso,
      snapshotVerdict: verdict,
      snapshotTotalSnowCm: snow,
      snapshotPeakDaytimeGustMph:
          (json['snapshotPeakDaytimeGustMph'] as num?)?.toDouble(),
      createdAtMs: created,
      lastNotifiedAtMs: (json['lastNotifiedAtMs'] as num?)?.toInt(),
    );
  }
}

/// Pure hysteresis evaluator for "Watch Weekend" model-shift alerts.
class WatchedWeekendEvaluator {
  const WatchedWeekendEvaluator._();

  static const Duration cooldown = Duration(hours: 12);
  static const double snowSwingThresholdCm = 5.0;
  static const double windHoldCrossMph = 45.0;

  static ({bool shouldNotify, String? reason, bool isWindHoldDowngrade})
      evaluateShift({
    required WatchedWeekend watch,
    required TripVerdict newVerdict,
    required double newTotalSnowCm,
    required double? newPeakDaytimeGustMph,
    required DateTime now,
    required bool quietHoursEnabled,
  }) {
    if (watch.isExpired(now)) {
      return (shouldNotify: false, reason: null, isWindHoldDowngrade: false);
    }
    if (CustomAlertEvaluator.isInQuietHours(
      now,
      quietHoursEnabled: quietHoursEnabled,
    )) {
      return (shouldNotify: false, reason: null, isWindHoldDowngrade: false);
    }

    final oldVerdict = watch.verdict;
    final verdictFlipped = oldVerdict != newVerdict;
    final isWindHoldDowngrade =
        newVerdict == TripVerdict.windHold && oldVerdict != TripVerdict.windHold;

    final snowDelta = newTotalSnowCm - watch.snapshotTotalSnowCm;
    final snowSwung = snowDelta.abs() >= snowSwingThresholdCm;

    final oldGust = watch.snapshotPeakDaytimeGustMph;
    final newGust = newPeakDaytimeGustMph;
    final gustCrossed45 = oldGust != null &&
        newGust != null &&
        ((oldGust < windHoldCrossMph && newGust >= windHoldCrossMph) ||
            (oldGust >= windHoldCrossMph && newGust < windHoldCrossMph));

    if (!verdictFlipped && !snowSwung && !gustCrossed45) {
      return (shouldNotify: false, reason: null, isWindHoldDowngrade: false);
    }

    final lastMs = watch.lastNotifiedAtMs;
    if (!isWindHoldDowngrade && lastMs != null) {
      final lastAt = DateTime.fromMillisecondsSinceEpoch(lastMs);
      if (now.difference(lastAt) < cooldown) {
        return (shouldNotify: false, reason: null, isWindHoldDowngrade: false);
      }
    }

    String reason;
    if (verdictFlipped) {
      reason = 'Verdict shifted: ${oldVerdict.label} → ${newVerdict.label}';
    } else if (gustCrossed45) {
      reason = newGust >= windHoldCrossMph
          ? 'Daytime summit gusts jumped to ${newGust.round()} mph (>=45 mph)'
          : 'Daytime summit gusts eased to ${newGust.round()} mph (<45 mph)';
    } else {
      final sign = snowDelta >= 0 ? '+' : '';
      reason =
          'Snow forecast shifted $sign${snowDelta.toStringAsFixed(1)} cm (now ${newTotalSnowCm.toStringAsFixed(1)} cm)';
    }

    return (
      shouldNotify: true,
      reason: reason,
      isWindHoldDowngrade: isWindHoldDowngrade,
    );
  }
}
