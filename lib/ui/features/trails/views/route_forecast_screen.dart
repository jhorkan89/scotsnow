import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/trail_models.dart';
import '../../../../domain/use_cases/trail_weather_analytics.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/view_models/app_state_view_model.dart';
import '../../../core/widgets/atmospheric_glass.dart';
import '../../../core/widgets/instrument_panel.dart';
import '../../../core/widgets/scotsnow_drawer.dart';
import '../view_models/trails_view_model.dart';
import '../widgets/trail_chrome.dart';
import '../widgets/trail_theme.dart';
import '../widgets/trail_waymarker_badge.dart';

enum TrailForecastWindow {
  h24('24h'),
  h72('72h'),
  d7('7 Days');

  const TrailForecastWindow(this.label);
  final String label;
}

/// Tab 2 in Trails Mode: "Where in the UK is dry this week?"
class RouteForecastScreen extends StatefulWidget {
  const RouteForecastScreen({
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
  State<RouteForecastScreen> createState() => _RouteForecastScreenState();
}

class _RouteForecastScreenState extends State<RouteForecastScreen> {
  TrailForecastWindow _window = TrailForecastWindow.h72;
  bool _showMap = false;

  ({double ukmo, double ecmwf, double gfs}) _rainForWindow(
    TrailForecastBriefing? briefing,
  ) {
    final anchor = briefing?.highAnchor;
    if (anchor == null) return (ukmo: 0.0, ecmwf: 0.0, gfs: 0.0);
    switch (_window) {
      case TrailForecastWindow.h24:
        return (
          ukmo: anchor.rain24hUkmo,
          ecmwf: anchor.rain24hEcmwf,
          gfs: anchor.rain24hGfs,
        );
      case TrailForecastWindow.h72:
        return (
          ukmo: anchor.rain72hUkmo,
          ecmwf: anchor.rain72hEcmwf,
          gfs: anchor.rain72hGfs,
        );
      case TrailForecastWindow.d7:
        return (
          ukmo: anchor.rain7dUkmo,
          ecmwf: anchor.rain7dEcmwf,
          gfs: anchor.rain7dGfs,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.appState, widget.trailsViewModel]),
      builder: (context, _) {
        final vm = widget.trailsViewModel;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final colors = Theme.of(context).colorScheme;

        // Surface user-imported .gpx routes at the top, then sort bundled routes driest-first
        final custom = vm.customRoutes;
        final bundled = vm.allRoutes
            .where((r) => !r.isCustomGpx)
            .toList()
          ..sort((a, b) {
            final ra = _rainForWindow(vm.briefingFor(a.id));
            final rb = _rainForWindow(vm.briefingFor(b.id));
            final ca = (ra.ukmo + ra.ecmwf + ra.gfs) / 3.0;
            final cb = (rb.ukmo + rb.ecmwf + rb.gfs) / 3.0;
            return ca.compareTo(cb);
          });
        final ordered = [...custom, ...bundled];

        return Scaffold(
          drawer: ScotSnowDrawer(viewModel: widget.appState),
          appBar: TrailsAppBar(
            titleText: 'Route Forecast',
            sosTrailName: vm.activeSosTrailName,
            sosFallbackPoint: vm.activeSosTrailPoint,
            extraActions: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: SizedBox(
                  width: 96,
                  child: InstrumentSegmentedBar<bool>(
                    key: const ValueKey('route_forecast_view_toggle'),
                    dense: true,
                    segments: const [
                      InstrumentSegment(value: false, label: 'List'),
                      InstrumentSegment(value: true, label: 'Map'),
                    ],
                    selected: _showMap,
                    onSelected: (v) {
                      setState(() => _showMap = v);
                      if (widget.isActiveTab) {
                        widget.onMapModeChanged?.call(v);
                      }
                    },
                  ),
                ),
              ),
            ],
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                    child: InstrumentSegmentedBar<TrailForecastWindow>(
                      dense: true,
                      segments: TrailForecastWindow.values
                          .map(
                            (w) => InstrumentSegment(value: w, label: w.label),
                          )
                          .toList(),
                      selected: _window,
                      onSelected: (w) => setState(() => _window = w),
                    ),
                  ),
                  Expanded(
                    child: _showMap
                        ? _buildUkMap(ordered, vm, isDark)
                        : RefreshIndicator(
                            onRefresh: () =>
                                vm.refreshOverview(forceRefresh: true),
                            child: ListView.separated(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
                              itemCount: ordered.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 12),
                              itemBuilder: (context, index) {
                                final route = ordered[index];
                                final briefing = vm.briefingFor(route.id);
                                final rain = _rainForWindow(briefing);
                                final high = briefing?.highAnchor;
                                final bog = high != null
                                    ? TrailWeatherAnalytics.classifyBogFactor(
                                        high.past72hRainMm,
                                      )
                                    : BogFactor.damp;
                                final clag = high != null
                                    ? TrailWeatherAnalytics.computeClagAltitudeM(
                                        anchorEleM: high.eleM.toDouble(),
                                        tempC: high.currentTempC,
                                        dewPointC: high.currentDewPointC,
                                      )
                                    : null;
                                final bestDay =
                                    TrailWeatherAnalytics.bestDayLabel72h(
                                  briefing,
                                );
                                final verdict =
                                    TrailWeatherAnalytics.evaluateRouteVerdict(
                                  route: route,
                                  briefing: briefing,
                                );
                                final verdictColor = TrailColors.forVerdict(
                                  verdict,
                                  isDark: isDark,
                                );

                                return AtmosphericGlassCard(
                                  onTap: () =>
                                      context.push('/trails/${route.id}'),
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          TrailWaymarkerBadge(
                                            type: route.waymarkerType,
                                            size: 30,
                                            accentColor: verdictColor,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  route.name,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: AppTheme.displayStyle(
                                                    fontSize: 15.5,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                                Text(
                                                  '${route.region} · ${TrailUnits.formatMiles(route.distanceKm)}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: AppTheme.bodyStyle(
                                                    fontSize: 11.5,
                                                    color: colors
                                                        .onSurfaceVariant,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: TrailColors.ukmoCyan
                                                  .withValues(alpha: 0.14),
                                              borderRadius:
                                                  BorderRadius.circular(5),
                                              border: Border.all(
                                                color: TrailColors.ukmoCyan
                                                    .withValues(alpha: 0.45),
                                              ),
                                            ),
                                            child: Text(
                                              'Best: $bestDay',
                                              style: AppTheme.telemetryStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w800,
                                                color: TrailColors.ukmoCyan,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      TrailModelRainBars(
                                        ukmoRainMm: rain.ukmo,
                                        ecmwfRainMm: rain.ecmwf,
                                        gfsRainMm: rain.gfs,
                                        dayOffset:
                                            _window == TrailForecastWindow.d7
                                                ? 4
                                                : 0,
                                        compact: true,
                                      ),
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        children: [
                                          _MiniStat(
                                            label:
                                                'Gusts ${TrailUnits.formatWindMph(high?.currentGustMph)}',
                                            color: colors.onSurface,
                                          ),
                                          _MiniStat(
                                            label: clag != null
                                                ? 'Clag ${TrailUnits.formatElevationM(clag)} vs ${TrailUnits.formatElevationM(route.highPointM)}'
                                                : 'High ${TrailUnits.formatElevationM(route.highPointM)}',
                                            color: clag != null &&
                                                    clag < route.highPointM
                                                ? TrailColors.amberWarn
                                                : colors.onSurfaceVariant,
                                          ),
                                          _MiniStat(
                                            label: 'Bog: ${bog.label}',
                                            color: TrailColors.forBogFactor(
                                              bog,
                                              isDark: isDark,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildUkMap(
    List<TrailRoute> routes,
    TrailsViewModel vm,
    bool isDark,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          border: Border.all(color: TrailColors.border(context)),
        ),
        clipBehavior: Clip.antiAlias,
        child: FlutterMap(
          key: const ValueKey('route_forecast_uk_map'),
          options: const MapOptions(
            initialCenter: LatLng(55.4, -3.3),
            initialZoom: 5.9,
          ),
          children: [
            TrailColors.buildOsmTileLayer(),
            MarkerLayer(
              markers: routes.map((route) {
                final briefing = vm.briefingFor(route.id);
                final verdict = TrailWeatherAnalytics.evaluateRouteVerdict(
                  route: route,
                  briefing: briefing,
                );
                final color = TrailColors.forVerdict(verdict, isDark: isDark);
                final lat = (route.startPoint.lat + route.endPoint.lat) * 0.5;
                final lon = (route.startPoint.lon + route.endPoint.lon) * 0.5;

                return Marker(
                  point: LatLng(lat, lon),
                  width: 118,
                  height: 36,
                  child: GestureDetector(
                    onTap: () => _showQuickPreview(route, briefing, verdict),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: TrailColors.abyssBg.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: color, width: 1.3),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: color,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              route.name.split(' ').take(2).join(' '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.telemetryStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  void _showQuickPreview(
    TrailRoute route,
    TrailForecastBriefing? briefing,
    TrailVerdict verdict,
  ) {
    final rain = _rainForWindow(briefing);
    final avgRain = (rain.ukmo + rain.ecmwf + rain.gfs) / 3.0;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  route.name,
                  style: AppTheme.displayStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${verdict.label} · ${_window.label} avg rain: ${TrailUnits.formatRainMm(avgRain)}',
                  style: AppTheme.telemetryStyle(
                    fontSize: 12.5,
                    color: TrailColors.ukmoCyan,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      context.push('/trails/${route.id}');
                    },
                    child: const Text('Open Route Details →'),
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

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        label,
        style: AppTheme.telemetryStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
