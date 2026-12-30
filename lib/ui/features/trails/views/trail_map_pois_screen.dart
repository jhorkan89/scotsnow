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
import '../../../core/widgets/scotsnow_drawer.dart';
import '../view_models/trails_view_model.dart';
import '../widgets/trail_3d_map_view.dart';
import '../widgets/trail_chrome.dart';
import '../widgets/trail_elevation_chart.dart';
import '../widgets/trail_theme.dart';

/// Tab 2 in Trails Mode: `Map & POIs`
/// Combines Route Overview, 2-Part Pack Call, Going Now vs Plan Ahead (12-Month
/// Season Bar), 2D Dark Topo / 3D Terrain Map with Underfoot-Coloured Polyline,
/// Synced Live Weather Scrubber, and Tappable Curated POIs with Google Maps links.
class TrailMapPoisScreen extends StatefulWidget {
  const TrailMapPoisScreen({
    super.key,
    required this.appState,
    required this.trailsViewModel,
    this.isActiveTab = true,
    this.onMapModeChanged,
  });

  final AppStateViewModel appState;
  final TrailsViewModel trailsViewModel;
  final bool isActiveTab;
  final ValueChanged<bool>? onMapModeChanged;

  @override
  State<TrailMapPoisScreen> createState() => _TrailMapPoisScreenState();
}

