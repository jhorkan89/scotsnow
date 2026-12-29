import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:scotsnow/domain/models/ski_hill.dart';

/// A single archived daylight frame stored on the `webcam-archive` branch.
class WebcamArchiveFrame {
  const WebcamArchiveFrame({
    required this.timestampUtc,
    required this.path,
  });

  final DateTime timestampUtc;
  final String path;

  String resolveUrl(String baseUrl) {
    final cleanBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final cleanPath = path.startsWith('/') ? path.substring(1) : path;
    return '$cleanBase/$cleanPath';
  }

  /// Concise local label such as `Sun 13:00`.
  String shortTimestampLabel() =>
      DateFormat('EEE HH:00').format(timestampUtc.toLocal());

  /// Compact hour label such as `15:00`.
  String hourLabel() => DateFormat('HH:00').format(timestampUtc.toLocal());

  /// Compact day/date label such as `Sun 28 Dec`.
  String dayDateLabel() =>
      DateFormat('EEE d MMM').format(timestampUtc.toLocal());
}

/// Parsed `manifest.json` from the shared `webcam-archive` branch.
class WebcamArchiveManifest {
  const WebcamArchiveManifest({
    required this.generatedAtUtc,
    required this.retentionHours,
    required this.framesByCamKey,
  });

  static const WebcamArchiveManifest empty = WebcamArchiveManifest(
    generatedAtUtc: null,
    retentionHours: 72,
    framesByCamKey: {},
  );

  final DateTime? generatedAtUtc;
  final int retentionHours;
  final Map<String, List<WebcamArchiveFrame>> framesByCamKey;

  bool get isEmpty => framesByCamKey.isEmpty;

  factory WebcamArchiveManifest.fromJson(Map<String, dynamic> json) {
    final generatedRaw = json['generated_at'] as String?;
    final generated =
        generatedRaw != null ? DateTime.tryParse(generatedRaw)?.toUtc() : null;
    final retention = (json['retention_hours'] as num?)?.toInt() ?? 72;
    final rawCams = json['cams'] as Map<String, dynamic>? ?? const {};
    final parsed = <String, List<WebcamArchiveFrame>>{};

    for (final entry in rawCams.entries) {
      final list = entry.value;
      if (list is! List) continue;
      final frames = <WebcamArchiveFrame>[];
      for (final item in list) {
        if (item is! Map<String, dynamic>) continue;
        final tsRaw = item['ts'] as String?;
        final path = item['path'] as String?;
        if (tsRaw == null || path == null || path.isEmpty) continue;
        final ts = DateTime.tryParse(tsRaw)?.toUtc();
        if (ts == null) continue;
        frames.add(WebcamArchiveFrame(timestampUtc: ts, path: path));
      }
      if (frames.isNotEmpty) {
        frames.sort((a, b) => a.timestampUtc.compareTo(b.timestampUtc));
        parsed[entry.key] = List.unmodifiable(frames);
      }
    }

    return WebcamArchiveManifest(
      generatedAtUtc: generated,
      retentionHours: retention,
      framesByCamKey: Map.unmodifiable(parsed),
    );
  }

  /// Returns frames from the last 48 hours for [camKey], sorted oldest → newest.
  List<WebcamArchiveFrame> framesLast48h(
    String camKey, {
    DateTime? now,
  }) {
    final all = framesByCamKey[camKey];
    if (all == null || all.isEmpty) return const [];
    final cutoff = (now ?? DateTime.now()).toUtc().subtract(
          const Duration(hours: 48),
        );
    return all.where((f) => !f.timestampUtc.isBefore(cutoff)).toList();
  }

  /// Selects yesterday's clearest midday daylight frame (closest to 12:30 local).
  WebcamArchiveFrame? yesterdayMiddayFrame(
    String camKey, {
    DateTime? now,
  }) {
    final all = framesByCamKey[camKey];
    if (all == null || all.isEmpty) return null;
    final refLocal = (now ?? DateTime.now()).toLocal();
    final yesterday = DateTime(
      refLocal.year,
      refLocal.month,
      refLocal.day,
    ).subtract(const Duration(days: 1));
    final target = DateTime(
      yesterday.year,
      yesterday.month,
      yesterday.day,
      12,
      30,
    );

    WebcamArchiveFrame? best;
    Duration? bestDiff;
    for (final frame in all) {
      final local = frame.timestampUtc.toLocal();
      if (local.year == yesterday.year &&
          local.month == yesterday.month &&
          local.day == yesterday.day) {
        final diff = local.difference(target).abs();
        if (bestDiff == null || diff < bestDiff) {
          bestDiff = diff;
          best = frame;
        }
      }
    }
    return best;
  }

  /// Returns today's latest daylight frame, or the most recent frame within 24h.
  WebcamArchiveFrame? latestDaylightFrame(
    String camKey, {
    DateTime? now,
  }) {
    final all = framesByCamKey[camKey];
    if (all == null || all.isEmpty) return null;
    final refLocal = (now ?? DateTime.now()).toLocal();
    for (var i = all.length - 1; i >= 0; i--) {
      final local = all[i].timestampUtc.toLocal();
      if (local.year == refLocal.year &&
          local.month == refLocal.month &&
          local.day == refLocal.day) {
        return all[i];
      }
    }
    final cutoff = refLocal.toUtc().subtract(const Duration(hours: 24));
    for (var i = all.length - 1; i >= 0; i--) {
      if (!all[i].timestampUtc.isBefore(cutoff)) {
        return all[i];
      }
    }
    return null;
  }
}

