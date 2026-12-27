import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import '../../domain/models/hill_coverage.dart';
import 'local_cache_service.dart';
import 'web_proxy_helper.dart';

/// Live lift & piste count summary for a single Scottish resort.
class ResortLiftStatus {
  const ResortLiftStatus({
    required this.hillId,
    required this.liftsOpen,
    required this.liftsTotal,
    required this.runsOpen,
    required this.status,
    this.note = '',
    this.opsNote = '',
    this.fetchedAt,
    this.baseFacilityOpen = false,
    this.baseFacilityNote = '',
    this.staleWarning = false,
    this.roadGateStatus,
    this.roadGates = const [],
    this.liftStatuses = const {},
  });

  final String hillId;
  final int liftsOpen;
  final int liftsTotal;
  final int runsOpen;
  final String status;
  final String note;
  final String opsNote;
  final DateTime? fetchedAt;
  final bool baseFacilityOpen;
  final String baseFacilityNote;
  final bool staleWarning;
  final RoadGateStatus? roadGateStatus;
  final List<String> roadGates;
  final Map<String, String> liftStatuses;

  String get effectiveOpsNote => opsNote.isNotEmpty ? opsNote : note;

  bool get isWindHold =>
      status.toLowerCase().contains('wind') ||
      status.toLowerCase().contains('hold');

  bool get isClosed =>
      status.toLowerCase().contains('closed') || liftsOpen <= 0;

  String get badgeLabel =>
      isWindHold ? 'Wind Hold' : (isClosed ? 'Closed' : '$liftsOpen/$liftsTotal Lifts');

  static const Map<String, Map<String, String>> _liftAliases = {
    'cairngorm': {
      'funicular': 'Cairngorm Mountain Railway',
      'cairngorm mountain railway': 'Cairngorm Mountain Railway',
      'day lodge poma': 'Daylodge Poma',
      'daylodge poma': 'Daylodge Poma',
      'ptarmigan t-bar': 'Ptarmigan Tow',
      'ptarmigan tow': 'Ptarmigan Tow',
      'coire na ciste t-bar': 'Ciste T-Bar',
      'ciste t-bar': 'Ciste T-Bar',
      'coire cas t-bar': 'Coire Cas T-Bar',
      'fiacaill ridge poma': 'Fiacaill Ridge Poma',
      'm1 poma': 'M1 Poma',
      'west wall poma': 'West Wall Poma',
      'car park t-bar': 'Car Park T-Bar',
      'polar express trainer lift': 'Polar Express Trainer Lift',
      'sunkid tow': 'Sunkid Tow',
      'snowbadger magic carpet 1': 'Snowbadger Magic Carpet 1',
      'snowbadger magic carpet 2': 'Snowbadger Magic Carpet 2',
    },
    'glenshee': {
      'cairnwell t-bar': 'Cairnwell T-Bar',
      'bucharts t-bar': 'Butchart’s T-Bar',
      'butcharts t-bar': 'Butchart’s T-Bar',
      'bucharts access poma': 'Butchart’s Access Poma',
      'butcharts access poma': 'Butchart’s Access Poma',
      'carn aosda t-bar': 'Carn Aosda T-Bar',
      'meall o dhar poma': 'Meall Odhar Poma',
      'rope tow': 'Nursery Rope Tow',
    },
    'glencoe': {
      'rannoch chairlift': 'Rannoch Triple Chair',
      'the wall t-bar': 'Wall T-Bar',
      'main basin t-bar tow': 'Main Basin T-Bar',
    },
    'nevis_range': {
      'gondola': 'Mountain Gondola',
    },
    'lecht': {
      'snowy owl chairlift': 'Snowy Owl Triple Chairlift',
      'osprey': 'Osprey Poma',
      'robin sunkid': 'Robin Magic Carpet',
      'wren sunkid': 'Wren Magic Carpet',
      'penguin sunkid': 'Penguin Magic Carpet',
      'eagle 1': 'Eagle T-Bar',
      'eagle 2': 'Eaglet / Eagle 2 Poma',
      'falcon': 'Falcon T-Bar',
      'harrier': 'Harrier Poma',
      'buzzard': 'Buzzard Poma',
      'grouse': 'Grouse Poma',
      'kestrel': 'Kestrel Poma',
      'ptarmigan': 'Ptarmigan Poma',
    },
  };

