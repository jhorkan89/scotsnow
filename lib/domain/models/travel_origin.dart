/// Normalized UK postcode origin with resolved WGS84 coordinates.
class TravelOrigin {
  const TravelOrigin({
    required this.postcode,
    required this.latitude,
    required this.longitude,
  });

  final String postcode;
  final double latitude;
  final double longitude;

  static final RegExp _ukFullPostcodeRegex = RegExp(
    r'^(GIR\s0AA|[A-Z]{1,2}\d[A-Z\d]?\s\d[A-Z]{2})$',
  );
  static final RegExp _ukSectorRegex = RegExp(
    r'^[A-Z]{1,2}\d[A-Z\d]?\s\d$',
  );
  static final RegExp _ukOutcodeRegex = RegExp(
    r'^[A-Z]{1,2}\d[A-Z\d]?$',
  );

  /// Trims, uppercases, collapses spaces, and formats full postcodes (`NE6 5XX`),
  /// sector codes (`G1 1`, `EH2 2`), and outcodes (`PH1`, `DD1`, `AB11`).
  static String normalizePostcode(String raw) {
    final compact = raw.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
    if (compact.isEmpty) return '';
    // Full postcode: 5..7 chars ending in digit + 2 letters
    if (RegExp(r'^(GIR0AA|[A-Z]{1,2}\d[A-Z\d]?\d[A-Z]{2})$').hasMatch(compact)) {
      final split = compact.length - 3;
      return '${compact.substring(0, split)} ${compact.substring(split)}';
    }
    // Sector code: outcode + single digit (e.g. G11 -> G1 1, EH22 -> EH2 2)
    if (RegExp(r'^[A-Z]{1,2}\d[A-Z\d]?\d$').hasMatch(compact) &&
        !_ukOutcodeRegex.hasMatch(compact)) {
      final split = compact.length - 1;
      return '${compact.substring(0, split)} ${compact.substring(split)}';
    }
    // Already spaced sector or outcode
    final collapsed = raw.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
    return collapsed;
  }

  /// True for full UK postcodes (`NE6 5XX`, `EH1 1AA`).
  static bool isFullUkPostcode(String raw) {
    return _ukFullPostcodeRegex.hasMatch(normalizePostcode(raw));
  }

  /// Extracts the outcode (`G1`, `EH2`, `PH1`) for partial/sector postcodes.
  /// Returns `null` for full postcodes or invalid strings.
  static String? extractOutcode(String raw) {
    final normalized = normalizePostcode(raw);
    if (_ukSectorRegex.hasMatch(normalized)) {
      return normalized.split(' ').first;
    }
    if (_ukOutcodeRegex.hasMatch(normalized)) {
      return normalized;
    }
    return null;
  }

  /// Validates full postcodes, sector codes (`G1 1`), and outcodes (`PH1`).
  static bool isValidUkPostcode(String raw) {
    final normalized = normalizePostcode(raw);
    return _ukFullPostcodeRegex.hasMatch(normalized) ||
        _ukSectorRegex.hasMatch(normalized) ||
        _ukOutcodeRegex.hasMatch(normalized);
  }

  Map<String, dynamic> toJson() => {
        'postcode': postcode,
        'latitude': latitude,
        'longitude': longitude,
      };

  static TravelOrigin? fromJson(Map<String, dynamic> json) {
    final postcode = json['postcode'] as String?;
    final lat = (json['latitude'] as num?)?.toDouble();
    final lon = (json['longitude'] as num?)?.toDouble();
    if (postcode == null || postcode.isEmpty || lat == null || lon == null) {
      return null;
    }
    return TravelOrigin(
      postcode: postcode,
      latitude: lat,
      longitude: lon,
    );
  }
}

/// Driving distance and duration estimate from [TravelOrigin] to a ski hill.
class RouteEstimate {
  const RouteEstimate({
    required this.hillId,
    required this.distanceMiles,
    required this.durationMinutes,
    required this.isApprox,
  });

  final String hillId;
  final int distanceMiles;
  final int durationMinutes;
  final bool isApprox;

  String get formattedDuration {
    final hours = durationMinutes ~/ 60;
    final mins = durationMinutes % 60;
    final prefix = isApprox ? '~' : '';
    if (hours == 0) return '$prefix${mins}m';
    if (mins == 0) return '$prefix${hours}h';
    return '$prefix${hours}h ${mins}m';
  }

  String get formattedSummary {
    final approxTag = isApprox ? ' ~approx' : '';
    return '$formattedDuration ($distanceMiles mi$approxTag)';
  }

  Map<String, dynamic> toJson() => {
        'hillId': hillId,
        'distanceMiles': distanceMiles,
        'durationMinutes': durationMinutes,
        'isApprox': isApprox,
      };

  static RouteEstimate? fromJson(Map<String, dynamic> json) {
    final hillId = json['hillId'] as String?;
    final miles = (json['distanceMiles'] as num?)?.toInt();
    final mins = (json['durationMinutes'] as num?)?.toInt();
    if (hillId == null || miles == null || mins == null) return null;
    return RouteEstimate(
      hillId: hillId,
      distanceMiles: miles,
      durationMinutes: mins,
      isApprox: json['isApprox'] as bool? ?? true,
    );
  }
}
