/// Grouping for all 14 Scottish & Northern UK snowsports venues.
enum HillCategory {
  scottishBig5('Resorts'),
  clubHills('Club Hills'),
  drySlopes('Dry Slopes');

  const HillCategory(this.label);

  /// Human-readable category label shown in filter chips and badges.
  final String label;

  /// True for natural-snow venues (Highland resorts and volunteer club hills).
  bool get isRealSnow => this != HillCategory.drySlopes;
}

/// Live webcam or high-pass road camera feed for a venue.
class WebcamFeed {
  const WebcamFeed({
    required this.title,
    this.imageUrl,
    required this.pageUrl,
    this.isRoadCam = false,
  });

  final String title;
  final String? imageUrl;
  final String pageUrl;
  final bool isRoadCam;
}

/// Approach road and snow-gate information for mountain passes.
class RoadAccessInfo {
  const RoadAccessInfo({
    required this.routeName,
    required this.gateName,
    required this.statusSummary,
    required this.trafficUrl,
  });

  final String routeName;
  final String gateName;
  final String statusSummary;
  final String trafficUrl;
}

/// Static metadata for a Scottish or Northern English ski venue.
class SkiHill {
  const SkiHill({
    required this.id,
    required this.name,
    required this.region,
    required this.category,
    required this.latitude,
    required this.longitude,
    required this.baseElevationM,
    required this.summitElevationM,
    required this.totalLifts,
    required this.totalRuns,
    required this.websiteUrl,
    required this.snowReportUrl,
    required this.facebookUrl,
    required this.instagramUrl,
    required this.logoUrl,
    required this.monogram,
    required this.brandColorValue,
    required this.pisteMapUrl,
    required this.saisRegionName,
    required this.saisUrl,
    required this.mwisUrl,
    required this.webcams,
    required this.roadAccess,
    this.pisteMapAsset,
    this.primaryRoadLabel,
    this.pisteCenterLat,
    this.pisteCenterLon,
    this.metOfficeUrl,
    this.midElevationM,
    this.windHoldMph = 42,
    this.windHoldLabel = 'Upper Tows',
    this.exposedDirections = const ['W', 'SW', 'NW'],
    this.pistePreviewZoom,
  });

  final String id;
  final String name;
  final String region;
  final HillCategory category;
  final double latitude;
  final double longitude;
  final int baseElevationM;
  final int summitElevationM;
  final int totalLifts;
  final int totalRuns;
  final String websiteUrl;
  final String snowReportUrl;
  final String facebookUrl;
  final String? instagramUrl;
  final String logoUrl;
  final String monogram;
  final int brandColorValue;
  final String pisteMapUrl;
  final String? saisRegionName;
  final String? saisUrl;
  final String? mwisUrl;
  final List<WebcamFeed> webcams;
  final RoadAccessInfo roadAccess;
  final String? pisteMapAsset;
  final String? primaryRoadLabel;
  final double? pisteCenterLat;
  final double? pisteCenterLon;
  final String? metOfficeUrl;
  final int? midElevationM;
  final int windHoldMph;
  final String windHoldLabel;
  final List<String> exposedDirections;
  final double? pistePreviewZoom;

  int get slopesElevationM =>
      midElevationM ?? ((baseElevationM + summitElevationM) / 2).round();

  double get mapPreviewZoom => pistePreviewZoom ?? 13.0;

  double get mapCenterLat => pisteCenterLat ?? latitude;
  double get mapCenterLon => pisteCenterLon ?? longitude;

  int get verticalDropM => summitElevationM - baseElevationM;

  /// Short `@handle` extracted from [instagramUrl], when verified.
  String? get instagramHandle {
    final url = instagramUrl;
    if (url == null) return null;
    final uri = Uri.tryParse(url);
    if (uri == null || uri.pathSegments.isEmpty) return null;
    final handle = uri.pathSegments.firstWhere(
      (segment) => segment.isNotEmpty,
      orElse: () => '',
    );
    return handle.isEmpty ? null : '@$handle';
  }
}
