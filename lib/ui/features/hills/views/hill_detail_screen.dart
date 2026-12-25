import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/data/services/offline_map_pack_service.dart';
import 'package:scotsnow/data/services/preferences_service.dart';
import 'package:scotsnow/data/services/sais_service.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/models/ski_hill.dart';
import 'package:scotsnow/domain/use_cases/custom_alert_evaluator.dart';
import 'package:scotsnow/domain/use_cases/scottish_intelligence.dart';
import 'package:scotsnow/domain/use_cases/send_it_calculator.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/utils/external_launcher.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/atmospheric_glass.dart';
import 'package:scotsnow/ui/core/widgets/qa_simulation_banner.dart';
import 'package:scotsnow/ui/core/widgets/resort_logo_avatar.dart';
import 'package:scotsnow/ui/core/widgets/status_badges.dart';
import 'package:scotsnow/ui/features/hills/widgets/hourly_trend_chart.dart';
import 'package:scotsnow/ui/features/hills/widgets/mountain_elevation_profile.dart';

/// Detailed 4-tab view for a single ski hill:
/// 1. Coverage & Piste  2. Forecast & Models  3. Webcams & Roads  4. Socials & Alerts
class HillDetailScreen extends StatelessWidget {
  const HillDetailScreen({
    super.key,
    required this.hillId,
    required this.viewModel,
  });

