import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../domain/models/radar_and_news.dart';

/// Persistent HTTP client for RainViewer radar tiles with:
/// - Explicit `User-Agent` & connect/receive timeouts
/// - Bounded in-memory LRU tile cache (180 tiles / 15 min TTL) so looping
///   across radar frames renders instantaneously without re-downloading
/// - Non-disposable lifecycle under `flutter_map`'s `TileLayer.dispose()`
///   (because `NetworkTileProvider` only closes internally created clients).
class RadarTileHttpClient extends http.BaseClient {
  RadarTileHttpClient({
    http.Client? inner,
    this.onTileIssue,
  }) : _inner = inner ?? http.Client();

  final http.Client _inner;
  final void Function(String message)? onTileIssue;

  static const int _maxEntries = 180;
  static const Duration _tileTtl = Duration(minutes: 15);
  static const Duration _tileTimeout = Duration(seconds: 7);
  static const String _userAgent = 'ScotSnow/1.5 (uk.co.scotsnow.app)';

  final LinkedHashMap<
          String,
          ({Uint8List bytes, Map<String, String> headers, DateTime cachedAt})>
      _cache = LinkedHashMap();

  bool _closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final urlKey = request.url.toString();
    final cached = _cache[urlKey];
    if (cached != null) {
      if (DateTime.now().difference(cached.cachedAt) <= _tileTtl) {
        // Touch LRU order.
        _cache.remove(urlKey);
        _cache[urlKey] = cached;
        return http.StreamedResponse(
          Stream.value(cached.bytes),
          200,
          headers: cached.headers,
          request: request,
        );
      }
      _cache.remove(urlKey);
    }

    if (_closed) {
      return http.StreamedResponse(
        const Stream.empty(),
        499,
        request: request,
      );
    }

    request.headers.putIfAbsent('User-Agent', () => _userAgent);

    try {
      final streamed = await _inner.send(request).timeout(_tileTimeout);
      if (streamed.statusCode == 429) {
        onTileIssue?.call('Radar tiles rate-limited — tap Retry shortly.');
        return streamed;
      }
      if (streamed.statusCode == 200) {
        final bytes = await streamed.stream.toBytes().timeout(_tileTimeout);
        if (bytes.isNotEmpty) {
          _store(urlKey, bytes, Map<String, String>.from(streamed.headers));
        }
        return http.StreamedResponse(
          Stream.value(bytes),
          200,
          headers: streamed.headers,
          reasonPhrase: streamed.reasonPhrase,
          request: request,
        );
      }
      return streamed;
    } on TimeoutException {
      onTileIssue?.call('Radar tile timeout — tap Retry if map stalls.');
      rethrow;
    }
  }

  void _store(String key, Uint8List bytes, Map<String, String> headers) {
    if (_cache.length >= _maxEntries) {
      _cache.remove(_cache.keys.first);
    }
    _cache[key] = (bytes: bytes, headers: headers, cachedAt: DateTime.now());
  }

  /// Gently warms the 6 core Scotland / Northern England zoom-6 overview tiles
  /// across frames in batches of 4 so playback loops smoothly.
  Future<void> prefetchOverviewFrames(
    String host,
    List<RadarFrame> frames,
  ) async {
    if (_closed || frames.isEmpty) return;

    const coords = <(int, int)>[
      (30, 18),
      (31, 18),
      (30, 19),
      (31, 19),
      (30, 20),
      (31, 20),
    ];

    final uris = <Uri>[];
    for (final frame in frames) {
      final template = frame.tileUrlTemplate(host);
      for (final (x, y) in coords) {
        final url = template
            .replaceAll('{z}', '6')
            .replaceAll('{x}', '$x')
            .replaceAll('{y}', '$y');
        if (!_cache.containsKey(url)) {
          uris.add(Uri.parse(url));
        }
      }
    }

    for (var i = 0; i < uris.length; i += 4) {
      if (_closed) return;
      final batch = uris.skip(i).take(4);
      await Future.wait(
        batch.map((uri) async {
          if (_closed) return;
          try {
            await get(uri).timeout(_tileTimeout);
          } catch (_) {
            // Best-effort warmup; individual tile errors are non-fatal.
          }
        }),
      );
    }
  }

  @override
  void close() {
    _closed = true;
    _cache.clear();
    _inner.close();
  }
}
