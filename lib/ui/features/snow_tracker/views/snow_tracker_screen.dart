import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/use_cases/send_it_calculator.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/resort_logo_avatar.dart';
import 'package:scotsnow/ui/core/widgets/status_badges.dart';

enum SnowWindow {
  h24('Next 24h'),
  h72('Next 72h'),
  d7('Next 7 Days');

  const SnowWindow(this.label);
  final String label;
}

/// Tab 2: Multi-Model Expected Snow Leaderboard ("Coming Soon") across all
/// 10 natural-snow hills.
class SnowTrackerScreen extends StatefulWidget {
  const SnowTrackerScreen({super.key, required this.viewModel});

  final AppStateViewModel viewModel;

  @override
  State<SnowTrackerScreen> createState() => _SnowTrackerScreenState();
}

class _SnowTrackerScreenState extends State<SnowTrackerScreen> {
  SnowWindow _window = SnowWindow.h72;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final hills = widget.viewModel.realSnowHills;
        hills.sort((a, b) => _windowSnow(b).compareTo(_windowSnow(a)));

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'Expected Snow Tracker',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SegmentedButton<SnowWindow>(
                      segments: SnowWindow.values
                          .map((w) => ButtonSegment(value: w, label: Text(w.label)))
                          .toList(),
                      selected: {_window},
                      onSelectionChanged: (s) =>
                          setState(() => _window = s.first),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Comparing UK Met Office vs ECMWF vs NOAA GFS at summit elevation.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: hills.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final item = hills[index];
                    final fc = item.forecast;
                    final avg = _windowSnow(item);
                    final ukmo = fc == null ? null : _modelValue(fc.models[0]);
                    final ecmwf = fc == null ? null : _modelValue(fc.models[1]);
                    final gfs = fc == null ? null : _modelValue(fc.models[2]);
                    final maxBar = math.max(
                      15.0,
                      math.max(
                        ukmo ?? 0.0,
                        math.max(ecmwf ?? 0.0, gfs ?? 0.0),
                      ),
                    );

                    return Card(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => context.push('/hills/${item.hill.id}'),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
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
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.iceCyan,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  ResortLogoAvatar(hill: item.hill, size: 34),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.hill.name,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 15,
                                          ),
                                        ),
                                        Text(
                                          '${item.hill.category.label} • Summit ${item.hill.summitElevationM}m',
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    avg != null
                                        ? '${avg.toStringAsFixed(1)} cm'
                                        : '—',
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w900,
                                      color: AppTheme.iceCyan,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              _ModelRow(
                                label: 'UKMO',
                                valueCm: ukmo,
                                maxCm: maxBar,
                                color: AppTheme.iceCyan,
                              ),
                              const SizedBox(height: 4),
                              _ModelRow(
                                label: 'ECMWF',
                                valueCm: ecmwf,
                                maxCm: maxBar,
                                color: AppTheme.powderViolet,
                              ),
                              const SizedBox(height: 4),
                              _ModelRow(
                                label: 'GFS',
                                valueCm: gfs,
                                maxCm: maxBar,
                                color: AppTheme.emeraldOpen,
                              ),
                              if (fc != null) ...[
                                const SizedBox(height: 8),
                                Builder(
                                  builder: (context) {
                                    final agreement = _windowAgreement(fc);
                                    final freezeLabel = _windowFreezeLabel(fc);
                                    final windInfo =
                                        _windowWindInfo(item, fc);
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
                                          label: windInfo.label,
                                          color: StatusPill.forWindRisk(
                                            windInfo.risk,
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ],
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

  double? _windowSnow(HillSummaryItem item) {
    final fc = item.forecast;
    if (fc == null) return null;
    switch (_window) {
      case SnowWindow.h24:
        return fc.consensus24hSnowCm;
      case SnowWindow.h72:
        return fc.consensus72hSnowCm;
      case SnowWindow.d7:
        return fc.consensus7dSnowCm;
    }
  }

  double _modelValue(dynamic modelTotals) {
    switch (_window) {
      case SnowWindow.h24:
        return modelTotals.next24hCm as double;
      case SnowWindow.h72:
        return modelTotals.next72hCm as double;
      case SnowWindow.d7:
        return modelTotals.next7dCm as double;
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
          ? 'Freeze Now ${fc.currentFreezingLevelM!.round()}m'
          : 'Freeze Now —';
    }
    double? minFreeze;
    for (final day in fc.daily.take(_windowDayCount)) {
      final f = day.minFreezingLevelM;
      if (f != null && (minFreeze == null || f < minFreeze)) {
        minFreeze = f;
      }
    }
    return minFreeze != null ? 'Min Freeze ${minFreeze.round()}m' : 'Min Freeze —';
  }

  ({String label, WindHoldRisk risk}) _windowWindInfo(
    HillSummaryItem item,
    HillForecast fc,
  ) {
    if (fc.daily.isEmpty) {
      return (
        label: 'Wind Now: ${item.assessment.windRisk.label}',
        risk: item.assessment.windRisk,
      );
    }
    double? maxGust;
    for (final day in fc.daily.take(_windowDayCount)) {
      final g = day.maxSummitGustMph;
      if (g != null && (maxGust == null || g > maxGust)) {
        maxGust = g;
      }
    }
    final risk = SendItCalculator.classifyWindRisk(
      maxGust,
      profile: WindProfile.forHill(item.hill),
    );
    return (label: 'Peak Wind: ${risk.label}', risk: risk);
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
  final double? valueCm;
  final double maxCm;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final frac = ((valueCm ?? 0.0) / maxCm).clamp(0.0, 1.0);
    return Row(
      children: [
        SizedBox(
          width: 48,
          child: Text(
            label,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: frac == 0 ? 0.01 : frac,
              minHeight: 7,
              color: color,
              backgroundColor: color.withValues(alpha: 0.14),
            ),
          ),
        ),
        SizedBox(
          width: 52,
          child: Text(
            valueCm != null ? '${valueCm!.toStringAsFixed(1)}cm' : '—',
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