class _TrailMapPoisScreenState extends State<TrailMapPoisScreen> {
  bool _show3d = false;
  bool _planAheadMode = false;
  int _selectedMonth = DateTime.now().month;
  bool _useHighVariant = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.trailsViewModel.loadRouteDetail(
        widget.trailsViewModel.activeTrailId,
        useHighVariant: _useHighVariant,
      );
    });
  }

  void _openGoogleMapsPoi(BuildContext context, TrailPoi poi) {
    final query = Uri.encodeComponent('${poi.name} ${poi.lat},${poi.lon}');
    ExternalLauncher.openUrl(
      context,
      'https://www.google.com/maps/search/?api=1&query=$query',
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.appState, widget.trailsViewModel]),
      builder: (context, _) {
        final vm = widget.trailsViewModel;
        final route = vm.activeRoute;
        final points = vm.trackFor(route.id, useHighVariant: _useHighVariant);
        final briefing = vm.briefingFor(route.id);
        final summary = vm.summaryFor(route.id, useHighVariant: _useHighVariant);

        final totalKm =
            points.isNotEmpty ? points.last.cumulativeKm : route.distanceKm;
        final scrubKm = vm.scrubFraction * totalKm;
        final telemetry = TrailWeatherAnalytics.telemetryAtDistance(
          route: route,
          points: points,
          distanceKm: scrubKm,
          briefing: briefing,
        );
        final pointUnderfoot =
            TrailWeatherAnalytics.segmentUnderfootList(points, briefing);

        final focusedPoi = vm.focusedPoiId != null
            ? route.pois
                .where((p) => p.id == vm.focusedPoiId)
                .firstOrNull
            : null;

        final isDark = Theme.of(context).brightness == Brightness.dark;
        final colors = Theme.of(context).colorScheme;
        final border = TrailColors.border(context);

        return Scaffold(
          drawer: ScotSnowDrawer(viewModel: widget.appState),
          appBar: TrailsAppBar(
            titleText: 'Map & POIs',
            extraActions: [
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: FilledButton(
                  key: const ValueKey('map_plan_mission_btn'),
                  onPressed: () => context.go('/trails/plan'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    minimumSize: const Size(0, 32),
                  ),
                  child: const Text('Mission →'),
                ),
              ),
            ],
          ),
          body: LayoutBuilder(
            builder: (context, constraints) {
              final isDesktop = constraints.maxWidth >= 900.0;
              final mapHeight = isDesktop
                  ? 340.0
                  : (MediaQuery.of(context).size.height * 0.36)
                      .clamp(210.0, 290.0);

              final headerCard = _RouteHeaderBlock(
                route: route,
                allRoutes: vm.allRoutes,
                summary: summary,
                planAheadMode: _planAheadMode,
                selectedMonth: _selectedMonth,
                useHighVariant: _useHighVariant,
                onSelectRoute: (id) {
                  vm.selectActiveTrail(id);
                  context.go('/trails/$id');
                },
                onTogglePlanAhead: (v) => setState(() => _planAheadMode = v),
                onSelectMonth: (m) => setState(() => _selectedMonth = m),
                onToggleVariant: (v) {
                  setState(() => _useHighVariant = v);
                  vm.loadRouteDetail(route.id, useHighVariant: v);
                },
              );

              final packStrip = _PackCallStrip(
                packCall: summary.packCall,
                underfoot: summary.underfoot,
                isDark: isDark,
              );

              final mapAndScrubber = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Map Mode Toggle + Map Card
                  Row(
                    children: [
                      SizedBox(
                        width: 176,
                        child: InstrumentSegmentedBar<bool>(
                          key: const ValueKey('trail_2d_3d_toggle'),
                          dense: true,
                          segments: const [
                            InstrumentSegment(value: false, label: '2D Topo'),
                            InstrumentSegment(value: true, label: '3D Terrain'),
                          ],
                          selected: _show3d,
                          onSelected: (v) {
                            setState(() => _show3d = v);
                            if (widget.isActiveTab) {
                              widget.onMapModeChanged?.call(v);
                            }
                          },
                        ),
                      ),
                      const Spacer(),
                      if (summary.isForecastUncertain)
                        const ForecastUncertainBadge(),
                    ],
                  ),
                  const SizedBox(height: 8),

                  Container(
                    height: mapHeight,
                    decoration: BoxDecoration(
                      color: TrailColors.abyssBg,
                      borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                      border: Border.all(color: border, width: 1),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      children: [
                        if (_show3d)
                          Trail3DMapView(
                            route: route,
                            points: points,
                            pointUnderfoot: pointUnderfoot,
                            scrubLat: telemetry.lat,
                            scrubLon: telemetry.lon,
                          )
                        else
                          _Route2DUnderfootMap(
                            route: route,
                            points: points,
                            pointUnderfoot: pointUnderfoot,
                            telemetry: telemetry,
                            focusedPoiId: vm.focusedPoiId,
                            onTapPoi: (poi) => vm.setFocusedPoi(
                              vm.focusedPoiId == poi.id ? null : poi.id,
                            ),
                          ),

                        // Floating Live Weather Pill anchored cleanly over map
                        Positioned(
                          top: 8,
                          left: 8,
                          right: 8,
                          child: Align(
                            alignment: Alignment.topLeft,
                            child: _FloatingLiveWeatherPill(
                              key: const ValueKey('floating_live_weather_pill'),
                              telemetry: telemetry,
                              isDark: isDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  if (focusedPoi != null) ...[
                    const SizedBox(height: 8),
                    _SelectedPoiCard(
                      poi: focusedPoi,
                      onClose: () => vm.setFocusedPoi(null),
                      onOpenMaps: () => _openGoogleMapsPoi(context, focusedPoi),
                    ),
                  ],

                  const SizedBox(height: 8),

                  // Tight 4-Metric Strip directly above Elevation Chart
                  _FourMetricScrubStrip(
                    telemetry: telemetry,
                    isDark: isDark,
                  ),

                  const SizedBox(height: 8),

                  // Smooth Underfoot-Coloured Elevation Profile
                  TrailElevationChart(
                    points: points,
                    pointUnderfoot: pointUnderfoot,
                    stageDistanceKms:
                        route.stops.map((s) => s.km).toList(),
                    scrubFraction: vm.scrubFraction,
                    onScrubChanged: vm.setScrubFraction,
                    clagAltitudeM: telemetry.clagAltitudeM,
                    freezingLevelM: telemetry.freezingLevelM,
                    highPointM: route.highPointM,
                  ),
                ],
              );

              final poisSection = _PoisListSection(
                pois: route.pois,
                focusedPoiId: vm.focusedPoiId,
                onTapPoi: (poi) {
                  vm.setFocusedPoi(poi.id);
                  if (route.distanceKm > 0) {
                    vm.setScrubFraction(poi.km / route.distanceKm);
                  }
                },
                onOpenMaps: (poi) => _openGoogleMapsPoi(context, poi),
                colors: colors,
                border: border,
              );

              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1200),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
                    child: isDesktop
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 56, child: mapAndScrubber),
                              const SizedBox(width: 16),
                              Expanded(
                                flex: 44,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    headerCard,
                                    const SizedBox(height: 10),
                                    packStrip,
                                    const SizedBox(height: 10),
                                    poisSection,
                                  ],
                                ),
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              headerCard,
                              const SizedBox(height: 10),
                              packStrip,
                              const SizedBox(height: 10),
                              mapAndScrubber,
                              const SizedBox(height: 12),
                              poisSection,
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

class _RouteHeaderBlock extends StatelessWidget {
  const _RouteHeaderBlock({
    required this.route,
    required this.allRoutes,
    required this.summary,
    required this.planAheadMode,
    required this.selectedMonth,
    required this.useHighVariant,
    required this.onSelectRoute,
    required this.onTogglePlanAhead,
    required this.onSelectMonth,
    required this.onToggleVariant,
  });

  final TrailRoute route;
  final List<TrailRoute> allRoutes;
  final TrailRouteSummary summary;
  final bool planAheadMode;
  final int selectedMonth;
  final bool useHighVariant;
  final ValueChanged<String> onSelectRoute;
  final ValueChanged<bool> onTogglePlanAhead;
  final ValueChanged<int> onSelectMonth;
  final ValueChanged<bool> onToggleVariant;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final border = TrailColors.border(context);
    final monthData = route.monthlySeason.isNotEmpty
        ? route.monthlySeason[(selectedMonth - 1).clamp(0, 11)]
        : null;

    return AtmosphericGlassCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: route.id,
                    isDense: true,
                    isExpanded: true,
                    style: TrailTypography.label(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: colors.onSurface,
                    ),
                    items: allRoutes
                        .map(
                          (r) => DropdownMenuItem<String>(
                            value: r.id,
                            child: Text(
                              r.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (id) {
                      if (id != null) onSelectRoute(id);
                    },
                  ),
                ),
              ),
              if (route.variant != null) ...[
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(
                    useHighVariant
                        ? route.variant!.highLabel
                        : route.variant!.lowLabel,
                  ),
                  selected: useHighVariant,
                  onSelected: onToggleVariant,
                ),
              ],
            ],
          ),
          const SizedBox(height: 3),
          Text(
            '${TrailUnits.formatMiles(route.distanceKm, decimals: 0)} · ${TrailUnits.formatAscentM(route.ascentM)} · ${route.annualHikersLabel}',
            style: TrailTypography.mono(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: TrailColors.ukmoCyan,
            ),
          ),
          if (route.synopsis.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              route.synopsis,
              style: TrailTypography.label(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 8),
          InstrumentSegmentedBar<bool>(
            dense: true,
            segments: const [
              InstrumentSegment(value: false, label: 'Going Now (7d)'),
              InstrumentSegment(value: true, label: 'Plan Ahead (12-Mo)'),
            ],
            selected: planAheadMode,
            onSelected: onTogglePlanAhead,
          ),
          if (planAheadMode && route.monthlySeason.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: route.monthlySeason.map((m) {
                final selected = m.monthIndex == selectedMonth;
                final col = TrailColors.forSeasonSuitability(m.suitability);
                return Expanded(
                  child: GestureDetector(
                    onTap: () => onSelectMonth(m.monthIndex),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 1.5),
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      decoration: BoxDecoration(
                        color: selected
                            ? col.withValues(alpha: 0.28)
                            : col.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: selected ? col : border,
                          width: selected ? 1.4 : 0.8,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        m.shortLabel,
                        style: TrailTypography.mono(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: selected ? col : colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            if (monthData != null) ...[
              const SizedBox(height: 7),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: TrailColors.bg(context),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      children: [
                        Text(
                          '${monthData.suitability.label} · ${monthData.typicalTempLabel}',
                          style: TrailTypography.mono(
                            fontSize: 11,
                            color: TrailColors.forSeasonSuitability(
                              monthData.suitability,
                            ),
                          ),
                        ),
                        Text(
                          'Daylight ${monthData.daylightLabel}',
                          style: TrailTypography.mono(
                            fontSize: 11,
                            color: colors.onSurface,
                          ),
                        ),
                        Text(
                          'Midges: ${monthData.midgeRisk.label}',
                          style: TrailTypography.mono(
                            fontSize: 11,
                            color: TrailColors.forMidgeRisk(
                              monthData.midgeRisk,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      monthData.gearCue,
                      style: TrailTypography.label(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _PackCallStrip extends StatelessWidget {
  const _PackCallStrip({
    required this.packCall,
    required this.underfoot,
    required this.isDark,
  });

  final TrailPackCall packCall;
  final UnderfootState underfoot;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final ufColor = TrailColors.forUnderfoot(underfoot, isDark: isDark);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: AtmosphericGlassCard(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.hiking_rounded, size: 13, color: ufColor),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        'FOOTWEAR & LEGS',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TrailTypography.mono(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: ufColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  packCall.footwearTitle,
                  style: TrailTypography.label(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  packCall.footwearDetail,
                  style: TrailTypography.label(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: AtmosphericGlassCard(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.backpack_outlined,
                      size: 13,
                      color: TrailColors.ukmoCyan,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        'SHELL & SLEEP',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TrailTypography.mono(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: TrailColors.ukmoCyan,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  packCall.shellAndCampTitle,
                  style: TrailTypography.label(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  packCall.shellAndCampDetail,
                  style: TrailTypography.label(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
      ),
    );
  }
}

class _Route2DUnderfootMap extends StatelessWidget {
  const _Route2DUnderfootMap({
    required this.route,
    required this.points,
    required this.pointUnderfoot,
    required this.telemetry,
    required this.focusedPoiId,
    required this.onTapPoi,
  });

  final TrailRoute route;
  final List<TrailTrackPoint> points;
  final List<UnderfootState> pointUnderfoot;
  final TrailPointTelemetry telemetry;
  final String? focusedPoiId;
  final ValueChanged<TrailPoi> onTapPoi;

  @override
  Widget build(BuildContext context) {
    final center = points.isNotEmpty
        ? LatLng(
            points.map((p) => p.lat).reduce((a, b) => a + b) / points.length,
            points.map((p) => p.lon).reduce((a, b) => a + b) / points.length,
          )
        : LatLng(route.startPoint.lat, route.startPoint.lon);

    final glowLines = <Polyline>[];
    final coreLines = <Polyline>[];
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1];
      final b = points[i];
      final uf = i < pointUnderfoot.length
          ? pointUnderfoot[i]
          : UnderfootState.damp;
      final col = TrailColors.forUnderfoot(uf);
      glowLines.add(
        Polyline(
          points: [LatLng(a.lat, a.lon), LatLng(b.lat, b.lon)],
          strokeWidth: 7.5,
          color: col.withValues(alpha: 0.22),
        ),
      );
      coreLines.add(
        Polyline(
          points: [LatLng(a.lat, a.lon), LatLng(b.lat, b.lon)],
          strokeWidth: 3.6,
          color: col,
        ),
      );
    }

    return FlutterMap(
      key: ValueKey('trail_2d_map_${route.id}_${points.length}'),
      options: MapOptions(
        initialCenter: center,
        initialZoom: route.category == TrailCategory.peak ? 11.4 : 8.3,
      ),
      children: [
        TrailColors.buildDarkTopoTileLayer(),
        if (glowLines.isNotEmpty) PolylineLayer(polylines: glowLines),
        if (coreLines.isNotEmpty) PolylineLayer(polylines: coreLines),
        MarkerLayer(
          markers: [
            for (final poi in route.pois)
              Marker(
                point: LatLng(poi.lat, poi.lon),
                width: 28,
                height: 28,
                child: GestureDetector(
                  onTap: () => onTapPoi(poi),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: TrailColors.cardSurface.withValues(alpha: 0.94),
                          border: Border.all(
                            color: focusedPoiId == poi.id
                                ? TrailColors.ukmoCyan
                                : TrailColors.hairline,
                            width: focusedPoiId == poi.id ? 2 : 1.2,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          TrailColors.iconForPoi(poi.category),
                          size: 13,
                          color: focusedPoiId == poi.id
                              ? TrailColors.ukmoCyan
                              : Colors.white,
                        ),
                      ),
                      if (poi.bookAhead)
                        Positioned(
                          right: 0,
                          top: 0,
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: TrailColors.amberWarn,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            Marker(
              key: const ValueKey('trail_map_scrubber_marker'),
              point: LatLng(telemetry.lat, telemetry.lon),
              width: 22,
              height: 22,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: TrailColors.ukmoCyan.withValues(alpha: 0.3),
                  border: Border.all(color: TrailColors.ukmoCyan, width: 2.5),
                ),
                child: Center(
                  child: Container(
                    width: 7,
                    height: 7,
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
    );
  }
}

class _FloatingLiveWeatherPill extends StatelessWidget {
  const _FloatingLiveWeatherPill({
    super.key,
    required this.telemetry,
    required this.isDark,
  });

  final TrailPointTelemetry telemetry;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final skyColor = TrailColors.forSky(telemetry.skyCondition);
    final ufColor =
        TrailColors.forUnderfoot(telemetry.underfootState, isDark: isDark);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: TrailColors.abyssBg.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: TrailColors.hairline),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Icon(
            TrailColors.iconForSky(telemetry.skyCondition),
            size: 13,
            color: skyColor,
          ),
          Text(
            '${telemetry.skyCondition.label} · ${telemetry.precipMmH.toStringAsFixed(1)} mm/h · ${telemetry.tempC.round()}°C',
            style: TrailTypography.mono(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          Text(
            telemetry.underfootState.label,
            style: TrailTypography.mono(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: ufColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _FourMetricScrubStrip extends StatelessWidget {
  const _FourMetricScrubStrip({
    required this.telemetry,
    required this.isDark,
  });

  final TrailPointTelemetry telemetry;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final border = TrailColors.border(context);
    final colors = Theme.of(context).colorScheme;
    final ufColor =
        TrailColors.forUnderfoot(telemetry.underfootState, isDark: isDark);
    final skyColor = TrailColors.forSky(telemetry.skyCondition);

    return Container(
      key: const ValueKey('trail_telemetry_strip'),
      decoration: BoxDecoration(
        color: TrailColors.surface(context),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _cell(
              context,
              label: 'DIST & ELEV',
              child: Text(
                '${TrailUnits.formatMiles(telemetry.distanceKm)} · ${telemetry.eleM.round()}m',
                maxLines: 1,
                style: TrailTypography.mono(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: TrailColors.ukmoCyan,
                ),
              ),
            ),
            Container(width: 1, color: border),
            _cell(
              context,
              label: 'SKY',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    TrailColors.iconForSky(telemetry.skyCondition),
                    size: 11,
                    color: skyColor,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '${telemetry.skyCondition.shortWord} · ${telemetry.precipMmH.toStringAsFixed(1)}',
                    maxLines: 1,
                    style: TrailTypography.mono(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: skyColor,
                    ),
                  ),
                ],
              ),
            ),
            Container(width: 1, color: border),
            _cell(
              context,
              label: 'WIND',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Transform.rotate(
                    angle: (telemetry.windDirDeg + 180) * math.pi / 180,
                    child: Icon(
                      Icons.navigation_rounded,
                      size: 10,
                      color: colors.onSurface,
                    ),
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '${telemetry.windMph.round()}/${telemetry.gustMph.round()} ${telemetry.windCompass}',
                    maxLines: 1,
                    style: TrailTypography.mono(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: colors.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            Container(width: 1, color: border),
            _cell(
              context,
              label: 'UNDERFOOT',
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: ufColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: ufColor.withValues(alpha: 0.5)),
                ),
                child: Text(
                  telemetry.underfootState.label,
                  maxLines: 1,
                  style: TrailTypography.mono(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: ufColor,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cell(
    BuildContext context, {
    required String label,
    required Widget child,
  }) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TrailTypography.mono(
                fontSize: 8.5,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: child,
            ),
          ],
        ),
      ),
    );
  }
}

class _SelectedPoiCard extends StatelessWidget {
  const _SelectedPoiCard({
    required this.poi,
    required this.onClose,
    required this.onOpenMaps,
  });

  final TrailPoi poi;
  final VoidCallback onClose;
  final VoidCallback onOpenMaps;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AtmosphericGlassCard(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                TrailColors.iconForPoi(poi.category),
                size: 16,
                color: TrailColors.ukmoCyan,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${poi.name} · ${TrailUnits.formatMiles(poi.km)}',
                  style: TrailTypography.label(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (poi.bookAhead)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: TrailColors.amberWarn.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: TrailColors.amberWarn.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    'Book Ahead',
                    style: TrailTypography.mono(
                      fontSize: 9.5,
                      color: TrailColors.amberWarn,
                    ),
                  ),
                ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close_rounded, size: 17),
                onPressed: onClose,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            poi.note,
            style: TrailTypography.label(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: poi.tags
                      .map(
                        (t) => Text(
                          t,
                          style: TrailTypography.mono(
                            fontSize: 10.5,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
              OutlinedButton(
                onPressed: onOpenMaps,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  minimumSize: const Size(0, 30),
                ),
                child: const Text('Open in Google Maps ↗'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PoisListSection extends StatelessWidget {
  const _PoisListSection({
    required this.pois,
    required this.focusedPoiId,
    required this.onTapPoi,
    required this.onOpenMaps,
    required this.colors,
    required this.border,
  });

  final List<TrailPoi> pois;
  final String? focusedPoiId;
  final ValueChanged<TrailPoi> onTapPoi;
  final ValueChanged<TrailPoi> onOpenMaps;
  final ColorScheme colors;
  final Color border;

  @override
  Widget build(BuildContext context) {
    if (pois.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'CURATED STOPS & POIS (${pois.length})',
          style: TrailTypography.mono(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 6),
        for (final poi in pois) ...[
          AtmosphericGlassCard(
            onTap: () => onTapPoi(poi),
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      TrailColors.iconForPoi(poi.category),
                      size: 15,
                      color: focusedPoiId == poi.id
                          ? TrailColors.ukmoCyan
                          : colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        poi.name,
                        style: TrailTypography.label(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      TrailUnits.formatMiles(poi.km),
                      style: TrailTypography.mono(
                        fontSize: 10.5,
                        color: TrailColors.ukmoCyan,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  poi.note,
                  style: TrailTypography.label(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (poi.bookAhead)
                            Text(
                              'Book Ahead',
                              style: TrailTypography.mono(
                                fontSize: 10,
                                color: TrailColors.amberWarn,
                              ),
                            ),
                          for (final t in poi.tags)
                            Text(
                              t,
                              style: TrailTypography.mono(
                                fontSize: 10,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => onOpenMaps(poi),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        minimumSize: const Size(0, 28),
                      ),
                      child: const Text('Open in Google Maps ↗'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}
