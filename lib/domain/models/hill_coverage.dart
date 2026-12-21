/// Operational state of lifts/tows at a venue.
enum LiftOperationStatus {
  open('Open'),
  partial('Partial'),
  windHold('Wind Hold'),
  standby('Standby'),
  closed('Closed'),
  unverified('Check Live Report'),
  unknown('Unknown');

  const LiftOperationStatus(this.label);

  final String label;

  static LiftOperationStatus fromKey(String? raw) {
    if (raw == null || raw.isEmpty) return LiftOperationStatus.unknown;
    return LiftOperationStatus.values.firstWhere(
      (value) => value.name == raw,
      orElse: () => LiftOperationStatus.unknown,
    );
  }
}

/// Status of approach road / snow gates.
enum RoadGateStatus {
  open('Gates Open'),
  caution('Winter Caution'),
  closed('Gates Closed'),
  unknown('Verify Gate');

  const RoadGateStatus(this.label);

  final String label;

  static RoadGateStatus fromKey(String? raw) {
    if (raw == null || raw.isEmpty) return RoadGateStatus.unknown;
    return RoadGateStatus.values.firstWhere(
      (value) => value.name == raw,
      orElse: () => RoadGateStatus.unknown,
    );
  }
}

/// Freshness of scraped or manual resort coverage data.
enum ScrapeFreshness {
  fresh('Live'),
  awaitingUpdate('Awaiting Report'),
  stale('Stale'),
  unavailable('Unavailable'),
  manualLinkOnly('Club FB Only');

  const ScrapeFreshness(this.label);

  final String label;

  static ScrapeFreshness fromKey(String? raw) {
    if (raw == null || raw.isEmpty) return ScrapeFreshness.unavailable;
    return ScrapeFreshness.values.firstWhere(
      (value) => value.name == raw,
      orElse: () => ScrapeFreshness.unavailable,
    );
  }
}

/// Daily lift, run, snow depth, and road-gate report for a venue.
class HillCoverage {
  const HillCoverage({
    required this.hillId,
    required this.operationStatus,
    required this.liftsOpen,
    required this.liftsTotal,
    required this.runsOpen,
    required this.runsTotal,
    required this.baseDepthCm,
    required this.upperDepthCm,
    required this.surfaceSummary,
    required this.reporterNote,
    required this.roadStatus,
    required this.roadNote,
    required this.updatedAt,
    this.isSeedData = true,
    this.freshness = ScrapeFreshness.unavailable,
    this.reportUpdatedAt,
  });

  final String hillId;
  final LiftOperationStatus operationStatus;
  final int liftsOpen;
  final int liftsTotal;
  final int runsOpen;
  final int runsTotal;
  final int baseDepthCm;
  final int upperDepthCm;
  final String surfaceSummary;
  final String reporterNote;
  final RoadGateStatus roadStatus;
  final String roadNote;
  final DateTime updatedAt;
  final bool isSeedData;
  final ScrapeFreshness freshness;
  final DateTime? reportUpdatedAt;

  /// True once Phase 2 live lift scrapers populate verified counts.
  bool get hasLiveLiftData =>
      operationStatus != LiftOperationStatus.unverified &&
      operationStatus != LiftOperationStatus.unknown;

  double get liftOpenFraction =>
      liftsTotal <= 0 ? 0.0 : (liftsOpen / liftsTotal).clamp(0.0, 1.0);

  double get runOpenFraction =>
      runsTotal <= 0 ? 0.0 : (runsOpen / runsTotal).clamp(0.0, 1.0);

  factory HillCoverage.fromJson(Map<String, dynamic> json) {
    return HillCoverage(
      hillId: json['hillId'] as String,
      operationStatus: LiftOperationStatus.fromKey(
        json['operationStatus'] as String?,
      ),
      liftsOpen: (json['liftsOpen'] as num?)?.toInt() ?? 0,
      liftsTotal: (json['liftsTotal'] as num?)?.toInt() ?? 0,
      runsOpen: (json['runsOpen'] as num?)?.toInt() ?? 0,
      runsTotal: (json['runsTotal'] as num?)?.toInt() ?? 0,
      baseDepthCm: (json['baseDepthCm'] as num?)?.toInt() ?? 0,
      upperDepthCm: (json['upperDepthCm'] as num?)?.toInt() ?? 0,
      surfaceSummary: json['surfaceSummary'] as String? ?? 'No report',
      reporterNote: json['reporterNote'] as String? ?? '',
      roadStatus: RoadGateStatus.fromKey(json['roadStatus'] as String?),
      roadNote: json['roadNote'] as String? ?? '',
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
      isSeedData: json['isSeedData'] as bool? ?? false,
      freshness: ScrapeFreshness.fromKey(json['freshness'] as String?),
      reportUpdatedAt: DateTime.tryParse(
        json['reportUpdatedAt'] as String? ?? '',
      ),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'hillId': hillId,
      'operationStatus': operationStatus.name,
      'liftsOpen': liftsOpen,
      'liftsTotal': liftsTotal,
      'runsOpen': runsOpen,
      'runsTotal': runsTotal,
      'baseDepthCm': baseDepthCm,
      'upperDepthCm': upperDepthCm,
      'surfaceSummary': surfaceSummary,
      'reporterNote': reporterNote,
      'roadStatus': roadStatus.name,
      'roadNote': roadNote,
      'updatedAt': updatedAt.toIso8601String(),
      'isSeedData': isSeedData,
      'freshness': freshness.name,
      if (reportUpdatedAt != null)
        'reportUpdatedAt': reportUpdatedAt!.toIso8601String(),
    };
  }
}
