import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'sais_service.dart';

/// Web-safe implementation of [LocalCacheService] backed by browser
/// [SharedPreferences] with strict size budgets so localStorage quota is never
/// exhausted.
class LocalCacheService {
  LocalCacheService({Object? baseDir});

  static const int _maxSingleWebcamBytes = 220 * 1024;
  static const int _maxTotalWebcamBase64Chars = 1800000;
  static const int _maxSmallJsonChars = 200000;

  static const String _saisKey = 'web_cache_sais_v1';
  static const String _liftStatusKey = 'web_cache_lift_status_v1';
  static const String _watchedWeekendsKey = 'web_cache_watched_weekends_v1';
  static const String _camIndexKey = 'web_cam_index_v1';

  bool _lastWebcamQuotaRejected = false;

  bool get lastWebcamQuotaRejected => _lastWebcamQuotaRejected;

  // --- Forecast JSON (no-op on web to avoid 5MB localStorage quota errors) ---

  Future<void> saveCombinedForecastJson({
    required String combinedJson,
    required List<String> hillIds,
    required List<int> slotsPerHill,
    required DateTime fetchedAt,
  }) async {}

  Future<
      ({
        String combinedJson,
        List<String> hillIds,
        List<int> slotsPerHill,
        DateTime fetchedAt,
      })?> loadCombinedForecastJson() async {
    return null;
  }

  Future<void> saveForecastJson({
    required String baseJson,
    required String summitJson,
    required DateTime fetchedAt,
  }) async {}

  Future<({String baseJson, String summitJson, DateTime fetchedAt})?>
      loadForecastJson() async {
    return null;
  }

  // --- SAIS JSON ---

