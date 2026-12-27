import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import 'web_proxy_helper.dart';

/// Met Office Severe Weather Warning severity levels.
enum MetOfficeSeverity {
  yellow('Yellow'),
  amber('Amber'),
  red('Red');

  const MetOfficeSeverity(this.label);
  final String label;
}

/// Parsed Met Office Severe Weather Warning RSS item.
class MetOfficeWarning {
  const MetOfficeWarning({
    required this.title,
    required this.summary,
    required this.severity,
    required this.regionCode,
    required this.regionName,
    required this.url,
    this.pubDate,
  });

  final String title;
  final String summary;
  final MetOfficeSeverity severity;
  final String regionCode;
  final String regionName;
  final String url;
  final String? pubDate;
}

/// Lightweight, fail-safe fetcher for Met Office Severe Weather Warnings RSS XML.
/// Never throws or blocks UI when offline or when no warnings are active.
class MetOfficeWarningsService {
  MetOfficeWarningsService({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;

  static const String highlandsFeedUrl =
      'https://www.metoffice.gov.uk/public/data/PWSCache/WarningsRSS/Region/he';
  static const String grampianFeedUrl =
      'https://www.metoffice.gov.uk/public/data/PWSCache/WarningsRSS/Region/gr';

  static const Map<String, String> regionUrls = {
    'he': highlandsFeedUrl,
    'gr': grampianFeedUrl,
  };

  static const Map<String, String> regionNames = {
    'he': 'Highlands & Eilean Siar',
    'gr': 'Grampian',
  };

  static String? regionCodeForHill(String hillId) {
    switch (hillId) {
      case 'glencoe':
      case 'nevis_range':
      case 'cairngorm':
        return 'he';
      case 'glenshee':
      case 'lecht':
        return 'gr';
      default:
        return null;
    }
  }

  static String? regionNameForCode(String code) => regionNames[code];

  Future<Map<String, List<MetOfficeWarning>>> fetchAll() async {
    final entries = await Future.wait(
      regionUrls.entries.map((entry) async {
        final warnings = await _fetchRegion(entry.key, entry.value);
        return MapEntry(entry.key, warnings);
      }),
    );
    return Map<String, List<MetOfficeWarning>>.fromEntries(entries);
  }

  Future<List<MetOfficeWarning>> _fetchRegion(
    String regionCode,
    String feedUrl,
  ) async {
    try {
      final response = await _client
          .get(
            Uri.parse(WebProxyHelper.resolveUrl(feedUrl)),
            headers: kIsWeb
                ? null
                : const {
                    'User-Agent':
                        'ScotSnow/2.0.0 (https://github.com/jhorkan89/scotsnow)',
                  },
          )
          .timeout(const Duration(seconds: 6));

      if (response.statusCode != 200 || response.body.trim().isEmpty) {
        return const [];
      }
      return parseRssXml(response.body, regionCode: regionCode);
    } catch (_) {
      return const [];
    }
  }

  /// Parses Met Office Warnings RSS `<item>` blocks for [regionCode].
  static List<MetOfficeWarning> parseRssXml(
    String xml, {
    required String regionCode,
  }) {
    final results = <MetOfficeWarning>[];
    final itemRegex = RegExp(r'<item>([\s\S]*?)</item>', caseSensitive: false);
    final regionName = regionNames[regionCode] ?? regionCode.toUpperCase();
    final fallbackUrl = regionUrls[regionCode] ?? highlandsFeedUrl;

    for (final match in itemRegex.allMatches(xml)) {
      final block = match.group(1) ?? '';
      final rawTitle = _extractTag(block, 'title');
      final rawDesc = _extractTag(block, 'description');
      final rawLink = _extractTag(block, 'link');
      final rawPubDate = _extractTag(block, 'pubDate');

      final cleanTitle = _stripHtml(rawTitle);
      final cleanDesc = _stripHtml(rawDesc);
      if (cleanTitle.isEmpty && cleanDesc.isEmpty) continue;

      final combined = '$cleanTitle $cleanDesc'.toLowerCase();
      final severity = combined.contains('red')
          ? MetOfficeSeverity.red
          : (combined.contains('amber')
              ? MetOfficeSeverity.amber
              : MetOfficeSeverity.yellow);

      results.add(
        MetOfficeWarning(
          title: cleanTitle.isNotEmpty
              ? cleanTitle
              : '${severity.label} Weather Warning ($regionName)',
          summary: cleanDesc,
          severity: severity,
          regionCode: regionCode,
          regionName: regionName,
          url: rawLink.startsWith('http') ? rawLink : fallbackUrl,
          pubDate: rawPubDate.isNotEmpty ? rawPubDate : null,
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

  static String _stripHtml(String raw) {
    return raw
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
