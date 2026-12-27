import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/core/platform/platform_env.dart';
import 'package:scotsnow/data/catalog/resort_inventory_catalog.dart';
import 'package:scotsnow/data/services/lift_status_service.dart';
import 'package:scotsnow/data/services/met_office_warnings_service.dart';
import 'package:scotsnow/data/services/offline_map_pack_service.dart';
import 'package:scotsnow/data/services/preferences_service.dart';
import 'package:scotsnow/data/services/sais_service.dart';
import 'package:scotsnow/data/services/web_proxy_helper.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/models/ski_hill.dart';
import 'package:scotsnow/domain/use_cases/custom_alert_evaluator.dart';
import 'package:scotsnow/domain/use_cases/scottish_intelligence.dart';
import 'package:scotsnow/domain/use_cases/send_it_calculator.dart';
import 'package:scotsnow/domain/use_cases/wind_direction_helper.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/utils/external_launcher.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/atmospheric_glass.dart';
import 'package:scotsnow/ui/core/widgets/instrument_panel.dart';
import 'package:scotsnow/ui/core/widgets/qa_simulation_banner.dart';
import 'package:scotsnow/ui/core/widgets/resort_logo_avatar.dart';
import 'package:scotsnow/ui/core/widgets/scaled_snow_bars.dart';
import 'package:scotsnow/ui/core/widgets/status_badges.dart';
import 'package:scotsnow/ui/core/widgets/wind_direction_badge.dart';
import 'package:scotsnow/ui/features/hills/widgets/hourly_trend_chart.dart';
import 'package:scotsnow/ui/features/hills/widgets/mountain_elevation_profile.dart';
import 'package:scotsnow/ui/features/hills/widgets/webcam_compare_view.dart';
import 'package:scotsnow/ui/features/maps/snow_3d_map_view.dart';

enum LiftDotState { open, windHold, closed, verifyOfficial, unknown }

/// Detailed 4-tab view for a single ski hill:
/// 1. Forecast  2. Lifts & Map  3. Cams & Roads  4. Alerts & Links
class HillDetailScreen extends StatelessWidget {
  const HillDetailScreen({
    super.key,
    required this.hillId,
    required this.viewModel,
  });

  final String hillId;
  final AppStateViewModel viewModel;

