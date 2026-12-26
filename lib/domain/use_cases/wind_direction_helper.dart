import 'dart:math' as math;

/// Meteorological wind-direction helpers.
///
/// Open-Meteo `wind_direction_10m` is the **origin** bearing (where the wind is
/// blowing *from*: `270°` = West, `225°` = South-West). All visual arrows and
/// compass indicators use the **travel** direction `(origin + 180) % 360` so a
/// West wind (`270°`) points right (`90°`, `→`) and a SW wind (`225°`) points
/// up-right (`45°`, `↗`).
class WindDirectionHelper {
  const WindDirectionHelper._();

  static const List<String> _cardinals8 = [
    'N',
    'NE',
    'E',
    'SE',
    'S',
    'SW',
    'W',
    'NW',
  ];

  static const List<String> _cardinals16 = [
    'N',
    'NNE',
    'NE',
    'ENE',
    'E',
    'ESE',
    'SE',
    'SSE',
    'S',
    'SSW',
    'SW',
    'WSW',
    'W',
    'WNW',
    'NW',
    'NNW',
  ];

  static const List<String> _travelArrows = [
    '↑',
    '↗',
    '→',
    '↘',
    '↓',
    '↙',
    '←',
    '↖',
  ];

  /// Converts an origin bearing (0–360°) to travel direction (0–360° clockwise from North).
  static double travelDegreesFromOrigin(double originDeg) {
    return ((originDeg + 180.0) % 360.0 + 360.0) % 360.0;
  }

  /// Travel angle in radians clockwise from North (up).
  static double travelRadiansFromOrigin(double originDeg) {
    return travelDegreesFromOrigin(originDeg) * math.pi / 180.0;
  }

  /// 8-point cardinal of where the wind is blowing *from* (e.g. `270°` -> `'W'`).
  static String cardinal8(double originDeg) {
    final normalized = ((originDeg % 360.0) + 360.0) % 360.0;
    final idx = ((normalized + 22.5) ~/ 45.0) % 8;
    return _cardinals8[idx];
  }

  /// 16-point cardinal of where the wind is blowing *from* (e.g. `'SSW'`, `'SW'`).
  static String cardinal16(double originDeg) {
    final normalized = ((originDeg % 360.0) + 360.0) % 360.0;
    final idx = ((normalized + 11.25) ~/ 22.5) % 16;
    return _cardinals16[idx];
  }

  /// True when [originDeg] matches any sector in [exposedDirections].
  static bool isExposedDirection(
    double? originDeg,
    List<String> exposedDirections,
  ) {
    if (originDeg == null || exposedDirections.isEmpty) return false;
    final c8 = cardinal8(originDeg).toUpperCase();
    final c16 = cardinal16(originDeg).toUpperCase();
    for (final dir in exposedDirections) {
      final upper = dir.trim().toUpperCase();
      if (upper == c8 || upper == c16) return true;
    }
    return false;
  }

  /// Unicode arrow pointing in the wind's travel direction (`270°` W -> `'→'`).
  static String travelArrowGlyph(double originDeg) {
    final travel = travelDegreesFromOrigin(originDeg);
    final idx = ((travel + 22.5) ~/ 45.0) % 8;
    return _travelArrows[idx];
  }

  /// Formats `'17 mph ↗ SW'` (or `'17 mph'` when direction is unavailable).
  static String formatInlineWind(double? mph, double? originDeg) {
    if (mph == null) return '--';
    final rounded = mph.round();
    if (originDeg == null) return '$rounded mph';
    return '$rounded mph ${travelArrowGlyph(originDeg)} ${cardinal8(originDeg)}';
  }

  /// Vector-averaged circular mean for a list of origin bearings in degrees.
  static double? circularMeanDegrees(Iterable<double> originDegrees) {
    var sumSin = 0.0;
    var sumCos = 0.0;
    var count = 0;
    for (final deg in originDegrees) {
      final rad = deg * math.pi / 180.0;
      sumSin += math.sin(rad);
      sumCos += math.cos(rad);
      count++;
    }
    if (count == 0) return null;
    if (sumSin.abs() < 1e-9 && sumCos.abs() < 1e-9) return null;
    final meanRad = math.atan2(sumSin, sumCos);
    return ((meanRad * 180.0 / math.pi) % 360.0 + 360.0) % 360.0;
  }
}
