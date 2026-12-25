import 'dart:convert';

import 'package:http/http.dart' as http;

import 'local_cache_service.dart';

/// Live lift & piste count summary for a single Scottish resort.
class ResortLiftStatus {
  const ResortLiftStatus({
    required this.hillId,
    required this.liftsOpen,
    required this.liftsTotal,
    required this.runsOpen,
    required this.status,
    this.note = '',
    this.liftStatuses = const {},
  });

  final String hillId;
  final int liftsOpen;
  final int liftsTotal;
  final int runsOpen;
  final String status;
  final String note;
  final Map<String, String> liftStatuses;

  bool get isClosed =>
      status.toLowerCase().contains('closed') || liftsOpen <= 0;

  String get badgeLabel =>
      isClosed ? 'Closed' : '$liftsOpen/$liftsTotal Lifts';

  static ResortLiftStatus? fromJson(
    String hillId,
    Map<String, dynamic> json,
  ) {
    final open = (json['liftsOpen'] as num?)?.toInt();
    final total = (json['liftsTotal'] as num?)?.toInt();
    final runs = (json['runsOpen'] as num?)?.toInt() ?? 0;
    final status = (json['status'] as String?)?.trim() ?? '';
    if (open == null || total == null || total <= 0 || status.isEmpty) {
      return null;
    }
    final rawLiftMap = json['liftStatuses'];
    final liftStatuses = <String, String>{};
    if (rawLiftMap is Map<String, dynamic>) {
      for (final entry in rawLiftMap.entries) {
        if (entry.value != null) {
          liftStatuses[entry.key] = entry.value.toString();
        }
      }
    }
    return ResortLiftStatus(
      hillId: hillId,
      liftsOpen: open.clamp(0, total),
      liftsTotal: total,
      runsOpen: runs < 0 ? 0 : runs,
      status: status,
      note: (json['note'] as String?)?.trim() ?? '',
      liftStatuses: liftStatuses,
    );
  }
}

class LiftStatusFeed {
  const LiftStatusFeed({
    required this.updatedAt,
    required this.resorts,
  });

  final DateTime updatedAt;
  final Map<String, ResortLiftStatus> resorts;

  bool isStaleAt(DateTime now) =>
      now.difference(updatedAt) > const Duration(hours: 24);
}

/// Fetches the GitHub Actions–generated `data/lift_status.json` static feed
/// with local offline cache fallback and >24h staleness hiding.
class LiftStatusService {
  LiftStatusService({
    http.Client? client,
    this.localCache,
  }) : _client = client ?? http.Client();

  static const String rawFeedUrl =
      'https://raw.githubusercontent.com/jhorkan89/scotsnow/main/data/lift_status.json';

  /// Optional remote live_status.json override for v1.7.0 per-lift scrapers.
  static const String? liveStatusOverrideUrl = null;

  final http.Client _client;
  final LocalCacheService? localCache;

  Future<LiftStatusFeed?> fetchLatest({DateTime? now}) async {
    final clockNow = now ?? DateTime.now();
    try {
      final response = await _client
          .get(
            Uri.parse(rawFeedUrl),
            headers: const {'User-Agent': 'ScotSnow/1.5.1'},
          )
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 200 && response.body.trim().isNotEmpty) {
        final parsed = parseFeedJson(response.body);
        if (parsed != null) {
          await localCache?.saveLiftStatusJson(response.body, clockNow);
          return parsed.isStaleAt(clockNow) ? null : parsed;
        }
      }
    } catch (_) {
      // Fall through to local cache.
    }

    final cached = await localCache?.loadLiftStatusJson();
    if (cached == null) return null;
    final parsed = parseFeedJson(cached.rawJson);
    if (parsed == null || parsed.isStaleAt(clockNow)) return null;
    return parsed;
  }

  static LiftStatusFeed? parseFeedJson(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) return null;
      final updatedAt = DateTime.tryParse(decoded['updatedAt'] as String? ?? '');
      final resortsMap = decoded['resorts'];
      if (updatedAt == null || resortsMap is! Map<String, dynamic>) {
        return null;
      }

      final out = <String, ResortLiftStatus>{};
      for (final entry in resortsMap.entries) {
        if (entry.value is! Map<String, dynamic>) continue;
        final status = ResortLiftStatus.fromJson(
          entry.key,
          entry.value as Map<String, dynamic>,
        );
        if (status != null) {
          out[entry.key] = status;
        }
      }
      if (out.isEmpty) return null;
      return LiftStatusFeed(updatedAt: updatedAt, resorts: out);
    } catch (_) {
      return null;
    }
  }
}
