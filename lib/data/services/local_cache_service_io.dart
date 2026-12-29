import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'sais_service.dart';

/// Lightweight local JSON & rolling webcam snapshot cache in the app's
/// documents/files directory. Never throws when offline or in unit tests.
class LocalCacheService {
  LocalCacheService({Directory? baseDir}) : _overrideDir = baseDir;

  static const MethodChannel _channel =
      MethodChannel('uk.co.scotsnow/home_widget');

  final Directory? _overrideDir;
  Directory? _resolvedCacheDir;

  bool get lastWebcamQuotaRejected => false;

  Future<Directory?> _cacheDir() async {
    if (_resolvedCacheDir != null) return _resolvedCacheDir;
    if (kIsWeb) return null;

    Directory? root = _overrideDir;
    if (root == null) {
      if (Platform.environment.containsKey('FLUTTER_TEST')) {
        return null;
      }
      try {
        final path = await _channel.invokeMethod<String>('getAppFilesDir');
        if (path != null && path.isNotEmpty) {
          root = Directory(path);
        }
      } catch (_) {
        return null;
      }
    }
    if (root == null) return null;

    final cache = Directory('${root.path}${Platform.pathSeparator}scotsnow_cache');
    if (!cache.existsSync()) {
      cache.createSync(recursive: true);
    }
    _resolvedCacheDir = cache;
    return cache;
  }

  Future<File?> _file(String name) async {
    final dir = await _cacheDir();
    if (dir == null) return null;
    return File('${dir.path}${Platform.pathSeparator}$name');
  }

  // --- Forecast JSON (v2 combined file-only + v1 legacy) ---

  Future<void> saveCombinedForecastJson({
    required String combinedJson,
    required List<String> hillIds,
    required List<int> slotsPerHill,
    required DateTime fetchedAt,
  }) async {
    try {
      final f = await _file('forecast_cache_v2.json');
      if (f == null) return;
      await f.writeAsString(
        jsonEncode({
          'fetchedAt': fetchedAt.toIso8601String(),
          'hillIds': hillIds,
          'slotsPerHill': slotsPerHill,
          'combinedJson': combinedJson,
        }),
      );
    } catch (_) {}
  }

