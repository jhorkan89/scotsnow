import 'package:intl/intl.dart';

/// Display formatting helpers enforcing UK hill-walking units across all Trails UI:
/// `mi` for distance, `m` for elevation/ascent/clag/freezing level,
/// `mph` for wind/gusts, `°C` for temperature, and `mm` for rainfall.
class TrailUnits {
  const TrailUnits._();

  static const double kmPerMile = 1.609344;
  static const double milesPerKm = 0.621371;

  static double kmToMiles(double km) => km * milesPerKm;
  static double milesToKm(double miles) => miles * kmPerMile;

  static String formatMiles(double km, {int decimals = 1}) {
    final mi = kmToMiles(km);
    if (decimals == 0) return '${mi.round()} mi';
    return '${mi.toStringAsFixed(decimals)} mi';
  }

  static String formatElevationM(num meters) {
    final formatted = NumberFormat('#,##0').format(meters.round());
    return '${formatted}m';
  }

  static String formatAscentM(num meters) {
    final formatted = NumberFormat('#,##0').format(meters.round());
    return '+${formatted}m';
  }

  static String formatTempC(double? tempC) {
    if (tempC == null) return '--°C';
    return '${tempC.round()}°C';
  }

  static String formatWindMph(double? mph) {
    if (mph == null) return '-- mph';
    return '${mph.round()} mph';
  }

  static String formatRainMm(double? mm, {int decimals = 1}) {
    if (mm == null) return '-- mm';
    if (decimals == 0) return '${mm.round()} mm';
    return '${mm.toStringAsFixed(decimals)} mm';
  }
}

enum TrailCategory {
  thruHike('Thru-Hikes'),
  peak('Peaks'),
  customGpx('My GPX');

  const TrailCategory(this.label);
  final String label;
}

enum TrailWaymarkerType {
  thistle,
  lochRidge,
  acorn,
  cross,
  wallTurret,
  mountainPin,
  customGpx,
}

enum TrailStayType {
  wild('Wild'),
  site('Site'),
  roof('Roof');

  const TrailStayType(this.label);
  final String label;

  TrailStayType get next {
    switch (this) {
      case TrailStayType.wild:
        return TrailStayType.site;
      case TrailStayType.site:
        return TrailStayType.roof;
      case TrailStayType.roof:
        return TrailStayType.wild;
    }
  }

  static TrailStayType fromName(String? raw) {
    return TrailStayType.values.firstWhere(
      (e) => e.name == raw,
      orElse: () => TrailStayType.wild,
    );
  }
}

enum TrailModelSource {
  consensus('Consensus'),
  ukmo('UKMO'),
  ecmwf('ECMWF'),
  gfs('GFS');

  const TrailModelSource(this.label);
  final String label;
}

enum BogFactor {
  firm('Firm'),
  damp('Damp'),
  boggy('Boggy'),
  saturated('Saturated');

  const BogFactor(this.label);
  final String label;
}

enum MidgeRisk {
  low('Low'),
  moderate('Mod'),
  high('High');

  const MidgeRisk(this.label);
  final String label;
}

enum TrailVerdict {
  goodWindow('Good Window'),
  breezyShowery('Breezy / Showery'),
  boggyExposed('Boggy / Exposed');

  const TrailVerdict(this.label);
  final String label;
}

enum TrailExposureTier {
  sheltered('Sheltered'),
  breezy('Breezy'),
  exposed('Exposed'),
  severe('Severe');

  const TrailExposureTier(this.label);
  final String label;
}

class TrailTrackPoint {
  const TrailTrackPoint({
    required this.lat,
    required this.lon,
    required this.eleM,
    required this.cumulativeKm,
  });

  final double lat;
  final double lon;
  final double eleM;
  final double cumulativeKm;

  Map<String, dynamic> toJson() => {
        'lat': double.parse(lat.toStringAsFixed(5)),
        'lon': double.parse(lon.toStringAsFixed(5)),
        'eleM': eleM.round(),
        'km': double.parse(cumulativeKm.toStringAsFixed(3)),
      };

