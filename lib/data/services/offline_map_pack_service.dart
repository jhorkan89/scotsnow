import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;

/// Persistent 7-day disk cache & pre-warmer for OpenStreetMap / OpenSnowMap
/// tiles so maps stay readable in zero-signal mountain car parks.
class OfflineMapPackService {
  const OfflineMapPackService._();

  static const Duration _freshAge = Duration(days: 7);
  static const int _maxBytes = 150 * 1024 * 1024; // 150 MB

  /// Tests set this to `false` so no native cache isolates/storage are started.
  static bool diskCacheEnabled = true;

  static final http.Client _sharedHttpClient = http.Client();
  static TileProvider? _sharedProvider;

  static MapCachingProvider? _cachingProvider() {
    if (kIsWeb || !diskCacheEnabled) return null;
    try {
      return BuiltInMapCachingProvider.getOrCreateInstance(
        overrideFreshAge: _freshAge,
        maxCacheSize: _maxBytes,
      );
    } catch (_) {
      return null;
    }
  }

  /// Creates a [NetworkTileProvider] backed by flutter_map's 7-day disk cache.
  ///
  /// Passing a persistent [httpClient] prevents [TileLayer.dispose] from
  /// closing the shared HTTP client when switching hills or tabs.
  static TileProvider createCachedTileProvider() {
    if (kIsWeb) {
      return _sharedProvider ??= NetworkTileProvider(
        httpClient: _sharedHttpClient,
        cachingProvider: DisabledMapCachingProvider(),
        silenceExceptions: true,
      );
    }
    return _sharedProvider ??= NetworkTileProvider(
      httpClient: _sharedHttpClient,
      headers: {'User-Agent': 'ScotSnow/1.2 (uk.co.scotsnow.app)'},
      cachingProvider:
          diskCacheEnabled ? _cachingProvider() : DisabledMapCachingProvider(),
      silenceExceptions: true,
    );
  }

  /// Pre-fetches Scotland & North Pennines OSM overview tiles (zoom 6 & 7)
  /// directly into the disk cache so the Radar tab base map works offline.
  static Future<({int totalCached, int newlyDownloaded})>
      preWarmScotlandAndPenninesTiles({
    http.Client? client,
  }) async {
    if (kIsWeb) {
      return (totalCached: 0, newlyDownloaded: 0);
    }
    final provider = _cachingProvider();
    if (provider == null || !provider.isSupported) {
      return (totalCached: 0, newlyDownloaded: 0);
    }

    final ownedClient = client == null;
    final httpClient = client ?? http.Client();
    var totalCached = 0;
    var newlyDownloaded = 0;

    try {
      final urls = _scotlandOverviewTileUrls();
      for (final url in urls) {
        try {
          final existing = await provider.getTile(url);
          if (existing != null && !existing.metadata.isStale) {
            totalCached++;
            continue;
          }
          final response = await httpClient
              .get(
                Uri.parse(url),
                headers: const {'User-Agent': 'ScotSnow/1.1 (uk.co.scotsnow.app)'},
              )
              .timeout(const Duration(seconds: 6));
          if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
            await provider.putTile(
              url: url,
              bytes: response.bodyBytes,
              metadata: CachedMapTileMetadata(
                staleAt: DateTime.timestamp().add(_freshAge),
                lastModified: null,
                etag: null,
              ),
            );
            totalCached++;
            newlyDownloaded++;
          }
        } catch (_) {
          // Skip individual tile errors silently so offline pack stays resilient.
        }
      }
    } finally {
      if (ownedClient) {
        httpClient.close();
      }
    }
    return (totalCached: totalCached, newlyDownloaded: newlyDownloaded);
  }

  static List<String> _scotlandOverviewTileUrls() {
    final urls = <String>[];
    // Bounding box covering Cumbria/Pennines (54.3N) up to Cairngorms/Nevis (57.6N)
    const minLat = 54.3;
    const maxLat = 57.6;
    const minLon = -5.5;
    const maxLon = -1.2;

    for (final z in const [6, 7]) {
      final xMin = _lonToTileX(minLon, z);
      final xMax = _lonToTileX(maxLon, z);
      final yMin = _latToTileY(maxLat, z);
      final yMax = _latToTileY(minLat, z);
      for (var x = xMin; x <= xMax; x++) {
        for (var y = yMin; y <= yMax; y++) {
          urls.add('https://tile.openstreetmap.org/$z/$x/$y.png');
        }
      }
    }
    return urls;
  }

  static int _lonToTileX(double lon, int zoom) {
    return (((lon + 180.0) / 360.0) * math.pow(2, zoom)).floor();
  }

  static int _latToTileY(double lat, int zoom) {
    final rad = lat * math.pi / 180.0;
    final n = math.pow(2, zoom);
    return ((1.0 - math.log(math.tan(rad) + (1.0 / math.cos(rad))) / math.pi) /
            2.0 *
            n)
        .floor();
  }
}