  Future<void> saveSaisJson(
    Map<String, SaisReport> reports,
    DateTime updatedAt,
  ) async {
    try {
      final encoded = jsonEncode({
        'updatedAt': updatedAt.toIso8601String(),
        'reports': {
          for (final e in reports.entries)
            e.key: {
              'regionName': e.value.regionName,
              'level': e.value.level.name,
              'summary': e.value.summary,
              'url': e.value.url,
            },
        },
      });
      if (encoded.length > _maxSmallJsonChars) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_saisKey, encoded);
    } catch (_) {}
  }

  Future<({Map<String, SaisReport> reports, DateTime updatedAt})?>
      loadSaisJson() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_saisKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final updatedAt = DateTime.tryParse(decoded['updatedAt'] as String? ?? '');
      final rawReports = decoded['reports'];
      if (updatedAt == null || rawReports is! Map<String, dynamic>) return null;

      final out = <String, SaisReport>{};
      for (final entry in rawReports.entries) {
        final v = entry.value;
        if (v is! Map<String, dynamic>) continue;
        final levelName = v['level'] as String? ?? '';
        final level = SaisHazardLevel.values.firstWhere(
          (l) => l.name == levelName,
          orElse: () => SaisHazardLevel.offSeason,
        );
        out[entry.key] = SaisReport(
          regionName: v['regionName'] as String? ?? entry.key,
          level: level,
          summary: v['summary'] as String? ?? '',
          url: v['url'] as String? ?? 'https://www.sais.gov.uk/',
        );
      }
      return (reports: out, updatedAt: updatedAt);
    } catch (_) {
      return null;
    }
  }

  // --- Lift Status JSON ---

  Future<void> saveLiftStatusJson(String rawJson, DateTime fetchedAt) async {
    try {
      final encoded = jsonEncode({
        'fetchedAt': fetchedAt.toIso8601String(),
        'rawJson': rawJson,
      });
      if (encoded.length > _maxSmallJsonChars) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_liftStatusKey, encoded);
    } catch (_) {}
  }

  Future<({String rawJson, DateTime fetchedAt})?> loadLiftStatusJson() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawStr = prefs.getString(_liftStatusKey);
      if (rawStr == null || rawStr.isEmpty) return null;
      final decoded = jsonDecode(rawStr);
      if (decoded is! Map<String, dynamic>) return null;
      final raw = decoded['rawJson'] as String?;
      final fetchedAt = DateTime.tryParse(decoded['fetchedAt'] as String? ?? '');
      if (raw == null || fetchedAt == null) return null;
      return (rawJson: raw, fetchedAt: fetchedAt);
    } catch (_) {
      return null;
    }
  }

  // --- Watched Weekends JSON ---

  Future<void> saveWatchedWeekendsJson(String rawJson) async {
    try {
      if (rawJson.length > _maxSmallJsonChars) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_watchedWeekendsKey, rawJson);
    } catch (_) {}
  }

  Future<String?> loadWatchedWeekendsJson() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_watchedWeekendsKey);
    } catch (_) {
      return null;
    }
  }

  // --- Rolling Webcam Snapshots (base64 in SharedPreferences with quota guard) ---

  String _storageId(String hillId, String camKey) {
    final safeKey = camKey == 'primary'
        ? 'primary'
        : camKey.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return '${hillId}_$safeKey';
  }

  @Deprecated('Replaced by shared GitHub Actions daylight webcam archive.')
  Future<void> saveWebcamSnapshot(
    String hillId,
    Uint8List bytes, {
    DateTime? now,
    String camKey = 'primary',
  }) async {
    if (bytes.isEmpty) return;
    if (bytes.length > _maxSingleWebcamBytes) {
      _lastWebcamQuotaRejected = true;
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final id = _storageId(hillId, camKey);
      final metaKey = 'web_cam_meta_$id';
      final todayKey = 'web_cam_today_$id';
      final yesterdayKey = 'web_cam_yesterday_$id';

      final todayStr = DateFormat('yyyy-MM-dd').format(now ?? DateTime.now());
      final newB64 = base64Encode(bytes);

      String? prevTodayDate;
      String? yesterdayDate;
      final existingMetaRaw = prefs.getString(metaKey);
      if (existingMetaRaw != null) {
        try {
          final meta = jsonDecode(existingMetaRaw);
          if (meta is Map<String, dynamic>) {
            prevTodayDate = meta['todayDate'] as String?;
            yesterdayDate = meta['yesterdayDate'] as String?;
          }
        } catch (_) {}
      }

      final prevTodayB64 = prefs.getString(todayKey);
      var rolledYesterdayB64 = prefs.getString(yesterdayKey);
      if (prevTodayDate != null &&
          prevTodayDate != todayStr &&
          prevTodayB64 != null) {
        rolledYesterdayB64 = prevTodayB64;
        yesterdayDate = prevTodayDate;
      }

      final entryChars = newB64.length + (rolledYesterdayB64?.length ?? 0);
      final index = _readCamIndex(prefs);
      index[id] = {
        'chars': entryChars,
        'ts': (now ?? DateTime.now()).millisecondsSinceEpoch,
      };

      // Evict oldest entries if total webcam storage exceeds budget.
      var totalChars = 0;
      for (final v in index.values) {
        totalChars += (v['chars'] as num?)?.toInt() ?? 0;
      }
      if (totalChars > _maxTotalWebcamBase64Chars) {
        final entries = index.entries.where((e) => e.key != id).toList()
          ..sort((a, b) {
            final ta = (a.value['ts'] as num?)?.toInt() ?? 0;
            final tb = (b.value['ts'] as num?)?.toInt() ?? 0;
            return ta.compareTo(tb);
          });
        for (final old in entries) {
          if (totalChars <= _maxTotalWebcamBase64Chars) break;
          await prefs.remove('web_cam_meta_${old.key}');
          await prefs.remove('web_cam_today_${old.key}');
          await prefs.remove('web_cam_yesterday_${old.key}');
          totalChars -= (old.value['chars'] as num?)?.toInt() ?? 0;
          index.remove(old.key);
        }
      }

      if (rolledYesterdayB64 != null) {
        await prefs.setString(yesterdayKey, rolledYesterdayB64);
      }
      await prefs.setString(todayKey, newB64);
      await prefs.setString(
        metaKey,
        jsonEncode({
          'todayDate': todayStr,
          'yesterdayDate': yesterdayDate,
        }),
      );
      await prefs.setString(_camIndexKey, jsonEncode(index));
      _lastWebcamQuotaRejected = false;
    } catch (_) {
      _lastWebcamQuotaRejected = true;
    }
  }

  Map<String, Map<String, dynamic>> _readCamIndex(SharedPreferences prefs) {
    final raw = prefs.getString(_camIndexKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return {};
      return {
        for (final e in decoded.entries)
          if (e.value is Map<String, dynamic>)
            e.key: Map<String, dynamic>.from(e.value as Map<String, dynamic>),
      };
    } catch (_) {
      return {};
    }
  }

  Future<
      ({
        Uint8List? todayBytes,
        String? todayDate,
        Uint8List? yesterdayBytes,
        String? yesterdayDate,
      })> loadWebcamSnapshots(
    String hillId, {
    String camKey = 'primary',
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final id = _storageId(hillId, camKey);
      final metaRaw = prefs.getString('web_cam_meta_$id');
      final todayB64 = prefs.getString('web_cam_today_$id');
      final yesterdayB64 = prefs.getString('web_cam_yesterday_$id');

      String? todayDate;
      String? yesterdayDate;
      if (metaRaw != null) {
        try {
          final meta = jsonDecode(metaRaw);
          if (meta is Map<String, dynamic>) {
            todayDate = meta['todayDate'] as String?;
            yesterdayDate = meta['yesterdayDate'] as String?;
          }
        } catch (_) {}
      }

      Uint8List? decodeSafe(String? b64) {
        if (b64 == null || b64.isEmpty) return null;
        try {
          return base64Decode(b64);
        } catch (_) {
          return null;
        }
      }

      return (
        todayBytes: decodeSafe(todayB64),
        todayDate: todayDate,
        yesterdayBytes: decodeSafe(yesterdayB64),
        yesterdayDate: yesterdayDate,
      );
    } catch (_) {
      return (
        todayBytes: null,
        todayDate: null,
        yesterdayBytes: null,
        yesterdayDate: null,
      );
    }
  }
}
