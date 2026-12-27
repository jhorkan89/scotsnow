import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/models/ski_hill.dart';
import 'package:scotsnow/domain/use_cases/send_it_calculator.dart';
import 'package:scotsnow/domain/use_cases/trip_planner_engine.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/utils/external_launcher.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/atmospheric_glass.dart';
import 'package:scotsnow/ui/core/widgets/instrument_panel.dart';
import 'package:scotsnow/ui/core/widgets/resort_logo_avatar.dart';
import 'package:scotsnow/ui/core/widgets/scaled_snow_bars.dart';
import 'package:scotsnow/ui/core/widgets/wind_direction_badge.dart';
import 'package:scotsnow/ui/features/maps/snow_3d_map_view.dart';
import 'package:scotsnow/ui/features/snow_tracker/widgets/scotland_snow_map.dart';

enum SnowWindow {
  h24('Next 24h'),
  h72('Next 72h'),
  d7('Next 7 Days');

  const SnowWindow(this.label);
  final String label;
}

/// Tab 2: Dedicated Multi-Model Snow Forecast Hub + Hybrid Scotland Snow Map.
class SnowTrackerScreen extends StatefulWidget {
  const SnowTrackerScreen({super.key, required this.viewModel});

  final AppStateViewModel viewModel;

  /// Filters out elapsed past calendar days (e.g., yesterday after midnight).
  static List<DailyMountainSummary> filterActiveDaily(
    List<DailyMountainSummary> days, {
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    final today = DateTime.utc(ref.year, ref.month, ref.day);
    return days
        .where((d) {
          final dayDate = DateTime.utc(d.date.year, d.date.month, d.date.day);
          return !dayDate.isBefore(today);
        })
        .take(7)
        .toList();
  }

  /// Exact sum of the displayed daily rows so 7-Day header == sum of 7 rows.
  static ({double ukmo, double ecmwf, double gfs, double consensus})
      sevenDayTotalsFromDaily(List<DailyMountainSummary> activeDays) {
    var ukmo = 0.0;
    var ecmwf = 0.0;
    var gfs = 0.0;
    var consensus = 0.0;
    for (final d in activeDays) {
      ukmo += d.ukmoSnowCm;
      ecmwf += d.ecmwfSnowCm;
      gfs += d.gfsSnowCm;
      consensus += d.averageSnowCm;
    }
    return (ukmo: ukmo, ecmwf: ecmwf, gfs: gfs, consensus: consensus);
  }

  @override
  State<SnowTrackerScreen> createState() => _SnowTrackerScreenState();
}

class _SnowTrackerScreenState extends State<SnowTrackerScreen> {
  SnowWindow _window = SnowWindow.h72;
  HillCategory _selectedCategory = HillCategory.scottishBig5;
  bool _showMap = false;
  SnowMapLayer _mapLayer = SnowMapLayer.pins;
  String? _expandedHillId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final hills = widget.viewModel.allHills
            .where((h) => h.category == _selectedCategory)
            .map((h) => widget.viewModel.getHillSummary(h.id))
            .whereType<HillSummaryItem>()
            .toList()
          ..sort((a, b) => _windowSnow(b).compareTo(_windowSnow(a)));

