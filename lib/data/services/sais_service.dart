import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import 'web_proxy_helper.dart';

/// Official SAIS (Scottish Avalanche Information Service) hazard tiers.
enum SaisHazardLevel {
  low(1, 'Low'),
  moderate(2, 'Moderate'),
  considerable(3, 'Considerable'),
  high(4, 'High'),
  veryHigh(5, 'Very High'),
  checkBulletin(0, 'Check Bulletin'),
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
    this.publishedDate,
  });

  final String regionName;
  final SaisHazardLevel level;
  final String summary;
  final String url;
  final String? publishedDate;
}

/// Lightweight, fail-safe fetcher for daily SAIS avalanche hazard levels.
/// Parses the live SAIS homepage HTML (`https://www.sais.gov.uk/`) and enforces
/// a December–April winter date guard so winter failures never say "Off-season".
class SaisService {
  SaisService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const String homepageUrl = 'https://www.sais.gov.uk/';

  static const Map<String, String> regionUrls = {
    'Glencoe': 'https://www.sais.gov.uk/glencoe/',
    'Lochaber': 'https://www.sais.gov.uk/lochaber/',
    'Northern Cairngorms': 'https://www.sais.gov.uk/northern-cairngorms/',
    'Southern Cairngorms': 'https://www.sais.gov.uk/southern-cairngorms/',
  };

  /// True during the Scottish winter avalanche forecasting season (Dec–Apr).
  static bool isWinterSeason([DateTime? now]) {
    final m = (now ?? DateTime.now()).month;
    return m == 12 || (m >= 1 && m <= 4);
  }

  /// Safe fallback tier when no live report is available.
  static SaisHazardLevel fallbackLevel([DateTime? now]) {
    return isWinterSeason(now)
        ? SaisHazardLevel.checkBulletin
        : SaisHazardLevel.offSeason;
  }

  /// Fetches the live SAIS homepage HTML (which carries all Scottish region cards
  /// in a single request) and maps hazard levels per region.
  Future<Map<String, SaisReport>> fetchAll() async {
    try {
      final response = await _client
          .get(
            Uri.parse(WebProxyHelper.resolveUrl(homepageUrl)),
            headers: kIsWeb
                ? null
                : const {
                    'User-Agent':
                        'ScotSnow/1.6.3 (https://github.com/jhorkan89/scotsnow)',
                  },
          )
          .timeout(const Duration(seconds: 8));

      if (response.statusCode != 200 || response.body.trim().isEmpty) {
        return const {};
      }
      final htmlParsed = parseHomepageHtml(response.body);
      if (htmlParsed.isNotEmpty) {
        return htmlParsed;
      }
      return parseFeedXml(response.body);
    } catch (_) {
      return const {};
    }
  }

  /// Parses SAIS homepage `<a ... class="... sais-{level} ...">` region cards.
  static Map<String, SaisReport> parseHomepageHtml(String html) {
    final results = <String, SaisReport>{};
    final anchorRegex = RegExp(
      r'<a\b([^>]*)>([\s\S]*?)</a>',
      caseSensitive: false,
    );
    final classAttrRegex = RegExp(
      r'''class\s*=\s*["']([^"']*)["']''',
      caseSensitive: false,
    );
    final saisClassRegex = RegExp(
      r'\bsais-(very-?high|considerable|moderate|high|low)\b',
      caseSensitive: false,
    );
    final h3Regex = RegExp(r'<h3[^>]*>([\s\S]*?)</h3>', caseSensitive: false);
    final pubRegex = RegExp(
      r'<p\b[^>]*class\s*=\s*["\x27][^"\x27]*\bpublished\b[^"\x27]*["\x27][^>]*>([\s\S]*?)</p>',
      caseSensitive: false,
    );
    final pRegex = RegExp(r'<p\b[^>]*>([\s\S]*?)</p>', caseSensitive: false);

    for (final match in anchorRegex.allMatches(html)) {
      final attrs = match.group(1) ?? '';
      final classMatch = classAttrRegex.firstMatch(attrs);
      if (classMatch == null) continue;
      final classValue = classMatch.group(1) ?? '';
      final levelMatch = saisClassRegex.firstMatch(classValue);
      if (levelMatch == null) continue;

      final body = match.group(2) ?? '';
      final h3Match = h3Regex.firstMatch(body);
      final rawTitle = _cleanText(h3Match?.group(1) ?? '');
      if (rawTitle.isEmpty) continue;

      String? matchedRegion;
      for (final region in regionUrls.keys) {
        if (rawTitle.toLowerCase().contains(region.toLowerCase())) {
          matchedRegion = region;
          break;
        }
      }
      if (matchedRegion == null) continue;

      final level = _levelFromToken(levelMatch.group(1) ?? '');
      if (level == null) continue;

      final pubMatch = pubRegex.firstMatch(body);
      final published =
          pubMatch != null ? _cleanText(pubMatch.group(1) ?? '') : null;

      String summary = '';
      for (final pMatch in pRegex.allMatches(body)) {
        final fullTag = pMatch.group(0) ?? '';
        if (fullTag.contains('published') || fullTag.contains('link')) continue;
        final text = _cleanText(pMatch.group(1) ?? '');
        if (text.isNotEmpty && text.toLowerCase() != 'view detailed report') {
          summary = text;
          break;
        }
      }
      if (published != null && published.isNotEmpty && summary.isNotEmpty) {
        summary = '$summary ($published)';
      }

      results.putIfAbsent(
        matchedRegion,
        () => SaisReport(
          regionName: matchedRegion!,
          level: level,
          summary: summary.isNotEmpty
              ? summary
              : 'SAIS $matchedRegion: ${level.label} avalanche hazard.',
          url: regionUrls[matchedRegion]!,
          publishedDate: published,
        ),
      );
    }

    return results;
  }

  /// Legacy RSS `<item>` parser kept for compatibility with existing unit tests.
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

      final cleanSummary = _cleanText(desc);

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

  static SaisHazardLevel? _levelFromToken(String token) {
    switch (token.toLowerCase().replaceAll('-', '')) {
      case 'low':
        return SaisHazardLevel.low;
      case 'moderate':
        return SaisHazardLevel.moderate;
      case 'considerable':
        return SaisHazardLevel.considerable;
      case 'high':
        return SaisHazardLevel.high;
      case 'veryhigh':
        return SaisHazardLevel.veryHigh;
      default:
        return null;
    }
  }

  static String _cleanText(String raw) {
    return raw
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&#8211;', '–')
        .replaceAll('&#8217;', '’')
        .replaceAll('&quot;', '"')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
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
      return isWinterSeason()
          ? SaisHazardLevel.checkBulletin
          : SaisHazardLevel.offSeason;
    }
    return null;
  }
}
