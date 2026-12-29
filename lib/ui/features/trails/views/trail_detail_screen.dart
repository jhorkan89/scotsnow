import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/trail_models.dart';
import '../../../../domain/use_cases/trail_weather_analytics.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/external_launcher.dart';
import '../../../core/view_models/app_state_view_model.dart';
import '../../../core/widgets/atmospheric_glass.dart';
import '../../../core/widgets/instrument_panel.dart';
import '../view_models/trails_view_model.dart';
import '../widgets/trail_chrome.dart';
import '../widgets/trail_elevation_chart.dart';
import '../widgets/trail_sos_sheet.dart';
import '../widgets/trail_theme.dart';

/// Route Detail Screen — opens immediately with zero setup modal.
/// Features synced 2D exposure map, slim live telemetry strip, scrubbable
/// elevation/clag/0°C profile, 3-model comparison, bog factor, Windy, & MWIS/SAIS.
class TrailDetailScreen extends StatefulWidget {
  const TrailDetailScreen({
    super.key,
    required this.trailId,
    required this.appState,
    required this.trailsViewModel,
  });

  final String trailId;
  final AppStateViewModel appState;
  final TrailsViewModel trailsViewModel;

  @override
  State<TrailDetailScreen> createState() => _TrailDetailScreenState();
}

