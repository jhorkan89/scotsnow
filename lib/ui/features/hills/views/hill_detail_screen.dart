import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/data/services/offline_map_pack_service.dart';
import 'package:scotsnow/data/services/preferences_service.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/models/ski_hill.dart';
import 'package:scotsnow/domain/use_cases/send_it_calculator.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/utils/external_launcher.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/atmospheric_glass.dart';
import 'package:scotsnow/ui/core/widgets/postcode_picker_sheet.dart';
import 'package:scotsnow/ui/core/widgets/qa_simulation_banner.dart';
import 'package:scotsnow/ui/core/widgets/resort_logo_avatar.dart';
import 'package:scotsnow/ui/core/widgets/status_badges.dart';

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
                              ? '${hill.category.label} • ${hill.region} • ${hill.baseElevationM}m–${hill.summitElevationM}m (${summary.assessment.distanceMiles} mi)'
                              : '${hill.category.label} • ${hill.region} • ${hill.baseElevationM}m–${hill.summitElevationM}m',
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
                labelColor: colors.primary,
                unselectedLabelColor: colors.onSurfaceVariant,
                indicatorColor: colors.primary,
                dividerColor: colors.outlineVariant,
                tabs: isRealSnow
                    ? const [
                        Tab(text: 'Forecast'),
                        Tab(text: 'Lifts & Map'),
                        Tab(text: 'Cams & Roads'),
                        Tab(text: 'Socials & Alerts'),
                      ]
                    : const [
                        Tab(text: 'Forecast'),
                        Tab(text: 'Venue & Map'),
                        Tab(text: 'Socials & Alerts'),
                      ],
              ),
            ),
            body: Column(
              children: [
                QaSimulationBanner(viewModel: viewModel),
                Expanded(
                  child: TabBarView(
                    children: isRealSnow
                        ? [
                            _ForecastModelsTab(summary: summary),
                            _CoverageTab(
                              summary: summary,
                              viewModel: viewModel,
                            ),
                            _WebcamsRoadsTab(summary: summary),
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
    final route = viewModel.routeEstimateFor(hill.id);
    final origin = viewModel.origin;
    final colors = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        AtmosphericGlassCard(
          glowColor: AppTheme.iceCyan,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: colors.primary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Icon(
                      Icons.directions_outlined,
                      color: colors.primary,
                      size: 17,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Journey & Navigation',
                      style: AppTheme.displayStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                  if (origin != null)
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => showPostcodePickerSheet(context, viewModel),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        child: Text(
                          origin.postcode,
                          style: AppTheme.telemetryStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: colors.primary,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (origin == null)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Set your UK postcode to calculate drive time and distance.',
                        style: AppTheme.bodyStyle(
                          fontSize: 12.5,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () =>
                          showPostcodePickerSheet(context, viewModel),
                      child: const Text('Set Postcode'),
                    ),
                  ],
                )
              else if (route != null)
                Text(
                  'From ${origin.postcode}: ${route.formattedSummary}',
                  style: AppTheme.telemetryStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.1,
                    color: colors.onSurface,
                  ),
                )
              else if (summary.assessment.distanceMiles != null)
                Text(
                  'From ${origin.postcode}: ~${summary.assessment.distanceMiles} mi ~approx',
                  style: AppTheme.telemetryStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.1,
                    color: colors.onSurface,
                  ),
                ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: () => ExternalLauncher.openGoogleMapsNavigation(
                      context,
                      hill.latitude,
                      hill.longitude,
                    ),
                    icon: const Icon(Icons.navigation_outlined, size: 16),
                    label: const Text('Google Maps'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => ExternalLauncher.openWazeNavigation(
                      context,
                      hill.latitude,
                      hill.longitude,
                    ),
                    icon: const Icon(Icons.directions_car_outlined, size: 16),
                    label: const Text('Waze'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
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
                  '${hill.totalLifts} lifts • ${hill.totalRuns} runs total. Live lift scraping arrives in Phase 2.',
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
        if (hill.saisUrl != null || hill.mwisUrl != null) ...[
          AtmosphericGlassCard(
            glowColor: AppTheme.amberWarn,
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Mountain Safety & Avalanche',
                  style: AppTheme.displayStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (hill.saisUrl != null)
                      OutlinedButton.icon(
                        onPressed: () =>
                            ExternalLauncher.openUrl(context, hill.saisUrl!),
                        icon: const Icon(Icons.warning_amber, size: 16),
                        label: Text('SAIS ${hill.saisRegionName}'),
                      ),
                    if (hill.mwisUrl != null)
                      OutlinedButton.icon(
                        onPressed: () =>
                            ExternalLauncher.openUrl(context, hill.mwisUrl!),
                        icon: const Icon(Icons.terrain, size: 16),
                        label: const Text('MWIS Mountain Forecast'),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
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
                    initialCenter: LatLng(hill.latitude, hill.longitude),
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
                          point: LatLng(hill.latitude, hill.longitude),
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
    final freezeRatio = (freezeM == null || hill.verticalDropM <= 0)
        ? 0.5
        : ((freezeM - hill.baseElevationM) / hill.verticalDropM)
            .clamp(0.0, 1.0);
    final freezeLabel = freezeM != null ? '${freezeM.round()}m' : '--';
    final depthLabel = fc.modelSnowDepthCm != null
        ? '${fc.modelSnowDepthCm!.toStringAsFixed(0)} cm'
        : '--';
    final outlook = SendItCalculator.bestDayOutlook(
      hill: hill,
      forecast: fc,
      coverage: summary.coverage,
      liveAssessment: summary.assessment,
    );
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
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Best Weather Day',
                        style: AppTheme.displayStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    StatusPill(
                      label: 'Weather Outlook Only',
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  outlook.bannerSummary,
                  style: AppTheme.telemetryStyle(
                    fontSize: 13,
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
                'Base vs Summit Right Now',
                style: AppTheme.displayStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _ElevationBox(
                        title: 'Base (${hill.baseElevationM}m)',
                        snapshot: fc.baseCurrent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ElevationBox(
                        title: 'Summit (${hill.summitElevationM}m)',
                        snapshot: fc.summitCurrent,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Freezing Level: $freezeLabel  '
                  '(Est. model snow depth: $depthLabel — not measured)',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                if (hill.category.isRealSnow) ...[
                  const SizedBox(height: 4),
                  Builder(
                    builder: (context) {
                      final snowLine = fc.snowLineForHill(hill);
                      final lineText = snowLine.estSnowLineM != null
                          ? 'Est. Snow Line ~${snowLine.estSnowLineM} m • ${snowLine.band.label}'
                          : 'Est. Snow Line -- • ${snowLine.band.label}';
                      return Text(
                        lineText,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: StatusPill.forSnowLineBand(snowLine.band),
                        ),
                      );
                    },
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  'Est. Wind Disruption: ${summary.assessment.windRisk.label} — verify with official lift report',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: StatusPill.forWindRisk(summary.assessment.windRisk),
                  ),
                ),
                const SizedBox(height: 8),
                AnimatedTelemetryBar(
                  fraction: freezeRatio,
                  color: (freezeM != null && freezeM <= hill.baseElevationM)
                      ? AppTheme.iceCyan
                      : AppTheme.amberWarn,
                  height: 8,
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Base ${hill.baseElevationM}m',
                        style: const TextStyle(fontSize: 11)),
                    Text('Summit ${hill.summitElevationM}m',
                        style: const TextStyle(fontSize: 11)),
                  ],
                ),
                const Divider(height: 20),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Est. Summit Visibility',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${visibilityTier.label} — ${visibilityTier.description}',
                            style: TextStyle(
                              fontSize: 12,
                              color: visColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (hill.category != HillCategory.drySlopes)
                      TextButton(
                        onPressed: () {
                          DefaultTabController.maybeOf(context)?.animateTo(2);
                        },
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 32),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('Webcams', style: TextStyle(fontSize: 12)),
                      ),
                    TextButton(
                      onPressed: () => ExternalLauncher.openUrl(
                        context,
                        hill.mwisUrl ?? 'https://www.mwis.org.uk/forecasts/scottish',
                      ),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text('MWIS', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ],
            ),
        ),
        if (hill.category.isRealSnow) ...[
          const SizedBox(height: 14),
          _Past7dTrendCard(trend: fc.recentSnowTrend),
        ],
        const SizedBox(height: 14),
        AtmosphericGlassCard(
          glowColor: StatusPill.forSnowAgreement(fc.agreement7d),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '7-Day Multi-Model Snowfall (cm)',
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
                ],
              ),
                const SizedBox(height: 10),
                const Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    _LegendDot(color: AppTheme.iceCyan, label: 'UK Met Office'),
                    _LegendDot(color: AppTheme.powderViolet, label: 'ECMWF'),
                    _LegendDot(color: AppTheme.emeraldOpen, label: 'NOAA GFS'),
                  ],
                ),
                const SizedBox(height: 12),
                ...fc.models.map(
                  (m) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(m.modelLabel,
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text(
                          '24h: ${m.next24hCm.toStringAsFixed(1)}cm  •  '
                          '72h: ${m.next72hCm.toStringAsFixed(1)}cm  •  '
                          '7d: ${m.next7dCm.toStringAsFixed(1)}cm',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 20),
                ...fc.daily.map((day) => _DailyModelBarRow(day: day, hill: hill)),
              ],
            ),
        ),
      ],
    );
  }
}

class _WebcamsRoadsTab extends StatefulWidget {
  const _WebcamsRoadsTab({required this.summary});

  final HillSummaryItem summary;

  @override
  State<_WebcamsRoadsTab> createState() => _WebcamsRoadsTabState();
}

class _WebcamsRoadsTabState extends State<_WebcamsRoadsTab> {
  int _refreshNonce = DateTime.now().millisecondsSinceEpoch;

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
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.tonalIcon(
          onPressed: () => ExternalLauncher.openUrl(context, cam.pageUrl),
          icon: const Icon(Icons.open_in_new, size: 16),
          label: const Text('Open Live Cam'),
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
                  onPressed: () => ExternalLauncher.openUrl(
                    context,
                    hill.roadAccess.trafficUrl,
                  ),
                  icon: const Icon(Icons.traffic, size: 16),
                  label: const Text('Check Live Road & Gate Feed'),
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
            if (hasStillCam)
              TextButton.icon(
                onPressed: () => setState(
                  () => _refreshNonce = DateTime.now().millisecondsSinceEpoch,
                ),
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
                onPressed: () => ExternalLauncher.openUrl(
                  context,
                  'https://www.cairngormmountain.co.uk/live-webcams/',
                ),
                icon: const Icon(Icons.live_tv, size: 16),
                label: const Text('Watch Live Feed'),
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
          ...hill.webcams.map(
            (cam) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                clipBehavior: Clip.antiAlias,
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
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      trailing: cam.imageUrl != null
                          ? TextButton(
                              onPressed: () =>
                                  ExternalLauncher.openUrl(context, cam.pageUrl),
                              child: const Text('Live Page'),
                            )
                          : null,
                    ),
                    if (cam.imageUrl == null)
                      _buildOpenCamRow(context, cam)
                    else
                      Image.network(
                        _cacheBustedUrl(cam.imageUrl!),
                        headers: const {
                          'User-Agent':
                              'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
                        },
                        fit: BoxFit.cover,
                        frameBuilder:
                            (context, child, frame, wasSynchronouslyLoaded) {
                          if (wasSynchronouslyLoaded || frame != null) {
                            return AspectRatio(
                              aspectRatio: 16 / 9,
                              child: child,
                            );
                          }
                          return AspectRatio(
                            aspectRatio: 16 / 9,
                            child: Container(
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
                            ),
                          );
                        },
                        errorBuilder: (context, _, _) =>
                            _buildOpenCamRow(context, cam),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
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
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Live Socials & Club Updates',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                const SizedBox(height: 6),
                Text(
                  hill.instagramUrl != null
                      ? 'Opens directly in your Custom Tab / social apps so you see real-time lift and tow posts.'
                      : 'This volunteer club posts updates via Facebook & their website (no official Instagram account).',
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      onPressed: () =>
                          ExternalLauncher.openUrl(context, hill.facebookUrl),
                      icon: const Icon(Icons.facebook, size: 18),
                      label: const Text('Facebook'),
                    ),
                    if (hill.instagramUrl != null)
                      OutlinedButton.icon(
                        onPressed: () => ExternalLauncher.openUrl(
                          context,
                          hill.instagramUrl!,
                        ),
                        icon: const Icon(Icons.camera_alt_outlined, size: 18),
                        label: Text(
                          igHandle != null ? 'Instagram ($igHandle)' : 'Instagram',
                        ),
                      ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          ExternalLauncher.openUrl(context, hill.websiteUrl),
                      icon: const Icon(Icons.public, size: 18),
                      label: const Text('Website'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Mountain & Powder Push Alerts',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    StatusPill(
                      label: 'Active On-Device',
                      color: AppTheme.emeraldOpen,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'Checks Open-Meteo in the background (06:00–21:00 UK) and fires Android notifications — no quiet-hours spam. Connects to Firebase FCM topics in Phase 2.',
                  style: TextStyle(fontSize: 12),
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
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Snow Gate / Road Watch'),
                  subtitle: const Text('Queued for Phase 2 DATEX II road scrapers'),
                  value: alerts.snowGate,
                  onChanged: (v) => viewModel.updateHillAlerts(
                    hill.id,
                    alerts.copyWith(snowGate: v),
                  ),
                ),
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
                  label: const Text('Send Test Alert'),
                ),
              ],
            ),
          ),
        ),
      ],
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

class _ElevationBox extends StatelessWidget {
  const _ElevationBox({required this.title, required this.snapshot});

  final String title;
  final ElevationWeatherSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            snapshot.tempC != null
                ? '${snapshot.tempC!.toStringAsFixed(1)}°C'
                : '--',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            snapshot.feelsLikeC != null
                ? 'Feels ${snapshot.feelsLikeC!.round()}°C'
                : 'Feels --',
            style: TextStyle(
              fontSize: 11,
              color: colors.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Wind ${snapshot.windMph?.round() ?? '--'} mph (Gust ${snapshot.gustMph?.round() ?? '--'})',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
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
          const SizedBox(height: 4),
          Text(
            'Model estimate from past 7d forecasts — check resort report for actual piste cover.',
            style: AppTheme.bodyStyle(
              fontSize: 11,
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.65),
            ),
          ),
        ],
      ),
    );
  }
}