/// Fetches the shared 48-hour daylight webcam archive (`manifest.json` + frames)
/// from the `webcam-archive` branch on GitHub Raw using plain HTTP GET requests
/// with zero custom headers (avoiding CORS preflight on Flutter Web).
class WebcamArchiveService {
  WebcamArchiveService({
    http.Client? client,
    this.baseUrl = defaultBaseUrl,
    DateTime Function()? clock,
  })  : _client = client ?? http.Client(),
        _clock = clock ?? DateTime.now;

  static const String defaultBaseUrl = String.fromEnvironment(
    'WEBCAM_ARCHIVE_BASE_URL',
    defaultValue:
        'https://raw.githubusercontent.com/jhorkan89/scotsnow/webcam-archive',
  );

  static const double highlandLat = 57.19;
  static const double highlandLon = -3.83;
  static const Duration _cacheTtl = Duration(minutes: 5);

  final http.Client _client;
  final String baseUrl;
  final DateTime Function() _clock;

  WebcamArchiveManifest? _cachedManifest;
  DateTime? _cachedAt;

  /// Canonical camId slug matching `scripts/archive_webcams.py`.
  static String camIdFor(WebcamFeed cam) => cam.title
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');

  /// Archive key `{hillId}/{camId}` matching `manifest.json`.
  static String archiveKey(String hillId, WebcamFeed cam) =>
      '$hillId/${camIdFor(cam)}';

  /// NOAA solar sunrise/sunset in UTC for Aviemore (57.19, -3.83).
  static ({DateTime sunriseUtc, DateTime sunsetUtc}) highlandDaylightWindowUtc(
    DateTime dt,
  ) {
    final utc = dt.toUtc();
    final dayStart = DateTime.utc(utc.year, utc.month, utc.day);
    final dayOfYear = dayStart.difference(DateTime.utc(utc.year, 1, 1)).inDays + 1;
    final gamma = 2.0 * math.pi / 365.0 * (dayOfYear - 1);

    final eqTime = 229.18 *
        (0.000075 +
            0.001868 * math.cos(gamma) -
            0.032077 * math.sin(gamma) -
            0.014615 * math.cos(2 * gamma) -
            0.040849 * math.sin(2 * gamma));
    final decl = 0.006918 -
        0.399912 * math.cos(gamma) +
        0.070257 * math.sin(gamma) -
        0.006758 * math.cos(2 * gamma) +
        0.000907 * math.sin(2 * gamma) -
        0.002697 * math.cos(3 * gamma) +
        0.001480 * math.sin(3 * gamma);

    final latRad = highlandLat * math.pi / 180.0;
    final zenithRad = 90.833 * math.pi / 180.0;
    final cosHa = (math.cos(zenithRad) / (math.cos(latRad) * math.cos(decl)) -
            math.tan(latRad) * math.tan(decl))
        .clamp(-1.0, 1.0);
    final haDeg = math.acos(cosHa) * 180.0 / math.pi;

    final sunriseMins = 720.0 - 4.0 * (highlandLon + haDeg) - eqTime;
    final sunsetMins = 720.0 - 4.0 * (highlandLon - haDeg) - eqTime;

    return (
      sunriseUtc: dayStart.add(Duration(seconds: (sunriseMins * 60).round())),
      sunsetUtc: dayStart.add(Duration(seconds: (sunsetMins * 60).round())),
    );
  }

  /// Returns true when [dt] is within Highland sunrise/sunset +/- [marginMinutes].
  static bool isHighlandDaylight(
    DateTime dt, {
    int marginMinutes = 20,
  }) {
    final utc = dt.toUtc();
    final window = highlandDaylightWindowUtc(utc);
    final margin = Duration(minutes: marginMinutes);
    return !utc.isBefore(window.sunriseUtc.subtract(margin)) &&
        !utc.isAfter(window.sunsetUtc.add(margin));
  }

  Future<WebcamArchiveManifest> fetchManifest({bool forceRefresh = false}) async {
    final now = _clock();
    if (!forceRefresh &&
        _cachedManifest != null &&
        _cachedAt != null &&
        now.difference(_cachedAt!) < _cacheTtl) {
      return _cachedManifest!;
    }

    try {
      final cleanBase = baseUrl.endsWith('/')
          ? baseUrl.substring(0, baseUrl.length - 1)
          : baseUrl;
      final bucket = now.toUtc().millisecondsSinceEpoch ~/ (5 * 60 * 1000);
      final uri = Uri.parse('$cleanBase/manifest.json?v=$bucket');
      // Plain HTTP GET with zero custom headers to avoid CORS preflight on web.
      final resp = await _client.get(uri).timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200 && resp.body.isNotEmpty) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map<String, dynamic>) {
          final manifest = WebcamArchiveManifest.fromJson(decoded);
          _cachedManifest = manifest;
          _cachedAt = now;
          return manifest;
        }
      }
    } catch (_) {}

    return _cachedManifest ?? WebcamArchiveManifest.empty;
  }
}