  /// Normalizes an official resort lift label to its canonical
  /// `ResortInventoryCatalog` lift name.
  static String canonicalLiftName(String hillId, String rawName) {
    final trimmed = rawName.replaceAll(RegExp(r'\s+'), ' ').trim();
    final key = trimmed.toLowerCase().replaceAll('’', "'");
    return _liftAliases[hillId]?[key] ?? trimmed;
  }

  /// Preserves the last-known-good [ResortLiftStatus] when a scrape hits a
  /// selector miss (`parsedRowCount == 0`) or fails (`parsed == null`).
  static ResortLiftStatus? mergeWithPrevious({
    required Map<String, ResortLiftStatus> previous,
    required String hillId,
    required ResortLiftStatus? parsed,
    required int parsedRowCount,
  }) {
    if (parsed != null && parsedRowCount > 0) {
      return parsed;
    }
    final prev = previous[hillId];
    if (prev != null) {
      return ResortLiftStatus(
        hillId: prev.hillId,
        liftsOpen: prev.liftsOpen,
        liftsTotal: prev.liftsTotal,
        runsOpen: prev.runsOpen,
        status: prev.status,
        note: prev.note,
        opsNote: prev.opsNote,
        fetchedAt: prev.fetchedAt,
        baseFacilityOpen: prev.baseFacilityOpen,
        baseFacilityNote: prev.baseFacilityNote,
        staleWarning: true,
        roadGateStatus: prev.roadGateStatus,
        roadGates: prev.roadGates,
        liftStatuses: prev.liftStatuses,
      );
    }
    return parsed;
  }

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
          final canonical = canonicalLiftName(hillId, entry.key);
          liftStatuses[canonical] = entry.value.toString();
        }
      }
    }
    final rawGate = (json['roadGateStatus'] as String?)?.trim();
    final roadGateStatus = (rawGate != null && rawGate.isNotEmpty)
        ? RoadGateStatus.fromKey(rawGate)
        : null;
    final rawGatesList = json['roadGates'];
    final roadGates = rawGatesList is List
        ? rawGatesList.map((e) => e.toString()).toList()
        : const <String>[];

    final opsNote = (json['opsNote'] as String?)?.trim() ?? '';
    final note = (json['note'] as String?)?.trim() ?? '';
    return ResortLiftStatus(
      hillId: hillId,
      liftsOpen: open.clamp(0, total),
      liftsTotal: total,
      runsOpen: runs < 0 ? 0 : runs,
      status: status,
      note: note,
      opsNote: opsNote.isNotEmpty ? opsNote : note,
      fetchedAt: DateTime.tryParse(json['fetchedAt'] as String? ?? ''),
      baseFacilityOpen: json['baseFacilityOpen'] == true,
      baseFacilityNote: (json['baseFacilityNote'] as String?)?.trim() ?? '',
      staleWarning: json['staleWarning'] == true,
      roadGateStatus: roadGateStatus,
      roadGates: roadGates,
      liftStatuses: liftStatuses,
    );
  }
}

class LiftStatusFeed {
  const LiftStatusFeed({
    required this.updatedAt,
    required this.resorts,
    this.snowGates = const {},
  });

  final DateTime updatedAt;
  final Map<String, ResortLiftStatus> resorts;
  final Map<String, String> snowGates;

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
            Uri.parse(WebProxyHelper.resolveUrl(rawFeedUrl)),
            headers: kIsWeb ? null : const {'User-Agent': 'ScotSnow/1.6.4'},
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

      final gatesRaw = decoded['snowGates'];
      final snowGates = <String, String>{};
      if (gatesRaw is Map<String, dynamic>) {
        for (final entry in gatesRaw.entries) {
          if (entry.value != null) {
            snowGates[entry.key] = entry.value.toString();
          }
        }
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
      return LiftStatusFeed(
        updatedAt: updatedAt,
        resorts: out,
        snowGates: snowGates,
      );
    } catch (_) {
      return null;
    }
  }
}
