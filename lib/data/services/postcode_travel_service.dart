import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import '../../domain/models/ski_hill.dart';
import '../../domain/models/travel_origin.dart';
import '../../domain/use_cases/send_it_calculator.dart';
import 'preferences_service.dart';

enum PostcodeLookupError {
  invalidFormat,
  notFound,
  networkError,
}

class PostcodeLookupResult {
  const PostcodeLookupResult.success(this.origin)
      : error = null,
        errorMessage = null;

  const PostcodeLookupResult.failure(this.error, this.errorMessage)
      : origin = null;

  final TravelOrigin? origin;
  final PostcodeLookupError? error;
  final String? errorMessage;

  bool get isSuccess => origin != null;
}

/// Abstract routing matrix provider so OSRM can be swapped for Mapbox or Google
/// Distance Matrix without touching callers.
abstract class RoutingProvider {
  Future<Map<String, RouteEstimate>> fetchRoutes({
    required TravelOrigin origin,
    required List<SkiHill> hills,
  });
}

/// Zero-config single-request OSRM Table API provider.
class OsrmRoutingProvider implements RoutingProvider {
  OsrmRoutingProvider({http.Client? client})
      : _client = client ?? http.Client();

  final http.Client _client;
  final HaversineRoutingProvider _fallback = const HaversineRoutingProvider();

  static const Duration _timeout = Duration(seconds: 8);

  @override
  Future<Map<String, RouteEstimate>> fetchRoutes({
    required TravelOrigin origin,
    required List<SkiHill> hills,
  }) async {
    if (hills.isEmpty) return const {};

    final coords = <String>[
      '${origin.longitude.toStringAsFixed(5)},${origin.latitude.toStringAsFixed(5)}',
      for (final h in hills)
        '${h.longitude.toStringAsFixed(5)},${h.latitude.toStringAsFixed(5)}',
    ].join(';');

    final uri = Uri.parse(
      'https://router.project-osrm.org/table/v1/driving/$coords'
      '?sources=0&annotations=duration,distance',
    );

    final response = await _client.get(
      uri,
      headers: kIsWeb ? null : const {'User-Agent': 'ScotSnow/1.3 (uk.co.scotsnow.app)'},
    ).timeout(_timeout);

    if (response.statusCode != 200) {
      throw Exception('OSRM HTTP ${response.statusCode}');
    }

    return parseOsrmTableResponse(
      response.body,
      origin: origin,
      hills: hills,
      fallback: _fallback,
    );
  }

  /// Parses an OSRM `/table/v1/driving/` JSON response into [RouteEstimate]s.
  static Map<String, RouteEstimate> parseOsrmTableResponse(
    String rawJson, {
    required TravelOrigin origin,
    required List<SkiHill> hills,
    HaversineRoutingProvider fallback = const HaversineRoutingProvider(),
  }) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic> || decoded['code'] != 'Ok') {
      throw const FormatException('Invalid OSRM table response');
    }

    final durations = decoded['durations'] as List<dynamic>?;
    final distances = decoded['distances'] as List<dynamic>?;
    if (durations == null ||
        durations.isEmpty ||
        distances == null ||
        distances.isEmpty) {
      throw const FormatException('Missing OSRM durations/distances');
    }

    final rowDur = durations.first as List<dynamic>;
    final rowDist = distances.first as List<dynamic>;
    final result = <String, RouteEstimate>{};

    for (var i = 0; i < hills.length; i++) {
      final hill = hills[i];
      final col = i + 1; // index 0 is the origin itself
      final sec = col < rowDur.length ? (rowDur[col] as num?)?.toDouble() : null;
      final meters =
          col < rowDist.length ? (rowDist[col] as num?)?.toDouble() : null;

      if (sec == null || meters == null || sec <= 0 || meters <= 0) {
        result[hill.id] = fallback.estimateSingle(origin: origin, hill: hill);
      } else {
        result[hill.id] = RouteEstimate(
          hillId: hill.id,
          distanceMiles: (meters / 1609.344).round().clamp(1, 9999),
          durationMinutes: (sec / 60.0).round().clamp(1, 9999),
          isApprox: false,
        );
      }
    }

    return result;
  }
}

/// Offline / rate-limit fallback using Haversine straight-line distance with
/// a 1.25x Highland road factor.
class HaversineRoutingProvider implements RoutingProvider {
  const HaversineRoutingProvider();

