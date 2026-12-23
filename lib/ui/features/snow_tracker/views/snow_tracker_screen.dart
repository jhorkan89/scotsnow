import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/models/ski_hill.dart';
import 'package:scotsnow/domain/use_cases/send_it_calculator.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/atmospheric_glass.dart';
import 'package:scotsnow/ui/core/widgets/resort_logo_avatar.dart';
import 'package:scotsnow/ui/core/widgets/status_badges.dart';
import 'package:scotsnow/ui/features/snow_tracker/widgets/weekend_planner_sheet.dart';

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
              TextButton.icon(
                onPressed: () =>
                    showWeekendPlannerSheet(context, widget.viewModel),
                icon: const Icon(Icons.event_available_outlined, size: 17),
                label: const Text('Weekend Planner ›'),
              ),
              const SizedBox(width: 6),
            ],
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: HillCategory.values.map((category) {
                          final selected = _selectedCategory == category;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => setState(() {
                                _selectedCategory = category;
                                _expandedHillId = null;
                              }),
                              child: AnimatedContainer(
                                duration: AppTheme.motionBase,
                                curve: AppTheme.motionCurve,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 13,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  color: selected
                                      ? colors.primary
                                      : colors.surface,
                                  border: Border.all(
                                    color: selected
                                        ? colors.primary
                                        : colors.outlineVariant,
                                  ),
                                  boxShadow: selected && isDark
                                      ? [
                                          BoxShadow(
                                            color: colors.primary
                                                .withValues(alpha: 0.25),
                                            blurRadius: 12,
                                            offset: const Offset(0, 3),
                                          ),
                                        ]
                                      : null,
                                ),
                                child: Text(
                                  category.label,
                                  style: AppTheme.bodyStyle(
                                    fontSize: 12.5,
                                    fontWeight: selected
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                    color: selected
                                        ? colors.onPrimary
                                        : colors.onSurface,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<SnowWindow>(
                      segments: SnowWindow.values
                          .map((w) => ButtonSegment(value: w, label: Text(w.label)))
                          .toList(),
                      selected: {_window},
                      onSelectionChanged: (s) =>
                          setState(() => _window = s.first),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'UK Met Office vs ECMWF vs NOAA GFS at summit elevation — tap any card for 7-day breakdown.',
                      style: AppTheme.bodyStyle(
                        fontSize: 12,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
                  itemCount: hills.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final item = hills[index];
                    final fc = item.forecast;
                    final avg = _windowSnow(item);
                    final ukmo = fc == null ? 0.0 : _modelValue(fc.models[0]);
                    final ecmwf = fc == null ? 0.0 : _modelValue(fc.models[1]);
                    final gfs = fc == null ? 0.0 : _modelValue(fc.models[2]);
                    final maxBar =
                        math.max(15.0, math.max(ukmo, math.max(ecmwf, gfs)));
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
                                  CircleAvatar(
                                    radius: 13,
                                    backgroundColor:
                                        AppTheme.iceCyan.withValues(alpha: 0.16),
                                    child: Text(
                                      '${index + 1}',
                                      style: AppTheme.telemetryStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.iceCyan,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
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
                                    return Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        StatusPill(
                                          label: agreement.label,
                                          color: StatusPill.forSnowAgreement(
                                            agreement,
                                          ),
                                        ),
                                        StatusPill(
                                          label: freezeLabel,
                                          color: AppTheme.iceCyan,
                                        ),
                                        StatusPill(
                                          label: windRisk.shortLabel,
                                          color:
                                              StatusPill.forWindRisk(windRisk),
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
      return fc.currentFreezingLevelM != null
          ? 'Freeze ${fc.currentFreezingLevelM!.round()}m'
          : 'Freeze --';
    }
    double? minFreeze;
    for (final day in fc.daily.take(_windowDayCount)) {
      final f = day.minFreezingLevelM;
      if (f != null && (minFreeze == null || f < minFreeze)) {
        minFreeze = f;
      }
    }
    return minFreeze != null ? 'Freeze ${minFreeze.round()}m' : 'Freeze --';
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
    final peakDayTotal = math.max(
      1.0,
      forecast.daily.fold<double>(
        0.0,
        (best, d) => math.max(best, d.ukmoSnowCm + d.ecmwfSnowCm + d.gfsSnowCm),
      ),
    );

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
          final sumModels = day.ukmoSnowCm + day.ecmwfSnowCm + day.gfsSnowCm;
          final isDry = sumModels < 0.1;
          return Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: Row(
              children: [
                SizedBox(
                  width: 52,
                  child: Text(
                    label,
                    style: AppTheme.telemetryStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Expanded(
                  child: isDry
                      ? Text(
                          '—',
                          style: AppTheme.telemetryStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurfaceVariant.withValues(alpha: 0.6),
                          ),
                        )
                      : Row(
                          children: [
                            Expanded(
                              child: _StackedModelMicroBar(
                                ukmoCm: day.ukmoSnowCm,
                                ecmwfCm: day.ecmwfSnowCm,
                                gfsCm: day.gfsSnowCm,
                                peakTotalCm: peakDayTotal,
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 44,
                              child: Text(
                                '${day.averageSnowCm.toStringAsFixed(1)}cm',
                                textAlign: TextAlign.right,
                                style: AppTheme.telemetryStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: colors.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 48,
                  child: Text(
                    day.maxSummitGustMph != null
                        ? '${day.maxSummitGustMph!.round()} mph'
                        : '-- mph',
                    textAlign: TextAlign.right,
                    style: AppTheme.telemetryStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: onOpenResort,
            icon: const Icon(Icons.open_in_new_rounded, size: 15),
            label: const Text('Open Resort ›'),
          ),
        ),
      ],
    );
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

class _StackedModelMicroBar extends StatelessWidget {
  const _StackedModelMicroBar({
    required this.ukmoCm,
    required this.ecmwfCm,
    required this.gfsCm,
    required this.peakTotalCm,
  });

  final double ukmoCm;
  final double ecmwfCm;
  final double gfsCm;
  final double peakTotalCm;

  @override
  Widget build(BuildContext context) {
    final total = ukmoCm + ecmwfCm + gfsCm;
    final totalFraction = (total / peakTotalCm).clamp(0.06, 1.0);
    final colors = Theme.of(context).colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final barWidth = constraints.maxWidth * totalFraction;
        final safeTotal = total <= 0 ? 1.0 : total;
        final uFlex = ((ukmoCm / safeTotal) * 1000).round().clamp(0, 1000);
        final eFlex = ((ecmwfCm / safeTotal) * 1000).round().clamp(0, 1000);
        final gFlex = ((gfsCm / safeTotal) * 1000).round().clamp(0, 1000);

        return Container(
          height: 7,
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: colors.outlineVariant.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(999),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              width: barWidth,
              height: 7,
              child: Row(
                children: [
                  if (uFlex > 0)
                    Expanded(
                      flex: uFlex,
                      child: Container(color: AppTheme.iceCyan),
                    ),
                  if (eFlex > 0)
                    Expanded(
                      flex: eFlex,
                      child: Container(color: AppTheme.powderViolet),
                    ),
                  if (gFlex > 0)
                    Expanded(
                      flex: gFlex,
                      child: Container(color: AppTheme.emeraldOpen),
                    ),
                ],
              ),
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
