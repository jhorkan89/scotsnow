import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/models/radar_and_news.dart';

/// Fetches live past-2-hour radar frames from RainViewer's 2026 API.
class RainViewerService {
  RainViewerService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<String> fetchRawRadarJson() async {
    final response = await _client
        .get(
          Uri.parse('https://api.rainviewer.com/public/weather-maps.json'),
          headers: const {'User-Agent': 'ScotSnow/1.5 (uk.co.scotsnow.app)'},
        )
        .timeout(const Duration(seconds: 8));

    if (response.statusCode == 429) {
      throw Exception('RainViewer rate-limited (429)');
    }
    if (response.statusCode != 200) {
      throw Exception('RainViewer API failed (${response.statusCode})');
    }
    return response.body;
  }

  ({String host, List<RadarFrame> frames}) parseRadarJson(String body) {
    final map = jsonDecode(body) as Map<String, dynamic>;
    final host = map['host'] as String? ?? 'https://tilecache.rainviewer.com';
    final radar = map['radar'] as Map<String, dynamic>? ?? const {};
    final past = radar['past'] as List<dynamic>? ?? const [];

    final frames = past
        .whereType<Map<String, dynamic>>()
        .map((item) {
          return RadarFrame(
            timeEpochSec: (item['time'] as num?)?.toInt() ?? 0,
            path: item['path'] as String? ?? '',
          );
        })
        .where((f) => f.path.isNotEmpty)
        .toList();

    return (host: host, frames: frames);
  }

  Future<({String host, List<RadarFrame> frames})> fetchRadarFrames() async {
    final body = await fetchRawRadarJson();
    return parseRadarJson(body);
  }
}