  Future<
      ({
        String combinedJson,
        List<String> hillIds,
        List<int> slotsPerHill,
        DateTime fetchedAt,
      })?> loadCombinedForecastJson() async {
    try {
      final f = await _file('forecast_cache_v2.json');
      if (f == null || !f.existsSync()) return null;
      final decoded = jsonDecode(await f.readAsString());
      if (decoded is! Map<String, dynamic>) return null;
      final combined = decoded['combinedJson'] as String?;
      final hillIdsRaw = decoded['hillIds'] as List<dynamic>?;
      final slotsRaw = decoded['slotsPerHill'] as List<dynamic>?;
      final fetchedAt = DateTime.tryParse(decoded['fetchedAt'] as String? ?? '');
      if (combined == null ||
          hillIdsRaw == null ||
          slotsRaw == null ||
          fetchedAt == null) {
        return null;
      }
      return (
        combinedJson: combined,
        hillIds: hillIdsRaw.map((e) => e.toString()).toList(),
        slotsPerHill: slotsRaw.map((e) => (e as num).toInt()).toList(),
        fetchedAt: fetchedAt,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveForecastJson({
    required String baseJson,
    required String summitJson,
    required DateTime fetchedAt,
  }) async {
    try {
      final f = await _file('forecast_cache.json');
      if (f == null) return;
      await f.writeAsString(
        jsonEncode({
          'fetchedAt': fetchedAt.toIso8601String(),
          'baseJson': baseJson,
          'summitJson': summitJson,
        }),
      );
    } catch (_) {}
  }

  Future<({String baseJson, String summitJson, DateTime fetchedAt})?>
      loadForecastJson() async {
    try {
      final f = await _file('forecast_cache.json');
      if (f == null || !f.existsSync()) return null;
      final decoded = jsonDecode(await f.readAsString());
      if (decoded is! Map<String, dynamic>) return null;
      final base = decoded['baseJson'] as String?;
      final summit = decoded['summitJson'] as String?;
      final fetchedAt = DateTime.tryParse(decoded['fetchedAt'] as String? ?? '');
      if (base == null || summit == null || fetchedAt == null) return null;
      return (baseJson: base, summitJson: summit, fetchedAt: fetchedAt);
    } catch (_) {
      return null;
    }
  }

  // --- SAIS JSON ---

  Future<void> saveSaisJson(
    Map<String, SaisReport> reports,
    DateTime updatedAt,
  ) async {
    try {
      final f = await _file('sais_cache.json');
      if (f == null) return;
      await f.writeAsString(
        jsonEncode({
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
        }),
      );
    } catch (_) {}
  }

  Future<({Map<String, SaisReport> reports, DateTime updatedAt})?>
      loadSaisJson() async {
    try {
      final f = await _file('sais_cache.json');
      if (f == null || !f.existsSync()) return null;
      final decoded = jsonDecode(await f.readAsString());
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
      final f = await _file('lift_status_cache.json');
      if (f == null) return;
      await f.writeAsString(
        jsonEncode({
          'fetchedAt': fetchedAt.toIso8601String(),
          'rawJson': rawJson,
        }),
      );
    } catch (_) {}
  }

  Future<({String rawJson, DateTime fetchedAt})?> loadLiftStatusJson() async {
    try {
      final f = await _file('lift_status_cache.json');
      if (f == null || !f.existsSync()) return null;
      final decoded = jsonDecode(await f.readAsString());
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
      final f = await _file('watched_weekends.json');
      if (f == null) return;
      await f.writeAsString(rawJson);
    } catch (_) {}
  }

  Future<String?> loadWatchedWeekendsJson() async {
    try {
      final f = await _file('watched_weekends.json');
      if (f == null || !f.existsSync()) return null;
      return await f.readAsString();
    } catch (_) {
      return null;
    }
  }

  // --- Rolling Webcam Snapshots (max 2 per webcam: today & yesterday) ---

  Future<Directory?> _webcamDir(
    String hillId, {
    String camKey = 'primary',
  }) async {
    final dir = await _cacheDir();
    if (dir == null) return null;
    final sep = Platform.pathSeparator;
    final String path;
    if (camKey == 'primary') {
      path = '${dir.path}${sep}webcams$sep$hillId';
    } else {
      final safeKey = camKey.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      path = '${dir.path}${sep}webcams$sep$hillId$sep$safeKey';
    }
    final sub = Directory(path);
    if (!sub.existsSync()) {
      sub.createSync(recursive: true);
    }
    return sub;
  }

  @Deprecated('Replaced by shared GitHub Actions daylight webcam archive.')
  Future<void> saveWebcamSnapshot(
    String hillId,
    Uint8List bytes, {
    DateTime? now,
    String camKey = 'primary',
  }) async {
    if (bytes.isEmpty) return;
    try {
      final dir = await _webcamDir(hillId, camKey: camKey);
      if (dir == null) return;
      final todayStr = DateFormat('yyyy-MM-dd').format(now ?? DateTime.now());
      final sep = Platform.pathSeparator;
      final metaFile = File('${dir.path}${sep}meta.json');
      final todayFile = File('${dir.path}${sep}today.jpg');
      final yesterdayFile = File('${dir.path}${sep}yesterday.jpg');

      String? prevTodayDate;
      String? yesterdayDate;
      if (metaFile.existsSync()) {
        try {
          final meta = jsonDecode(await metaFile.readAsString());
          if (meta is Map<String, dynamic>) {
            prevTodayDate = meta['todayDate'] as String?;
            yesterdayDate = meta['yesterdayDate'] as String?;
          }
        } catch (_) {}
      }

      if (prevTodayDate != null &&
          prevTodayDate != todayStr &&
          todayFile.existsSync()) {
        await yesterdayFile.writeAsBytes(await todayFile.readAsBytes());
        yesterdayDate = prevTodayDate;
      }

      await todayFile.writeAsBytes(bytes);
      await metaFile.writeAsString(
        jsonEncode({
          'todayDate': todayStr,
          'yesterdayDate': yesterdayDate,
        }),
      );
    } catch (_) {}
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
      final dir = await _webcamDir(hillId, camKey: camKey);
      if (dir == null) {
        return (
          todayBytes: null,
          todayDate: null,
          yesterdayBytes: null,
          yesterdayDate: null,
        );
      }
      final sep = Platform.pathSeparator;
      final metaFile = File('${dir.path}${sep}meta.json');
      final todayFile = File('${dir.path}${sep}today.jpg');
      final yesterdayFile = File('${dir.path}${sep}yesterday.jpg');

      String? todayDate;
      String? yesterdayDate;
      if (metaFile.existsSync()) {
        try {
          final meta = jsonDecode(await metaFile.readAsString());
          if (meta is Map<String, dynamic>) {
            todayDate = meta['todayDate'] as String?;
            yesterdayDate = meta['yesterdayDate'] as String?;
          }
        } catch (_) {}
      }

      final todayBytes =
          todayFile.existsSync() ? await todayFile.readAsBytes() : null;
      final yesterdayBytes =
          yesterdayFile.existsSync() ? await yesterdayFile.readAsBytes() : null;

      return (
        todayBytes: todayBytes,
        todayDate: todayDate,
        yesterdayBytes: yesterdayBytes,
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