  final String hillId;
  final AppStateViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final summary = viewModel.getHillSummary(hillId);
        if (summary == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Hill Not Found')),
            body: const Center(child: Text('Could not find this ski venue.')),
          );
        }

        final hill = summary.hill;
        final isRealSnow = hill.category.isRealSnow;
        final colors = Theme.of(context).colorScheme;
        return DefaultTabController(
          key: ValueKey('${hill.id}_${isRealSnow ? 4 : 3}'),
          length: isRealSnow ? 4 : 3,
          child: Scaffold(
            appBar: AppBar(
              title: Row(
                children: [
                  ResortLogoAvatar(hill: hill, size: 32),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hill.name,
                          style: AppTheme.displayStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.35,
                            color: colors.onSurface,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          summary.assessment.distanceMiles != null
                              ? '${hill.region} • ${hill.baseElevationM}m–${hill.summitElevationM}m (${summary.assessment.distanceMiles} mi)'
                              : '${hill.region} • ${hill.baseElevationM}m–${hill.summitElevationM}m',
                          style: AppTheme.telemetryStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0,
                            color: colors.onSurfaceVariant,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  icon: Icon(
                    summary.isFavourite ? Icons.star : Icons.star_border,
                    color: summary.isFavourite
                        ? AppTheme.amberWarn
                        : colors.onSurfaceVariant,
                  ),
                  onPressed: () => viewModel.toggleFavourite(hill.id),
                ),
              ],
              bottom: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelPadding: const EdgeInsets.symmetric(horizontal: 12),
                labelStyle: AppTheme.bodyStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
                labelColor: colors.primary,
                unselectedLabelColor: colors.onSurfaceVariant,
                indicatorColor: colors.primary,
                dividerColor: colors.outlineVariant,
                tabs: isRealSnow
                    ? const [
                        Tab(text: 'Forecast'),
                        Tab(text: 'Lifts & Map'),
                        Tab(text: 'Cams & Roads'),
                        Tab(text: 'Alerts & Links'),
                      ]
                    : const [
                        Tab(text: 'Forecast'),
                        Tab(text: 'Venue & Map'),
                        Tab(text: 'Alerts & Links'),
                      ],
              ),
            ),
            body: Column(
              children: [
                QaSimulationBanner(viewModel: viewModel),
                if (isRealSnow && summary.forecast != null)
                  _ScottishIntelligenceStrip(
                    hill: hill,
                    forecast: summary.forecast!,
                    saisReport: viewModel.saisReportFor(hill),
                  ),
                Expanded(
                  child: TabBarView(
                    children: isRealSnow
                        ? [
                            _ForecastModelsTab(summary: summary),
                            _CoverageTab(
                              summary: summary,
                              viewModel: viewModel,
                            ),
                            _WebcamsRoadsTab(
                              summary: summary,
                              viewModel: viewModel,
                            ),
                            _SocialsAlertsTab(
                              summary: summary,
                              viewModel: viewModel,
                            ),
                          ]
                        : [
                            _ForecastModelsTab(summary: summary),
                            _CoverageTab(
                              summary: summary,
                              viewModel: viewModel,
                            ),
                            _SocialsAlertsTab(
                              summary: summary,
                              viewModel: viewModel,
                            ),
                          ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CoverageTab extends StatelessWidget {
  const _CoverageTab({
    required this.summary,
    required this.viewModel,
  });

  final HillSummaryItem summary;
  final AppStateViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final hill = summary.hill;
    final cov = summary.coverage;
    final liftColor = StatusPill.forLiftStatus(cov.operationStatus);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        AtmosphericGlassCard(
          glowColor: liftColor,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  StatusPill(
                    label: cov.operationStatus.label,
                    color: liftColor,
                    prominent: true,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (cov.hasLiveLiftData) ...[
                Text(
                  'Lifts & Tows: ${cov.liftsOpen} / ${cov.liftsTotal} open',
                  style: AppTheme.telemetryStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                AnimatedTelemetryBar(
                  fraction: cov.liftOpenFraction,
                  color: liftColor,
                  height: 7,
                ),
                const SizedBox(height: 12),
                Text(
                  'Runs & Pistes: ${cov.runsOpen} / ${cov.runsTotal} open',
                  style: AppTheme.telemetryStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                AnimatedTelemetryBar(
                  fraction: cov.runOpenFraction,
                  color: AppTheme.iceCyan,
                  height: 7,
                ),
              ] else ...[
                Text(
                  '${hill.totalLifts} lifts • ${hill.totalRuns} runs total.',
                  style: AppTheme.bodyStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
                if (cov.hasLiveLiftData && hill.category.isRealSnow) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _InfoStatBox(
                          label: 'Base Depth',
                          value: '${cov.baseDepthCm} cm',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _InfoStatBox(
                          label: 'Upper Depth',
                          value: '${cov.upperDepthCm} cm',
                        ),
                      ),
                    ],
                  ),
                ],
                if (cov.hasLiveLiftData) ...[
                  const SizedBox(height: 12),
                  Text(
                    cov.surfaceSummary,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (cov.reporterNote.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      cov.reporterNote,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.72),
                      ),
                    ),
                  ],
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: () =>
                          ExternalLauncher.openUrl(context, hill.snowReportUrl),
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: const Text('Official Snow Report'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          ExternalLauncher.openUrl(context, hill.pisteMapUrl),
                      icon: const Icon(Icons.map, size: 16),
                      label: const Text('Official Piste Map'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        const SizedBox(height: 14),
        AtmosphericGlassCard(
          glowColor: AppTheme.frostSlate,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: Text(
                  'OpenSnowMap Piste & Terrain Preview (Cached Offline)',
                  style: AppTheme.displayStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                  ),
                ),
              ),
              SizedBox(
                height: 220,
                child: FlutterMap(
                  key: ValueKey('map_${hill.id}'),
                  options: MapOptions(
                    initialCenter: LatLng(hill.mapCenterLat, hill.mapCenterLon),
                    initialZoom: 13.0,
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'uk.co.scotsnow.app',
                      tileProvider:
                          OfflineMapPackService.createCachedTileProvider(),
                    ),
                    TileLayer(
                      urlTemplate:
                          'https://tiles.opensnowmap.org/pistes/{z}/{x}/{y}.png',
                      userAgentPackageName: 'uk.co.scotsnow.app',
                      tileProvider:
                          OfflineMapPackService.createCachedTileProvider(),
                    ),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: LatLng(hill.mapCenterLat, hill.mapCenterLon),
                          width: 36,
                          height: 36,
                          child: const Icon(
                            Icons.location_on,
                            color: AppTheme.crimsonAlert,
                            size: 32,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ForecastModelsTab extends StatelessWidget {
  const _ForecastModelsTab({required this.summary});

  final HillSummaryItem summary;

  @override
  Widget build(BuildContext context) {
    final hill = summary.hill;
    final fc = summary.forecast;

    if (fc == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('No forecast cached yet. Pull to refresh when online.'),
        ),
      );
    }

    final freezeM = fc.currentFreezingLevelM;
    final depthLabel = fc.modelSnowDepthCm != null
        ? '${fc.modelSnowDepthCm!.toStringAsFixed(0)} cm'
        : '--';
    final outlook = SendItCalculator.bestDayOutlook(
      hill: hill,
      forecast: fc,
      coverage: summary.coverage,
      liveAssessment: summary.assessment,
    );
    final snowLine =
        hill.category.isRealSnow ? fc.snowLineForHill(hill) : null;
    final visibilityTier = fc.summitCurrent.visibilityTier;
    final visColor = switch (visibilityTier) {
      SummitVisibility.good => AppTheme.emeraldOpen,
      SummitVisibility.patchy => AppTheme.amberWarn,
      SummitVisibility.poor => AppTheme.crimsonAlert,
      SummitVisibility.unknown => AppTheme.stormSlate,
    };

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        if (outlook != null) ...[
          AtmosphericGlassCard(
            glowColor: AppTheme.iceCyan,
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Best Weather Day',
                  style: AppTheme.displayStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  outlook.bannerSummary,
                  style: AppTheme.telemetryStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        AtmosphericGlassCard(
          glowColor: StatusPill.forVerdict(summary.assessment.verdictLabel),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Base vs Summit',
                style: AppTheme.displayStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 12),
              MountainElevationProfile(
                hill: hill,
                baseSnap: fc.baseCurrent,
                summitSnap: fc.summitCurrent,
                freezingLevelM: freezeM,
                snowLine: snowLine,
              ),
              const Divider(height: 22),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  StatusPill(
                    icon: Icons.air_rounded,
                    label: summary.assessment.windRisk.shortLabel,
                    color: StatusPill.forWindRisk(summary.assessment.windRisk),
                  ),
                  StatusPill(
                    icon: Icons.visibility_outlined,
                    label: 'Vis: ${visibilityTier.label}',
                    color: visColor,
                  ),
                  if (hill.category.isRealSnow && fc.modelSnowDepthCm != null)
                    StatusPill(
                      icon: Icons.layers_outlined,
                      label: 'Model Depth $depthLabel',
                      color: AppTheme.frostSlate,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (hill.category != HillCategory.drySlopes)
                    TextButton.icon(
                      onPressed: () {
                        DefaultTabController.maybeOf(context)?.animateTo(2);
                      },
                      icon: const Icon(Icons.videocam_outlined, size: 16),
                      label: const Text('Webcams', style: TextStyle(fontSize: 12)),
                    ),
                  TextButton.icon(
                    onPressed: () => ExternalLauncher.openUrl(
                      context,
                      hill.mwisUrl ?? 'https://www.mwis.org.uk/forecasts/scottish',
                    ),
                    icon: const Icon(Icons.terrain_outlined, size: 16),
                    label: const Text('MWIS', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (fc.next24Hours.isNotEmpty) ...[
          const SizedBox(height: 14),
          HourlyTrendChartCard(
            hours: fc.next24Hours,
            hours7d: fc.next7dHourly,
            hill: hill,
            forecast: fc,
          ),
        ],
        if (hill.category.isRealSnow) ...[
          const SizedBox(height: 14),
          _Past7dTrendCard(trend: fc.recentSnowTrend),
        ],
        const SizedBox(height: 14),
        _SevenDaySnowCard(forecast: fc, hill: hill),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            'Forecasts combine Open-Meteo UKMO, ECMWF & GFS models. Always verify official resort lift & snow-gate reports before travel.',
            textAlign: TextAlign.center,
            style: AppTheme.bodyStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _SevenDaySnowCard extends StatefulWidget {
  const _SevenDaySnowCard({required this.forecast, required this.hill});

  final HillForecast forecast;
  final SkiHill hill;

  @override
  State<_SevenDaySnowCard> createState() => _SevenDaySnowCardState();
}

class _SevenDaySnowCardState extends State<_SevenDaySnowCard> {
  bool _showModelSplit = false;

  @override
  Widget build(BuildContext context) {
    final fc = widget.forecast;
    final colors = Theme.of(context).colorScheme;

    return AtmosphericGlassCard(
      glowColor: StatusPill.forSnowAgreement(fc.agreement7d),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '7-Day Snowfall',
                  style: AppTheme.displayStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
              StatusPill(
                label: fc.agreement7d.label,
                color: StatusPill.forSnowAgreement(fc.agreement7d),
              ),
              const SizedBox(width: 4),
              TextButton(
                onPressed: () =>
                    setState(() => _showModelSplit = !_showModelSplit),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  _showModelSplit ? 'Hide Split' : 'Model Split ›',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
          if (_showModelSplit) ...[
            const SizedBox(height: 8),
            const Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                _LegendDot(color: AppTheme.iceCyan, label: 'UK Met Office'),
                _LegendDot(color: AppTheme.powderViolet, label: 'ECMWF'),
                _LegendDot(color: AppTheme.emeraldOpen, label: 'NOAA GFS'),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '7d totals: ${fc.models.map((m) => '${m.modelLabel} ${m.next7dCm.toStringAsFixed(1)}cm').join(' • ')}',
              style: AppTheme.telemetryStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
          const Divider(height: 20),
          ...fc.daily.map(
            (day) => _DailyModelBarRow(
              day: day,
              hill: widget.hill,
              showModelSplit: _showModelSplit,
            ),
          ),
        ],
      ),
    );
  }
}

class _WebcamsRoadsTab extends StatefulWidget {
  const _WebcamsRoadsTab({
    required this.summary,
    required this.viewModel,
  });

  final HillSummaryItem summary;
  final AppStateViewModel viewModel;

  @override
  State<_WebcamsRoadsTab> createState() => _WebcamsRoadsTabState();
}

class _CamSnapshotState {
  const _CamSnapshotState({
    this.todayBytes,
    this.todayDate,
    this.yesterdayBytes,
    this.yesterdayDate,
  });

  final Uint8List? todayBytes;
  final String? todayDate;
  final Uint8List? yesterdayBytes;
  final String? yesterdayDate;

  bool get canCompare => yesterdayBytes != null && todayBytes != null;
}

class _WebcamsRoadsTabState extends State<_WebcamsRoadsTab> {
  static const Map<String, String> _webcamHeaders = {
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
  };

  int _refreshNonce = DateTime.now().millisecondsSinceEpoch;
  final Map<String, _CamSnapshotState> _snapshots = {};
  final Set<String> _compareEnabledKeys = {};

  @override
  void initState() {
    super.initState();
    _loadAndCacheAllWebcams();
  }

  String _camKey(int index, WebcamFeed cam) {
    final firstStillIdx =
        widget.summary.hill.webcams.indexWhere((c) => c.imageUrl != null);
    if (index == firstStillIdx) return 'primary';
    final slug = cam.title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    return 'cam_${index}_$slug';
  }

  Future<void> _loadAndCacheAllWebcams() async {
    final hillId = widget.summary.hill.id;
    final cache = widget.viewModel.localCacheService;
    final cams = widget.summary.hill.webcams;

    // First load any existing cached snapshots for every still webcam.
    for (var i = 0; i < cams.length; i++) {
      final cam = cams[i];
      if (cam.imageUrl == null) continue;
      final key = _camKey(i, cam);
      final existing = await cache.loadWebcamSnapshots(hillId, camKey: key);
      if (mounted) {
        setState(() {
          _snapshots[key] = _CamSnapshotState(
            todayBytes: existing.todayBytes,
            todayDate: existing.todayDate,
            yesterdayBytes: existing.yesterdayBytes,
            yesterdayDate: existing.yesterdayDate,
          );
        });
      }
    }

    final inTest = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
    if (inTest || widget.viewModel.isOffline) return;

    await Future.wait([
      for (var i = 0; i < cams.length; i++)
        if (cams[i].imageUrl != null)
          _fetchAndCacheCam(hillId, _camKey(i, cams[i]), cams[i].imageUrl!),
    ]);
  }

  Future<void> _fetchAndCacheCam(
    String hillId,
    String camKey,
    String imageUrl,
  ) async {
    try {
      final cache = widget.viewModel.localCacheService;
      final resp = await http
          .get(
            Uri.parse(_cacheBustedUrl(imageUrl)),
            headers: _webcamHeaders,
          )
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
        await cache.saveWebcamSnapshot(
          hillId,
          resp.bodyBytes,
          camKey: camKey,
        );
        final updated = await cache.loadWebcamSnapshots(hillId, camKey: camKey);
        if (mounted) {
          setState(() {
            _snapshots[camKey] = _CamSnapshotState(
              todayBytes: updated.todayBytes,
              todayDate: updated.todayDate,
              yesterdayBytes: updated.yesterdayBytes,
              yesterdayDate: updated.yesterdayDate,
            );
          });
        }
      }
    } catch (_) {}
  }

  void _reloadAllCams() {
    for (final cam in widget.summary.hill.webcams) {
      if (cam.imageUrl == null) continue;
      PaintingBinding.instance.imageCache.evict(
        NetworkImage(_cacheBustedUrl(cam.imageUrl!), headers: _webcamHeaders),
      );
    }
    setState(() {
      _refreshNonce = DateTime.now().millisecondsSinceEpoch;
    });
    _loadAndCacheAllWebcams();
  }

  String _cacheBustedUrl(String rawUrl) {
    final uri = Uri.parse(rawUrl);
    return uri.replace(
      queryParameters: {
        ...uri.queryParameters,
        't': '$_refreshNonce',
      },
    ).toString();
  }

  Widget _buildOpenCamRow(BuildContext context, WebcamFeed cam) {
    final offline = widget.viewModel.isOffline;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.tonalIcon(
          onPressed: offline
              ? null
              : () => ExternalLauncher.openUrl(context, cam.pageUrl),
          icon: Icon(
            offline ? Icons.signal_wifi_off_rounded : Icons.open_in_new,
            size: 16,
          ),
          label: Text(offline ? 'Requires signal' : 'Open Live Cam'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hill = widget.summary.hill;
    final cov = widget.summary.coverage;
    final hasStillCam = hill.webcams.any((c) => c.imageUrl != null);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.add_road, color: AppTheme.iceCyan),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${hill.roadAccess.routeName} (${hill.roadAccess.gateName})',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                StatusPill(
                  label: cov.roadStatus.label,
                  color: StatusPill.forRoadStatus(cov.roadStatus),
                ),
                const SizedBox(height: 8),
                Text(hill.roadAccess.statusSummary),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: widget.viewModel.isOffline
                      ? null
                      : () => ExternalLauncher.openUrl(
                            context,
                            hill.roadAccess.trafficUrl,
                          ),
                  icon: Icon(
                    widget.viewModel.isOffline
                        ? Icons.signal_wifi_off_rounded
                        : Icons.traffic,
                    size: 16,
                  ),
                  label: Text(
                    widget.viewModel.isOffline
                        ? 'Road & Gate Feed • Requires signal'
                        : 'Check Live Road & Gate Feed',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Slope & Pass Webcams',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            if (hasStillCam && !widget.viewModel.isOffline)
              TextButton.icon(
                onPressed: _reloadAllCams,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Reload Cams'),
              ),
          ],
        ),
        if (hill.id == 'cairngorm')
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                onPressed: widget.viewModel.isOffline
                    ? null
                    : () => ExternalLauncher.openUrl(
                          context,
                          'https://www.cairngormmountain.co.uk/live-webcams/',
                        ),
                icon: Icon(
                  widget.viewModel.isOffline
                      ? Icons.signal_wifi_off_rounded
                      : Icons.live_tv,
                  size: 16,
                ),
                label: Text(
                  widget.viewModel.isOffline
                      ? 'Live Feed • Requires signal'
                      : 'Watch Live Feed',
                ),
              ),
            ),
          ),
        if (hill.webcams.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'No public slope webcams listed for this venue — check club socials or the road feed above.',
              ),
            ),
          )
        else
          ...List.generate(hill.webcams.length, (camIndex) {
            final cam = hill.webcams[camIndex];
            final camKey = _camKey(camIndex, cam);
            final snap = _snapshots[camKey];
            final canCompare = snap != null && snap.canCompare;
            final showCompare = canCompare && _compareEnabledKeys.contains(camKey);
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: AtmosphericGlassCard(
                glowColor: cam.isRoadCam ? AppTheme.amberWarn : AppTheme.iceCyan,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ListTile(
                      dense: true,
                      leading: Icon(
                        cam.isRoadCam ? Icons.traffic : Icons.videocam,
                        color: AppTheme.iceCyan,
                      ),
                      title: Text(
                        cam.title,
                        style: AppTheme.displayStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      trailing: canCompare
                          ? ChoiceChip(
                              label: const Text('Yesterday vs. Today'),
                              selected: showCompare,
                              showCheckmark: false,
                              onSelected: (v) => setState(() {
                                if (v) {
                                  _compareEnabledKeys.add(camKey);
                                } else {
                                  _compareEnabledKeys.remove(camKey);
                                }
                              }),
                            )
                          : (cam.imageUrl != null && !widget.viewModel.isOffline
                              ? TextButton(
                                  onPressed: () => ExternalLauncher.openUrl(
                                    context,
                                    cam.pageUrl,
                                  ),
                                  child: const Text('Live Page'),
                                )
                              : null),
                    ),
                    if (cam.imageUrl == null)
                      _buildOpenCamRow(context, cam)
                    else if (showCompare)
                      _WebcamCompareSlider(
                        yesterdayBytes: snap.yesterdayBytes!,
                        todayBytes: snap.todayBytes!,
                        yesterdayLabel: snap.yesterdayDate ?? 'Yesterday',
                        todayLabel: snap.todayDate ?? 'Today',
                      )
                    else if (widget.viewModel.isOffline &&
                        snap?.todayBytes != null)
                      SizedBox(
                        width: double.infinity,
                        child: Image.memory(
                          snap!.todayBytes!,
                          fit: BoxFit.contain,
                        ),
                      )
                    else if (widget.viewModel.isOffline)
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 0, 16, 14),
                        child: StatusPill(
                          icon: Icons.signal_wifi_off_rounded,
                          label: 'Requires signal',
                          color: AppTheme.stormSlate,
                        ),
                      )
                    else
                      GestureDetector(
                        onTap: () => showDialog<void>(
                          context: context,
                          builder: (_) => _WebcamLightboxDialog(cam: cam),
                        ),
                        child: Stack(
                          children: [
                            ConstrainedBox(
                              constraints: const BoxConstraints(
                                minHeight: 130,
                                maxHeight: 380,
                              ),
                              child: SizedBox(
                                width: double.infinity,
                                child: Image.network(
                                  _cacheBustedUrl(cam.imageUrl!),
                                  key: ValueKey('${cam.imageUrl}_$_refreshNonce'),
                                  headers: _webcamHeaders,
                                  fit: BoxFit.contain,
                                  frameBuilder: (
                                    context,
                                    child,
                                    frame,
                                    wasSynchronouslyLoaded,
                                  ) {
                                    if (wasSynchronouslyLoaded ||
                                        frame != null) {
                                      return child;
                                    }
                                    return Container(
                                      height: 180,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .surfaceContainerHighest,
                                      alignment: Alignment.center,
                                      child: const SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                    );
                                  },
                                  errorBuilder: (context, _, _) =>
                                      _buildOpenCamRow(context, cam),
                                ),
                              ),
                            ),
                            Positioned(
                              right: 10,
                              bottom: 10,
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: AppTheme.abyssBg.withValues(alpha: 0.72),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.2),
                                  ),
                                ),
                                child: const Icon(
                                  Icons.zoom_out_map_rounded,
                                  size: 16,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}

class _WebcamCompareSlider extends StatefulWidget {
  const _WebcamCompareSlider({
    required this.yesterdayBytes,
    required this.todayBytes,
    required this.yesterdayLabel,
    required this.todayLabel,
  });

  final Uint8List yesterdayBytes;
  final Uint8List todayBytes;
  final String yesterdayLabel;
  final String todayLabel;

  @override
  State<_WebcamCompareSlider> createState() => _WebcamCompareSliderState();
}

class _WebcamCompareSliderState extends State<_WebcamCompareSlider> {
  double _split = 0.5;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragUpdate: (d) {
            if (width <= 0) return;
            setState(() {
              _split = (d.localPosition.dx / width).clamp(0.05, 0.95);
            });
          },
          onTapDown: (d) {
            if (width <= 0) return;
            setState(() {
              _split = (d.localPosition.dx / width).clamp(0.05, 0.95);
            });
          },
          child: SizedBox(
            height: 210,
            width: width,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.memory(widget.todayBytes, fit: BoxFit.cover),
                ClipRect(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    widthFactor: _split,
                    child: SizedBox(
                      width: width,
                      height: 210,
                      child: Image.memory(
                        widget.yesterdayBytes,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: (width * _split) - 1,
                  top: 0,
                  bottom: 0,
                  child: Container(width: 2, color: Colors.white),
                ),
                Positioned(
                  left: (width * _split) - 14,
                  top: 91,
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: AppTheme.abyssBg.withValues(alpha: 0.85),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    child: const Icon(
                      Icons.compare_arrows,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                ),
                Positioned(
                  left: 10,
                  top: 10,
                  child: StatusPill(
                    label: widget.yesterdayLabel,
                    color: AppTheme.stormSlate,
                  ),
                ),
                Positioned(
                  right: 10,
                  top: 10,
                  child: StatusPill(
                    label: widget.todayLabel,
                    color: AppTheme.iceCyan,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _WebcamLightboxDialog extends StatefulWidget {
  const _WebcamLightboxDialog({required this.cam});

  final WebcamFeed cam;

  @override
  State<_WebcamLightboxDialog> createState() => _WebcamLightboxDialogState();
}

class _WebcamLightboxDialogState extends State<_WebcamLightboxDialog> {
  int _nonce = DateTime.now().millisecondsSinceEpoch;
  DateTime _loadedAt = DateTime.now();

  String get _imageUrl {
    final uri = Uri.parse(widget.cam.imageUrl!);
    return uri.replace(
      queryParameters: {
        ...uri.queryParameters,
        't': '$_nonce',
      },
    ).toString();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog.fullscreen(
      backgroundColor: AppTheme.abyssBg,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.cam.title,
                          style: AppTheme.displayStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'Refreshed ${DateFormat('HH:mm:ss').format(_loadedAt)}',
                          style: AppTheme.telemetryStyle(
                            fontSize: 11,
                            color: AppTheme.darkMutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh image',
                    onPressed: () {
                      PaintingBinding.instance.imageCache.evict(
                        NetworkImage(
                          _imageUrl,
                          headers: const {
                            'User-Agent':
                                'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
                          },
                        ),
                      );
                      setState(() {
                        _nonce = DateTime.now().millisecondsSinceEpoch;
                        _loadedAt = DateTime.now();
                      });
                    },
                    icon: const Icon(Icons.refresh, color: Colors.white),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, color: Colors.white),
                  ),
                ],
              ),
            ),
            Expanded(
              child: InteractiveViewer(
                minScale: 1.0,
                maxScale: 5.0,
                child: Center(
                  child: Image.network(
                    _imageUrl,
                    headers: const {
                      'User-Agent':
                          'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
                    },
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SocialsAlertsTab extends StatelessWidget {
  const _SocialsAlertsTab({
    required this.summary,
    required this.viewModel,
  });

  final HillSummaryItem summary;
  final AppStateViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final hill = summary.hill;
    final HillAlertPrefs alerts = viewModel.getHillAlerts(hill.id);
    final igHandle = hill.instagramHandle;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        AtmosphericGlassCard(
          glowColor: AppTheme.iceCyan,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Mountain & Powder Push Alerts',
                style: AppTheme.displayStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Checks Open-Meteo in the background (06:00–21:00 UK) and fires Android notifications — no quiet-hours spam.',
                style: AppTheme.bodyStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Weather Window / Tow Watch'),
                subtitle: const Text(
                    'Alert when gusts <35 mph & freeze level drops below summit'),
                value: alerts.towOpen,
                onChanged: (v) => viewModel.updateHillAlerts(
                  hill.id,
                  alerts.copyWith(towOpen: v),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Incoming Powder (>10 cm)'),
                subtitle: const Text('Alert when 72h snow forecast hits >=10 cm'),
                value: alerts.powder10cm,
                onChanged: (v) => viewModel.updateHillAlerts(
                  hill.id,
                  alerts.copyWith(powder10cm: v),
                ),
              ),
              const Divider(height: 16),
              Builder(
                builder: (context) {
                  final custom = viewModel.getCustomAlertRule(hill.id);
                  return ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    childrenPadding: const EdgeInsets.only(bottom: 8),
                    title: Text(
                      'Custom Snow Alert',
                      style: AppTheme.displayStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                      ),
                    ),
                    subtitle: Text(
                      custom.enabled
                          ? 'Active: >=${custom.minSnow72hCm}cm • <=${custom.maxGustMph} mph'
                          : 'Off — set custom snow, wind & surface triggers',
                      style: AppTheme.bodyStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Enable Custom Alert'),
                        value: custom.enabled,
                        onChanged: (v) => viewModel.updateCustomAlertRule(
                          hill.id,
                          custom.copyWith(enabled: v),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Min 72h Snowfall',
                          style: AppTheme.bodyStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        children: CustomHillAlertRule.snowThresholdOptions
                            .map(
                              (cm) => ChoiceChip(
                                label: Text('${cm}cm'),
                                selected: custom.minSnow72hCm == cm,
                                onSelected: (_) =>
                                    viewModel.updateCustomAlertRule(
                                  hill.id,
                                  custom.copyWith(minSnow72hCm: cm),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Max Summit Gusts',
                          style: AppTheme.bodyStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        children: CustomHillAlertRule.gustThresholdOptions
                            .map(
                              (mph) => ChoiceChip(
                                label: Text('<= $mph mph'),
                                selected: custom.maxGustMph == mph,
                                onSelected: (_) =>
                                    viewModel.updateCustomAlertRule(
                                  hill.id,
                                  custom.copyWith(maxGustMph: mph),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                      const SizedBox(height: 6),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Good surface only'),
                        subtitle: const Text(
                          'Ignore rain-soaked Wet Cement or Bulletproof Ice',
                        ),
                        value: custom.onlyGoodSurface,
                        onChanged: (v) => viewModel.updateCustomAlertRule(
                          hill.id,
                          custom.copyWith(onlyGoodSurface: v),
                        ),
                      ),
                    ],
                  );
                },
              ),
              if (kDebugMode || viewModel.isSimulating) ...[
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  onPressed: () async {
                    final ok = await viewModel.sendTestAlert(hill.name);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ok
                              ? 'Test alert notification sent for ${hill.name}!'
                              : 'Notification permission requested — tap Test Alert again once allowed.',
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.notifications_active_outlined, size: 16),
                  label: const Text('Send Test Notification'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Official Channels',
          style: AppTheme.displayStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _ChannelTile(
                badge: const _FacebookBrandBadge(),
                title: 'Facebook',
                subtitle: 'Page & Group',
                accent: const Color(0xFF1877F2),
                onTap: () => ExternalLauncher.openUrl(context, hill.facebookUrl),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ChannelTile(
                badge: _InstagramBrandBadge(enabled: hill.instagramUrl != null),
                title: 'Instagram',
                subtitle: igHandle ?? 'No Official IG',
                accent: hill.instagramUrl != null
                    ? const Color(0xFFDD2A7B)
                    : AppTheme.stormSlate,
                onTap: hill.instagramUrl != null
                    ? () =>
                        ExternalLauncher.openUrl(context, hill.instagramUrl!)
                    : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _ChannelTile(
                badge: const _WebsiteBrandBadge(),
                title: 'Website',
                subtitle: 'Tickets & Info',
                accent: const Color(0xFF0D9488),
                onTap: () => ExternalLauncher.openUrl(context, hill.websiteUrl),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ChannelTile(
                badge: const _AvalancheWarningBadge(),
                title: hill.saisUrl != null
                    ? 'SAIS Avalanche'
                    : (hill.mwisUrl != null ? 'MWIS Forecast' : 'Snow Report'),
                subtitle: hill.saisRegionName ??
                    (hill.mwisUrl != null ? 'Mountain Weather' : 'Live Updates'),
                accent: const Color(0xFFFACC15),
                onTap: () => ExternalLauncher.openUrl(
                  context,
                  hill.saisUrl ?? hill.mwisUrl ?? hill.snowReportUrl,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ChannelTile extends StatelessWidget {
  const _ChannelTile({
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.onTap,
  });

  final Widget badge;
  final String title;
  final String subtitle;
  final Color accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Opacity(
      opacity: onTap != null ? 1.0 : 0.55,
      child: AtmosphericGlassCard(
        glowColor: accent,
        borderRadius: 18,
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                badge,
                const Spacer(),
                if (onTap != null)
                  Icon(
                    Icons.open_in_new_rounded,
                    size: 14,
                    color: colors.onSurfaceVariant,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: AppTheme.displayStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: AppTheme.bodyStyle(
                fontSize: 11.5,
                color: colors.onSurfaceVariant,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoStatBox extends StatelessWidget {
  const _InfoStatBox({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11)),
          Text(
            value,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

class _Past7dTrendCard extends StatelessWidget {
  const _Past7dTrendCard({required this.trend});

  final RecentSnowTrend? trend;

  @override
  Widget build(BuildContext context) {
    final hint = trend?.surfaceHint ?? SnowSurfaceHint.unknown;
    final snowText = trend?.past7dSnowfallCm != null
        ? '+${trend!.past7dSnowfallCm!.toStringAsFixed(1)} cm past 7d'
        : '-- cm past 7d';
    final thawText = trend?.past7dThawHours != null
        ? '${trend!.past7dThawHours} thaw hrs'
        : '-- thaw hrs';
    final lastSnowText = trend?.lastSnowLabel ?? 'Last snow: --';

    return AtmosphericGlassCard(
      glowColor: StatusPill.forSurfaceHint(hint),
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Past 7d Model Trend',
                  style: AppTheme.displayStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              StatusPill(
                label: hint.label,
                color: StatusPill.forSurfaceHint(hint),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '$snowText • $thawText • $lastSnowText',
            style: AppTheme.telemetryStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0,
            ),
          ),
        ],
      ),
    );
  }
}

class _DailyModelBarRow extends StatelessWidget {
  const _DailyModelBarRow({
    required this.day,
    required this.hill,
    required this.showModelSplit,
  });

  final DailyMountainSummary day;
  final SkiHill hill;
  final bool showModelSplit;

  @override
  Widget build(BuildContext context) {
    final maxSnow = math.max(
      15.0,
      math.max(day.ukmoSnowCm, math.max(day.ecmwfSnowCm, day.gfsSnowCm)),
    );
    final label = DateFormat('EEE d').format(day.date);
    final daySnowLine =
        hill.category.isRealSnow ? day.snowLineForHill(hill) : null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            child: Text(
              label,
              style: AppTheme.telemetryStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Expanded(
            child: showModelSplit
                ? Column(
                    children: [
                      _MiniBar(
                        value: day.ukmoSnowCm,
                        max: maxSnow,
                        color: AppTheme.iceCyan,
                      ),
                      const SizedBox(height: 2),
                      _MiniBar(
                        value: day.ecmwfSnowCm,
                        max: maxSnow,
                        color: AppTheme.powderViolet,
                      ),
                      const SizedBox(height: 2),
                      _MiniBar(
                        value: day.gfsSnowCm,
                        max: maxSnow,
                        color: AppTheme.emeraldOpen,
                      ),
                    ],
                  )
                : AnimatedTelemetryBar(
                    fraction: day.averageSnowCm <= 0
                        ? 0.0
                        : (day.averageSnowCm / maxSnow).clamp(0.0, 1.0),
                    color: day.averageSnowCm >= 5.0
                        ? AppTheme.iceCyan
                        : AppTheme.frostSlate,
                    height: 7,
                  ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 102,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  day.maxSummitGustMph != null
                      ? '${day.averageSnowCm.toStringAsFixed(1)}cm • ${day.maxSummitGustMph!.round()}mph'
                      : '${day.averageSnowCm.toStringAsFixed(1)}cm • --mph',
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.telemetryStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (daySnowLine != null)
                  Text(
                    daySnowLine.band.shortLabel,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.bodyStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: StatusPill.forSnowLineBand(daySnowLine.band),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }
}

class _MiniBar extends StatelessWidget {
  const _MiniBar({required this.value, required this.max, required this.color});

  final double value;
  final double max;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final frac = value <= 0.0 ? 0.0 : (value / max).clamp(0.0, 1.0);
    return LayoutBuilder(
      builder: (context, constraints) {
        return Container(
          height: 5,
          width: constraints.maxWidth,
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(4),
          ),
          child: frac <= 0.0
              ? const SizedBox.shrink()
              : Container(
                  height: 5,
                  width: math.max(2.0, constraints.maxWidth * frac),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
        );
      },
    );
  }
}

class _FacebookBrandBadge extends StatelessWidget {
  const _FacebookBrandBadge();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 34,
      height: 34,
      child: CustomPaint(painter: _FacebookPainter()),
    );
  }
}

class _FacebookPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = const Color(0xFF1877F2);
    final r = size.width / 2;
    canvas.drawCircle(Offset(r, r), r, bg);

    final fPaint = Paint()..color = Colors.white;
    final path = Path()
      ..moveTo(size.width * 0.56, size.height)
      ..lineTo(size.width * 0.56, size.height * 0.59)
      ..lineTo(size.width * 0.70, size.height * 0.59)
      ..lineTo(size.width * 0.72, size.height * 0.45)
      ..lineTo(size.width * 0.56, size.height * 0.45)
      ..lineTo(size.width * 0.56, size.height * 0.37)
      ..quadraticBezierTo(
        size.width * 0.56,
        size.height * 0.29,
        size.width * 0.65,
        size.height * 0.29,
      )
      ..lineTo(size.width * 0.73, size.height * 0.29)
      ..lineTo(size.width * 0.73, size.height * 0.17)
      ..quadraticBezierTo(
        size.width * 0.67,
        size.height * 0.16,
        size.width * 0.60,
        size.height * 0.16,
      )
      ..quadraticBezierTo(
        size.width * 0.42,
        size.height * 0.16,
        size.width * 0.42,
        size.height * 0.35,
      )
      ..lineTo(size.width * 0.42, size.height * 0.45)
      ..lineTo(size.width * 0.31, size.height * 0.45)
      ..lineTo(size.width * 0.31, size.height * 0.59)
      ..lineTo(size.width * 0.42, size.height * 0.59)
      ..lineTo(size.width * 0.42, size.height)
      ..close();
    canvas.drawPath(path, fPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _InstagramBrandBadge extends StatelessWidget {
  const _InstagramBrandBadge({required this.enabled});

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        gradient: enabled
            ? const LinearGradient(
                begin: Alignment.bottomLeft,
                end: Alignment.topRight,
                colors: [
                  Color(0xFFF58529),
                  Color(0xFFDD2A7B),
                  Color(0xFF8134AF),
                  Color(0xFF515BD4),
                ],
              )
            : LinearGradient(
                colors: [
                  AppTheme.stormSlate.withValues(alpha: 0.45),
                  AppTheme.stormSlate.withValues(alpha: 0.30),
                ],
              ),
      ),
      child: CustomPaint(painter: _InstagramGlyphPainter()),
    );
  }
}

class _InstagramGlyphPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        size.width * 0.22,
        size.height * 0.22,
        size.width * 0.56,
        size.height * 0.56,
      ),
      const Radius.circular(5.5),
    );
    canvas.drawRRect(rect, stroke);
    canvas.drawCircle(
      Offset(size.width * 0.5, size.height * 0.5),
      size.width * 0.14,
      stroke,
    );
    canvas.drawCircle(
      Offset(size.width * 0.67, size.height * 0.33),
      1.7,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _WebsiteBrandBadge extends StatelessWidget {
  const _WebsiteBrandBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1EE3CF), Color(0xFF0D9488)],
        ),
      ),
      child: const Icon(Icons.language_rounded, color: Colors.white, size: 20),
    );
  }
}

class _AvalancheWarningBadge extends StatelessWidget {
  const _AvalancheWarningBadge();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 34,
      height: 34,
      child: CustomPaint(painter: _AvalancheTrianglePainter()),
    );
  }
}

class _AvalancheTrianglePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * 0.5, size.height * 0.08)
      ..lineTo(size.width * 0.94, size.height * 0.88)
      ..lineTo(size.width * 0.06, size.height * 0.88)
      ..close();

    canvas.drawPath(path, Paint()..color = const Color(0xFFFACC15));
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF111827)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeJoin = StrokeJoin.round,
    );

    final bang = Paint()
      ..color = const Color(0xFF111827)
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(size.width * 0.5, size.height * 0.36),
      Offset(size.width * 0.5, size.height * 0.62),
      bang,
    );
    canvas.drawCircle(
      Offset(size.width * 0.5, size.height * 0.74),
      1.6,
      Paint()..color = const Color(0xFF111827),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ScottishIntelligenceStrip extends StatelessWidget {
  const _ScottishIntelligenceStrip({
    required this.hill,
    required this.forecast,
    required this.saisReport,
  });

  final SkiHill hill;
  final HillForecast forecast;
  final SaisReport? saisReport;

  @override
  Widget build(BuildContext context) {
    final surface = ScottishIntelligence.evaluateSurface(
      hill: hill,
      forecast: forecast,
    );
    final visibility = ScottishIntelligence.evaluateVisibility(
      hill: hill,
      forecast: forecast,
    );

    final surfaceColor = switch (surface.type) {
      ScottishSurfaceType.coldPow => AppTheme.iceCyan,
      ScottishSurfaceType.windPackedChalk => AppTheme.frostSlate,
      ScottishSurfaceType.wetCement => AppTheme.amberWarn,
      ScottishSurfaceType.springCorn => AppTheme.emeraldOpen,
      ScottishSurfaceType.bulletproofIce => AppTheme.crimsonAlert,
      ScottishSurfaceType.unknown => AppTheme.stormSlate,
    };

    final visColor = switch (visibility.state) {
      ScottishVisibilityState.bluebird => AppTheme.emeraldOpen,
      ScottishVisibilityState.clearBelow => AppTheme.iceCyan,
      ScottishVisibilityState.claggedIn => AppTheme.amberWarn,
      ScottishVisibilityState.inversionLikely => AppTheme.powderViolet,
      ScottishVisibilityState.unknown => AppTheme.stormSlate,
    };

    final saisLevel = saisReport?.level;
    final saisColor = switch (saisLevel) {
      SaisHazardLevel.low => AppTheme.emeraldOpen,
      SaisHazardLevel.moderate => AppTheme.amberWarn,
      SaisHazardLevel.considerable => const Color(0xFFF97316),
      SaisHazardLevel.high || SaisHazardLevel.veryHigh => AppTheme.crimsonAlert,
      SaisHazardLevel.offSeason || null => AppTheme.stormSlate,
    };

    return SizedBox(
      width: double.infinity,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 24, 6),
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => _showExplainSheet(
                context,
                title: surface.type.label,
                body: '${surface.gearCallout}\n${surface.reason}',
                color: surfaceColor,
              ),
              child: StatusPill(
                icon: Icons.ac_unit_rounded,
                label: surface.type.label,
                color: surfaceColor,
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => _showExplainSheet(
                context,
                title: visibility.shortLabel,
                body: visibility.reason,
                color: visColor,
              ),
              child: StatusPill(
                icon: Icons.visibility_outlined,
                label: visibility.shortLabel,
                color: visColor,
              ),
            ),
            if (hill.saisRegionName != null) ...[
              const SizedBox(width: 8),
              InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => _showExplainSheet(
                  context,
                  title: saisReport != null
                      ? 'SAIS ${hill.saisRegionName}: ${saisReport!.level.label}'
                      : 'SAIS ${hill.saisRegionName}: Off-season',
                  body: saisReport?.summary ??
                      'Daily SAIS avalanche bulletins are published during the Scottish winter season.',
                  color: saisColor,
                  actionUrl: saisReport?.url ?? hill.saisUrl,
                  actionLabel: 'Open SAIS Forecast',
                ),
                child: StatusPill(
                  icon: Icons.warning_amber_rounded,
                  label: saisReport != null
                      ? 'SAIS: ${saisReport!.level.label}'
                      : 'SAIS: Off-season',
                  color: saisColor,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showExplainSheet(
    BuildContext context, {
    required String title,
    required String body,
    required Color color,
    String? actionUrl,
    String? actionLabel,
  }) {
    final colors = Theme.of(context).colorScheme;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      style: AppTheme.displayStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                body,
                style: AppTheme.bodyStyle(
                  fontSize: 13.5,
                  height: 1.45,
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (actionUrl != null && actionLabel != null) ...[
                const SizedBox(height: 14),
                FilledButton.tonalIcon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    ExternalLauncher.openUrl(context, actionUrl);
                  },
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: Text(actionLabel),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
