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

  static String formatTempC(double? tempC, {int decimals = 0}) {
    if (tempC == null) return '--°C';
    if (decimals > 0) return '${tempC.toStringAsFixed(decimals)}°C';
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

enum TrailSurfaceType {
  canalTowpath('ct', 0.45),
  forestTrack('ft', 0.80),
  peatMoorland('pm', 1.55),
  hillPath('hp', 1.05),
  rockGravel('rg', 0.55),
  valleyLane('vl', 0.60);

  const TrailSurfaceType(this.code, this.drainageModifier);
  final String code;
  final double drainageModifier;

  static TrailSurfaceType fromCode(String? code) {
    switch (code) {
      case 'ct':
        return TrailSurfaceType.canalTowpath;
      case 'ft':
        return TrailSurfaceType.forestTrack;
      case 'pm':
        return TrailSurfaceType.peatMoorland;
      case 'rg':
        return TrailSurfaceType.rockGravel;
      case 'vl':
        return TrailSurfaceType.valleyLane;
      case 'hp':
      default:
        return TrailSurfaceType.hillPath;
    }
  }
}

enum UnderfootState {
  firm('Firm'),
  damp('Damp'),
  boggy('Boggy'),
  peatSoup('Peat Soup');

  const UnderfootState(this.label);
  final String label;
}

enum TrailSkyCondition {
  dry('Dry', 'Dry'),
  cloudy('Cloudy', 'Cloudy'),
  drizzle('Drizzle', 'Drizzle'),
  lightRain('Light Rain', 'Showers'),
  moderateRain('Moderate Rain', 'Rain'),
  heavyRain('Heavy Rain', 'Wet'),
  sleet('Sleet', 'Sleet'),
  snow('Snow', 'Snow');

  const TrailSkyCondition(this.label, this.shortWord);
  final String label;
  final String shortWord;
}

enum MidgeRisk {
  low('Low'),
  moderate('Mod'),
  high('High');

  const MidgeRisk(this.label);
  final String label;
}

enum TrailSeasonSuitability {
  ideal('Ideal'),
  shoulder('Shoulder'),
  winter('Winter');

  const TrailSeasonSuitability(this.label);
  final String label;
}

enum TrailPoiCategory {
  wildCamp('Wild Camp'),
  bothy('Bothy'),
  hostel('Hostel / B&B'),
  shop('Shop'),
  pub('Pub / Cafe'),
  water('Water'),
  warning('Alert / Note');

  const TrailPoiCategory(this.label);
  final String label;
}

enum TrailPace {
  fast('Fast', 1.25),
  standard('Standard', 1.0),
  relaxed('Relaxed', 0.8);

  const TrailPace(this.label, this.speedFactor);
  final String label;
  final double speedFactor;
}

class TrailMonthProfile {
  const TrailMonthProfile({
    required this.monthIndex,
    required this.shortLabel,
    required this.suitability,
    required this.midgeRisk,
    required this.typicalTempLabel,
    required this.daylightLabel,
    required this.gearCue,
  });

  final int monthIndex;
  final String shortLabel;
  final TrailSeasonSuitability suitability;
  final MidgeRisk midgeRisk;
  final String typicalTempLabel;
  final String daylightLabel;
  final String gearCue;
}

class TrailPoi {
  const TrailPoi({
    required this.id,
    required this.name,
    required this.km,
    required this.lat,
    required this.lon,
    required this.eleM,
    required this.category,
    required this.note,
    this.bookAhead = false,
    this.tags = const [],
  });

  final String id;
  final String name;
  final double km;
  final double lat;
  final double lon;
  final int eleM;
  final TrailPoiCategory category;
  final String note;
  final bool bookAhead;
  final List<String> tags;
}

class TrailPackCall {
  const TrailPackCall({
    required this.footwearTitle,
    required this.footwearDetail,
    required this.footwearShortPill,
    required this.shellAndCampTitle,
    required this.shellAndCampDetail,
  });

  final String footwearTitle;
  final String footwearDetail;
  final String footwearShortPill;
  final String shellAndCampTitle;
  final String shellAndCampDetail;
}

class TrailRouteSummary {
  const TrailRouteSummary({
    required this.underfoot,
    required this.past72hRainMm,
    required this.next72hRainMm,
    required this.maxGustMph,
    required this.dominantSky,
    required this.worstCamp02TempC,
    required this.wetDaysCount,
    required this.isForecastUncertain,
    required this.packCall,
  });

  final UnderfootState underfoot;
  final double past72hRainMm;
  final double next72hRainMm;
  final double maxGustMph;
  final TrailSkyCondition dominantSky;
  final double worstCamp02TempC;
  final int wetDaysCount;
  final bool isForecastUncertain;
  final TrailPackCall packCall;
}

class TrailTrackPoint {
  const TrailTrackPoint({
    required this.lat,
    required this.lon,
    required this.eleM,
    required this.cumulativeKm,
    this.surfaceType = TrailSurfaceType.hillPath,
  });

  final double lat;
  final double lon;
  final double eleM;
  final double cumulativeKm;
  final TrailSurfaceType surfaceType;

  Map<String, dynamic> toJson() => {
        'lat': double.parse(lat.toStringAsFixed(5)),
        'lon': double.parse(lon.toStringAsFixed(5)),
        'eleM': eleM.round(),
        'km': double.parse(cumulativeKm.toStringAsFixed(3)),
        'surf': surfaceType.code,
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
      surfaceType: TrailSurfaceType.fromCode(json['surf'] as String?),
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
    this.synopsis = '',
    this.typicalDaysLabel = '4–6d',
    this.annualHikersLabel = '~5k/yr',
    this.bestMonthsLabel = 'Best: Apr–Oct',
    this.microBadges = const ['Wild OK', 'Shops', 'Burns'],
    this.monthlySeason = const [],
    this.pois = const [],
    this.mwisUrl = 'https://www.mwis.org.uk/',
    this.metOfficeUrl =
        'https://www.metoffice.gov.uk/weather/specialist-forecasts/mountain',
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
  final String synopsis;
  final String typicalDaysLabel;
  final String annualHikersLabel;
  final String bestMonthsLabel;
  final List<String> microBadges;
  final List<TrailMonthProfile> monthlySeason;
  final List<TrailPoi> pois;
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
      synopsis: 'User-imported GPX route with live underfoot & elevation weather.',
      typicalDaysLabel: '${(json['defaultDays'] as num?)?.round() ?? 1}d',
      annualHikersLabel: 'Custom GPX',
      bestMonthsLabel: 'All Year',
      microBadges: const ['Custom GPX', 'Live Weather'],
    );
  }
}