class _TrailDetailScreenState extends State<TrailDetailScreen> {
  double _scrubFraction = 0.35;
  bool _useHighVariant = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.trailsViewModel.loadRouteDetail(
        widget.trailId,
        useHighVariant: _useHighVariant,
      );
    });
  }

  void _open3dMapHook(
    BuildContext context,
    TrailRoute route,
    TrailPointTelemetry telemetry,
  ) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '3D Trail Terrain Hook',
                  style: AppTheme.displayStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${route.name} · ${telemetry.osGridRef} (${TrailUnits.formatElevationM(telemetry.eleM)})',
                  style: AppTheme.telemetryStyle(
                    fontSize: 12.5,
                    color: TrailColors.ukmoCyan,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '3D terrain flyover is wired at this route hook for Phase 2.',
                  style: AppTheme.bodyStyle(
                    fontSize: 13,
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.trailsViewModel,
      builder: (context, _) {
        final vm = widget.trailsViewModel;
        final route = vm.routeById(widget.trailId);
        if (route == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Trail Not Found')),
            body: const Center(child: Text('Could not find this trail.')),
          );
        }

        final points = vm.trackFor(route.id, useHighVariant: _useHighVariant);
        final briefing = vm.briefingFor(route.id);
        final selectedModel = vm.selectedModel;
        final totalKm =
            points.isNotEmpty ? points.last.cumulativeKm : route.distanceKm;
        final scrubKm = _scrubFraction * totalKm;

        final telemetry = TrailWeatherAnalytics.telemetryAtDistance(
          route: route,
          points: points,
          distanceKm: scrubKm,
          briefing: briefing,
        );
        vm.updateActiveSosPoint(
          route.name,
          TrailTrackPoint(
            lat: telemetry.lat,
            lon: telemetry.lon,
            eleM: telemetry.eleM,
            cumulativeKm: telemetry.distanceKm,
          ),
        );

        final colors = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final highAnchor = briefing?.highAnchor;
        final bog = highAnchor != null
            ? TrailWeatherAnalytics.classifyBogFactor(highAnchor.past72hRainMm)
            : BogFactor.damp;

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 4,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  route.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.displayStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: colors.onSurface,
                  ),
                ),
                Text(
                  '${TrailUnits.formatMiles(route.distanceKm)} · ${TrailUnits.formatAscentM(route.ascentM)} · High ${TrailUnits.formatElevationM(route.highPointM)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.telemetryStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Emergency SOS',
                icon: const Icon(
                  Icons.sos_rounded,
                  color: TrailColors.sosCrimson,
                ),
                onPressed: () => showTrailSosSheet(
                  context,
                  trailName: route.name,
                  fallbackPoint: TrailTrackPoint(
                    lat: telemetry.lat,
                    lon: telemetry.lon,
                    eleM: telemetry.eleM,
                    cumulativeKm: telemetry.distanceKm,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: FilledButton(
                  key: const ValueKey('detail_plan_trip_btn'),
                  onPressed: () {
                    vm.selectPlannerTrail(route.id);
                    context.go('/hills?tab=2');
                  },
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    minimumSize: const Size(0, 34),
                  ),
                  child: const Text('Plan this trip →'),
                ),
              ),
            ],
          ),
          body: LayoutBuilder(
            builder: (context, constraints) {
              final isDesktop = constraints.maxWidth >= 900.0;
              final mapHeight = isDesktop
                  ? 330.0
                  : (MediaQuery.of(context).size.height * 0.38)
                      .clamp(220.0, 320.0);

              final headerControls = Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 280,
                    child: InstrumentSegmentedBar<TrailModelSource>(
                      dense: true,
                      segments: TrailModelSource.values
                          .map(
                            (m) => InstrumentSegment(value: m, label: m.label),
                          )
                          .toList(),
                      selected: selectedModel,
                      onSelected: vm.setSelectedModel,
                    ),
                  ),
                  TrailOfflineCachePill(
                    briefing: briefing,
                    onSaveOffline: () async {
                      final ok = await vm.saveRouteOffline(route.id);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? 'Route briefing cached for offline access.'
                                : 'Offline — retained existing cache.',
                          ),
                        ),
                      );
                    },
                  ),
                  if (route.variant != null)
                    ChoiceChip(
                      label: Text(
                        _useHighVariant
                            ? route.variant!.highLabel
                            : route.variant!.lowLabel,
                      ),
                      selected: _useHighVariant,
                      onSelected: (v) {
                        setState(() => _useHighVariant = v);
                        vm.loadRouteDetail(route.id, useHighVariant: v);
                      },
                    ),
                ],
              );

              final leftColumn = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 2D Topographic Map (~40% height on mobile)
                  _Route2DMapCard(
                    height: mapHeight,
                    route: route,
                    points: points,
                    briefing: briefing,
                    telemetry: telemetry,
                    onOpen3d: () => _open3dMapHook(context, route, telemetry),
                  ),
                  const SizedBox(height: 8),

                  // Slim Live Telemetry Strip sandwiched between map & graph
                  _LiveTelemetryStrip(
                    telemetry: telemetry,
                    isDark: isDark,
                  ),
                  const SizedBox(height: 8),

                  // Scrubbable Elevation / Clag / 0°C Freezing Graph
                  TrailElevationChart(
                    points: points,
                    scrubFraction: _scrubFraction,
                    onScrubChanged: (f) => setState(() => _scrubFraction = f),
                    clagAltitudeM: telemetry.clagAltitudeM,
                    freezingLevelM: telemetry.freezingLevelM,
                    highPointM: route.highPointM,
                  ),
                ],
              );

              final rightColumn = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 3-Model Rain / Snow Comparison
                  AtmosphericGlassCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '72h Multi-Model Rain',
                                style: AppTheme.displayStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if ((highAnchor?.snow72hCm ?? 0) >= 0.5)
                              Text(
                                'Snow ${highAnchor!.snow72hCm.toStringAsFixed(1)} cm',
                                style: AppTheme.telemetryStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: TrailColors.freezingIceBlue,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TrailModelRainBars(
                          ukmoRainMm: highAnchor?.rain72hUkmo ?? 0.0,
                          ecmwfRainMm: highAnchor?.rain72hEcmwf ?? 0.0,
                          gfsRainMm: highAnchor?.rain72hGfs ?? 0.0,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Bog Factor (72h prior rain) Summary
                  AtmosphericGlassCard(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Icon(
                          Icons.water_drop_outlined,
                          size: 20,
                          color: TrailColors.forBogFactor(bog, isDark: isDark),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Bog Factor: ${bog.label}',
                                style: AppTheme.displayStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: TrailColors.forBogFactor(
                                    bog,
                                    isDark: isDark,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '72h prior rain: ${TrailUnits.formatRainMm(highAnchor?.past72hRainMm ?? 0.0, decimals: 1)}',
                                style: AppTheme.telemetryStyle(
                                  fontSize: 12,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Windy Quick-Launch (Wind / Rain / Clouds)
                  AtmosphericGlassCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Windy Live Overlays',
                          style: AppTheme.displayStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _WindyButton(
                              label: 'Wind',
                              icon: Icons.air_rounded,
                              overlay: 'wind',
                              lat: telemetry.lat,
                              lon: telemetry.lon,
                            ),
                            _WindyButton(
                              label: 'Rain',
                              icon: Icons.umbrella_outlined,
                              overlay: 'rain',
                              lat: telemetry.lat,
                              lon: telemetry.lon,
                            ),
                            _WindyButton(
                              label: 'Clouds',
                              icon: Icons.cloud_outlined,
                              overlay: 'clouds',
                              lat: telemetry.lat,
                              lon: telemetry.lon,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Official Mountain Checks (MWIS / Met Office / SAIS)
                  InstrumentLinkGroup(
                    rows: [
                      InstrumentLinkRow(
                        title: 'MWIS Mountain Forecast',
                        subtitle: route.region,
                        leading: const Icon(
                          Icons.terrain_rounded,
                          size: 18,
                          color: TrailColors.ukmoCyan,
                        ),
                        onTap: () =>
                            ExternalLauncher.openUrl(context, route.mwisUrl),
                      ),
                      InstrumentLinkRow(
                        title: 'Met Office Mountain Forecast',
                        subtitle: 'UK summit & valley outlook',
                        leading: const Icon(
                          Icons.wb_cloudy_outlined,
                          size: 18,
                          color: TrailColors.ecmwfPurple,
                        ),
                        onTap: () => ExternalLauncher.openUrl(
                          context,
                          route.metOfficeUrl,
                        ),
                      ),
                      if (route.saisUrl != null)
                        InstrumentLinkRow(
                          title: 'SAIS Avalanche Report',
                          subtitle: 'Scottish winter hazard check',
                          leading: const Icon(
                            Icons.ac_unit_rounded,
                            size: 18,
                            color: TrailColors.freezingIceBlue,
                          ),
                          onTap: () => ExternalLauncher.openUrl(
                            context,
                            route.saisUrl!,
                          ),
                        ),
                    ],
                  ),
                ],
              );

              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1200),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        headerControls,
                        const SizedBox(height: 10),
                        if (isDesktop)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 58, child: leftColumn),
                              const SizedBox(width: 16),
                              Expanded(flex: 42, child: rightColumn),
                            ],
                          )
                        else ...[
                          leftColumn,
                          const SizedBox(height: 12),
                          rightColumn,
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _Route2DMapCard extends StatelessWidget {
  const _Route2DMapCard({
    required this.height,
    required this.route,
    required this.points,
    required this.briefing,
    required this.telemetry,
    required this.onOpen3d,
  });

  final double height;
  final TrailRoute route;
  final List<TrailTrackPoint> points;
  final TrailForecastBriefing? briefing;
  final TrailPointTelemetry telemetry;
  final VoidCallback onOpen3d;

  @override
  Widget build(BuildContext context) {
    final border = TrailColors.border(context);
    final center = points.isNotEmpty
        ? LatLng(
            points.map((p) => p.lat).reduce((a, b) => a + b) / points.length,
            points.map((p) => p.lon).reduce((a, b) => a + b) / points.length,
          )
        : LatLng(route.startPoint.lat, route.startPoint.lon);

    final polylines = <Polyline>[];
    if (points.length >= 2) {
      final anchor = briefing?.highAnchor;
      final gust = anchor?.currentGustMph ?? telemetry.gustMph;
      final windDir = anchor?.currentWindDirDeg ?? telemetry.windDirDeg;

      for (var i = 1; i < points.length; i++) {
        final a = points[i - 1];
        final b = points[i];
        final bearing =
            TrailWeatherAnalytics.bearingDeg(a.lat, a.lon, b.lat, b.lon);
        final tier = TrailWeatherAnalytics.classifySegmentExposure(
          eleM: math.max(a.eleM, b.eleM),
          gustMph: gust,
          segmentBearingDeg: bearing,
          windDirDeg: windDir,
        );
        polylines.add(
          Polyline(
            points: [LatLng(a.lat, a.lon), LatLng(b.lat, b.lon)],
            strokeWidth: 4.0,
            color: TrailColors.forExposure(tier),
          ),
        );
      }
    }

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: TrailColors.abyssBg,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: border, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          FlutterMap(
            key: ValueKey('trail_map_${route.id}_${points.length}'),
            options: MapOptions(
              initialCenter: center,
              initialZoom: route.category == TrailCategory.peak ? 11.2 : 8.3,
            ),
            children: [
              TrailColors.buildOsmTileLayer(),
              if (polylines.isNotEmpty) PolylineLayer(polylines: polylines),
              MarkerLayer(
                markers: [
                  for (final stop in route.stops)
                    Marker(
                      point: LatLng(stop.lat, stop.lon),
                      width: 14,
                      height: 14,
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: TrailColors.cardSurface,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.9),
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                  // Glowing scrubbed position marker
                  Marker(
                    key: const ValueKey('trail_map_scrubber_marker'),
                    point: LatLng(telemetry.lat, telemetry.lon),
                    width: 24,
                    height: 24,
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: TrailColors.ukmoCyan.withValues(alpha: 0.3),
                        border: Border.all(
                          color: TrailColors.ukmoCyan,
                          width: 2.5,
                        ),
                      ),
                      child: Center(
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          Positioned(
            top: 10,
            right: 10,
            child: Material(
              color: TrailColors.abyssBg.withValues(alpha: 0.88),
              borderRadius: BorderRadius.circular(7),
              child: InkWell(
                onTap: onOpen3d,
                borderRadius: BorderRadius.circular(7),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(
                      color: TrailColors.ukmoCyan.withValues(alpha: 0.55),
                    ),
                  ),
                  child: Text(
                    '3D Map',
                    style: AppTheme.telemetryStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: TrailColors.ukmoCyan,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveTelemetryStrip extends StatelessWidget {
  const _LiveTelemetryStrip({
    required this.telemetry,
    required this.isDark,
  });

  final TrailPointTelemetry telemetry;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final border = TrailColors.border(context);
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('trail_telemetry_strip'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDark ? TrailColors.cardSurface : AppTheme.glacialSurface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border, width: 1),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 4,
        children: [
          _chip(
            TrailUnits.formatMiles(telemetry.distanceKm),
            TrailColors.ukmoCyan,
          ),
          _chip(
            TrailUnits.formatElevationM(telemetry.eleM),
            colors.onSurface,
          ),
          _chip(
            '${TrailUnits.formatTempC(telemetry.tempC)} (Feels ${TrailUnits.formatTempC(telemetry.feelsLikeC)})',
            colors.onSurface,
          ),
          _chip(
            '${TrailUnits.formatWindMph(telemetry.windMph)} / G${telemetry.gustMph.round()} mph',
            TrailColors.amberWarn,
          ),
          _chip(
            'Clag ${TrailUnits.formatElevationM(telemetry.clagAltitudeM)}',
            colors.onSurfaceVariant,
          ),
          _chip(
            telemetry.osGridRef,
            TrailColors.gfsGreen,
          ),
        ],
      ),
    );
  }

  Widget _chip(String text, Color color) {
    return Text(
      text,
      style: AppTheme.telemetryStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w800,
        color: color,
      ),
    );
  }
}

class _WindyButton extends StatelessWidget {
  const _WindyButton({
    required this.label,
    required this.icon,
    required this.overlay,
    required this.lat,
    required this.lon,
  });

  final String label;
  final IconData icon;
  final String overlay;
  final double lat;
  final double lon;

  @override
  Widget build(BuildContext context) {
    final url =
        'https://www.windy.com/${lat.toStringAsFixed(3)}/${lon.toStringAsFixed(3)}?$overlay,${lat.toStringAsFixed(3)},${lon.toStringAsFixed(3)},10';
    return OutlinedButton.icon(
      onPressed: () => ExternalLauncher.openUrl(context, url),
      icon: Icon(icon, size: 15),
      label: Text(label),
    );
  }
}
