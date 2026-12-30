import 'dart:math' as math;

import '../../data/catalog/trails_catalog.dart';
import '../models/trail_models.dart';

class GpxParseException implements Exception {
  const GpxParseException(this.message);
  final String message;

  @override
  String toString() => message;
}

class RawGpxPoint {
  const RawGpxPoint({
    required this.lat,
    required this.lon,
    required this.eleM,
    this.name,
  });

  final double lat;
  final double lon;
  final double eleM;
  final String? name;
}

/// Pure-Dart GPX XML parser supporting OS Maps, Walkhighlands, and Komoot
/// `<trkpt>`, `<rtept>`, and `<wpt>` tags, with Douglas-Peucker simplification
/// down to `<= 250` points.
class GpxParser {
  const GpxParser._();

  static const int maxSimplifiedPoints = 250;

  static final RegExp _nameTagRe = RegExp(
    r'<(?:[a-zA-Z0-9_]+:)?name[^>]*>(.*?)</(?:[a-zA-Z0-9_]+:)?name>',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _eleTagRe = RegExp(
    r'<(?:[a-zA-Z0-9_]+:)?ele[^>]*>\s*([-+]?\d+(?:\.\d+)?)\s*</(?:[a-zA-Z0-9_]+:)?ele>',
    caseSensitive: false,
  );
  static final RegExp _latAttrRe = RegExp(
    r'''lat\s*=\s*["']([-+]?\d+(?:\.\d+)?)["']''',
    caseSensitive: false,
  );
  static final RegExp _lonAttrRe = RegExp(
    r'''lon\s*=\s*["']([-+]?\d+(?:\.\d+)?)["']''',
    caseSensitive: false,
  );

  /// Parses GPX XML into a persisted-ready [TrailRoute] with <= 250 points.
  static TrailRoute parseGpxToTrailRoute(
    String gpxXml, {
    String? fallbackName,
    String? id,
  }) {
    final trimmed = gpxXml.trim();
    if (trimmed.isEmpty) {
      throw const GpxParseException('GPX file is empty.');
    }

    var rawTrack = _extractPoints(trimmed, 'trkpt');
    if (rawTrack.length < 2) {
      rawTrack = _extractPoints(trimmed, 'rtept');
    }
    if (rawTrack.length < 2) {
      throw const GpxParseException(
        'No valid <trkpt> or <rtept> track points found in GPX.',
      );
    }

    final waypoints = _extractPoints(trimmed, 'wpt');
    final simplified = simplifyDouglasPeucker(
      rawTrack,
      maxPoints: maxSimplifiedPoints,
    );

    final trackPoints = <TrailTrackPoint>[];
    var cumKm = 0.0;
    var ascentM = 0.0;
    var highPointM = simplified.first.eleM;

    for (var i = 0; i < simplified.length; i++) {
      final p = simplified[i];
      if (i > 0) {
        final prev = simplified[i - 1];
        cumKm += TrailsCatalog.haversineKm(prev.lat, prev.lon, p.lat, p.lon);
        final deltaEle = p.eleM - prev.eleM;
        if (deltaEle > 2.0) {
          ascentM += deltaEle;
        }
      }
      if (p.eleM > highPointM) {
        highPointM = p.eleM;
      }
      trackPoints.add(
        TrailTrackPoint(
          lat: p.lat,
          lon: p.lon,
          eleM: p.eleM,
          cumulativeKm: cumKm,
        ),
      );
    }

    final routeName = _extractRouteName(trimmed) ??
        _cleanFallbackName(fallbackName) ??
        'Imported GPX Route';
    final routeId = id ?? 'gpx_${DateTime.now().millisecondsSinceEpoch}';

    final startPt = trackPoints.first;
    final endPt = trackPoints.last;
    final stops = _buildStopsFromTrackAndWaypoints(
      routeId: routeId,
      trackPoints: trackPoints,
      waypoints: waypoints,
    );

    final estDays = (cumKm / 24.0).ceil().clamp(1, 8);

    return TrailRoute(
      id: routeId,
      name: routeName,
      subtitle:
          'Custom GPX · ${TrailUnits.formatMiles(cumKm)} · ${TrailUnits.formatAscentM(ascentM)}',
      category: TrailCategory.customGpx,
      waymarkerType: TrailWaymarkerType.customGpx,
      region: 'Imported GPX',
      distanceKm: cumKm,
      ascentM: ascentM.round(),
      highPointM: highPointM.round(),
      defaultDays: estDays,
      posterAssetPath: 'assets/images/trails/${routeId}_topo.jpeg',
      inlinePoints: trackPoints,
      startPoint: TrailEndpoint(
        name: 'Start',
        lat: startPt.lat,
        lon: startPt.lon,
        nearestHub: 'Trailhead',
        publicTransportReturnNote:
            'Custom GPX route — check local Traveline Scotland / National Rail connections.',
      ),
      endPoint: TrailEndpoint(
        name: 'Finish',
        lat: endPt.lat,
        lon: endPt.lon,
        nearestHub: 'Finish',
        publicTransportReturnNote:
            'Custom GPX route — verify return transport before setting off.',
      ),
      stops: stops,
    );
  }

  /// Simplifies raw points using Douglas-Peucker so length <= [maxPoints],
  /// preserving start, end, and highest elevation point.
  static List<RawGpxPoint> simplifyDouglasPeucker(
    List<RawGpxPoint> points, {
    int maxPoints = maxSimplifiedPoints,
  }) {
    if (points.length <= maxPoints || points.length <= 2) {
      return List<RawGpxPoint>.from(points);
    }

    var highIdx = 0;
    for (var i = 1; i < points.length; i++) {
      if (points[i].eleM > points[highIdx].eleM) {
        highIdx = i;
      }
    }

    var lowTol = 2.0;
    var highTol = 2500.0;
    var best = points;

    for (var iter = 0; iter < 18; iter++) {
      final midTol = (lowTol + highTol) / 2.0;
      final candidate = _dpWithAnchor(points, highIdx, midTol);
      if (candidate.length <= maxPoints) {
        best = candidate;
        highTol = midTol;
      } else {
        lowTol = midTol;
      }
    }

    if (best.length > maxPoints) {
      // Uniform fallback cap if route has extreme zig-zags.
      final step = (best.length - 1) / (maxPoints - 1);
      final capped = <RawGpxPoint>[];
      for (var i = 0; i < maxPoints - 1; i++) {
        capped.add(best[(i * step).round()]);
      }
      capped.add(best.last);
      return capped;
    }

    return best;
  }

  static List<RawGpxPoint> _dpWithAnchor(
    List<RawGpxPoint> points,
    int anchorIdx,
    double toleranceMeters,
  ) {
    if (anchorIdx <= 0 || anchorIdx >= points.length - 1) {
      return _dpSegment(points, toleranceMeters);
    }
    final firstHalf = _dpSegment(
      points.sublist(0, anchorIdx + 1),
      toleranceMeters,
    );
    final secondHalf = _dpSegment(
      points.sublist(anchorIdx),
      toleranceMeters,
    );
    return [...firstHalf, ...secondHalf.skip(1)];
  }

  static List<RawGpxPoint> _dpSegment(
    List<RawGpxPoint> pts,
    double toleranceMeters,
  ) {
    if (pts.length <= 2) return pts;
    var maxDist = 0.0;
    var maxIdx = 0;
    final start = pts.first;
    final end = pts.last;

    for (var i = 1; i < pts.length - 1; i++) {
      final d = _perpendicularMeters(pts[i], start, end);
      if (d > maxDist) {
        maxDist = d;
        maxIdx = i;
      }
    }

    if (maxDist > toleranceMeters) {
      final left = _dpSegment(pts.sublist(0, maxIdx + 1), toleranceMeters);
      final right = _dpSegment(pts.sublist(maxIdx), toleranceMeters);
      return [...left, ...right.skip(1)];
    }
    return [start, end];
  }

  static double _perpendicularMeters(
    RawGpxPoint p,
    RawGpxPoint a,
    RawGpxPoint b,
  ) {
    final midLatRad = ((a.lat + b.lat) * 0.5) * math.pi / 180.0;
    const mPerDegLat = 111320.0;
    final mPerDegLon = 111320.0 * math.cos(midLatRad);

    final px = (p.lon - a.lon) * mPerDegLon;
    final py = (p.lat - a.lat) * mPerDegLat;
    final bx = (b.lon - a.lon) * mPerDegLon;
    final by = (b.lat - a.lat) * mPerDegLat;

    final lenSq = bx * bx + by * by;
    if (lenSq < 1e-9) {
      return math.sqrt(px * px + py * py);
    }
    final t = ((px * bx + py * by) / lenSq).clamp(0.0, 1.0);
    final projX = t * bx;
    final projY = t * by;
    final dx = px - projX;
    final dy = py - projY;
    return math.sqrt(dx * dx + dy * dy);
  }

  static List<RawGpxPoint> _extractPoints(String xml, String tagName) {
    final re = RegExp(
      '<(?:[a-zA-Z0-9_]+:)?$tagName\\b([^>]*?)(?:/>|>(.*?)</(?:[a-zA-Z0-9_]+:)?$tagName>)',
      caseSensitive: false,
      dotAll: true,
    );
    final out = <RawGpxPoint>[];
    for (final match in re.allMatches(xml)) {
      final attrs = match.group(1) ?? '';
      final body = match.group(2) ?? '';
      final latM = _latAttrRe.firstMatch(attrs);
      final lonM = _lonAttrRe.firstMatch(attrs);
      if (latM == null || lonM == null) continue;
      final lat = double.tryParse(latM.group(1)!);
      final lon = double.tryParse(lonM.group(1)!);
      if (lat == null || lon == null) continue;
      final eleM = _eleTagRe.firstMatch(body);
      final ele = double.tryParse(eleM?.group(1) ?? '') ?? 0.0;
      final nameM = _nameTagRe.firstMatch(body);
      final name = _cleanXmlText(nameM?.group(1));
      out.add(RawGpxPoint(lat: lat, lon: lon, eleM: ele, name: name));
    }
    return out;
  }

  static String? _extractRouteName(String xml) {
    // Prefer <trk><name> or <rte><name> or <metadata><name>
    final trkName = RegExp(
      r'<(?:[a-zA-Z0-9_]+:)?(?:trk|rte|metadata)\b[^>]*>.*?<(?:[a-zA-Z0-9_]+:)?name[^>]*>(.*?)</(?:[a-zA-Z0-9_]+:)?name>',
      caseSensitive: false,
      dotAll: true,
    ).firstMatch(xml);
    final candidate = _cleanXmlText(trkName?.group(1));
    if (candidate != null && candidate.isNotEmpty) return candidate;
    final anyName = _nameTagRe.firstMatch(xml);
    return _cleanXmlText(anyName?.group(1));
  }

  static String? _cleanXmlText(String? raw) {
    if (raw == null) return null;
    var s = raw.trim();
    if (s.startsWith('<![CDATA[') && s.endsWith(']]>')) {
      s = s.substring(9, s.length - 3).trim();
    }
    s = s
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'");
    return s.isEmpty ? null : s;
  }

  static String? _cleanFallbackName(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    return raw.trim().replaceAll(RegExp(r'\.gpx$', caseSensitive: false), '');
  }

  static List<TrailStop> _buildStopsFromTrackAndWaypoints({
    required String routeId,
    required List<TrailTrackPoint> trackPoints,
    required List<RawGpxPoint> waypoints,
  }) {
    final stops = <TrailStop>[
      TrailStop(
        id: '${routeId}_start',
        name: 'Start',
        km: 0.0,
        eleM: trackPoints.first.eleM.round(),
        lat: trackPoints.first.lat,
        lon: trackPoints.first.lon,
        defaultStayType: TrailStayType.site,
      ),
    ];

    for (var i = 0; i < waypoints.length; i++) {
      final w = waypoints[i];
      var bestIdx = 0;
      var bestDist = double.infinity;
      for (var j = 0; j < trackPoints.length; j++) {
        final d = TrailsCatalog.haversineKm(
          w.lat,
          w.lon,
          trackPoints[j].lat,
          trackPoints[j].lon,
        );
        if (d < bestDist) {
          bestDist = d;
          bestIdx = j;
        }
      }
      if (bestDist <= 3.0) {
        final tp = trackPoints[bestIdx];
        if (tp.cumulativeKm > 1.0 &&
            tp.cumulativeKm < trackPoints.last.cumulativeKm - 1.0) {
          stops.add(
            TrailStop(
              id: '${routeId}_wpt_$i',
              name: w.name ?? 'Waypoint ${i + 1}',
              km: tp.cumulativeKm,
              eleM: (w.eleM > 0 ? w.eleM : tp.eleM).round(),
              lat: tp.lat,
              lon: tp.lon,
              defaultStayType: TrailStayType.wild,
            ),
          );
        }
      }
    }

    stops.add(
      TrailStop(
        id: '${routeId}_end',
        name: 'Finish',
        km: trackPoints.last.cumulativeKm,
        eleM: trackPoints.last.eleM.round(),
        lat: trackPoints.last.lat,
        lon: trackPoints.last.lon,
        defaultStayType: TrailStayType.roof,
      ),
    );
    stops.sort((a, b) => a.km.compareTo(b.km));
    return stops;
  }
}
