import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/domain/use_cases/trip_planner_engine.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/atmospheric_glass.dart';
import 'package:scotsnow/ui/core/widgets/postcode_picker_sheet.dart';
import 'package:scotsnow/ui/core/widgets/resort_logo_avatar.dart';
import 'package:scotsnow/ui/core/widgets/status_badges.dart';
import 'package:scotsnow/ui/features/trip_planner/widgets/trip_sheet_modal.dart';

/// Tab 3: Scottish Weekend Trip Planner comparing This Weekend vs Next Weekend.
class TripPlannerScreen extends StatefulWidget {
  const TripPlannerScreen({super.key, required this.viewModel});

  final AppStateViewModel viewModel;

  @override
  State<TripPlannerScreen> createState() => _TripPlannerScreenState();
}

class _TripPlannerScreenState extends State<TripPlannerScreen> {
  bool _showNextWeekend = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final vm = widget.viewModel;
        final windows = TripPlannerEngine.resolveWeekends(DateTime.now());
        final activeWindow =
            _showNextWeekend ? windows.nextWeekend : windows.thisWeekend;

        final forecastsByHill = <String, dynamic>{};
        for (final h in vm.allHills) {
          final summary = vm.getHillSummary(h.id);
          if (summary?.forecast != null) {
            forecastsByHill[h.id] = summary!.forecast!;
          }
        }

        final evaluations = TripPlannerEngine.evaluateAll(
          hills: vm.allHills,
          forecastsByHill: forecastsByHill.cast(),
          window: activeWindow,
          routeForHill: vm.routeEstimateFor,
        );

        return Scaffold(
          appBar: AppBar(
            title: const Text('Trip Planner'),
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Starting Location Bar
                    AtmosphericGlassCard(
                      glowColor: AppTheme.iceCyan,
                      onTap: () => showPostcodePickerSheet(context, vm),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            size: 18,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              vm.origin != null
                                  ? 'Starting Location: ${vm.origin!.postcode}'
                                  : 'Starting Location: Enter Postcode',
                              style: AppTheme.telemetryStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            vm.origin != null ? 'Edit' : 'Set',
                            style: AppTheme.bodyStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: colors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    // Date-stamped Weekend Segmented Toggle
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<bool>(
                        segments: [
                          ButtonSegment(
                            value: false,
                            label: Text(
                              'This Weekend\n${windows.thisWeekend.dateRangeLabel}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                          ButtonSegment(
                            value: true,
                            label: Text(
                              'Next Weekend\n${windows.nextWeekend.dateRangeLabel}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                        ],
                        selected: {_showNextWeekend},
                        onSelectionChanged: (s) =>
                            setState(() => _showNextWeekend = s.first),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusPill(
                          icon: _showNextWeekend
                              ? Icons.auto_awesome_outlined
                              : Icons.layers_outlined,
                          label: _showNextWeekend
                              ? 'Long-Range • ECMWF/GFS'
                              : 'UKMO / ECMWF / GFS',
                          color: _showNextWeekend
                              ? AppTheme.powderViolet
                              : AppTheme.iceCyan,
                        ),
                        Text(
                          'Scored on pre-weekend snowpack + 09:00–16:00 lift hours',
                          style: AppTheme.bodyStyle(
                            fontSize: 11.5,
                            color: colors.onSurfaceVariant,
                          ),
                          softWrap: true,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () => vm.refresh(forceRefresh: true),
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 112),
                    itemCount: evaluations.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, idx) {
                    final eval = evaluations[idx];
                    final verdictColor = _verdictColor(eval.verdict);
                    final isWatching = vm.isWatchingWeekend(
                      eval.hill.id,
                      eval.window.weekendStartIso,
                    );
                    final driveText = TripPlannerEngine.formatDriveBadge(
                      eval.hill,
                      eval.routeEstimate,
                    );

                    return StaggeredEntrance(
                      key: ValueKey(
                        '${activeWindow.weekendStartIso}_${eval.hill.id}',
                      ),
                      index: idx,
                      child: TactilePressScale(
                        child: AtmosphericGlassCard(
                          glowColor: verdictColor,
                          onTap: () => showTripSheetModal(
                            context: context,
                            viewModel: vm,
                            evaluation: eval,
                          ),
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  CircleAvatar(
                                    radius: 13,
                                    backgroundColor:
                                        verdictColor.withValues(alpha: 0.18),
                                    child: Text(
                                      '${idx + 1}',
                                      style: AppTheme.telemetryStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: verdictColor,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  ResortLogoAvatar(hill: eval.hill, size: 34),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          eval.hill.name,
                                          style: AppTheme.displayStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w800,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          '${eval.hill.region} • ${eval.hill.baseElevationM}–${eval.hill.summitElevationM}m',
                                          style: AppTheme.bodyStyle(
                                            fontSize: 11.5,
                                            color: colors.onSurfaceVariant,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (isWatching)
                                    const Padding(
                                      padding: EdgeInsets.only(right: 6),
                                      child: Icon(
                                        Icons.notifications_active,
                                        size: 18,
                                        color: AppTheme.iceCyan,
                                      ),
                                    ),
                                  StatusPill(
                                    label: eval.verdict.label,
                                    color: verdictColor,
                                    prominent: true,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  StatusPill(
                                    icon: Icons.ac_unit_rounded,
                                    label:
                                        'Week Build-Up: ${eval.weekBuildUpCm.toStringAsFixed(1)} cm',
                                    color: eval.weekBuildUpCm >= 5
                                        ? AppTheme.iceCyan
                                        : AppTheme.frostSlate,
                                  ),
                                  StatusPill(
                                    icon: Icons.air_rounded,
                                    label: eval.peakDaytimeGustMph != null
                                        ? 'Day Gusts ${eval.peakDaytimeGustMph!.round()} mph'
                                        : 'Gusts --',
                                    color: (eval.peakDaytimeGustMph ?? 0) >= 45
                                        ? AppTheme.crimsonAlert
                                        : AppTheme.frostSlate,
                                  ),
                                  if (eval.avgDaytimeFreezeM != null)
                                    StatusPill(
                                      icon: Icons.thermostat_rounded,
                                      label: TripPlannerEngine.formatFreezingLevel(
                                        eval.avgDaytimeFreezeM,
                                      ),
                                      color: AppTheme.frostSlate,
                                    ),
                                ],
                              ),
                              if (driveText != null) ...[
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.directions_car_outlined,
                                      size: 14,
                                      color: colors.primary,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        driveText,
                                        style: AppTheme.telemetryStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: colors.onSurface,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    Text(
                                      'Trip Sheet ›',
                                      style: AppTheme.bodyStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: colors.primary,
                                      ),
                                    ),
                                  ],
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
              ),
            ],
          ),
        );
      },
    );
  }

  static Color _verdictColor(TripVerdict verdict) {
    return switch (verdict) {
      TripVerdict.prime => AppTheme.emeraldOpen,
      TripVerdict.good => AppTheme.iceCyan,
      TripVerdict.marginal => AppTheme.frostSlate,
      TripVerdict.thawRisk => AppTheme.amberWarn,
      TripVerdict.windHold => AppTheme.crimsonAlert,
    };
  }
}
