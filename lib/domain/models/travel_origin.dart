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

  static final RegExp _ukPostcodeRegex = RegExp(
    r'^(GIR\s0AA|[A-Z]{1,2}\d[A-Z\d]?\s\d[A-Z]{2})$',
  );

  /// Trims, uppercases, collapses spaces, and inserts a single space before
  /// the 3-character inward code (e.g. `ne65xx` -> `NE6 5XX`).
  static String normalizePostcode(String raw) {
    final compact = raw.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
    if (compact.length < 5) return compact;
    final split = compact.length - 3;
    return '${compact.substring(0, split)} ${compact.substring(split)}';
  }

  /// Validates standard UK postcode syntax after normalization.
  static bool isValidUkPostcode(String raw) {
    final normalized = normalizePostcode(raw);
    return _ukPostcodeRegex.hasMatch(normalized);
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
