import 'package:http/http.dart' as http;

/// Official SAIS (Scottish Avalanche Information Service) hazard tiers.
enum SaisHazardLevel {
  low(1, 'Low'),
  moderate(2, 'Moderate'),
  considerable(3, 'Considerable'),
  high(4, 'High'),
  veryHigh(5, 'Very High'),
  offSeason(0, 'Off-season');

  const SaisHazardLevel(this.rank, this.label);

  final int rank;
  final String label;
}

class SaisReport {
  const SaisReport({
    required this.regionName,
    required this.level,
    required this.summary,
    required this.url,
  });

  final String regionName;
  final SaisHazardLevel level;
  final String summary;
  final String url;
}

/// Lightweight, fail-safe fetcher for daily SAIS avalanche hazard levels.
/// Never throws or blocks UI when offline or out of season.
class SaisService {
  SaisService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const Map<String, String> regionUrls = {
    'Glencoe': 'https://www.sais.gov.uk/glencoe/',
    'Lochaber': 'https://www.sais.gov.uk/lochaber/',
    'Northern Cairngorms': 'https://www.sais.gov.uk/northern-cairngorms/',
    'Southern Cairngorms': 'https://www.sais.gov.uk/southern-cairngorms/',
  };

  /// Fetches SAIS RSS/feed and maps hazard levels per region.
  /// Returns an empty map cleanly on any network error or out-of-season feed.
  Future<Map<String, SaisReport>> fetchAll() async {
    try {
      final response = await _client
          .get(
            Uri.parse('https://www.sais.gov.uk/feed/'),
            headers: const {
              'User-Agent': 'ScotSnow/1.5.1 (https://github.com/jhorkan89/scotsnow)',
            },
          )
          .timeout(const Duration(seconds: 6));

      if (response.statusCode != 200 || response.body.trim().isEmpty) {
        return const {};
      }
      return parseFeedXml(response.body);
    } catch (_) {
      return const {};
    }
  }

  /// Parses SAIS RSS `<item>` blocks into per-region [SaisReport] entries.
  static Map<String, SaisReport> parseFeedXml(String xml) {
    final results = <String, SaisReport>{};
    final itemRegex = RegExp(r'<item>([\s\S]*?)</item>', caseSensitive: false);
    for (final match in itemRegex.allMatches(xml)) {
      final block = match.group(1) ?? '';
      final title = _extractTag(block, 'title');
      final desc = _extractTag(block, 'description');
      final combined = '$title $desc';

      String? matchedRegion;
      for (final region in regionUrls.keys) {
        if (combined.toLowerCase().contains(region.toLowerCase())) {
          matchedRegion = region;
          break;
        }
      }
      if (matchedRegion == null) continue;

      final level = _parseHazardLevel(combined);
      if (level == null) continue;

      final cleanSummary = desc
          .replaceAll(RegExp(r'<[^>]*>'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      results.putIfAbsent(
        matchedRegion,
        () => SaisReport(
          regionName: matchedRegion!,
          level: level,
          summary: cleanSummary.isNotEmpty
              ? cleanSummary
              : 'SAIS $matchedRegion: ${level.label} avalanche hazard.',
          url: regionUrls[matchedRegion]!,
        ),
      );
    }
    return results;
  }

  static String _extractTag(String block, String tag) {
    final match = RegExp(
      '<$tag[^>]*>(?:<!\\[CDATA\\[)?([\\s\\S]*?)(?:\\]\\]>)?<\\/$tag>',
      caseSensitive: false,
    ).firstMatch(block);
    return (match?.group(1) ?? '').trim();
  }

  static SaisHazardLevel? _parseHazardLevel(String text) {
    final lower = text.toLowerCase();
    if (lower.contains('very high')) return SaisHazardLevel.veryHigh;
    if (lower.contains('considerable')) return SaisHazardLevel.considerable;
    if (lower.contains('moderate')) return SaisHazardLevel.moderate;
    if (lower.contains('high')) return SaisHazardLevel.high;
    if (lower.contains('low')) return SaisHazardLevel.low;
    if (lower.contains('off-season') || lower.contains('closed for summer')) {
      return SaisHazardLevel.offSeason;
    }
    return null;
  }
}