        return Scaffold(
          appBar: AppBar(
            title: const Text('Snow Forecast'),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: SizedBox(
                  width: 122,
                  child: InstrumentSegmentedBar<bool>(
                    key: const ValueKey('snow_view_toggle'),
                    dense: true,
                    segments: const [
                      InstrumentSegment(value: false, label: 'List'),
                      InstrumentSegment(value: true, label: 'Map'),
                    ],
                    selected: _showMap,
                    onSelected: (v) => setState(() => _showMap = v),
                  ),
                ),
              ),
            ],
          ),
          body: Column(
            children: [
              if (!(_showMap && _mapLayer != SnowMapLayer.pins))
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      InstrumentSegmentedBar<HillCategory>(
                        segments: HillCategory.values
                            .map(
                              (category) => InstrumentSegment(
                                value: category,
                                label: category.label,
                              ),
                            )
                            .toList(),
                        selected: _selectedCategory,
                        onSelected: (category) => setState(() {
                          _selectedCategory = category;
                          _expandedHillId = null;
                        }),
                      ),
                      const SizedBox(height: 8),
                      InstrumentSegmentedBar<SnowWindow>(
                        dense: true,
                        segments: SnowWindow.values
                            .map(
                              (w) => InstrumentSegment(
                                value: w,
                                label: w.label,
                              ),
                            )
                            .toList(),
                        selected: _window,
                        onSelected: (w) => setState(() => _window = w),
                      ),
                      if (!_showMap) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Live Open-Meteo feeds (UKMO vs ECMWF vs GFS) at Slopes elevation — tap any card for 7-day breakdown.',
                          style: AppTheme.bodyStyle(
                            fontSize: 12,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              Expanded(
                child: _showMap
                    ? ScotlandSnowMap(
                        hills: hills,
                        selectedCategory: _selectedCategory,
                        snowForHill: _windowSnow,
                        windowLabel: _window.label,
                        onLayerChanged: (l) => setState(() => _mapLayer = l),
                        onLaunch3D: () => showFullscreenSnow3DMap(
                          context,
                          viewModel: widget.viewModel,
                          initialHillId: hills.isNotEmpty
                              ? hills.first.hill.id
                              : 'cairngorm',
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () =>
                            widget.viewModel.refresh(forceRefresh: true),
                        child: ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                          itemCount: hills.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final item = hills[index];
                            final fc = item.forecast;
                            final activeDays = fc == null
                                ? const <DailyMountainSummary>[]
                                : SnowTrackerScreen.filterActiveDaily(fc.daily);
                            final avg = _windowSnow(item);
                            final totals = _modelValues(fc, activeDays);
                            final scale = SnowScaleSpec.compute(
                              math.max(
                                totals.ukmo,
                                math.max(totals.ecmwf, totals.gfs),
                              ),
                              minCeiling: 10.0,
                              step: _window == SnowWindow.h24 ? 5.0 : 10.0,
                            );
                            final isExpanded = _expandedHillId == item.hill.id;

                            return StaggeredEntrance(
                              key: ValueKey(
                                '${_selectedCategory.name}_${_window.name}_${item.hill.id}',
                              ),
                              index: index,
                              child: TactilePressScale(
                                child: AtmosphericGlassCard(
                                  glowColor: avg >= 5.0
                                      ? AppTheme.heavySnowColor(isDark)
                                      : AppTheme.neutralStatusColor(isDark),
                                  onTap: () {
                                    setState(() {
                                      _expandedHillId =
                                          isExpanded ? null : item.hill.id;
                                    });
                                  },
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          ResortLogoAvatar(
                                            hill: item.hill,
                                            size: 36,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  item.hill.name,
                                                  style: AppTheme.displayStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 16,
                                                  ),
                                                ),
                                                Text(
                                                  '${item.hill.region} • Slopes ${item.hill.slopesElevationM}m',
                                                  style: AppTheme.telemetryStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    letterSpacing: 0,
                                                    color:
                                                        colors.onSurfaceVariant,
                                                  ),
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ],
                                            ),
                                          ),
                                          Text(
                                            '${avg.toStringAsFixed(1)} cm',
                                            style: AppTheme.telemetryStyle(
                                              fontSize: 19,
                                              fontWeight: FontWeight.w900,
                                              color: colors.primary,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Icon(
                                            isExpanded
                                                ? Icons.expand_less_rounded
                                                : Icons.expand_more_rounded,
                                            size: 20,
                                            color: colors.onSurfaceVariant,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),
                                      _ScaledComparisonGroup(
                                        ukmo: totals.ukmo,
                                        ecmwf: totals.ecmwf,
                                        gfs: totals.gfs,
                                        scale: scale,
                                        isDark: isDark,
                                      ),
                                      if (fc != null) ...[
                                        const SizedBox(height: 8),
                                        Builder(
                                          builder: (context) {
                                            final agreement =
                                                _windowAgreement(fc);
                                            final freezeLabel =
                                                _windowFreezeLabel(
                                              fc,
                                              activeDays,
                                            );
                                            final windRisk = _windowWindRisk(
                                              item,
                                              fc,
                                              activeDays,
                                            );
                                            final agreeColor =
                                                _agreementColor(
                                              agreement,
                                              isDark,
                                            );
                                            final windColor = _windRiskColor(
                                              windRisk,
                                              isDark,
                                            );
                                            final agreeIcon = switch (agreement) {
                                              SnowModelAgreement.agree =>
                                                Icons.check_circle_outline_rounded,
                                              SnowModelAgreement.spread =>
                                                Icons.compare_arrows_rounded,
                                              SnowModelAgreement.trace =>
                                                Icons.remove_circle_outline_rounded,
                                            };
                                            return Row(
                                              children: [
                                                Icon(
                                                  agreeIcon,
                                                  size: 13.5,
                                                  color: agreeColor,
                                                ),
                                                const SizedBox(width: 4),
                                                Expanded(
                                                  child: Text.rich(
                                                    TextSpan(
                                                      style: AppTheme.bodyStyle(
                                                        fontSize: 11.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                      children: [
                                                        TextSpan(
                                                          text: agreement.label,
                                                          style: TextStyle(
                                                            color: agreeColor,
                                                          ),
                                                        ),
                                                        TextSpan(
                                                          text:
                                                              ' • $freezeLabel • ',
                                                          style: TextStyle(
                                                            color: colors
                                                                .onSurfaceVariant,
                                                          ),
                                                        ),
                                                        TextSpan(
                                                          text:
                                                              windRisk.shortLabel,
                                                          style: TextStyle(
                                                            color: windColor,
                                                          ),
                                                        ),
                                                        if (HillForecast.hasWindScourRisk(
                                                          snowCm: avg,
                                                          gustMph: _windowPeakGust(
                                                            fc,
                                                            activeDays,
                                                          ),
                                                        ))
                                                          TextSpan(
                                                            text:
                                                                ' • Wind-Scour Risk',
                                                            style: TextStyle(
                                                              color: AppTheme
                                                                  .amberSemantic(
                                                                isDark,
                                                              ),
                                                            ),
                                                          ),
                                                      ],
                                                    ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            );
                                          },
                                        ),
                                      ],
                                      AnimatedCrossFade(
                                        firstChild: const SizedBox.shrink(),
                                        secondChild: fc == null
                                            ? const SizedBox.shrink()
                                            : _ExpandedDailyBreakdown(
                                                hill: item.hill,
                                                forecast: fc,
                                                activeDays: activeDays,
                                                onOpenResort: () =>
                                                    context.push(
                                                  '/hills/${item.hill.id}',
                                                ),
                                              ),
                                        crossFadeState: isExpanded
                                            ? CrossFadeState.showSecond
                                            : CrossFadeState.showFirst,
                                        duration: AppTheme.motionBase,
                                        sizeCurve: AppTheme.motionCurve,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  double _windowSnow(HillSummaryItem item) {
    final fc = item.forecast;
    if (fc == null) return 0;
    switch (_window) {
      case SnowWindow.h24:
        return fc.consensus24hSnowCm;
      case SnowWindow.h72:
        return fc.consensus72hSnowCm;
      case SnowWindow.d7:
        final activeDays = SnowTrackerScreen.filterActiveDaily(fc.daily);
        if (activeDays.isNotEmpty) {
          return SnowTrackerScreen.sevenDayTotalsFromDaily(activeDays)
              .consensus;
        }
        return fc.consensus7dSnowCm;
    }
  }

  ({double ukmo, double ecmwf, double gfs}) _modelValues(
    HillForecast? fc,
    List<DailyMountainSummary> activeDays,
  ) {
    if (fc == null || fc.models.length < 3) {
      return (ukmo: 0.0, ecmwf: 0.0, gfs: 0.0);
    }
    switch (_window) {
      case SnowWindow.h24:
        return (
          ukmo: fc.models[0].next24hCm,
          ecmwf: fc.models[1].next24hCm,
          gfs: fc.models[2].next24hCm,
        );
      case SnowWindow.h72:
        return (
          ukmo: fc.models[0].next72hCm,
          ecmwf: fc.models[1].next72hCm,
          gfs: fc.models[2].next72hCm,
        );
      case SnowWindow.d7:
        if (activeDays.isNotEmpty) {
          final t = SnowTrackerScreen.sevenDayTotalsFromDaily(activeDays);
          return (ukmo: t.ukmo, ecmwf: t.ecmwf, gfs: t.gfs);
        }
        return (
          ukmo: fc.models[0].next7dCm,
          ecmwf: fc.models[1].next7dCm,
          gfs: fc.models[2].next7dCm,
        );
    }
  }

  SnowModelAgreement _windowAgreement(HillForecast fc) {
    switch (_window) {
      case SnowWindow.h24:
        return fc.agreement24h;
      case SnowWindow.h72:
        return fc.agreement72h;
      case SnowWindow.d7:
        return fc.agreement7d;
    }
  }

  int get _windowDayCount {
    switch (_window) {
      case SnowWindow.h24:
        return 1;
      case SnowWindow.h72:
        return 3;
      case SnowWindow.d7:
        return 7;
    }
  }

  String _windowFreezeLabel(
    HillForecast fc,
    List<DailyMountainSummary> activeDays,
  ) {
    if (activeDays.isEmpty) {
      final raw = TripPlannerEngine.formatFreezingLevel(
        fc.currentFreezingLevelM,
        prefix: false,
      );
      return 'Min Freeze $raw';
    }
    double? minFreeze;
    for (final day in activeDays.take(_windowDayCount)) {
      final f = day.minFreezingLevelM;
      if (f != null && (minFreeze == null || f < minFreeze)) {
        minFreeze = f;
      }
    }
    final raw = TripPlannerEngine.formatFreezingLevel(minFreeze, prefix: false);
    return 'Min Freeze $raw';
  }

  double? _windowPeakGust(
    HillForecast fc,
    List<DailyMountainSummary> activeDays,
  ) {
    if (activeDays.isEmpty) return fc.slopesCurrent.gustMph;
    double? maxGust;
    for (final day in activeDays.take(_windowDayCount)) {
      final g = day.slopesMaxGustMph;
      if (g != null && (maxGust == null || g > maxGust)) {
        maxGust = g;
      }
    }
    return maxGust;
  }

  WindHoldRisk _windowWindRisk(
    HillSummaryItem item,
    HillForecast fc,
    List<DailyMountainSummary> activeDays,
  ) {
    if (activeDays.isEmpty) {
      return item.assessment.windRisk;
    }
    final maxGust = _windowPeakGust(fc, activeDays);
    return SendItCalculator.classifyWindRisk(
      maxGust,
      profile: WindProfile.forHill(item.hill),
    );
  }

  static Color _agreementColor(SnowModelAgreement agreement, bool isDark) {
    return switch (agreement) {
      SnowModelAgreement.trace => AppTheme.neutralStatusColor(isDark),
      SnowModelAgreement.agree => AppTheme.emeraldSemantic(isDark),
      SnowModelAgreement.spread => AppTheme.powderViolet,
    };
  }

  static Color _windRiskColor(WindHoldRisk risk, bool isDark) {
    return switch (risk) {
      WindHoldRisk.low => AppTheme.emeraldSemantic(isDark),
      WindHoldRisk.moderate => AppTheme.amberSemantic(isDark),
      WindHoldRisk.high => AppTheme.crimsonSemantic(isDark),
      WindHoldRisk.unknown => AppTheme.neutralStatusColor(isDark),
    };
  }
}

class _ScaledComparisonGroup extends StatelessWidget {
  const _ScaledComparisonGroup({
    required this.ukmo,
    required this.ecmwf,
    required this.gfs,
    required this.scale,
    required this.isDark,
  });

  final double ukmo;
  final double ecmwf;
  final double gfs;
  final SnowScaleSpec scale;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final gridColor = Theme.of(context)
        .colorScheme
        .outlineVariant
        .withValues(alpha: isDark ? 0.45 : 0.65);

    return Column(
      children: [
        Stack(
          children: [
            Positioned.fill(
              left: 48,
              right: 54,
              child: CustomPaint(
                painter: DashedScaleGridPainter(
                  scale: scale,
                  lineColor: gridColor,
                ),
              ),
            ),
            Column(
              children: [
                _ModelRow(
                  label: 'UKMO',
                  valueCm: ukmo,
                  ceilingCm: scale.ceilingCm,
                  color: AppTheme.heavySnowColor(isDark),
                ),
                const SizedBox(height: 5),
                _ModelRow(
                  label: 'ECMWF',
                  valueCm: ecmwf,
                  ceilingCm: scale.ceilingCm,
                  color: AppTheme.powderViolet,
                ),
                const SizedBox(height: 5),
                _ModelRow(
                  label: 'GFS',
                  valueCm: gfs,
                  ceilingCm: scale.ceilingCm,
                  color: AppTheme.emeraldSemantic(isDark),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.only(left: 48, right: 54),
          child: ScaleTickAxisRow(scale: scale),
        ),
      ],
    );
  }
}

class _ExpandedDailyBreakdown extends StatelessWidget {
  const _ExpandedDailyBreakdown({
    required this.hill,
    required this.forecast,
    required this.activeDays,
    required this.onOpenResort,
  });

  final SkiHill hill;
  final HillForecast forecast;
  final List<DailyMountainSummary> activeDays;
  final VoidCallback onOpenResort;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final days = activeDays.isNotEmpty ? activeDays : forecast.daily;
    final maxDayModel = days.fold<double>(
      0.0,
      (best, d) => math.max(
        best,
        math.max(d.ukmoSnowCm, math.max(d.ecmwfSnowCm, d.gfsSnowCm)),
      ),
    );
    final scale = SnowScaleSpec.compute(
      maxDayModel,
      minCeiling: 10.0,
      step: 5.0,
    );
    final gridColor =
        colors.outlineVariant.withValues(alpha: isDark ? 0.45 : 0.65);

    final windyUrl =
        'https://www.windy.com/${hill.latitude}/${hill.longitude}?${hill.latitude},${hill.longitude},11';
    final metOfficeUrl = hill.metOfficeUrl ??
        'https://www.metoffice.gov.uk/weather/specialist-forecasts/mountain';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 22),
        Row(
          children: [
            Expanded(
              child: Text(
                '7-Day Model Breakdown',
                style: AppTheme.displayStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: colors.onSurface,
                ),
              ),
            ),
            _MiniLegendDot(
              color: AppTheme.heavySnowColor(isDark),
              label: 'UKMO',
            ),
            const SizedBox(width: 8),
            const _MiniLegendDot(color: AppTheme.powderViolet, label: 'ECMWF'),
            const SizedBox(width: 8),
            _MiniLegendDot(
              color: AppTheme.emeraldSemantic(isDark),
              label: 'GFS',
            ),
          ],
        ),
        const SizedBox(height: 8),
        Stack(
          children: [
            Positioned.fill(
              left: 48,
              right: 170,
              child: CustomPaint(
                painter: DashedScaleGridPainter(
                  scale: scale,
                  lineColor: gridColor,
                ),
              ),
            ),
            Column(
              children: days.map((day) {
                final label = DateFormat('EEE d').format(day.date);
                final cond = _dailyConditionBadge(day, isDark: isDark);
                final gusts = day.slopesMaxGustMph;
                final windDir = day.dominantWindDirectionDeg;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 48,
                        child: Text(
                          label,
                          style: AppTheme.telemetryStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            TracklessSnowBar(
                              valueCm: day.ukmoSnowCm,
                              ceilingCm: scale.ceilingCm,
                              color: AppTheme.heavySnowColor(isDark),
                            ),
                            const SizedBox(height: 2),
                            TracklessSnowBar(
                              valueCm: day.ecmwfSnowCm,
                              ceilingCm: scale.ceilingCm,
                              color: AppTheme.powderViolet,
                            ),
                            const SizedBox(height: 2),
                            TracklessSnowBar(
                              valueCm: day.gfsSnowCm,
                              ceilingCm: scale.ceilingCm,
                              color: AppTheme.emeraldSemantic(isDark),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      SizedBox(
                        width: 40,
                        child: Text(
                          '${day.averageSnowCm.toStringAsFixed(1)}cm',
                          textAlign: TextAlign.right,
                          style: AppTheme.telemetryStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: colors.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      SizedBox(
                        width: 26,
                        child: Center(
                          child: WindDirectionBadge(
                            speedMph: gusts,
                            windDirectionDeg: windDir,
                            size: 20,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      SizedBox(
                        width: 92,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Icon(cond.icon, size: 12.5, color: cond.color),
                            const SizedBox(width: 3),
                            Flexible(
                              child: Text(
                                cond.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.bodyStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: cond.color,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(left: 48, right: 158),
          child: ScaleTickAxisRow(scale: scale),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: InstrumentActionButton(
                label: 'Windy.com ↗',
                onPressed: () => ExternalLauncher.openUrl(context, windyUrl),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: InstrumentActionButton(
                label: 'Met Office ↗',
                onPressed: () =>
                    ExternalLauncher.openUrl(context, metOfficeUrl),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: InstrumentActionButton(
                label: 'Resort Website ↗',
                onPressed: () =>
                    ExternalLauncher.openUrl(context, hill.websiteUrl),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: onOpenResort,
            child: const Text('Open Resort Detail ›'),
          ),
        ),
      ],
    );
  }

  static ({IconData icon, String label, Color color}) _dailyConditionBadge(
    DailyMountainSummary day, {
    required bool isDark,
  }) {
    final gusts = day.slopesMaxGustMph ?? 0;
    if (gusts >= 45) {
      return (
        icon: Icons.air_rounded,
        label: 'Blown Out',
        color: AppTheme.crimsonSemantic(isDark),
      );
    }
    if (day.averageSnowCm >= 5.0) {
      return (
        icon: Icons.ac_unit_rounded,
        label: 'Heavy Snow',
        color: AppTheme.heavySnowColor(isDark),
      );
    }
    return switch (day.lightState) {
      MountainLightState.bluebird => (
          icon: Icons.wb_sunny_rounded,
          label: 'Bluebird',
          color: AppTheme.emeraldSemantic(isDark),
        ),
      MountainLightState.brightBroken => (
          icon: Icons.wb_cloudy_outlined,
          label: 'Bright',
          color: AppTheme.heavySnowColor(isDark),
        ),
      MountainLightState.flatLight => (
          icon: Icons.cloud_rounded,
          label: 'Flat Light',
          color: AppTheme.neutralStatusColor(isDark),
        ),
      MountainLightState.clagWhiteout => (
          icon: Icons.dehaze_rounded,
          label: 'Clag',
          color: AppTheme.amberSemantic(isDark),
        ),
    };
  }
}

class _MiniLegendDot extends StatelessWidget {
  const _MiniLegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 3),
        Text(
          label,
          style: AppTheme.bodyStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _ModelRow extends StatelessWidget {
  const _ModelRow({
    required this.label,
    required this.valueCm,
    required this.ceilingCm,
    required this.color,
  });

  final String label;
  final double valueCm;
  final double ceilingCm;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 48,
          child: Text(
            label,
            style: AppTheme.bodyStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Expanded(
          child: TracklessSnowBar(
            valueCm: valueCm,
            ceilingCm: ceilingCm,
            color: color,
            height: 6.5,
          ),
        ),
        SizedBox(
          width: 54,
          child: Text(
            '${valueCm.toStringAsFixed(1)}cm',
            textAlign: TextAlign.right,
            style: AppTheme.telemetryStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