  /// Resolves the indicator dot state for a static lift row.
  /// Solid green is only shown when per-lift data confirms open OR 100% of
  /// resort lifts are open. Partial-open days with total-only counts render
  /// muted amber (`verifyOfficial`).
  static LiftDotState resolveLiftDotState({
    required String liftName,
    required ResortLiftStatus? live,
  }) {
    if (live == null) return LiftDotState.unknown;
    final perLift = live.liftStatuses[liftName];
    if (perLift != null) {
      final lower = perLift.toLowerCase();
      if (lower.contains('open')) return LiftDotState.open;
      if (lower.contains('hold')) return LiftDotState.windHold;
      return LiftDotState.closed;
    }
    if (live.isClosed || live.liftsOpen <= 0) return LiftDotState.closed;
    if (live.liftsTotal > 0 && live.liftsOpen >= live.liftsTotal) {
      return LiftDotState.open;
    }
    return LiftDotState.verifyOfficial;
  }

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
                Expanded(
                  child: TabBarView(
                    children: isRealSnow
                        ? [
                            _ForecastModelsTab(
                              summary: summary,
                              saisReport: viewModel.saisReportFor(hill),
                              viewModel: viewModel,
                            ),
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
                            _ForecastModelsTab(
                              summary: summary,
                              saisReport: null,
                              viewModel: viewModel,
                            ),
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

class _CoverageTab extends StatefulWidget {
  const _CoverageTab({
    required this.summary,
    required this.viewModel,
  });

  final HillSummaryItem summary;
  final AppStateViewModel viewModel;

  @override
  State<_CoverageTab> createState() => _CoverageTabState();
}

class _CoverageTabState extends State<_CoverageTab> {
  bool _showPisteLayer = true;
  bool _show3DMap = false;
  bool _openLiftsOnly = false;

  Widget _liftTypeSvg(LiftType type, Color color) {
    return SvgPicture.asset(
      type.svgAssetPath,
      width: 18,
      height: 18,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }

  void _openFullscreenMap(BuildContext context, SkiHill hill) {
    var showPistes = _showPisteLayer;
    showDialog<void>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return Dialog.fullscreen(
            backgroundColor: AppTheme.abyssBg,
            child: SafeArea(
              child: Stack(
                children: [
                  FlutterMap(
                    options: MapOptions(
                      initialCenter: LatLng(hill.mapCenterLat, hill.mapCenterLon),
                      initialZoom: hill.mapPreviewZoom + 0.5,
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'uk.co.scotsnow.app',
                        tileProvider:
                            OfflineMapPackService.createCachedTileProvider(),
                      ),
                      if (showPistes)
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
                  Positioned(
                    top: 12,
                    left: 12,
                    right: 12,
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.abyssBg.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(
                              AppTheme.controlRadius,
                            ),
                            border: Border.all(color: AppTheme.darkBorderSubtle),
                          ),
                          child: Text(
                            hill.name,
                            style: AppTheme.displayStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const Spacer(),
                        InstrumentActionButton(
                          label: showPistes ? 'Pistes On' : 'Pistes Off',
                          icon: Icons.layers_outlined,
                          onPressed: () =>
                              setDialogState(() => showPistes = !showPistes),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          style: IconButton.styleFrom(
                            backgroundColor:
                                AppTheme.abyssBg.withValues(alpha: 0.85),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppTheme.controlRadius,
                              ),
                            ),
                          ),
                          onPressed: () => Navigator.of(ctx).pop(),
                          icon: const Icon(Icons.close, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hill = widget.summary.hill;
    final cov = widget.summary.coverage;
    final live = widget.viewModel.liveLiftStatusFor(hill.id);
    final inventory = ResortInventoryCatalog.forHill(hill.id);
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border =
        isDark ? AppTheme.darkBorderSubtle : AppTheme.lightBorderSubtle;

    final int liftsOpen = live?.liftsOpen ?? cov.liftsOpen;
    final int liftsTotal = live?.liftsTotal ?? hill.totalLifts;
    final int runsOpen = live?.runsOpen ?? cov.runsOpen;
    final int runsTotal = hill.totalRuns;
    final bool hasLive = live != null || cov.hasLiveLiftData;
    final String statusLabel = live != null
        ? live.status
        : (cov.hasLiveLiftData ? cov.operationStatus.label : 'Check Report');
    final Color statusColor = live != null
        ? (live.isClosed ? AppTheme.crimsonAlert : AppTheme.emeraldOpen)
        : StatusPill.forLiftStatus(cov.operationStatus);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        InstrumentHairlineStrip(
          cells: [
            InstrumentStripCell(
              label: 'LIFTS',
              value: hasLive ? '$liftsOpen / $liftsTotal Open' : '-- / $liftsTotal',
            ),
            InstrumentStripCell(
              label: 'PISTES',
              value: hasLive ? '$runsOpen / $runsTotal Open' : '-- / $runsTotal',
            ),
            InstrumentStripCell(
              label: 'STATUS',
              value: statusLabel,
              dotColor: statusColor,
              valueColor: statusColor,
              subtitle: hasLive ? 'Live feed' : 'Static inventory',
            ),
          ],
        ),
        if (live != null && live.effectiveOpsNote.isNotEmpty) ...[
          const SizedBox(height: 10),
          _OpsNoteBanner(live: live, isDark: isDark),
        ],
        const SizedBox(height: 12),

        // Interactive Trail Map Card
        Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
            border: Border.all(color: border, width: 1),
            boxShadow: AppTheme.cardShadows(isDark),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (hill.category == HillCategory.scottishBig5) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 170,
                        child: InstrumentSegmentedBar<bool>(
                          dense: true,
                          segments: const [
                            InstrumentSegment(value: false, label: '2D Piste'),
                            InstrumentSegment(value: true, label: '3D Snow'),
                          ],
                          selected: _show3DMap,
                          onSelected: (v) => setState(() => _show3DMap = v),
                        ),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () {
                          if (_show3DMap) {
                            showFullscreenSnow3DMap(
                              context,
                              viewModel: widget.viewModel,
                              initialHillId: hill.id,
                            );
                          } else {
                            _openFullscreenMap(context, hill);
                          }
                        },
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 30),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: const Icon(Icons.fullscreen_rounded, size: 16),
                        label: const Text(
                          'Fullscreen',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, thickness: 1, color: border),
              ],
              if (_show3DMap && hill.category == HillCategory.scottishBig5)
                SizedBox(
                  height: 270,
                  child: Snow3DMapView(
                    viewModel: widget.viewModel,
                    initialHillId: hill.id,
                    isFullscreen: false,
                  ),
                )
              else
                SizedBox(
                  height: 230,
                  child: Stack(
                    children: [
                      FlutterMap(
                        key: ValueKey('map_${hill.id}_$_showPisteLayer'),
                        options: MapOptions(
                          initialCenter:
                              LatLng(hill.mapCenterLat, hill.mapCenterLon),
                          initialZoom: hill.mapPreviewZoom,
                        ),
                        children: [
                          TileLayer(
                            urlTemplate:
                                'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            userAgentPackageName: 'uk.co.scotsnow.app',
                            tileProvider:
                                OfflineMapPackService.createCachedTileProvider(),
                          ),
                          if (_showPisteLayer)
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
                                point: LatLng(
                                  hill.mapCenterLat,
                                  hill.mapCenterLon,
                                ),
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
                      Positioned(
                        top: 10,
                        right: 10,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _MapOverlayButton(
                              icon: Icons.layers_outlined,
                              label: 'Layers',
                              active: _showPisteLayer,
                              onTap: () => setState(
                                () => _showPisteLayer = !_showPisteLayer,
                              ),
                            ),
                            if (hill.category != HillCategory.scottishBig5) ...[
                              const SizedBox(width: 6),
                              _MapOverlayButton(
                                icon: Icons.fullscreen_rounded,
                                label: 'Fullscreen',
                                onTap: () => _openFullscreenMap(context, hill),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              Divider(height: 1, thickness: 1, color: border),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        kIsWeb
                            ? 'OpenSnowMap Trail Preview'
                            : 'OpenSnowMap Trail Preview (Cached Offline)',
                        style: AppTheme.bodyStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () =>
                          ExternalLauncher.openUrl(context, hill.pisteMapUrl),
                      child: Text(
                        'Official Piste Map ↗',
                        style: AppTheme.bodyStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: colors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        if (inventory != null) ...[
          // Lifts Inventory Card
          AtmosphericGlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Lifts & Tows (${inventory.lifts.length})',
                          style: AppTheme.displayStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppTheme.alpineSurfaceHigh
                              : AppTheme.glacialSurfaceHigh,
                          borderRadius: BorderRadius.circular(
                            AppTheme.controlRadius,
                          ),
                          border: Border.all(color: border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _LiftFilterPill(
                              label: 'All',
                              selected: !_openLiftsOnly,
                              onTap: () =>
                                  setState(() => _openLiftsOnly = false),
                            ),
                            _LiftFilterPill(
                              label: 'Open',
                              selected: _openLiftsOnly,
                              onTap: () =>
                                  setState(() => _openLiftsOnly = true),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: () => ExternalLauncher.openUrl(
                          context,
                          hill.snowReportUrl,
                        ),
                        child: Text(
                          'Verify ↗',
                          style: AppTheme.bodyStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: colors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, thickness: 1, color: border),
                if (live != null &&
                    live.liftsOpen > 0 &&
                    live.liftsOpen < live.liftsTotal &&
                    live.liftStatuses.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    color: AppTheme.amberSemantic(isDark).withValues(alpha: 0.1),
                    child: Text(
                      '$liftsOpen of $liftsTotal lifts reported open — verify individual lifts in Official Report',
                      style: AppTheme.bodyStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.amberSemantic(isDark),
                      ),
                    ),
                  ),
                Builder(
                  builder: (context) {
                    final displayedLifts = _openLiftsOnly
                        ? inventory.lifts
                            .where(
                              (l) =>
                                  HillDetailScreen.resolveLiftDotState(
                                    liftName: l.name,
                                    live: live,
                                  ) ==
                                  LiftDotState.open,
                            )
                            .toList()
                        : inventory.lifts;
                    if (displayedLifts.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          'No individual lifts confirmed open — tap Verify ↗ for the official report.',
                          style: AppTheme.bodyStyle(
                            fontSize: 12,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      );
                    }
                    return Column(
                      children: [
                        for (var i = 0; i < displayedLifts.length; i++) ...[
                          if (i > 0)
                            Divider(height: 1, thickness: 1, color: border),
                          Builder(
                            builder: (context) {
                              final lift = displayedLifts[i];
                              final dotState =
                                  HillDetailScreen.resolveLiftDotState(
                                liftName: lift.name,
                                live: live,
                              );
                              final Color dotColor = switch (dotState) {
                                LiftDotState.open => AppTheme.emeraldOpen,
                                LiftDotState.windHold =>
                                  AppTheme.amberSemantic(isDark),
                                LiftDotState.closed => AppTheme.crimsonAlert,
                                LiftDotState.verifyOfficial => AppTheme
                                    .amberSemantic(isDark)
                                    .withValues(alpha: 0.72),
                                LiftDotState.unknown => colors.onSurfaceVariant
                                    .withValues(alpha: 0.45),
                              };
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    _liftTypeSvg(
                                      lift.type,
                                      colors.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            lift.name,
                                            style: AppTheme.bodyStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          Text(
                                            '${lift.type.label} • ${lift.elevationRange}',
                                            style: AppTheme.telemetryStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w500,
                                              color: colors.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: dotColor,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Runs & Pistes Difficulty Breakdown
          AtmosphericGlassCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Runs & Pistes Breakdown (${inventory.runs.total} total)',
                  style: AppTheme.displayStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _RunDifficultyCell(
                      label: 'Green',
                      count: inventory.runs.green,
                      color: AppTheme.emeraldOpen,
                    ),
                    const SizedBox(width: 8),
                    _RunDifficultyCell(
                      label: 'Blue',
                      count: inventory.runs.blue,
                      color: const Color(0xFF0284C7),
                    ),
                    const SizedBox(width: 8),
                    _RunDifficultyCell(
                      label: 'Red',
                      count: inventory.runs.red,
                      color: AppTheme.crimsonAlert,
                    ),
                    const SizedBox(width: 8),
                    _RunDifficultyCell(
                      label: 'Black',
                      count: inventory.runs.black,
                      color: const Color(0xFF0B1117),
                      dotBorderColor: isDark
                          ? Colors.white.withValues(alpha: 0.85)
                          : const Color(0xFF94A3B8),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: InstrumentActionButton(
                    label: 'Verify Official Report ↗',
                    primary: true,
                    onPressed: () =>
                        ExternalLauncher.openUrl(context, hill.snowReportUrl),
                  ),
                ),
              ],
            ),
          ),
        ] else ...[
          AtmosphericGlassCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${hill.totalLifts} lifts • ${hill.totalRuns} runs total.',
                  style: AppTheme.bodyStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: InstrumentActionButton(
                    label: 'Verify Official Report ↗',
                    primary: true,
                    onPressed: () =>
                        ExternalLauncher.openUrl(context, hill.snowReportUrl),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        _FreshnessCaption(
          sourceLabel: 'Resort / Open-Meteo',
          updatedAt: live?.fetchedAt ?? widget.summary.forecast?.fetchedAt,
        ),
      ],
    );
  }
}

class _MapOverlayButton extends StatelessWidget {
  const _MapOverlayButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.abyssBg.withValues(alpha: 0.84),
      borderRadius: BorderRadius.circular(AppTheme.controlRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.controlRadius),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTheme.controlRadius),
            border: Border.all(
              color: active ? AppTheme.iceCyan : AppTheme.darkBorderSubtle,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color: active ? AppTheme.iceCyan : Colors.white,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: AppTheme.bodyStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: active ? AppTheme.iceCyan : Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RunDifficultyCell extends StatelessWidget {
  const _RunDifficultyCell({
    required this.label,
    required this.count,
    required this.color,
    this.dotBorderColor,
  });

  final String label;
  final int count;
  final Color color;
  final Color? dotBorderColor;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: isDark
              ? AppTheme.alpineSurfaceHigh
              : AppTheme.glacialSurfaceHigh,
          borderRadius: BorderRadius.circular(AppTheme.controlRadius),
          border: Border.all(
            color: isDark
                ? AppTheme.darkBorderSubtle
                : AppTheme.lightBorderSubtle,
          ),
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: dotBorderColor != null
                        ? Border.all(color: dotBorderColor!, width: 1.5)
                        : null,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: AppTheme.bodyStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '$count',
              style: AppTheme.telemetryStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ForecastModelsTab extends StatelessWidget {
  const _ForecastModelsTab({
    required this.summary,
    required this.saisReport,
    required this.viewModel,
  });

  final HillSummaryItem summary;
  final SaisReport? saisReport;
  final AppStateViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final hill = summary.hill;
    final fc = summary.forecast;
    final colors = Theme.of(context).colorScheme;

    if (fc == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('No forecast cached yet. Pull to refresh when online.'),
        ),
      );
    }

    final live = viewModel.liveLiftStatusFor(hill.id);
    final hasOpenPistes =
        summary.coverage.runsOpen > 0 || (live?.runsOpen ?? 0) > 0;
    final freezeM = fc.currentFreezingLevelM;
    final outlook = SendItCalculator.bestDayOutlook(
      hill: hill,
      forecast: fc,
      coverage: summary.coverage,
      liveAssessment: summary.assessment,
    );
    final snowLine =
        hill.category.isRealSnow ? fc.snowLineForHill(hill) : null;
    final surface = hill.category.isRealSnow
        ? ScottishIntelligence.evaluateSurface(
            hill: hill,
            forecast: fc,
            hasOpenPistes: hasOpenPistes,
          )
        : null;
    final light = hill.category.isRealSnow
        ? ScottishIntelligence.evaluateLight(hill: hill, forecast: fc)
        : null;

    final slopesSnow = fc.modelSnowDepthCm ?? 0.0;
    final minSnow = fc.baseSnowDepthCm ?? (slopesSnow * 0.4).clamp(0.0, slopesSnow);
    final maxSnow = fc.summitSnowDepthCm ?? slopesSnow;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
      children: [
        if (hill.category.isRealSnow && surface != null && light != null) ...[
          _buildConditionsStrip(context, hill, surface, light),
          const SizedBox(height: 12),
        ],
        if (live != null && live.effectiveOpsNote.isNotEmpty) ...[
          _OpsNoteBanner(
            live: live,
            isDark: Theme.of(context).brightness == Brightness.dark,
          ),
          const SizedBox(height: 12),
        ],
        if (outlook != null) ...[
          _BestDayCard(
            outlook: outlook,
            onTap: () {
              viewModel.openTripPlannerForDate(outlook.date);
              context.go('/hills?tab=2');
            },
          ),
          const SizedBox(height: 12),
        ],
        AtmosphericGlassCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Elevation Profile',
                style: AppTheme.displayStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15.5,
                ),
              ),
              const SizedBox(height: 10),
              MountainElevationProfile(
                hill: hill,
                baseSnap: fc.baseCurrent,
                midSnap: fc.midCurrent,
                summitSnap: fc.summitCurrent,
                freezingLevelM: freezeM,
                snowLine: snowLine,
              ),
              const Divider(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      hill.category.isRealSnow
                          ? 'Slopes ${slopesSnow.toStringAsFixed(1)} cm • Range ${minSnow.toStringAsFixed(0)}–${maxSnow.toStringAsFixed(0)} cm'
                          : 'Dry Slope • Gust ${(fc.midCurrent?.gustMph ?? fc.summitCurrent.gustMph)?.round() ?? '--'} mph',
                      style: AppTheme.telemetryStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: colors.onSurfaceVariant,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (hill.category != HillCategory.drySlopes)
                    TextButton(
                      onPressed: () {
                        DefaultTabController.maybeOf(context)?.animateTo(2);
                      },
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 28),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text('Webcams', style: TextStyle(fontSize: 12)),
                    ),
                  TextButton(
                    onPressed: () => ExternalLauncher.openUrl(
                      context,
                      hill.mwisUrl ??
                          'https://www.mwis.org.uk/forecasts/scottish',
                    ),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('MWIS', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (fc.next24Hours.isNotEmpty) ...[
          const SizedBox(height: 12),
          HourlyTrendChartCard(
            hours: fc.next24Hours,
            hours7d: fc.next7dHourly,
            hill: hill,
            forecast: fc,
          ),
        ],
        if (hill.category.isRealSnow) ...[
          const SizedBox(height: 12),
          _RecentSnowpackCard(
            forecast: fc,
            hill: hill,
            hasOpenPistes: hasOpenPistes,
          ),
        ],
        const SizedBox(height: 12),
        _SevenDaySnowCard(forecast: fc, hill: hill),
        const SizedBox(height: 10),
        _FreshnessCaption(
          sourceLabel: 'Resort / Open-Meteo',
          updatedAt: live?.fetchedAt ?? fc.fetchedAt,
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            'Forecasts combine Open-Meteo UKMO, ECMWF & GFS models. Always verify official resort lift & snow-gate reports before travel.',
            textAlign: TextAlign.center,
            style: AppTheme.bodyStyle(
              fontSize: 11,
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildConditionsStrip(
    BuildContext context,
    SkiHill hill,
    ScottishSurfaceAssessment surface,
    MountainLightAssessment light,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor = switch (surface.type) {
      ScottishSurfaceType.coldPow => AppTheme.iceCyan,
      ScottishSurfaceType.windPackedChalk => AppTheme.frostSlate,
      ScottishSurfaceType.wetCement => AppTheme.amberWarn,
      ScottishSurfaceType.springCorn => AppTheme.emeraldOpen,
      ScottishSurfaceType.bulletproofIce => AppTheme.crimsonAlert,
      ScottishSurfaceType.thinPatchy => AppTheme.amberSemantic(isDark),
      ScottishSurfaceType.unknown => AppTheme.stormSlate,
    };

    final lightColor = light.isCloudInversion
        ? AppTheme.powderViolet
        : switch (light.state) {
            MountainLightState.bluebird => AppTheme.emeraldOpen,
            MountainLightState.brightBroken => AppTheme.iceCyan,
            MountainLightState.flatLight => AppTheme.stormSlate,
            MountainLightState.clagWhiteout => AppTheme.amberWarn,
          };

    final saisLevel = saisReport?.level;
    final saisColor = switch (saisLevel) {
      SaisHazardLevel.low => AppTheme.emeraldOpen,
      SaisHazardLevel.moderate => AppTheme.amberWarn,
      SaisHazardLevel.considerable => const Color(0xFFF97316),
      SaisHazardLevel.high || SaisHazardLevel.veryHigh => AppTheme.crimsonAlert,
      SaisHazardLevel.checkBulletin => AppTheme.amberSemantic(isDark),
      SaisHazardLevel.offSeason || null => AppTheme.stormSlate,
    };

    return InstrumentHairlineStrip(
      cells: [
        InstrumentStripCell(
          label: 'SNOW',
          value: surface.type.label,
          dotColor: surfaceColor,
          onTap: () => _ScottishIntelligenceStrip.showExplainSheet(
            context,
            title: surface.type.label,
            body: '${surface.gearCallout}\n${surface.reason}',
            color: surfaceColor,
          ),
        ),
        InstrumentStripCell(
          label: 'LIGHT',
          value: light.displayLabel,
          dotColor: lightColor,
          onTap: () => _ScottishIntelligenceStrip.showExplainSheet(
            context,
            title: light.displayLabel,
            body: light.reason,
            color: lightColor,
          ),
        ),
        InstrumentStripCell(
          label: 'SAIS',
          value: saisReport != null
              ? saisReport!.level.label
              : (hill.saisRegionName != null
                  ? SaisService.fallbackLevel().label
                  : 'N/A'),
          dotColor: saisColor,
          onTap: hill.saisRegionName == null
              ? null
              : () => _ScottishIntelligenceStrip.showExplainSheet(
                    context,
                    title: saisReport != null
                        ? 'SAIS ${hill.saisRegionName}: ${saisReport!.level.label}'
                        : 'SAIS ${hill.saisRegionName}: ${SaisService.fallbackLevel().label}',
                    body: saisReport?.summary ??
                        (SaisService.isWinterSeason()
                            ? 'Live SAIS avalanche bulletin could not be loaded — tap below to open the official SAIS forecast.'
                            : 'Daily SAIS avalanche bulletins are published during the Scottish winter season.'),
                    color: saisColor,
                    actionUrl: saisReport?.url ?? hill.saisUrl,
                    actionLabel: 'Open SAIS Forecast',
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
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              AlpinePillBadge(
                label: fc.agreement7d.label,
                color: StatusPill.forSnowAgreement(fc.agreement7d),
                showDot: true,
                compact: true,
              ),
              if (HillForecast.hasWindScourRisk(
                snowCm: fc.consensus7dSnowCm,
                gustMph: fc.daily
                    .map((d) => d.slopesMaxGustMph ?? 0.0)
                    .fold<double>(0.0, math.max),
              ))
                AlpinePillBadge(
                  label: 'Wind-Scour Risk (≥35 mph)',
                  color: AppTheme.amberSemantic(
                    Theme.of(context).brightness == Brightness.dark,
                  ),
                  icon: Icons.air_rounded,
                  compact: true,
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
          Builder(
            builder: (context) {
              final now = DateTime.now();
              final todayStart = DateTime(now.year, now.month, now.day);
              final activeDaily = fc.daily
                  .where((d) => !d.date.isBefore(todayStart))
                  .take(7)
                  .toList();
              final peakCm = activeDaily.fold<double>(
                0.0,
                (prev, d) => math.max(
                  prev,
                  math.max(
                    d.averageSnowCm,
                    math.max(d.ukmoSnowCm, math.max(d.ecmwfSnowCm, d.gfsSnowCm)),
                  ),
                ),
              );
              final scale = SnowScaleSpec.compute(
                peakCm,
                minCeiling: 10.0,
                step: 5.0,
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...activeDaily.map(
                    (day) => _DailyModelBarRow(
                      day: day,
                      hill: widget.hill,
                      showModelSplit: _showModelSplit,
                      scale: scale,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 56, right: 102, top: 2),
                    child: ScaleTickAxisRow(scale: scale),
                  ),
                ],
              );
            },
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
  final Set<String> _loadedCamKeys = {};
  final Set<String> _erroredCamKeys = {};
  bool _compareAll = false;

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

    final inTest = isFlutterTestEnv;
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
            headers: kIsWeb ? null : _webcamHeaders,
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
        NetworkImage(
          _cacheBustedUrl(cam.imageUrl!),
          headers: kIsWeb ? null : _webcamHeaders,
        ),
      );
    }
    setState(() {
      _refreshNonce = DateTime.now().millisecondsSinceEpoch;
      _loadedCamKeys.clear();
      _erroredCamKeys.clear();
    });
    _loadAndCacheAllWebcams();
  }

  String _cacheBustedUrl(String rawUrl) {
    final uri = Uri.parse(rawUrl);
    final busted = uri.replace(
      queryParameters: {
        ...uri.queryParameters,
        't': '$_refreshNonce',
      },
    ).toString();
    return WebProxyHelper.resolveUrl(busted);
  }

  Widget _buildOpenCamRow(BuildContext context, WebcamFeed cam) {
    final offline = widget.viewModel.isOffline;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      child: Align(
        alignment: Alignment.centerLeft,
        child: InstrumentActionButton(
          icon: offline ? Icons.signal_wifi_off_rounded : Icons.open_in_new,
          label: offline
              ? 'Requires signal'
              : 'Watch ${cam.title} ↗',
          onPressed: offline
              ? null
              : () => ExternalLauncher.openUrl(context, cam.pageUrl),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hill = widget.summary.hill;
    final cov = widget.summary.coverage;
    final hasStillCam = hill.webcams.any((c) => c.imageUrl != null);
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border =
        isDark ? AppTheme.darkBorderSubtle : AppTheme.lightBorderSubtle;
    final trunkPass = ResortInventoryCatalog.forHill(hill.id)?.trunkRoadPass ??
        hill.roadAccess.routeName;
    final roadColor = StatusPill.forRoadStatus(cov.roadStatus);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        InstrumentHairlineStrip(
          cells: [
            InstrumentStripCell(
              label: 'ACCESS ROAD',
              value: hill.roadAccess.routeName,
            ),
            InstrumentStripCell(
              label: 'SNOW GATES',
              value: cov.roadStatus.label,
              dotColor: roadColor,
              valueColor: roadColor,
            ),
            InstrumentStripCell(
              label: 'MAIN ROUTE',
              value: hill.primaryRoadLabel ?? 'Local',
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Road Cams & Traffic Card (no broken Traffic Scotland image embeds)
        AtmosphericGlassCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.traffic_outlined, size: 17, color: colors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Road Cams & Traffic',
                      style: AppTheme.displayStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '$trunkPass • ${hill.roadAccess.statusSummary}',
                style: AppTheme.bodyStyle(
                  fontSize: 12.5,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              if (hill.id == 'glenshee')
                Row(
                  children: [
                    Expanded(
                      child: InstrumentActionButton(
                        icon: widget.viewModel.isOffline
                            ? Icons.signal_wifi_off_rounded
                            : Icons.open_in_new_rounded,
                        label: widget.viewModel.isOffline
                            ? 'Requires signal'
                            : 'Traffic Scotland ↗',
                        onPressed: widget.viewModel.isOffline
                            ? null
                            : () => ExternalLauncher.openUrl(
                                  context,
                                  hill.roadAccess.trafficUrl,
                                ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: InstrumentActionButton(
                        icon: widget.viewModel.isOffline
                            ? Icons.signal_wifi_off_rounded
                            : Icons.traffic,
                        label: widget.viewModel.isOffline
                            ? 'Requires signal'
                            : 'A93 Snowroads ↗',
                        onPressed: widget.viewModel.isOffline
                            ? null
                            : () => ExternalLauncher.openUrl(
                                  context,
                                  'https://www.ski-glenshee.co.uk/Snowroad-webcams',
                                ),
                      ),
                    ),
                  ],
                )
              else
                SizedBox(
                  width: double.infinity,
                  child: InstrumentActionButton(
                    icon: widget.viewModel.isOffline
                        ? Icons.signal_wifi_off_rounded
                        : Icons.open_in_new_rounded,
                    label: widget.viewModel.isOffline
                        ? 'Road & Gate Feed • Requires signal'
                        : (hill.roadAccess.trafficUrl.contains('traffic.gov.scot')
                            ? 'Traffic Scotland Cameras ↗'
                            : 'Check Live Road & Gate Feed ↗'),
                    onPressed: widget.viewModel.isOffline
                        ? null
                        : () => ExternalLauncher.openUrl(
                              context,
                              hill.roadAccess.trafficUrl,
                            ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Slope & Pass Webcams',
              style: AppTheme.displayStyle(
                fontWeight: FontWeight.w800,
                fontSize: 15,
              ),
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
              child: InstrumentActionButton(
                icon: widget.viewModel.isOffline
                    ? Icons.signal_wifi_off_rounded
                    : Icons.live_tv,
                label: widget.viewModel.isOffline
                    ? 'Live Feed • Requires signal'
                    : 'Watch Cairngorm Live Feed ↗',
                onPressed: widget.viewModel.isOffline
                    ? null
                    : () => ExternalLauncher.openUrl(
                          context,
                          'https://www.cairngormmountain.co.uk/live-webcams/',
                        ),
              ),
            ),
          ),
        if (hill.webcams.isEmpty)
          AtmosphericGlassCard(
            padding: const EdgeInsets.all(14),
            child: Text(
              hill.category == HillCategory.scottishBig5
                  ? 'Live webcam feeds are linked above — tap to view on the resort website.'
                  : 'No public slope webcams listed for this venue — check club socials or the road feed above.',
              style: AppTheme.bodyStyle(
                fontSize: 12.5,
                color: colors.onSurfaceVariant,
              ),
            ),
          )
        else ...[
          if (hill.webcams.asMap().entries.any(
                (e) => _snapshots[_camKey(e.key, e.value)]?.canCompare == true,
              ))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('Yesterday vs. Today'),
                    selected: _compareAll,
                    showCheckmark: false,
                    onSelected: (v) => setState(() => _compareAll = v),
                  ),
                  const Spacer(),
                  if (!widget.viewModel.isOffline &&
                      hill.webcams.isNotEmpty)
                    TextButton(
                      onPressed: () => ExternalLauncher.openUrl(
                        context,
                        hill.webcams.first.pageUrl,
                      ),
                      child: const Text('Live Page ↗'),
                    ),
                ],
              ),
            )
          else if (kIsWeb && hasStillCam)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                widget.viewModel.localCacheService.lastWebcamQuotaRejected
                    ? 'Live web view — browser storage limit reached for Yesterday vs. Today snapshots.'
                    : 'Live web view — Yesterday vs. Today unlocks once two days of snapshots are saved in this browser.',
                style: AppTheme.bodyStyle(
                  fontSize: 11.5,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          ...List.generate(hill.webcams.length, (camIndex) {
            final cam = hill.webcams[camIndex];
            if (hill.id == 'glenshee' &&
                cam.isRoadCam &&
                cam.imageUrl == null) {
              return const SizedBox.shrink();
            }
            final camKey = _camKey(camIndex, cam);
            final snap = _snapshots[camKey];
            final canCompare = snap != null && snap.canCompare;
            final showCompare = canCompare && _compareAll;
            final offline = widget.viewModel.isOffline;
            final hasLoaded =
                _loadedCamKeys.contains(camKey) && !_erroredCamKeys.contains(camKey);
            final hasErrored = _erroredCamKeys.contains(camKey);
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                  border: Border.all(color: border, width: 1),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (cam.imageUrl == null) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                        child: Row(
                          children: [
                            Icon(
                              cam.isRoadCam ? Icons.traffic : Icons.videocam,
                              size: 16,
                              color: colors.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                cam.title,
                                style: AppTheme.displayStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      _buildOpenCamRow(context, cam),
                    ] else ...[
                      if (showCompare)
                        WebcamCompareView(
                          key: ValueKey('webcam_compare_view_$camKey'),
                          yesterdayBytes: snap.yesterdayBytes!,
                          todayBytes: snap.todayBytes!,
                          yesterdayLabel: snap.yesterdayDate ?? 'Yesterday',
                          todayLabel: snap.todayDate ?? 'Today',
                        )
                      else if (widget.viewModel.isOffline &&
                          snap?.todayBytes != null)
                        AspectRatio(
                          aspectRatio: 16 / 9,
                          child: Image.memory(
                            snap!.todayBytes!,
                            fit: BoxFit.cover,
                          ),
                        )
                      else if (widget.viewModel.isOffline)
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: Text(
                            'Requires signal to load live webcam.',
                            style: AppTheme.bodyStyle(
                              fontSize: 12,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        )
                      else
                        GestureDetector(
                          onTap: () => showDialog<void>(
                            context: context,
                            builder: (_) => _WebcamLightboxDialog(cam: cam),
                          ),
                          child: AspectRatio(
                            aspectRatio: 16 / 9,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.network(
                                  _cacheBustedUrl(cam.imageUrl!),
                                  key: ValueKey('${cam.imageUrl}_$_refreshNonce'),
                                  headers: kIsWeb ? null : _webcamHeaders,
                                  fit: BoxFit.cover,
                                    frameBuilder: (
                                      context,
                                      child,
                                      frame,
                                      wasSynchronouslyLoaded,
                                    ) {
                                      if (wasSynchronouslyLoaded ||
                                          frame != null) {
                                        if (!_loadedCamKeys.contains(camKey)) {
                                          WidgetsBinding.instance
                                              .addPostFrameCallback((_) {
                                            if (mounted) {
                                              setState(() {
                                                _loadedCamKeys.add(camKey);
                                                _erroredCamKeys.remove(camKey);
                                              });
                                            }
                                          });
                                        }
                                        return child;
                                      }
                                      return Container(
                                        color: colors.surfaceContainerHighest,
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
                                    errorBuilder: (context, _, _) {
                                      if (!_erroredCamKeys.contains(camKey)) {
                                        WidgetsBinding.instance
                                            .addPostFrameCallback((_) {
                                          if (mounted) {
                                            setState(() {
                                              _erroredCamKeys.add(camKey);
                                              _loadedCamKeys.remove(camKey);
                                            });
                                          }
                                        });
                                      }
                                      return Container(
                                        color: colors.surfaceContainerHighest,
                                        alignment: Alignment.center,
                                        child: _buildOpenCamRow(context, cam),
                                      );
                                    },
                                ),
                                Positioned(
                                  right: 8,
                                  top: 8,
                                  child: Container(
                                    padding: const EdgeInsets.all(5),
                                    decoration: BoxDecoration(
                                      color: AppTheme.abyssBg
                                          .withValues(alpha: 0.72),
                                      borderRadius: BorderRadius.circular(
                                        AppTheme.controlRadius,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.zoom_out_map_rounded,
                                      size: 15,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      // Clean dark bottom caption bar
                      Container(
                        width: double.infinity,
                        color: const Color(0xFF0B131C),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                cam.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.displayStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (offline)
                              Text(
                                '● Cached',
                                style: AppTheme.telemetryStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.amberWarn,
                                ),
                              )
                            else if (hasLoaded)
                              Text(
                                '● Live',
                                style: AppTheme.telemetryStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.emeraldOpen,
                                ),
                              )
                            else if (hasErrored)
                              Text(
                                '● Link',
                                style: AppTheme.telemetryStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.amberWarn,
                                ),
                              )
                            else
                              Text(
                                '● Loading',
                                style: AppTheme.telemetryStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white54,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
        ],
      ],
    );
  }
}

class _LiftFilterPill extends StatelessWidget {
  const _LiftFilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: selected ? colors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          label,
          style: AppTheme.telemetryStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            color: selected ? colors.onPrimary : colors.onSurfaceVariant,
          ),
        ),
      ),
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
    final busted = uri.replace(
      queryParameters: {
        ...uri.queryParameters,
        't': '$_nonce',
      },
    ).toString();
    return WebProxyHelper.resolveUrl(busted);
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
                          headers: kIsWeb
                              ? null
                              : const {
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
                    headers: kIsWeb
                        ? null
                        : const {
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
    final warnings = viewModel.metOfficeWarningsFor(hill);
    final saisReport = viewModel.saisReportFor(hill);
    final colors = Theme.of(context).colorScheme;
    final regionCode = MetOfficeWarningsService.regionCodeForHill(hill.id);
    final regionName = regionCode != null
        ? MetOfficeWarningsService.regionNameForCode(regionCode)
        : null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        // 1. Active Met Office Warnings
        Text(
          'Met Office Warnings',
          style: AppTheme.displayStyle(fontWeight: FontWeight.w800, fontSize: 15),
        ),
        const SizedBox(height: 8),
        if (warnings.isNotEmpty)
          ...warnings.map((w) {
            final warnColor = switch (w.severity) {
              MetOfficeSeverity.yellow => const Color(0xFFEAB308),
              MetOfficeSeverity.amber => AppTheme.amberWarn,
              MetOfficeSeverity.red => AppTheme.crimsonAlert,
            };
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InstrumentAccentCallout(
                accentColor: warnColor,
                onTap: () => ExternalLauncher.openUrl(context, w.url),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '${w.severity.label.toUpperCase()} WARNING',
                          style: AppTheme.telemetryStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.7,
                            color: warnColor,
                          ),
                        ),
                        const Spacer(),
                        Icon(
                          Icons.north_east_rounded,
                          size: 14,
                          color: colors.onSurfaceVariant,
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      w.title,
                      style: AppTheme.displayStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (w.summary.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        w.summary,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.bodyStyle(
                          fontSize: 12,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          })
        else
          AtmosphericGlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                const Icon(
                  Icons.check_circle_outline_rounded,
                  size: 16,
                  color: AppTheme.emeraldOpen,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    regionName != null
                        ? 'No active Met Office warnings ($regionName)'
                        : 'No active Met Office warnings',
                    style: AppTheme.bodyStyle(
                      fontSize: 12.5,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),

        // 2. SAIS Avalanche Row + 5-step Visual Hazard Scale
        if (hill.saisRegionName != null) ...[
          const SizedBox(height: 10),
          AtmosphericGlassCard(
            onTap: hill.saisUrl != null
                ? () => ExternalLauncher.openUrl(context, hill.saisUrl!)
                : null,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const _AvalancheWarningBadge(),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'SAIS ${hill.saisRegionName}',
                            style: AppTheme.displayStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            saisReport != null
                                ? '${saisReport.level.label} avalanche hazard'
                                : (SaisService.isWinterSeason()
                                    ? 'Check daily winter bulletin'
                                    : 'Off-season / check daily winter bulletin'),
                            style: AppTheme.bodyStyle(
                              fontSize: 11.5,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.north_east_rounded,
                      size: 15,
                      color: colors.onSurfaceVariant,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _SaisHazardScale(activeRank: saisReport?.level.rank ?? 0),
              ],
            ),
          ),
        ],

        const SizedBox(height: 16),

        // 3. Mountain & Safety Reports
        Text(
          'Mountain & Safety Reports',
          style: AppTheme.displayStyle(fontWeight: FontWeight.w800, fontSize: 15),
        ),
        const SizedBox(height: 8),
        InstrumentLinkGroup(
          rows: [
            InstrumentLinkRow(
              title: 'Official Resort Snow Report',
              subtitle: 'Live lifts, pistes & snow conditions',
              leading: Icon(Icons.ac_unit_rounded, size: 18, color: colors.primary),
              onTap: () => ExternalLauncher.openUrl(context, hill.snowReportUrl),
            ),
            if (hill.mwisUrl != null)
              InstrumentLinkRow(
                title: 'MWIS Forecast',
                subtitle: 'Mountain Weather Information Service',
                leading: Icon(Icons.terrain_outlined, size: 18, color: colors.primary),
                onTap: () => ExternalLauncher.openUrl(context, hill.mwisUrl!),
              ),
            if (hill.metOfficeUrl != null)
              InstrumentLinkRow(
                title: 'Met Office Mountain Forecast',
                subtitle: 'Official UK Met Office mountain outlook',
                leading: Icon(Icons.cloud_outlined, size: 18, color: colors.primary),
                onTap: () => ExternalLauncher.openUrl(context, hill.metOfficeUrl!),
              ),
            if (hill.saisUrl != null)
              InstrumentLinkRow(
                title: 'SAIS Avalanche Blog',
                subtitle: hill.saisRegionName ?? 'Scottish Avalanche Info',
                leading: const _AvalancheWarningBadge(),
                onTap: () => ExternalLauncher.openUrl(context, hill.saisUrl!),
              ),
            InstrumentLinkRow(
              title: hill.roadAccess.trafficUrl.contains('traffic.gov.scot')
                  ? 'Traffic Scotland Alerts'
                  : 'Local Road Cameras',
              subtitle: hill.roadAccess.routeName,
              leading: Icon(Icons.traffic_outlined, size: 18, color: colors.primary),
              onTap: () => ExternalLauncher.openUrl(
                context,
                hill.roadAccess.trafficUrl,
              ),
            ),
          ],
        ),

        const SizedBox(height: 16),

        // 4. Resort Channels
        Text(
          'Resort Channels',
          style: AppTheme.displayStyle(fontWeight: FontWeight.w800, fontSize: 15),
        ),
        const SizedBox(height: 8),
        InstrumentLinkGroup(
          rows: [
            InstrumentLinkRow(
              title: 'Official Facebook',
              subtitle: 'Page & Community Group',
              leading: const _FacebookBrandBadge(),
              onTap: () => ExternalLauncher.openUrl(context, hill.facebookUrl),
            ),
            InstrumentLinkRow(
              title: 'Official Instagram',
              subtitle: igHandle ?? 'No Official IG',
              leading: _InstagramBrandBadge(enabled: hill.instagramUrl != null),
              onTap: hill.instagramUrl != null
                  ? () => ExternalLauncher.openUrl(context, hill.instagramUrl!)
                  : null,
            ),
            InstrumentLinkRow(
              title: 'Resort Website & Tickets',
              subtitle: 'Passes, hire & resort info',
              leading: const _WebsiteBrandBadge(),
              onTap: () => ExternalLauncher.openUrl(context, hill.websiteUrl),
            ),
          ],
        ),

        const SizedBox(height: 16),

        // 5. Push & Custom Alerts
        if (kIsWeb)
          AtmosphericGlassCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Mountain & Powder Push Alerts',
                  style: AppTheme.displayStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      Icons.phone_android_rounded,
                      size: 18,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Background mountain alerts, custom snow triggers, and push notifications are available on the Android app.',
                        style: AppTheme.bodyStyle(
                          fontSize: 12.5,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          )
        else
          AtmosphericGlassCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Mountain & Powder Push Alerts',
                style: AppTheme.displayStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Checks Open-Meteo in the background (06:00–21:00 UK) and fires Android notifications — no quiet-hours spam.',
                style: AppTheme.bodyStyle(
                  fontSize: 12,
                  color: colors.onSurfaceVariant,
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
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      custom.enabled
                          ? 'Active: >=${custom.minSnow72hCm}cm • <=${custom.maxGustMph} mph'
                          : 'Off — set custom snow, wind & surface triggers',
                      style: AppTheme.bodyStyle(
                        fontSize: 12,
                        color: colors.onSurfaceVariant,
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
      ],
    );
  }
}

class _BestDayCard extends StatelessWidget {
  const _BestDayCard({
    required this.outlook,
    required this.onTap,
  });

  final BestDayOutlook outlook;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border =
        isDark ? AppTheme.darkBorderSubtle : AppTheme.lightBorderSubtle;
    final accent = outlook.forecastSnowCm >= 5.0
        ? AppTheme.heavySnowColor(isDark)
        : (outlook.lightState == MountainLightState.bluebird
            ? AppTheme.amberSemantic(isDark)
            : colors.primary);
    final IconData iconData = outlook.forecastSnowCm >= 4.0
        ? Icons.ac_unit_rounded
        : (outlook.lightState == MountainLightState.bluebird
            ? Icons.wb_sunny_rounded
            : Icons.cloud_queue_rounded);
    final windText = WindDirectionHelper.formatInlineWind(
      outlook.maxSummitGustMph,
      outlook.windDirectionDeg,
    );
    final tempText =
        (outlook.slopesTempC ?? outlook.minSummitTempC)?.round().toString() ??
            '--';

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(AppTheme.cardRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTheme.cardRadius),
            border: Border.all(color: border, width: 1),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppTheme.controlRadius),
                ),
                alignment: Alignment.center,
                child: Icon(iconData, size: 20, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Best Day: ${DateFormat('EEE d MMM').format(outlook.date)}',
                            style: AppTheme.displayStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            outlook.conditionPillLabel,
                            style: AppTheme.telemetryStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '~${outlook.forecastSnowCm.toStringAsFixed(0)} cm • $tempText°C slopes • $windText',
                      style: AppTheme.telemetryStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Tap to view in Trip Planner ›',
                      style: AppTheme.bodyStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: colors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentSnowpackCard extends StatelessWidget {
  const _RecentSnowpackCard({
    required this.forecast,
    required this.hill,
    required this.hasOpenPistes,
  });

  final HillForecast forecast;
  final SkiHill hill;
  final bool hasOpenPistes;

  String _plainEnglishTakeaway({
    required double depthCm,
    required SnowSurfaceHint hint,
    required int? thawHours,
    required int? daysSinceSnow,
  }) {
    if (hint == SnowSurfaceHint.thinPatchy) {
      return 'Just ${depthCm.toStringAsFixed(0)} cm depth — thin, patchy cover with bare rock and heather showing.';
    }
    final mildDays = thawHours != null ? (thawHours / 12.0).round() : 0;
    return switch (hint) {
      SnowSurfaceHint.coldDry =>
        'Fresh cold snow over the last few days — crisp winter surfaces.',
      SnowSurfaceHint.freshBuild =>
        'Steady snow build-up with cold temps — improving base coverage.',
      SnowSurfaceHint.freezeThawRisk => mildDays > 0
          ? '$mildDays mild ${mildDays == 1 ? 'day' : 'days'} since the last snow — expect firm, icy pistes.'
          : 'Freeze-thaw cycle since the last snowfall — firm, icy morning surfaces.',
      SnowSurfaceHint.thawCycle => mildDays > 0
          ? '$mildDays mild ${mildDays == 1 ? 'day' : 'days'} softening the snowpack — heavier, wet turns lower down.'
          : 'Mild temperatures softening the snowpack — heavier turns on lower runs.',
      SnowSurfaceHint.thinPatchy =>
        'Thin, patchy snow cover across the hill.',
      SnowSurfaceHint.unknown => daysSinceSnow != null
          ? 'Last measurable snow $daysSinceSnow ${daysSinceSnow == 1 ? 'day' : 'days'} ago.'
          : 'Snowpack history unavailable for this location.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final trend = forecast.recentSnowTrend;
    final depthCm = forecast.modelSnowDepthCm ?? 0.0;
    final isThinPatchy =
        hill.category.isRealSnow && depthCm < 3.0 && !hasOpenPistes;
    final hint =
        isThinPatchy ? SnowSurfaceHint.thinPatchy : (trend?.surfaceHint ?? SnowSurfaceHint.unknown);
    final colors = Theme.of(context).colorScheme;
    final hintColor = StatusPill.forSurfaceHint(hint);

    final snowText = trend?.past7dSnowfallCm != null
        ? '${trend!.past7dSnowfallCm!.toStringAsFixed(1)} cm snow last 7d'
        : '-- cm snow last 7d';
    final lastSnowText = trend?.lastSnowLabel ?? 'Last snow --';

    return AtmosphericGlassCard(
      glowColor: hintColor,
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Recent Snowpack',
                  style: AppTheme.displayStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              Text(
                '● ${hint.label}',
                style: AppTheme.telemetryStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: hintColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _plainEnglishTakeaway(
              depthCm: depthCm,
              hint: hint,
              thawHours: trend?.past7dThawHours,
              daysSinceSnow: trend?.daysSinceLastSnow,
            ),
            style: AppTheme.bodyStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '$snowText • $lastSnowText',
            style: AppTheme.telemetryStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: colors.onSurfaceVariant,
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
    required this.scale,
  });

  final DailyMountainSummary day;
  final SkiHill hill;
  final bool showModelSplit;
  final SnowScaleSpec scale;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final maxSnow = scale.ceilingCm;
    final label = DateFormat('EEE d').format(day.date);
    final daySnowLine =
        hill.category.isRealSnow ? day.snowLineForHill(hill) : null;
    final windMph = day.maxMidGustMph ?? day.maxSummitGustMph;
    final windDeg = day.dominantWindDirectionDeg;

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
          const SizedBox(width: 4),
          Expanded(
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: DashedScaleGridPainter(
                      scale: scale,
                      lineColor: Theme.of(context)
                          .colorScheme
                          .outlineVariant
                          .withValues(alpha: 0.55),
                    ),
                  ),
                ),
                if (showModelSplit)
                  Column(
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
                else
                  TracklessSnowBar(
                    valueCm: day.averageSnowCm,
                    ceilingCm: maxSnow,
                    color: day.averageSnowCm >= 5.0
                        ? AppTheme.heavySnowColor(isDark)
                        : Theme.of(context).colorScheme.primary,
                    height: 8,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 94,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${day.averageSnowCm.toStringAsFixed(1)} cm',
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.telemetryStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (daySnowLine != null)
                        Text(
                          daySnowLine.band.shortLabel,
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.bodyStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: StatusPill.forSnowLineBand(daySnowLine.band),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                WindDirectionBadge(
                  speedMph: windMph,
                  windDirectionDeg: windDeg,
                  size: 20,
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

class _ScottishIntelligenceStrip {
  const _ScottishIntelligenceStrip._();

  static void showExplainSheet(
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

class _SaisHazardScale extends StatelessWidget {
  const _SaisHazardScale({required this.activeRank});

  final int activeRank;

  static const List<({int rank, String label, Color color})> _tiers = [
    (rank: 1, label: '1 Low', color: Color(0xFF059669)),
    (rank: 2, label: '2 Mod', color: Color(0xFFEAB308)),
    (rank: 3, label: '3 Cons', color: Color(0xFFF97316)),
    (rank: 4, label: '4 High', color: Color(0xFFDC2626)),
    (rank: 5, label: '5 V.High', color: Color(0xFF7F1D1D)),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        for (var i = 0; i < _tiers.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: Builder(
              builder: (context) {
                final tier = _tiers[i];
                final isActive = activeRank == tier.rank;
                return Container(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(
                    color: tier.color.withValues(
                      alpha: isActive ? (isDark ? 0.30 : 0.18) : 0.09,
                    ),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: tier.color.withValues(
                        alpha: isActive ? 0.95 : 0.25,
                      ),
                      width: isActive ? 1.5 : 1,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    tier.label,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.telemetryStyle(
                      fontSize: 9.5,
                      fontWeight: isActive ? FontWeight.w900 : FontWeight.w600,
                      color: isActive
                          ? (isDark ? Colors.white : AppTheme.lightInkPrimary)
                          : Theme.of(context)
                              .colorScheme
                              .onSurfaceVariant
                              .withValues(alpha: 0.78),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _OpsNoteBanner extends StatefulWidget {
  const _OpsNoteBanner({required this.live, required this.isDark});

  final ResortLiftStatus live;
  final bool isDark;

  @override
  State<_OpsNoteBanner> createState() => _OpsNoteBannerState();
}

class _OpsNoteBannerState extends State<_OpsNoteBanner> {
  bool _expanded = false;

  String _ageLabel(DateTime? fetchedAt) {
    if (fetchedAt == null) return 'Live feed';
    final diff = DateTime.now().difference(fetchedAt.toLocal());
    if (diff.inMinutes < 1) return 'Updated just now';
    if (diff.inMinutes < 60) return 'Updated ${diff.inMinutes}m ago';
    if (diff.inHours < 24) return 'Updated ${diff.inHours}h ago';
    return 'Updated ${diff.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    final live = widget.live;
    final isDark = widget.isDark;
    final colors = Theme.of(context).colorScheme;
    final accent = (live.isWindHold || live.staleWarning)
        ? AppTheme.amberSemantic(isDark)
        : colors.primary;
    final note = live.effectiveOpsNote;
    final isLong = note.length > 95 || note.contains('\n');

    return InstrumentAccentCallout(
      accentColor: accent,
      onTap: isLong ? () => setState(() => _expanded = !_expanded) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                live.isWindHold
                    ? Icons.air_rounded
                    : Icons.campaign_outlined,
                size: 15,
                color: accent,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  live.isWindHold ? 'Resort Wind Hold Update' : 'Resort Ops Note',
                  style: AppTheme.displayStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
              ),
              if (live.baseFacilityOpen && live.baseFacilityNote.isNotEmpty)
                AlpinePillBadge(
                  label: live.baseFacilityNote,
                  color: AppTheme.emeraldSemantic(isDark),
                  compact: true,
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            note,
            maxLines: _expanded ? null : 2,
            overflow:
                _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
            style: AppTheme.bodyStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              height: 1.38,
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              Text(
                _ageLabel(live.fetchedAt),
                style: AppTheme.telemetryStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              if (isLong)
                Text(
                  _expanded ? 'Show less ▴' : 'Read more ▾',
                  style: AppTheme.bodyStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FreshnessCaption extends StatelessWidget {
  const _FreshnessCaption({
    required this.sourceLabel,
    required this.updatedAt,
  });

  final String sourceLabel;
  final DateTime? updatedAt;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final String ageText;
    if (updatedAt == null) {
      ageText = 'Cached';
    } else {
      final diff = DateTime.now().difference(updatedAt!.toLocal());
      if (diff.inMinutes < 1) {
        ageText = 'Updated just now';
      } else if (diff.inMinutes < 60) {
        ageText = 'Updated ${diff.inMinutes}m ago';
      } else if (diff.inHours < 24) {
        ageText = 'Updated ${diff.inHours}h ago';
      } else {
        ageText = 'Updated ${diff.inDays}d ago';
      }
    }
    return Text(
      'Source: $sourceLabel • $ageText',
      textAlign: TextAlign.center,
      style: AppTheme.telemetryStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w600,
        color: colors.onSurfaceVariant,
      ),
    );
  }
}