  static TrailTrackPoint? fromJson(Map<String, dynamic> json) {
    final lat = (json['lat'] as num?)?.toDouble();
    final lon = (json['lon'] as num?)?.toDouble();
    if (lat == null || lon == null) return null;
    return TrailTrackPoint(
      lat: lat,
      lon: lon,
      eleM: (json['eleM'] as num?)?.toDouble() ?? 0.0,
      cumulativeKm: (json['km'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class TrailStop {
  const TrailStop({
    required this.id,
    required this.name,
    required this.km,
    required this.eleM,
    required this.lat,
    required this.lon,
    required this.defaultStayType,
    this.isCustomPin = false,
  });

  final String id;
  final String name;
  final double km;
  final int eleM;
  final double lat;
  final double lon;
  final TrailStayType defaultStayType;
  final bool isCustomPin;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'km': double.parse(km.toStringAsFixed(2)),
        'eleM': eleM,
        'lat': double.parse(lat.toStringAsFixed(5)),
        'lon': double.parse(lon.toStringAsFixed(5)),
        'stay': defaultStayType.name,
        if (isCustomPin) 'custom': true,
      };

  static TrailStop? fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String?;
    final name = json['name'] as String?;
    final km = (json['km'] as num?)?.toDouble();
    final lat = (json['lat'] as num?)?.toDouble();
    final lon = (json['lon'] as num?)?.toDouble();
    if (id == null || name == null || km == null || lat == null || lon == null) {
      return null;
    }
    return TrailStop(
      id: id,
      name: name,
      km: km,
      eleM: (json['eleM'] as num?)?.round() ?? 0,
      lat: lat,
      lon: lon,
      defaultStayType: TrailStayType.fromName(json['stay'] as String?),
      isCustomPin: json['custom'] as bool? ?? false,
    );
  }
}

class TrailEndpoint {
  const TrailEndpoint({
    required this.name,
    required this.lat,
    required this.lon,
    required this.nearestHub,
    required this.publicTransportReturnNote,
  });

  final String name;
  final double lat;
  final double lon;
  final String nearestHub;
  final String publicTransportReturnNote;

  Map<String, dynamic> toJson() => {
        'name': name,
        'lat': lat,
        'lon': lon,
        'hub': nearestHub,
        'note': publicTransportReturnNote,
      };

  static TrailEndpoint? fromJson(Map<String, dynamic> json) {
    final name = json['name'] as String?;
    final lat = (json['lat'] as num?)?.toDouble();
    final lon = (json['lon'] as num?)?.toDouble();
    if (name == null || lat == null || lon == null) return null;
    return TrailEndpoint(
      name: name,
      lat: lat,
      lon: lon,
      nearestHub: json['hub'] as String? ?? name,
      publicTransportReturnNote: json['note'] as String? ?? '',
    );
  }
}

class TrailVariantSpec {
  const TrailVariantSpec({
    required this.id,
    required this.startStopId,
    required this.endStopId,
    required this.lowLabel,
    required this.highLabel,
    required this.highExtraKm,
    required this.highExtraAscentM,
    required this.highPointEleM,
  });

  final String id;
  final String startStopId;
  final String endStopId;
  final String lowLabel;
  final String highLabel;
  final double highExtraKm;
  final int highExtraAscentM;
  final int highPointEleM;
}

class TrailRoute {
  const TrailRoute({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.category,
    required this.waymarkerType,
    required this.region,
    required this.distanceKm,
    required this.ascentM,
    required this.highPointM,
    required this.startPoint,
    required this.endPoint,
    required this.stops,
    required this.posterAssetPath,
    this.trackAssetPath,
    this.inlinePoints,
    this.variant,
    this.defaultDays = 4,
    this.mwisUrl = 'https://www.mwis.org.uk/',
    this.metOfficeUrl = 'https://www.metoffice.gov.uk/weather/specialist-forecasts/mountain',
    this.saisUrl,
  });

  final String id;
  final String name;
  final String subtitle;
  final TrailCategory category;
  final TrailWaymarkerType waymarkerType;
  final String region;
  final double distanceKm;
  final int ascentM;
  final int highPointM;
  final TrailEndpoint startPoint;
  final TrailEndpoint endPoint;
  final List<TrailStop> stops;
  final String posterAssetPath;
  final String? trackAssetPath;
  final List<TrailTrackPoint>? inlinePoints;
  final TrailVariantSpec? variant;
  final int defaultDays;
  final String mwisUrl;
  final String metOfficeUrl;
  final String? saisUrl;

  bool get isCustomGpx => category == TrailCategory.customGpx;

  Map<String, dynamic> toCustomJson() => {
        'id': id,
        'name': name,
        'subtitle': subtitle,
        'region': region,
        'distanceKm': double.parse(distanceKm.toStringAsFixed(2)),
        'ascentM': ascentM,
        'highPointM': highPointM,
        'startPoint': startPoint.toJson(),
        'endPoint': endPoint.toJson(),
        'stops': stops.map((s) => s.toJson()).toList(),
        'points': (inlinePoints ?? const <TrailTrackPoint>[])
            .map((p) => p.toJson())
            .toList(),
        'defaultDays': defaultDays,
      };

  static TrailRoute? fromCustomJson(Map<String, dynamic> json) {
    final id = json['id'] as String?;
    final name = json['name'] as String?;
    final startRaw = json['startPoint'];
    final endRaw = json['endPoint'];
    if (id == null ||
        name == null ||
        startRaw is! Map<String, dynamic> ||
        endRaw is! Map<String, dynamic>) {
      return null;
    }
    final start = TrailEndpoint.fromJson(startRaw);
    final end = TrailEndpoint.fromJson(endRaw);
    if (start == null || end == null) return null;

    final stops = (json['stops'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(TrailStop.fromJson)
        .whereType<TrailStop>()
        .toList();
    final points = (json['points'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(TrailTrackPoint.fromJson)
        .whereType<TrailTrackPoint>()
        .toList();

    return TrailRoute(
      id: id,
      name: name,
      subtitle: json['subtitle'] as String? ?? 'Imported GPX Route',
      category: TrailCategory.customGpx,
      waymarkerType: TrailWaymarkerType.customGpx,
      region: json['region'] as String? ?? 'Custom GPX',
      distanceKm: (json['distanceKm'] as num?)?.toDouble() ?? 0.0,
      ascentM: (json['ascentM'] as num?)?.round() ?? 0,
      highPointM: (json['highPointM'] as num?)?.round() ?? 0,
      startPoint: start,
      endPoint: end,
      stops: stops,
      posterAssetPath: 'assets/images/trails/${id}_topo.jpeg',
      inlinePoints: points,
      defaultDays: (json['defaultDays'] as num?)?.round() ?? 1,
    );
  }
}

class TrailAnchorDayData {
  const TrailAnchorDayData({
    required this.dateIso,
    required this.sunriseIso,
    required this.sunsetIso,
    required this.maxTempC,
    required this.minTempC,
    required this.camp02TempC,
    required this.camp02FeelsLikeC,
    required this.camp02WindMph,
    required this.camp02GustMph,
    required this.camp02DewPointC,
    required this.dayMaxGustMph,
    required this.dayAvgWindMph,
    required this.dayWindDirDeg,
    required this.dayDewPointC,
    required this.minFreezingLevelM,
    required this.ukmoRainMm,
    required this.ecmwfRainMm,
    required this.gfsRainMm,
    required this.snowCm,
    required this.weatherCode,
  });

  final String dateIso;
  final String? sunriseIso;
  final String? sunsetIso;
  final double maxTempC;
  final double minTempC;
  final double camp02TempC;
  final double camp02FeelsLikeC;
  final double camp02WindMph;
  final double camp02GustMph;
  final double camp02DewPointC;
  final double dayMaxGustMph;
  final double dayAvgWindMph;
  final double dayWindDirDeg;
  final double dayDewPointC;
  final double? minFreezingLevelM;
  final double ukmoRainMm;
  final double ecmwfRainMm;
  final double gfsRainMm;
  final double snowCm;
  final int? weatherCode;

  double get consensusRainMm => (ukmoRainMm + ecmwfRainMm + gfsRainMm) / 3.0;

  double rainForModel(TrailModelSource model) {
    switch (model) {
      case TrailModelSource.consensus:
        return consensusRainMm;
      case TrailModelSource.ukmo:
        return ukmoRainMm;
      case TrailModelSource.ecmwf:
        return ecmwfRainMm;
      case TrailModelSource.gfs:
        return gfsRainMm;
    }
  }

  Map<String, dynamic> toJson() => {
        'd': dateIso,
        if (sunriseIso != null) 'sr': sunriseIso,
        if (sunsetIso != null) 'ss': sunsetIso,
        'tx': maxTempC,
        'tn': minTempC,
        'c2t': camp02TempC,
        'c2f': camp02FeelsLikeC,
        'c2w': camp02WindMph,
        'c2g': camp02GustMph,
        'c2d': camp02DewPointC,
        'dg': dayMaxGustMph,
        'dw': dayAvgWindMph,
        'dd': dayWindDirDeg,
        'ddp': dayDewPointC,
        if (minFreezingLevelM != null) 'fz': minFreezingLevelM,
        'ru': ukmoRainMm,
        're': ecmwfRainMm,
        'rg': gfsRainMm,
        'sc': snowCm,
        if (weatherCode != null) 'wc': weatherCode,
      };

  static TrailAnchorDayData? fromJson(Map<String, dynamic> json) {
    final dateIso = json['d'] as String?;
    if (dateIso == null) return null;
    return TrailAnchorDayData(
      dateIso: dateIso,
      sunriseIso: json['sr'] as String?,
      sunsetIso: json['ss'] as String?,
      maxTempC: (json['tx'] as num?)?.toDouble() ?? 8.0,
      minTempC: (json['tn'] as num?)?.toDouble() ?? 3.0,
      camp02TempC: (json['c2t'] as num?)?.toDouble() ?? 4.0,
      camp02FeelsLikeC: (json['c2f'] as num?)?.toDouble() ?? 1.0,
      camp02WindMph: (json['c2w'] as num?)?.toDouble() ?? 8.0,
      camp02GustMph: (json['c2g'] as num?)?.toDouble() ?? 14.0,
      camp02DewPointC: (json['c2d'] as num?)?.toDouble() ?? 2.0,
      dayMaxGustMph: (json['dg'] as num?)?.toDouble() ?? 18.0,
      dayAvgWindMph: (json['dw'] as num?)?.toDouble() ?? 11.0,
      dayWindDirDeg: (json['dd'] as num?)?.toDouble() ?? 235.0,
      dayDewPointC: (json['ddp'] as num?)?.toDouble() ?? 3.0,
      minFreezingLevelM: (json['fz'] as num?)?.toDouble(),
      ukmoRainMm: (json['ru'] as num?)?.toDouble() ?? 0.0,
      ecmwfRainMm: (json['re'] as num?)?.toDouble() ?? 0.0,
      gfsRainMm: (json['rg'] as num?)?.toDouble() ?? 0.0,
      snowCm: (json['sc'] as num?)?.toDouble() ?? 0.0,
      weatherCode: (json['wc'] as num?)?.toInt(),
    );
  }
}

class TrailAnchorSnapshot {
  const TrailAnchorSnapshot({
    required this.km,
    required this.lat,
    required this.lon,
    required this.eleM,
    required this.currentTempC,
    required this.currentDewPointC,
    required this.currentFeelsLikeC,
    required this.currentWindMph,
    required this.currentGustMph,
    required this.currentWindDirDeg,
    required this.currentFreezingLevelM,
    required this.past72hRainMm,
    required this.rain24hUkmo,
    required this.rain24hEcmwf,
    required this.rain24hGfs,
    required this.rain72hUkmo,
    required this.rain72hEcmwf,
    required this.rain72hGfs,
    required this.rain7dUkmo,
    required this.rain7dEcmwf,
    required this.rain7dGfs,
    required this.snow72hCm,
    required this.daily,
  });

  final double km;
  final double lat;
  final double lon;
  final int eleM;
  final double currentTempC;
  final double currentDewPointC;
  final double currentFeelsLikeC;
  final double currentWindMph;
  final double currentGustMph;
  final double currentWindDirDeg;
  final double? currentFreezingLevelM;
  final double past72hRainMm;
  final double rain24hUkmo;
  final double rain24hEcmwf;
  final double rain24hGfs;
  final double rain72hUkmo;
  final double rain72hEcmwf;
  final double rain72hGfs;
  final double rain7dUkmo;
  final double rain7dEcmwf;
  final double rain7dGfs;
  final double snow72hCm;
  final List<TrailAnchorDayData> daily;

  double get rain24hConsensus => (rain24hUkmo + rain24hEcmwf + rain24hGfs) / 3.0;
  double get rain72hConsensus => (rain72hUkmo + rain72hEcmwf + rain72hGfs) / 3.0;
  double get rain7dConsensus => (rain7dUkmo + rain7dEcmwf + rain7dGfs) / 3.0;

  Map<String, dynamic> toJson() => {
        'km': double.parse(km.toStringAsFixed(2)),
        'lat': double.parse(lat.toStringAsFixed(4)),
        'lon': double.parse(lon.toStringAsFixed(4)),
        'ele': eleM,
        't': currentTempC,
        'dp': currentDewPointC,
        'fl': currentFeelsLikeC,
        'w': currentWindMph,
        'g': currentGustMph,
        'wd': currentWindDirDeg,
        if (currentFreezingLevelM != null) 'fz': currentFreezingLevelM,
        'p72': past72hRainMm,
        'r24': [rain24hUkmo, rain24hEcmwf, rain24hGfs],
        'r72': [rain72hUkmo, rain72hEcmwf, rain72hGfs],
        'r7d': [rain7dUkmo, rain7dEcmwf, rain7dGfs],
        'sn': snow72hCm,
        'daily': daily.map((d) => d.toJson()).toList(),
      };

  static TrailAnchorSnapshot? fromJson(Map<String, dynamic> json) {
    final lat = (json['lat'] as num?)?.toDouble();
    final lon = (json['lon'] as num?)?.toDouble();
    if (lat == null || lon == null) return null;
    final r24 = (json['r24'] as List<dynamic>? ?? const [0, 0, 0])
        .map((e) => (e as num?)?.toDouble() ?? 0.0)
        .toList();
    final r72 = (json['r72'] as List<dynamic>? ?? const [0, 0, 0])
        .map((e) => (e as num?)?.toDouble() ?? 0.0)
        .toList();
    final r7d = (json['r7d'] as List<dynamic>? ?? const [0, 0, 0])
        .map((e) => (e as num?)?.toDouble() ?? 0.0)
        .toList();
    return TrailAnchorSnapshot(
      km: (json['km'] as num?)?.toDouble() ?? 0.0,
      lat: lat,
      lon: lon,
      eleM: (json['ele'] as num?)?.round() ?? 0,
      currentTempC: (json['t'] as num?)?.toDouble() ?? 8.0,
      currentDewPointC: (json['dp'] as num?)?.toDouble() ?? 5.0,
      currentFeelsLikeC: (json['fl'] as num?)?.toDouble() ?? 5.0,
      currentWindMph: (json['w'] as num?)?.toDouble() ?? 10.0,
      currentGustMph: (json['g'] as num?)?.toDouble() ?? 18.0,
      currentWindDirDeg: (json['wd'] as num?)?.toDouble() ?? 235.0,
      currentFreezingLevelM: (json['fz'] as num?)?.toDouble(),
      past72hRainMm: (json['p72'] as num?)?.toDouble() ?? 0.0,
      rain24hUkmo: r24.isNotEmpty ? r24[0] : 0.0,
      rain24hEcmwf: r24.length > 1 ? r24[1] : 0.0,
      rain24hGfs: r24.length > 2 ? r24[2] : 0.0,
      rain72hUkmo: r72.isNotEmpty ? r72[0] : 0.0,
      rain72hEcmwf: r72.length > 1 ? r72[1] : 0.0,
      rain72hGfs: r72.length > 2 ? r72[2] : 0.0,
      rain7dUkmo: r7d.isNotEmpty ? r7d[0] : 0.0,
      rain7dEcmwf: r7d.length > 1 ? r7d[1] : 0.0,
      rain7dGfs: r7d.length > 2 ? r7d[2] : 0.0,
      snow72hCm: (json['sn'] as num?)?.toDouble() ?? 0.0,
      daily: (json['daily'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(TrailAnchorDayData.fromJson)
          .whereType<TrailAnchorDayData>()
          .toList(),
    );
  }
}

class TrailForecastBriefing {
  const TrailForecastBriefing({
    required this.trailId,
    required this.fetchedAt,
    required this.anchors,
    this.isOverviewOnly = false,
  });

  final String trailId;
  final DateTime fetchedAt;
  final List<TrailAnchorSnapshot> anchors;
  final bool isOverviewOnly;

  bool isStaleAt(DateTime now) =>
      now.difference(fetchedAt) > const Duration(hours: 12);

  TrailAnchorSnapshot? get highAnchor {
    if (anchors.isEmpty) return null;
    return anchors.reduce((a, b) => a.eleM >= b.eleM ? a : b);
  }

  TrailAnchorSnapshot? get midAnchor {
    if (anchors.isEmpty) return null;
    return anchors[anchors.length ~/ 2];
  }

  Map<String, dynamic> toJson() => {
        'trailId': trailId,
        'fetchedAt': fetchedAt.toIso8601String(),
        'overviewOnly': isOverviewOnly,
        'anchors': anchors.map((a) => a.toJson()).toList(),
      };

  static TrailForecastBriefing? fromJson(Map<String, dynamic> json) {
    final trailId = json['trailId'] as String?;
    final fetchedAt = DateTime.tryParse(json['fetchedAt'] as String? ?? '');
    if (trailId == null || fetchedAt == null) return null;
    final anchors = (json['anchors'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(TrailAnchorSnapshot.fromJson)
        .whereType<TrailAnchorSnapshot>()
        .toList();
    if (anchors.isEmpty) return null;
    return TrailForecastBriefing(
      trailId: trailId,
      fetchedAt: fetchedAt,
      anchors: anchors,
      isOverviewOnly: json['overviewOnly'] as bool? ?? false,
    );
  }
}

class TrailPointTelemetry {
  const TrailPointTelemetry({
    required this.distanceKm,
    required this.eleM,
    required this.lat,
    required this.lon,
    required this.osGridRef,
    required this.tempC,
    required this.feelsLikeC,
    required this.windMph,
    required this.gustMph,
    required this.windDirDeg,
    required this.clagAltitudeM,
    required this.freezingLevelM,
    required this.exposureTier,
    this.midgeRisk,
  });

  final double distanceKm;
  final double eleM;
  final double lat;
  final double lon;
  final String osGridRef;
  final double tempC;
  final double feelsLikeC;
  final double windMph;
  final double gustMph;
  final double windDirDeg;
  final double clagAltitudeM;
  final double freezingLevelM;
  final TrailExposureTier exposureTier;
  final MidgeRisk? midgeRisk;
}

class TrailTripPlan {
  const TrailTripPlan({
    required this.trailId,
    required this.startDayOffset,
    required this.numDays,
    required this.stopIds,
    required this.stayTypesByDay,
    this.customStops = const [],
    this.useHighVariant = false,
  });

  final String trailId;
  final int startDayOffset;
  final int numDays;
  final List<String> stopIds;
  final Map<int, TrailStayType> stayTypesByDay;
  final List<TrailStop> customStops;
  final bool useHighVariant;

  TrailTripPlan copyWith({
    int? startDayOffset,
    int? numDays,
    List<String>? stopIds,
    Map<int, TrailStayType>? stayTypesByDay,
    List<TrailStop>? customStops,
    bool? useHighVariant,
  }) {
    return TrailTripPlan(
      trailId: trailId,
      startDayOffset: startDayOffset ?? this.startDayOffset,
      numDays: numDays ?? this.numDays,
      stopIds: stopIds ?? this.stopIds,
      stayTypesByDay: stayTypesByDay ?? this.stayTypesByDay,
      customStops: customStops ?? this.customStops,
      useHighVariant: useHighVariant ?? this.useHighVariant,
    );
  }

  Map<String, dynamic> toJson() => {
        'trailId': trailId,
        'startDayOffset': startDayOffset,
        'numDays': numDays,
        'stopIds': stopIds,
        'stays': {
          for (final e in stayTypesByDay.entries) e.key.toString(): e.value.name,
        },
        'customStops': customStops.map((s) => s.toJson()).toList(),
        'highVariant': useHighVariant,
      };

  static TrailTripPlan? fromJson(Map<String, dynamic> json) {
    final trailId = json['trailId'] as String?;
    if (trailId == null) return null;
    final staysRaw = json['stays'] as Map<String, dynamic>? ?? const {};
    final stays = <int, TrailStayType>{};
    for (final entry in staysRaw.entries) {
      final day = int.tryParse(entry.key);
      if (day != null) {
        stays[day] = TrailStayType.fromName(entry.value as String?);
      }
    }
    return TrailTripPlan(
      trailId: trailId,
      startDayOffset: (json['startDayOffset'] as num?)?.toInt() ?? 0,
      numDays: (json['numDays'] as num?)?.toInt() ?? 4,
      stopIds: (json['stopIds'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      stayTypesByDay: stays,
      customStops: (json['customStops'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(TrailStop.fromJson)
          .whereType<TrailStop>()
          .toList(),
      useHighVariant: json['highVariant'] as bool? ?? false,
    );
  }
}

class TrailOvernightBrief {
  const TrailOvernightBrief({
    required this.stayType,
    required this.stopName,
    required this.elevationM,
    required this.camp02TempC,
    required this.camp02FeelsLikeC,
    required this.pitchGustMph,
    required this.shelterRating,
    required this.bogFactor,
    this.midgeRisk,
  });

  final TrailStayType stayType;
  final String stopName;
  final int elevationM;
  final double camp02TempC;
  final double camp02FeelsLikeC;
  final double pitchGustMph;
  final String shelterRating;
  final BogFactor bogFactor;
  final MidgeRisk? midgeRisk;

  bool get isRoofedReset => stayType == TrailStayType.roof;
}

class TrailPlannedStage {
  const TrailPlannedStage({
    required this.dayNumber,
    required this.dateIso,
    required this.startStop,
    required this.endStop,
    required this.distanceKm,
    required this.ascentM,
    required this.naismithHours,
    required this.sunriseLabel,
    required this.sunsetLabel,
    required this.twilightLabel,
    required this.daylightHours,
    required this.hasHeadtorchRisk,
    required this.dayTempC,
    required this.dayMaxGustMph,
    required this.ukmoRainMm,
    required this.ecmwfRainMm,
    required this.gfsRainMm,
    required this.hasModelSpread,
    required this.midLat,
    required this.midLon,
    required this.overnight,
    this.supportsHighVariant = false,
    this.usingHighVariant = false,
    this.highVariantNudge,
  });

  final int dayNumber;
  final String dateIso;
  final TrailStop startStop;
  final TrailStop endStop;
  final double distanceKm;
  final int ascentM;
  final double naismithHours;
  final String sunriseLabel;
  final String sunsetLabel;
  final String twilightLabel;
  final double daylightHours;
  final bool hasHeadtorchRisk;
  final double dayTempC;
  final double dayMaxGustMph;
  final double ukmoRainMm;
  final double ecmwfRainMm;
  final double gfsRainMm;
  final bool hasModelSpread;
  final double midLat;
  final double midLon;
  final TrailOvernightBrief overnight;
  final bool supportsHighVariant;
  final bool usingHighVariant;
  final String? highVariantNudge;

  double get consensusRainMm => (ukmoRainMm + ecmwfRainMm + gfsRainMm) / 3.0;
}