  RouteEstimate estimateSingle({
    required TravelOrigin origin,
    required SkiHill hill,
  }) {
    final straightMiles = SendItCalculator.haversineMiles(
      origin.latitude,
      origin.longitude,
      hill.latitude,
      hill.longitude,
    );
    final roadMiles = (straightMiles * 1.25).round().clamp(1, 9999);
    final minutes = ((roadMiles / 42.0) * 60.0).round().clamp(1, 9999);
    return RouteEstimate(
      hillId: hill.id,
      distanceMiles: roadMiles,
      durationMinutes: minutes,
      isApprox: true,
    );
  }

  @override
  Future<Map<String, RouteEstimate>> fetchRoutes({
    required TravelOrigin origin,
    required List<SkiHill> hills,
  }) async {
    return {
      for (final h in hills) h.id: estimateSingle(origin: origin, hill: h),
    };
  }
}

/// Validates and geocodes UK postcodes via `postcodes.io`, and fetches/caches
/// driving estimates via [RoutingProvider] with Haversine fallback.
class PostcodeTravelService {
  PostcodeTravelService({
    http.Client? client,
    RoutingProvider? routingProvider,
    this.preferencesService,
  })  : _client = client ?? http.Client(),
        _routingProvider =
            routingProvider ?? OsrmRoutingProvider(client: client);

  final http.Client _client;
  final RoutingProvider _routingProvider;
  final PreferencesService? preferencesService;
  final HaversineRoutingProvider _haversine = const HaversineRoutingProvider();

  static const Duration _timeout = Duration(seconds: 8);

  Future<PostcodeLookupResult> lookupPostcode(String rawPostcode) async {
    final normalized = TravelOrigin.normalizePostcode(rawPostcode);
    if (!TravelOrigin.isValidUkPostcode(normalized)) {
      return const PostcodeLookupResult.failure(
        PostcodeLookupError.invalidFormat,
        'Enter a valid UK postcode or outcode (e.g. G1 1, PH1, NE6 5XX).',
      );
    }

    final outcode = TravelOrigin.extractOutcode(normalized);
    final isPartial = outcode != null;
    final uri = isPartial
        ? Uri.parse(
            'https://api.postcodes.io/outcodes/${Uri.encodeComponent(outcode)}',
          )
        : Uri.parse(
            'https://api.postcodes.io/postcodes/${Uri.encodeComponent(normalized.replaceAll(' ', ''))}',
          );

    try {
      final response = await _client.get(
        uri,
        headers: kIsWeb ? null : const {'User-Agent': 'ScotSnow/1.6 (uk.co.scotsnow.app)'},
      ).timeout(_timeout);

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final result = decoded['result'] as Map<String, dynamic>?;
        final lat = (result?['latitude'] as num?)?.toDouble();
        final lon = (result?['longitude'] as num?)?.toDouble();
        final canonical = isPartial
            ? normalized
            : ((result?['postcode'] as String?) ?? normalized);
        if (lat == null || lon == null) {
          return const PostcodeLookupResult.failure(
            PostcodeLookupError.notFound,
            'Postcode not found',
          );
        }
        return PostcodeLookupResult.success(
          TravelOrigin(
            postcode: TravelOrigin.normalizePostcode(canonical),
            latitude: lat,
            longitude: lon,
          ),
        );
      }

      if (response.statusCode == 404) {
        return const PostcodeLookupResult.failure(
          PostcodeLookupError.notFound,
          'Postcode not found',
        );
      }

      return PostcodeLookupResult.failure(
        PostcodeLookupError.networkError,
        'Could not verify postcode (HTTP ${response.statusCode}). Check connection and retry.',
      );
    } catch (_) {
      return const PostcodeLookupResult.failure(
        PostcodeLookupError.networkError,
        'Offline or network error — check connection and try again.',
      );
    }
  }

  Future<Map<String, RouteEstimate>> getRoutesForOrigin(
    TravelOrigin origin,
    List<SkiHill> hills, {
    bool persistCache = true,
  }) async {
    final cached = preferencesService?.getCachedRoutes(origin.postcode);
    if (cached != null && cached.isNotEmpty) {
      return cached;
    }

    Map<String, RouteEstimate> routes;
    try {
      routes = await _routingProvider.fetchRoutes(origin: origin, hills: hills);
    } catch (_) {
      routes = await _haversine.fetchRoutes(origin: origin, hills: hills);
    }

    if (persistCache && preferencesService != null && routes.isNotEmpty) {
      await preferencesService!.saveCachedRoutes(origin.postcode, routes);
    }
    return routes;
  }

  Future<Map<String, RouteEstimate>> approxRoutesForOrigin(
    TravelOrigin origin,
    List<SkiHill> hills,
  ) {
    return _haversine.fetchRoutes(origin: origin, hills: hills);
  }
}
