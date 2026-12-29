import 'dart:math' as math;

/// Pure-Dart offline converter from WGS84 `(lat, lon)` to a UK Ordnance Survey
/// 6-figure National Grid Reference (e.g. `NN 166 712`) via 7-parameter Helmert
/// datum transformation (WGS84 -> OSGB36) + Airy 1830 Transverse Mercator projection.
class OsGridRef {
  const OsGridRef._();

  // WGS84 ellipsoid
  static const double _wgsA = 6378137.0;
  static const double _wgsB = 6356752.314245;

  // Airy 1830 ellipsoid (OSGB36)
  static const double _airyA = 6377563.396;
  static const double _airyB = 6356256.909;

  // National Grid projection constants
  static const double _f0 = 0.9996012717;
  static const double _lat0 = 49.0 * math.pi / 180.0;
  static const double _lon0 = -2.0 * math.pi / 180.0;
  static const double _n0 = -100000.0;
  static const double _e0 = 400000.0;

  // Helmert WGS84 -> OSGB36 parameters
  static const double _tx = -446.448;
  static const double _ty = 125.157;
  static const double _tz = -542.060;
  static const double _s = 20.4894e-6;
  static const double _arcSecToRad = math.pi / (180.0 * 3600.0);
  static const double _rx = -0.1502 * _arcSecToRad;
  static const double _ry = -0.2470 * _arcSecToRad;
  static const double _rz = -0.8421 * _arcSecToRad;

  /// Converts WGS84 [lat] / [lon] (degrees) to a 6-figure UK OS Grid Reference
  /// (e.g. `NN 166 712`). Returns `'Outside UK Grid'` if out of bounds.
  static String toSixFigure(double lat, double lon) {
    final en = toEastingNorthing(lat, lon);
    if (en == null) return 'Outside UK Grid';
    return formatSixFigure(en.easting, en.northing);
  }

