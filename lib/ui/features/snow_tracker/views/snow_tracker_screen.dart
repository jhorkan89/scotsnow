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
import 'package:scotsnow/ui/core/widgets/status_badges.dart';

enum SnowWindow {
  h24('Next 24h'),
  h72('Next 72h'),
  d7('Next 7 Days');

  const SnowWindow(this.label);
  final String label;
}

/// Tab 2: Dedicated Multi-Model Snow Forecast Hub comparing UKMO, ECMWF, and GFS.
class SnowTrackerScreen extends StatefulWidget {
  const SnowTrackerScreen({super.key, required this.viewModel});

  final AppStateViewModel viewModel;

  @override
  State<SnowTrackerScreen> createState() => _SnowTrackerScreenState();
}

class _SnowTrackerScreenState extends State<SnowTrackerScreen> {
  SnowWindow _window = SnowWindow.h72;
  HillCategory _selectedCategory = HillCategory.scottishBig5;
  String? _expandedHillId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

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
          ),
          body: Column(
            children: [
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
                    const SizedBox(height: 8),
                    Text(
                      'Live Open-Meteo feeds (UKMO vs ECMWF vs GFS) at summit elevation — tap any card for 7-day breakdown.',
                      style: AppTheme.bodyStyle(
                        fontSize: 12,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () => widget.viewModel.refresh(forceRefresh: true),
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: hills.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final item = hills[index];
                    final fc = item.forecast;
                    final avg = _windowSnow(item);
                    final ukmo = fc == null ? 0.0 : _modelValue(fc.models[0]);
                    final ecmwf = fc == null ? 0.0 : _modelValue(fc.models[1]);
                    final gfs = fc == null ? 0.0 : _modelValue(fc.models[2]);
                    final scaleFloor = switch (_window) {
                      SnowWindow.h24 => 20.0,
                      SnowWindow.h72 => 35.0,
                      SnowWindow.d7 => 50.0,
                    };
                    final maxBar = math.max(
                      scaleFloor,
                      math.max(ukmo, math.max(ecmwf, gfs)),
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
                              ? AppTheme.iceCyan
                              : AppTheme.frostSlate,
                          onTap: () {
                            setState(() {
                              _expandedHillId =
                                  isExpanded ? null : item.hill.id;
                            });
                          },
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  ResortLogoAvatar(hill: item.hill, size: 36),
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
                                          '${item.hill.region} • Summit ${item.hill.summitElevationM}m',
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
                              _ModelRow(
                                label: 'UKMO',
                                valueCm: ukmo,
                                maxCm: maxBar,
                                color: AppTheme.iceCyan,
                              ),
                              const SizedBox(height: 5),
                              _ModelRow(
                                label: 'ECMWF',
                                valueCm: ecmwf,
                                maxCm: maxBar,
                                color: AppTheme.powderViolet,
                              ),
                              const SizedBox(height: 5),
                              _ModelRow(
                                label: 'GFS',
                                valueCm: gfs,
                                maxCm: maxBar,
                                color: AppTheme.emeraldOpen,
                              ),
                              if (fc != null) ...[
                                const SizedBox(height: 10),
                                Builder(
                                  builder: (context) {
                                    final agreement = _windowAgreement(fc);
                                    final freezeLabel = _windowFreezeLabel(fc);
                                    final windRisk = _windowWindRisk(item, fc);
                                    final agreeColor =
                                        StatusPill.forSnowAgreement(agreement);
                                    final windColor =
                                        StatusPill.forWindRisk(windRisk);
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
                                                fontWeight: FontWeight.w700,
                                              ),
                                              children: [
                                                TextSpan(
                                                  text: agreement.label,
                                                  style: TextStyle(
                                                    color: agreeColor,
                                                  ),
                                                ),
                                                TextSpan(
                                                  text: ' • $freezeLabel • ',
                                                  style: TextStyle(
                                                    color:
                                                        colors.onSurfaceVariant,
                                                  ),
                                                ),
                                                TextSpan(
                                                  text: windRisk.shortLabel,
                                                  style: TextStyle(
                                                    color: windColor,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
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
                                        onOpenResort: () => context
                                            .push('/hills/${item.hill.id}'),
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
        return fc.consensus7dSnowCm;
    }
  }

  double _modelValue(ModelSnowTotals modelTotals) {
    switch (_window) {
      case SnowWindow.h24:
        return modelTotals.next24hCm;
      case SnowWindow.h72:
        return modelTotals.next72hCm;
      case SnowWindow.d7:
        return modelTotals.next7dCm;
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

  String _windowFreezeLabel(HillForecast fc) {
    if (fc.daily.isEmpty) {
      return TripPlannerEngine.formatFreezingLevel(fc.currentFreezingLevelM);
    }
    double? minFreeze;
    for (final day in fc.daily.take(_windowDayCount)) {
      final f = day.minFreezingLevelM;
      if (f != null && (minFreeze == null || f < minFreeze)) {
        minFreeze = f;
      }
    }
    return TripPlannerEngine.formatFreezingLevel(minFreeze);
  }

  WindHoldRisk _windowWindRisk(HillSummaryItem item, HillForecast fc) {
    if (fc.daily.isEmpty) {
      return item.assessment.windRisk;
    }
    double? maxGust;
    for (final day in fc.daily.take(_windowDayCount)) {
      final g = day.maxSummitGustMph;
      if (g != null && (maxGust == null || g > maxGust)) {
        maxGust = g;
      }
    }
    return SendItCalculator.classifyWindRisk(
      maxGust,
      profile: WindProfile.forHill(item.hill),
    );
  }
}

class _ExpandedDailyBreakdown extends StatelessWidget {
  const _ExpandedDailyBreakdown({
    required this.hill,
    required this.forecast,
    required this.onOpenResort,
  });

  final SkiHill hill;
  final HillForecast forecast;
  final VoidCallback onOpenResort;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final peakDayModel = math.max(
      15.0,
      forecast.daily.fold<double>(
        0.0,
        (best, d) => math.max(
          best,
          math.max(d.ukmoSnowCm, math.max(d.ecmwfSnowCm, d.gfsSnowCm)),
        ),
      ),
    );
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
            const _MiniLegendDot(color: AppTheme.iceCyan, label: 'UKMO'),
            const SizedBox(width: 8),
            const _MiniLegendDot(color: AppTheme.powderViolet, label: 'ECMWF'),
            const SizedBox(width: 8),
            const _MiniLegendDot(color: AppTheme.emeraldOpen, label: 'GFS'),
          ],
        ),
        const SizedBox(height: 8),
        ...forecast.daily.map((day) {
          final label = DateFormat('EEE d').format(day.date);
          final cond = _dailyConditionBadge(day);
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
                      _ParallelModelBar(
                        valueCm: day.ukmoSnowCm,
                        maxCm: peakDayModel,
                        color: AppTheme.iceCyan,
                      ),
                      const SizedBox(height: 2),
                      _ParallelModelBar(
                        valueCm: day.ecmwfSnowCm,
                        maxCm: peakDayModel,
                        color: AppTheme.powderViolet,
                      ),
                      const SizedBox(height: 2),
                      _ParallelModelBar(
                        valueCm: day.gfsSnowCm,
                        maxCm: peakDayModel,
                        color: AppTheme.emeraldOpen,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 42,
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
                const SizedBox(width: 6),
                SizedBox(
                  width: 42,
                  child: Text(
                    day.maxSummitGustMph != null
                        ? '${day.maxSummitGustMph!.round()} mph'
                        : '-- mph',
                    textAlign: TextAlign.right,
                    style: AppTheme.telemetryStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 82,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Icon(cond.icon, size: 13, color: cond.color),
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
        }),
        const SizedBox(height: 8),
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
                label: 'Met Office Forecast ↗',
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
    DailyMountainSummary day,
  ) {
    if ((day.maxSummitGustMph ?? 0) >= 45) {
      return (
        icon: Icons.air_rounded,
        label: 'Blown Out',
        color: AppTheme.crimsonAlert,
      );
    }
    if (day.averageSnowCm >= 5.0) {
      return (
        icon: Icons.ac_unit_rounded,
        label: 'Heavy Snow',
        color: AppTheme.iceCyan,
      );
    }
    return switch (day.lightState) {
      MountainLightState.bluebird => (
          icon: Icons.wb_sunny_rounded,
          label: 'Bluebird',
          color: AppTheme.emeraldOpen,
        ),
      MountainLightState.brightBroken => (
          icon: Icons.wb_cloudy_outlined,
          label: 'Bright',
          color: AppTheme.iceCyan,
        ),
      MountainLightState.flatLight => (
          icon: Icons.cloud_rounded,
          label: 'Flat Light',
          color: AppTheme.stormSlate,
        ),
      MountainLightState.clagWhiteout => (
          icon: Icons.dehaze_rounded,
          label: 'Clag',
          color: AppTheme.amberWarn,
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

class _ParallelModelBar extends StatelessWidget {
  const _ParallelModelBar({
    required this.valueCm,
    required this.maxCm,
    required this.color,
  });

  final double valueCm;
  final double maxCm;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final frac = valueCm <= 0.0 ? 0.0 : (valueCm / maxCm).clamp(0.0, 1.0);
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        return Container(
          height: 5,
          width: constraints.maxWidth,
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: colors.outlineVariant.withValues(alpha: 0.28),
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

class _ModelRow extends StatelessWidget {
  const _ModelRow({
    required this.label,
    required this.valueCm,
    required this.maxCm,
    required this.color,
  });

  final String label;
  final double valueCm;
  final double maxCm;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final frac = (valueCm / maxCm).clamp(0.0, 1.0);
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
          child: AnimatedTelemetryBar(
            fraction: frac,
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
