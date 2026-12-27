import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import '../../domain/models/hill_coverage.dart';
import 'web_proxy_helper.dart';

/// Live Traffic Scotland snow-gate parser matching strictly against
/// Traffic Scotland's settlement gate names (never pass names like "Cairnwell").
class TrafficScotlandSnowGateService {
  TrafficScotlandSnowGateService({http.Client? client})
      : _client = client ?? http.Client();

  static const String snowGatesUrl =
      'https://www.traffic.gov.scot/traffic-information/snowgates';

  static const Map<String, List<String>> _settlementGateNamesByHill = {
    'glencoe': ['A82 Glencoe', 'A82 Tyndrum', 'A82 Bridge of Orchy'],
    'nevis_range': ['A82 Glencoe', 'A82 Tyndrum', 'A82 Bridge of Orchy'],
    'glenshee': ['A93 Spittal of Glenshee', 'A93 Braemar at caravan park'],
    'lecht': ['A939 Cock Bridge', 'A939 Bridge of Leachd'],
    'cairngorm': ['A9 Dalwhinnie', 'A9 Newtonmore', 'A9 Blair Atholl'],
  };

  final http.Client _client;

  Future<Map<String, String>> fetchAll() async {
    final resp = await _client
        .get(
          Uri.parse(WebProxyHelper.resolveUrl(snowGatesUrl)),
          headers: kIsWeb ? null : const {'User-Agent': 'ScotSnow/1.6.4'},
        )
        .timeout(const Duration(seconds: 7));
    if (resp.statusCode != 200 || resp.body.trim().isEmpty) {
      return const {};
    }
    return parseSnowGatesHtml(resp.body);
  }

  /// Parses `<h2 class="qsf">` gate headers and `Status:` paragraphs from
  /// Traffic Scotland's server-rendered snowgates page.
  static Map<String, String> parseSnowGatesHtml(String html) {
    final out = <String, String>{};
    final pattern = RegExp(
      r'<h2[^>]*class="[^"]*\bqsf\b[^"]*"[^>]*>(.*?)</h2>.*?<span[^>]*class="label"[^>]*>\s*Status:\s*</span>\s*([^<]+)</p>',
      caseSensitive: false,
      dotAll: true,
    );
    for (final match in pattern.allMatches(html)) {
      final rawName = match.group(1) ?? '';
      final rawStatus = match.group(2) ?? '';
      final name = rawName
          .replaceAll(RegExp(r'<[^>]+>'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      final status = rawStatus.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (name.isNotEmpty && status.isNotEmpty) {
        out[name] = status;
      }
    }
    return out;
  }

  /// Resolves [RoadGateStatus] strictly against settlement gate names.
  static RoadGateStatus resolveRoadStatusForHill(
    String hillId,
    Map<String, String> gates,
  ) {
    final targets = _settlementGateNamesByHill[hillId];
    if (targets == null || targets.isEmpty || gates.isEmpty) {
      return RoadGateStatus.unknown;
    }

    var sawClosed = false;
    var sawCaution = false;
    var sawOpen = false;

    for (final target in targets) {
      final targetLower = target.toLowerCase();
      for (final entry in gates.entries) {
        final gateLower = entry.key.toLowerCase();
        if (gateLower == targetLower || gateLower.contains(targetLower)) {
          final st = entry.value.toLowerCase();
          if (st.contains('closed')) {
            sawClosed = true;
          } else if (st.contains('caution') ||
              st.contains('restrict') ||
              st.contains('care')) {
            sawCaution = true;
          } else if (st.contains('open')) {
            sawOpen = true;
          }
          break;
        }
      }
    }

    if (sawClosed) return RoadGateStatus.closed;
    if (sawCaution) return RoadGateStatus.caution;
    if (sawOpen) return RoadGateStatus.open;
    return RoadGateStatus.unknown;
  }
}