  /// Converts WGS84 `(lat, lon)` to OSGB36 `(easting, northing)` in meters.
  static ({double easting, double northing})? toEastingNorthing(
    double latDeg,
    double lonDeg,
  ) {
    if (latDeg < 49.0 || latDeg > 61.5 || lonDeg < -9.5 || lonDeg > 2.5) {
      return null;
    }

    final phiW = latDeg * math.pi / 180.0;
    final lamW = lonDeg * math.pi / 180.0;

    // 1. WGS84 geodetic -> Cartesian
    final e2W = (_wgsA * _wgsA - _wgsB * _wgsB) / (_wgsA * _wgsA);
    final sinPhiW = math.sin(phiW);
    final cosPhiW = math.cos(phiW);
    final nuW = _wgsA / math.sqrt(1.0 - e2W * sinPhiW * sinPhiW);

    final x1 = nuW * cosPhiW * math.cos(lamW);
    final y1 = nuW * cosPhiW * math.sin(lamW);
    final z1 = (1.0 - e2W) * nuW * sinPhiW;

    // 2. Helmert 7-parameter transform WGS84 -> OSGB36
    final x2 = _tx + (1.0 + _s) * x1 - _rz * y1 + _ry * z1;
    final y2 = _ty + _rz * x1 + (1.0 + _s) * y1 - _rx * z1;
    final z2 = _tz - _ry * x1 + _rx * y1 + (1.0 + _s) * z1;

    // 3. Cartesian -> Airy 1830 geodetic
    final e2A = (_airyA * _airyA - _airyB * _airyB) / (_airyA * _airyA);
    final p = math.sqrt(x2 * x2 + y2 * y2);
    var phi = math.atan2(z2, p * (1.0 - e2A));
    for (var i = 0; i < 6; i++) {
      final sinPhi = math.sin(phi);
      final nu = _airyA / math.sqrt(1.0 - e2A * sinPhi * sinPhi);
      phi = math.atan2(z2 + e2A * nu * sinPhi, p);
    }
    final lam = math.atan2(y2, x2);

    // 4. Airy 1830 Transverse Mercator -> Easting & Northing
    final sinPhi = math.sin(phi);
    final cosPhi = math.cos(phi);
    final tanPhi = math.tan(phi);

    final nu = _airyA * _f0 / math.sqrt(1.0 - e2A * sinPhi * sinPhi);
    final rho =
        _airyA * _f0 * (1.0 - e2A) / math.pow(1.0 - e2A * sinPhi * sinPhi, 1.5);
    final eta2 = nu / rho - 1.0;

    final n = (_airyA - _airyB) / (_airyA + _airyB);
    final n2 = n * n;
    final n3 = n * n * n;

    final dLat = phi - _lat0;
    final sLat = phi + _lat0;
    final ma = (1.0 + n + (5.0 / 4.0) * n2 + (5.0 / 4.0) * n3) * dLat;
    final mb = (3.0 * n + 3.0 * n2 + (21.0 / 8.0) * n3) *
        math.sin(dLat) *
        math.cos(sLat);
    final mc = ((15.0 / 8.0) * n2 + (15.0 / 8.0) * n3) *
        math.sin(2.0 * dLat) *
        math.cos(2.0 * sLat);
    final md =
        (35.0 / 24.0) * n3 * math.sin(3.0 * dLat) * math.cos(3.0 * sLat);
    final m = _airyB * _f0 * (ma - mb + mc - md);

    final cos3 = cosPhi * cosPhi * cosPhi;
    final cos5 = cos3 * cosPhi * cosPhi;
    final tan2 = tanPhi * tanPhi;
    final tan4 = tan2 * tan2;

    final iVal = m + _n0;
    final ii = (nu / 2.0) * sinPhi * cosPhi;
    final iii = (nu / 24.0) * sinPhi * cos3 * (5.0 - tan2 + 9.0 * eta2);
    final iiia = (nu / 720.0) * sinPhi * cos5 * (61.0 - 58.0 * tan2 + tan4);
    final iv = nu * cosPhi;
    final v = (nu / 6.0) * cos3 * (nu / rho - tan2);
    final vi = (nu / 120.0) *
        cos5 *
        (5.0 - 18.0 * tan2 + tan4 + 14.0 * eta2 - 58.0 * tan2 * eta2);

    final dLon = lam - _lon0;
    final dLon2 = dLon * dLon;
    final dLon3 = dLon2 * dLon;
    final dLon4 = dLon3 * dLon;
    final dLon5 = dLon4 * dLon;
    final dLon6 = dLon5 * dLon;

    final northing = iVal + ii * dLon2 + iii * dLon4 + iiia * dLon6;
    final easting = _e0 + iv * dLon + v * dLon3 + vi * dLon5;

    if (easting < 0 || easting >= 700000 || northing < 0 || northing >= 1300000) {
      return null;
    }
    return (easting: easting, northing: northing);
  }

  /// Formats OSGB36 `(easting, northing)` in meters to `XX EEE NNN`.
  static String formatSixFigure(double easting, double northing) {
    if (easting < 0 || easting >= 700000 || northing < 0 || northing >= 1300000) {
      return 'Outside UK Grid';
    }
    final e100k = (easting / 100000.0).floor();
    final n100k = (northing / 100000.0).floor();

    var l1 = (19 - n100k) - (19 - n100k) % 5 + ((e100k + 10) / 5).floor();
    var l2 = (19 - n100k) * 5 % 25 + e100k % 5;

    if (l1 > 7) l1++; // Skip 'I'
    if (l2 > 7) l2++; // Skip 'I'

    final letters =
        String.fromCharCode(65 + l1) + String.fromCharCode(65 + l2);
    final eDigits = ((easting % 100000.0) / 100.0).floor().clamp(0, 999);
    final nDigits = ((northing % 100000.0) / 100.0).floor().clamp(0, 999);

    final eStr = eDigits.toString().padLeft(3, '0');
    final nStr = nDigits.toString().padLeft(3, '0');
    return '$letters $eStr $nStr';
  }
}