class TrailAnchorDayData {
  const TrailAnchorDayData({
    required this.dateIso,
    required this.sunriseIso,
    required this.sunsetIso,
    required this.dayHighTempC,
    required this.dayMeanTempC,
    required this.camp02TempC,
    required this.camp02FeelsLikeC,
    required this.camp02WindMph,
    required this.camp02GustMph,
    required this.dayMaxGustMph,
    required this.dayAvgWindMph,
    required this.dayWindDirDeg,
    required this.dayDewPointC,
    required this.minFreezingLevelM,
    required this.precipMm,
    required this.maxPrecipRateMmH,
    required this.snowCm,
    required this.weatherCode,
    this.isUncertain = false,
  });

  final String dateIso;
  final String? sunriseIso;
  final String? sunsetIso;
  final double dayHighTempC;
  final double dayMeanTempC;
  final double camp02TempC;
  final double camp02FeelsLikeC;
  final double camp02WindMph;
  final double camp02GustMph;
  final double dayMaxGustMph;
  final double dayAvgWindMph;
  final double dayWindDirDeg;
  final double dayDewPointC;
  final double? minFreezingLevelM;
  final double precipMm;
  final double maxPrecipRateMmH;
  final double snowCm;
  final int? weatherCode;
  final bool isUncertain;

  Map<String, dynamic> toJson() => {
        'd': dateIso,
        if (sunriseIso != null) 'sr': sunriseIso,
        if (sunsetIso != null) 'ss': sunsetIso,
        'tx': dayHighTempC,
        'tm': dayMeanTempC,
        'c2t': camp02TempC,
        'c2f': camp02FeelsLikeC,
        'c2w': camp02WindMph,
        'c2g': camp02GustMph,
        'dg': dayMaxGustMph,
        'dw': dayAvgWindMph,
        'dd': dayWindDirDeg,
        'ddp': dayDewPointC,
        if (minFreezingLevelM != null) 'fz': minFreezingLevelM,
        'pr': precipMm,
        'prr': maxPrecipRateMmH,
        'sc': snowCm,
        if (weatherCode != null) 'wc': weatherCode,
        if (isUncertain) 'u': true,
      };