class _DailyModelBarRow extends StatelessWidget {
  const _DailyModelBarRow({required this.day, required this.hill});

  final DailyMountainSummary day;
  final SkiHill hill;

  @override
  Widget build(BuildContext context) {
    final maxSnow = math.max(
      10.0,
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
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
          Expanded(
            child: Column(
              children: [
                _MiniBar(
                    value: day.ukmoSnowCm, max: maxSnow, color: AppTheme.iceCyan),
                const SizedBox(height: 2),
                _MiniBar(
                    value: day.ecmwfSnowCm,
                    max: maxSnow,
                    color: AppTheme.powderViolet),
                const SizedBox(height: 2),
                _MiniBar(
                    value: day.gfsSnowCm,
                    max: maxSnow,
                    color: AppTheme.emeraldOpen),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 96,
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
                  style: const TextStyle(
                    fontSize: 11,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                if (daySnowLine != null)
                  Text(
                    daySnowLine.band.shortLabel,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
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

class _MiniBar extends StatelessWidget {
  const _MiniBar({required this.value, required this.max, required this.color});

  final double value;
  final double max;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final frac = (value / max).clamp(0.0, 1.0);
    return Align(
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: frac == 0 ? 0.02 : frac,
        child: Container(
          height: 5,
          decoration: BoxDecoration(
            color: value == 0 ? color.withValues(alpha: 0.2) : color,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      ),
    );
  }
}
