import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../data/catalog/hills_catalog.dart';
import '../../domain/models/ski_hill.dart';
import '../../domain/use_cases/alert_notification_formatter.dart';
import '../../domain/use_cases/custom_alert_evaluator.dart';
import '../../domain/use_cases/watched_weekend_evaluator.dart';
import '../../ui/core/view_models/app_state_view_model.dart';
import 'preferences_service.dart';

/// Serializes Top 3 starred hills + background alert rules to native Android
/// SharedPreferences, Home Screen Widget, and Notification worker.
class HomeWidgetService {
  const HomeWidgetService();

  static const MethodChannel _channel =
      MethodChannel('uk.co.scotsnow/home_widget');

  /// Builds the compact JSON payload consumed by `ScotSnowWidgetProvider.kt`.
  static String buildWidgetPayloadJson({
    required List<HillSummaryItem> topHills,
    required DateTime updatedAt,
  }) {
    final limited = topHills.take(3).map((item) {
      final fc = item.forecast;
      return {
        'id': item.hill.id,
        'name': item.hill.name,
        'monogram': item.hill.monogram,
        'lat': item.hill.latitude,
        'lon': item.hill.longitude,
        'baseElev': item.hill.baseElevationM,
        'summitElev': item.hill.summitElevationM,
        'verdict': item.assessment.verdictLabel,
        'baseTempC': fc?.baseCurrent.tempC?.round(),
        'summitTempC': fc?.summitCurrent.tempC?.round(),
        'summitGustMph': fc?.summitCurrent.gustMph?.round(),
        'freezeM': fc?.currentFreezingLevelM?.round(),
        'snow72hCm': fc != null
            ? double.parse(fc.consensus72hSnowCm.toStringAsFixed(1))
            : null,
      };
    }).toList();

    return jsonEncode({
      'updatedAt': updatedAt.toIso8601String(),
      'hills': limited,
    });
  }

  /// Builds the JSON payload of per-hill alert rules and watched weekends for
  /// Android's repeating background weather notification receiver & WorkManager worker.
  static String buildAlertRulesJson({
    required List<SkiHill> hills,
    required HillAlertPrefs Function(String hillId) getPrefs,
    CustomHillAlertRule Function(String hillId)? getCustomRule,
    int Function(String hillId)? getLiftsOpen,
    double? Function(String hillId)? getModelSnowDepthCm,
    List<WatchedWeekend> watchedWeekends = const [],
    bool globalAlertsEnabled = true,
    bool quietHoursEnabled = true,
  }) {
    final rules = <Map<String, dynamic>>[];
    if (globalAlertsEnabled) {
      for (final hill in hills) {
        final prefs = getPrefs(hill.id);
        final custom =
            getCustomRule?.call(hill.id) ?? const CustomHillAlertRule();
        if (!prefs.anyEnabled && !custom.enabled) continue;
        rules.add({
          'id': hill.id,
          'name': hill.name,
          'shortName': AlertNotificationFormatter.shortResortName(hill.name),
          'lat': hill.latitude,
          'lon': hill.longitude,
          'summitElev': hill.summitElevationM,
          'towOpen': prefs.towOpen,
          'powder10cm': prefs.powder10cm,
          'snowGate': prefs.snowGate,
          'customEnabled': custom.enabled,
          'minSnow72hCm': custom.minSnow72hCm,
          'maxGustMph': custom.maxGustMph,
          'onlyGoodSurface': custom.onlyGoodSurface,
          'liftsOpen': getLiftsOpen?.call(hill.id) ?? -1,
          'modelSnowDepthCm': getModelSnowDepthCm?.call(hill.id) ?? -1.0,
        });
      }
    }
    final watchesJson = <Map<String, dynamic>>[];
    if (globalAlertsEnabled) {
      for (final w in watchedWeekends) {
        final hill = HillsCatalog.findById(w.hillId);
        watchesJson.add({
          ...w.toJson(),
          'lat': hill?.latitude ?? 56.8872,
          'lon': hill?.longitude ?? -3.4150,
          'baseElev': hill?.baseElevationM ?? 650,
          'summitElev': hill?.summitElevationM ?? 1068,
        });
      }
    }
    return jsonEncode({
      'globalAlertsEnabled': globalAlertsEnabled,
      'quietHoursEnabled': quietHoursEnabled,
      'rules': rules,
      'watchedWeekends': watchesJson,
    });
  }

  Future<void> syncTopHills({
    required List<HillSummaryItem> topHills,
    required DateTime updatedAt,
  }) async {
    if (kIsWeb) return;
    try {
      final payload = buildWidgetPayloadJson(
        topHills: topHills,
        updatedAt: updatedAt,
      );
      await _channel.invokeMethod<void>('updateWidget', {'payload': payload});
    } on MissingPluginException {
      // Safe no-op in tests or non-Android platforms.
    } catch (_) {}
  }

  Future<bool> requestPinWidget() async {
    if (kIsWeb) return false;
    try {
      final supported = await _channel.invokeMethod<bool>('pinWidget');
      return supported ?? false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> syncAlertRules({
    required List<SkiHill> hills,
    required HillAlertPrefs Function(String hillId) getPrefs,
    CustomHillAlertRule Function(String hillId)? getCustomRule,
    int Function(String hillId)? getLiftsOpen,
    double? Function(String hillId)? getModelSnowDepthCm,
    List<WatchedWeekend> watchedWeekends = const [],
    bool globalAlertsEnabled = true,
    bool quietHoursEnabled = true,
    bool requestPermission = false,
  }) async {
    if (kIsWeb) return;
    try {
      final payload = buildAlertRulesJson(
        hills: hills,
        getPrefs: getPrefs,
        getCustomRule: getCustomRule,
        getLiftsOpen: getLiftsOpen,
        getModelSnowDepthCm: getModelSnowDepthCm,
        watchedWeekends: watchedWeekends,
        globalAlertsEnabled: globalAlertsEnabled,
        quietHoursEnabled: quietHoursEnabled,
      );
      await _channel.invokeMethod<void>('syncAlertRules', {
        'payload': payload,
        'requestPermission': requestPermission,
      });
    } on MissingPluginException {
      // Safe no-op in tests or non-Android platforms.
    } catch (_) {}
  }

  Future<bool> sendTestNotification({required String hillName}) async {
    if (kIsWeb) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('sendTestNotification', {
        'hillName': hillName,
        'shortName': AlertNotificationFormatter.shortResortName(hillName),
      });
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<String?> consumeInitialHillId() async {
    if (kIsWeb) return null;
    try {
      return await _channel.invokeMethod<String>('getInitialHillId');
    } on MissingPluginException {
      return null;
    } catch (_) {
      return null;
    }
  }
}