  static TrailAnchorDayData? fromJson(Map<String, dynamic> json) {
    final dateIso = json['d'] as String?;
    if (dateIso == null) return null;
    return TrailAnchorDayData(
      dateIso: dateIso,
      sunriseIso: json['sr'] as String?,
      sunsetIso: json['ss'] as String?,
      dayHighTempC: (json['tx'] as num?)?.toDouble() ?? 10.0,
      dayMeanTempC: (json['tm'] as num?)?.toDouble() ?? 8.0,
      camp02TempC: (json['c2t'] as num?)?.toDouble() ?? 4.0,
      camp02FeelsLikeC: (json['c2f'] as num?)?.toDouble() ?? 1.0,
      camp02WindMph: (json['c2w'] as num?)?.toDouble() ?? 8.0,
      camp02GustMph: (json['c2g'] as num?)?.toDouble() ?? 14.0,
      dayMaxGustMph: (json['dg'] as num?)?.toDouble() ?? 18.0,
      dayAvgWindMph: (json['dw'] as num?)?.toDouble() ?? 11.0,
      dayWindDirDeg: (json['dd'] as num?)?.toDouble() ?? 235.0,
      dayDewPointC: (json['ddp'] as num?)?.toDouble() ?? 3.0,
      minFreezingLevelM: (json['fz'] as num?)?.toDouble(),
      precipMm: (json['pr'] as num?)?.toDouble() ?? 0.0,
      maxPrecipRateMmH: (json['prr'] as num?)?.toDouble() ?? 0.0,
      snowCm: (json['sc'] as num?)?.toDouble() ?? 0.0,
      weatherCode: (json['wc'] as num?)?.toInt(),
      isUncertain: json['u'] as bool? ?? false,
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
    required this.currentPrecipMmH,
    required this.currentSnowCmH,
    required this.currentWeatherCode,
    required this.past72hRainMm,
    required this.next24hRainMm,
    required this.next72hRainMm,
    required this.snow72hCm,
    required this.isForecastUncertain,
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
  final double currentPrecipMmH;
  final double currentSnowCmH;
  final int? currentWeatherCode;
  final double past72hRainMm;
  final double next24hRainMm;
  final double next72hRainMm;
  final double snow72hCm;
  final bool isForecastUncertain;
  final List<TrailAnchorDayData> daily;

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
        'cp': currentPrecipMmH,
        'cs': currentSnowCmH,
        if (currentWeatherCode != null) 'wc': currentWeatherCode,
        'p72': past72hRainMm,
        'n24': next24hRainMm,
        'n72': next72hRainMm,
        'sn': snow72hCm,
        if (isForecastUncertain) 'u': true,
        'daily': daily.map((d) => d.toJson()).toList(),
      };

  static TrailAnchorSnapshot? fromJson(Map<String, dynamic> json) {
    final lat = (json['lat'] as num?)?.toDouble();
    final lon = (json['lon'] as num?)?.toDouble();
    if (lat == null || lon == null) return null;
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
      currentPrecipMmH: (json['cp'] as num?)?.toDouble() ?? 0.0,
      currentSnowCmH: (json['cs'] as num?)?.toDouble() ?? 0.0,
      currentWeatherCode: (json['wc'] as num?)?.toInt(),
      past72hRainMm: (json['p72'] as num?)?.toDouble() ?? 0.0,
      next24hRainMm: (json['n24'] as num?)?.toDouble() ?? 0.0,
      next72hRainMm: (json['n72'] as num?)?.toDouble() ?? 0.0,
      snow72hCm: (json['sn'] as num?)?.toDouble() ?? 0.0,
      isForecastUncertain: json['u'] as bool? ?? false,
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
    required this.tempC,
    required this.feelsLikeC,
    required this.windMph,
    required this.gustMph,
    required this.windDirDeg,
    required this.windCompass,
    required this.precipMmH,
    required this.skyCondition,
    required this.underfootState,
    required this.clagAltitudeM,
    required this.freezingLevelM,
  });

  final double distanceKm;
  final double eleM;
  final double lat;
  final double lon;
  final double tempC;
  final double feelsLikeC;
  final double windMph;
  final double gustMph;
  final double windDirDeg;
  final String windCompass;
  final double precipMmH;
  final TrailSkyCondition skyCondition;
  final UnderfootState underfootState;
  final double clagAltitudeM;
  final double freezingLevelM;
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
    this.pace = TrailPace.standard,
  });

  final String trailId;
  final int startDayOffset;
  final int numDays;
  final List<String> stopIds;
  final Map<int, TrailStayType> stayTypesByDay;
  final List<TrailStop> customStops;
  final bool useHighVariant;
  final TrailPace pace;

  TrailTripPlan copyWith({
    int? startDayOffset,
    int? numDays,
    List<String>? stopIds,
    Map<int, TrailStayType>? stayTypesByDay,
    List<TrailStop>? customStops,
    bool? useHighVariant,
    TrailPace? pace,
  }) {
    return TrailTripPlan(
      trailId: trailId,
      startDayOffset: startDayOffset ?? this.startDayOffset,
      numDays: numDays ?? this.numDays,
      stopIds: stopIds ?? this.stopIds,
      stayTypesByDay: stayTypesByDay ?? this.stayTypesByDay,
      customStops: customStops ?? this.customStops,
      useHighVariant: useHighVariant ?? this.useHighVariant,
      pace: pace ?? this.pace,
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
        'pace': pace.name,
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
    final paceRaw = json['pace'] as String?;
    final pace = TrailPace.values.firstWhere(
      (p) => p.name == paceRaw,
      orElse: () => TrailPace.standard,
    );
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
      pace: pace,
    );
  }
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
    required this.daylightHours,
    required this.hasHeadtorchRisk,
    required this.dayTempC,
    required this.dayMaxGustMph,
    required this.windCompass,
    required this.skyCondition,
    required this.underfootState,
    required this.precipMm,
    required this.camp02TempC,
    required this.stayType,
    required this.endStopPois,
    required this.isForecastUncertain,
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
  final double daylightHours;
  final bool hasHeadtorchRisk;
  final double dayTempC;
  final double dayMaxGustMph;
  final String windCompass;
  final TrailSkyCondition skyCondition;
  final UnderfootState underfootState;
  final double precipMm;
  final double camp02TempC;
  final TrailStayType stayType;
  final List<TrailPoi> endStopPois;
  final bool isForecastUncertain;
  final bool supportsHighVariant;
  final bool usingHighVariant;
  final String? highVariantNudge;
}
