import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/data/catalog/resort_travel_catalog.dart';
import 'package:scotsnow/domain/use_cases/trip_planner_engine.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/utils/external_launcher.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/atmospheric_glass.dart';
import 'package:scotsnow/ui/core/widgets/postcode_picker_sheet.dart';
import 'package:scotsnow/ui/core/widgets/status_badges.dart';

/// Dedicated Trip Sheet modal opened from any resort in Trip Planner.
Future<void> showTripSheetModal({
  required BuildContext context,
  required AppStateViewModel viewModel,
  required TripResortEvaluation evaluation,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _TripSheetModal(
      viewModel: viewModel,
      evaluation: evaluation,
    ),
  );
}

class _TripSheetModal extends StatefulWidget {
  const _TripSheetModal({
    required this.viewModel,
    required this.evaluation,
  });

  final AppStateViewModel viewModel;
  final TripResortEvaluation evaluation;

  @override
  State<_TripSheetModal> createState() => _TripSheetModalState();
}

class _TripSheetModalState extends State<_TripSheetModal> {
  late bool _showTransitTab;

  @override
  void initState() {
    super.initState();
    _showTransitTab =
        widget.viewModel.travelMode == TravelModePreference.publicTransit;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final eval = widget.evaluation;
    final hill = eval.hill;
    final transit = ResortTravelCatalog.transitFor(hill.id);
    final stays = ResortTravelCatalog.staysFor(
      hillId: hill.id,
      fridayIso: eval.window.fridayIso,
      sundayIso: eval.window.sundayIso,
    );

    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final isWatching = widget.viewModel.isWatchingWeekend(
          hill.id,
          eval.window.weekendStartIso,
        );
        final verdictColor = switch (eval.verdict) {
          TripVerdict.prime => AppTheme.emeraldOpen,
          TripVerdict.good => AppTheme.iceCyan,
          TripVerdict.marginal => AppTheme.frostSlate,
          TripVerdict.thawRisk => AppTheme.amberWarn,
          TripVerdict.windHold => AppTheme.crimsonAlert,
        };
        final driveLabel = TripPlannerEngine.formatDriveBadge(
          hill,
          eval.routeEstimate,
        );

        return DraggableScrollableSheet(
          initialChildSize: 0.86,
          minChildSize: 0.55,
          maxChildSize: 0.96,
          builder: (context, scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: isDark ? AppTheme.abyssBg : colors.surface,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24)),
                border: Border(top: BorderSide(color: colors.outlineVariant)),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.outlineVariant,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  // Header
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 14, 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                hill.name,
                                style: AppTheme.displayStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    eval.window.dateRangeLabel,
                                    style: AppTheme.telemetryStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: colors.primary,
                                    ),
                                  ),
                                  StatusPill(
                                    label: eval.verdict.label,
                                    color: verdictColor,
                                    prominent: true,
                                  ),
                                  StatusPill(
                                    label:
                                        'Week Build-Up: ${eval.weekBuildUpCm.toStringAsFixed(1)} cm',
                                    color: AppTheme.iceCyan,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        FilledButton.tonalIcon(
                          key: const ValueKey('watch_weekend_button'),
                          onPressed: () =>
                              widget.viewModel.toggleWatchWeekend(eval),
                          icon: Icon(
                            isWatching
                                ? Icons.notifications_active
                                : Icons.notifications_none,
                            size: 18,
                            color: isWatching ? AppTheme.iceCyan : null,
                          ),
                          label: Text(isWatching ? 'Watching' : 'Watch Weekend'),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 30),
                      children: [
                        // 1. Riding Window Breakdown (09:00-16:00 Sat & Sun)
                        Text(
                          'Riding Window (09:00–16:00 Lift Hours)',
                          style: AppTheme.displayStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: _DaySummaryTile(
                                breakdown: eval.saturdayBreakdown,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _DaySummaryTile(
                                breakdown: eval.sundayBreakdown,
                              ),
                            ),
                          ],
                        ),
                        if (eval.saturdayBreakdown.hourlyPoints.isNotEmpty ||
                            eval.sundayBreakdown.hourlyPoints.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          _HourlyLiftStrip(
                            title: 'Sat Hourly',
                            points: eval.saturdayBreakdown.hourlyPoints,
                          ),
                          const SizedBox(height: 6),
                          _HourlyLiftStrip(
                            title: 'Sun Hourly',
                            points: eval.sundayBreakdown.hourlyPoints,
                          ),
                        ],

                        const SizedBox(height: 18),

                        // 2. Travel & Getting There
                        Text(
                          'Travel & Getting There',
                          style: AppTheme.displayStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(
                              value: false,
                              icon: Icon(Icons.directions_car_outlined, size: 16),
                              label: Text('Drive'),
                            ),
                            ButtonSegment(
                              value: true,
                              icon: Icon(Icons.directions_bus_outlined, size: 16),
                              label: Text('Public Transit'),
                            ),
                          ],
                          selected: {_showTransitTab},
                          onSelectionChanged: (s) =>
                              setState(() => _showTransitTab = s.first),
                        ),
                        const SizedBox(height: 10),
                        if (!_showTransitTab)
                          AtmosphericGlassCard(
                            glowColor: AppTheme.iceCyan,
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (widget.viewModel.origin == null)
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'Set your UK postcode to calculate real drive time & distance.',
                                          style: AppTheme.bodyStyle(
                                            fontSize: 12.5,
                                            color: colors.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () {
                                          Navigator.of(context).pop();
                                          showPostcodePickerSheet(
                                            context,
                                            widget.viewModel,
                                          );
                                        },
                                        child: const Text('Set Postcode'),
                                      ),
                                    ],
                                  )
                                else
                                  Text(
                                    driveLabel ??
                                        'From ${widget.viewModel.origin!.postcode}',
                                    style: AppTheme.telemetryStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                const SizedBox(height: 6),
                                Text(
                                  '${hill.roadAccess.routeName} • ${hill.roadAccess.gateName}',
                                  style: AppTheme.bodyStyle(
                                    fontSize: 12.5,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    FilledButton.tonalIcon(
                                      onPressed: () =>
                                          ExternalLauncher.openUrl(
                                        context,
                                        hill.roadAccess.trafficUrl,
                                      ),
                                      icon: const Icon(Icons.traffic, size: 16),
                                      label: const Text('Traffic Scotland'),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: () => ExternalLauncher
                                          .openGoogleMapsNavigation(
                                        context,
                                        hill.latitude,
                                        hill.longitude,
                                      ),
                                      icon: const Icon(
                                        Icons.navigation_outlined,
                                        size: 16,
                                      ),
                                      label: const Text('Google Maps'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          )
                        else
                          AtmosphericGlassCard(
                            glowColor: AppTheme.powderViolet,
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  transit.summary,
                                  style: AppTheme.displayStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                ...transit.steps.map(
                                  (step) => Padding(
                                    padding: const EdgeInsets.only(bottom: 5),
                                    child: Text(
                                      '• $step',
                                      style: AppTheme.bodyStyle(
                                        fontSize: 12.5,
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ),
                                if (transit.cautionNote != null) ...[
                                  const SizedBox(height: 4),
                                  StatusPill(
                                    icon: Icons.info_outline,
                                    label: transit.cautionNote!,
                                    color: AppTheme.amberWarn,
                                  ),
                                ],
                                const SizedBox(height: 8),
                                Text(
                                  PublicTransitInfo.under22Note,
                                  style: AppTheme.bodyStyle(
                                    fontSize: 11.5,
                                    color: AppTheme.emeraldOpen,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: transit.links
                                      .map(
                                        (l) => OutlinedButton.icon(
                                          onPressed: () =>
                                              ExternalLauncher.openUrl(
                                            context,
                                            l.url,
                                          ),
                                          icon: const Icon(
                                            Icons.open_in_new,
                                            size: 14,
                                          ),
                                          label: Text(l.label),
                                        ),
                                      )
                                      .toList(),
                                ),
                              ],
                            ),
                          ),

                        const SizedBox(height: 18),

                        // 3. Places to Stay (Fri-Sun)
                        Text(
                          'Places to Stay (Fri–Sun)',
                          style: AppTheme.displayStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: stays
                              .map(
                                (s) => ActionChip(
                                  avatar: const Icon(
                                    Icons.hotel_outlined,
                                    size: 16,
                                  ),
                                  label: Text(s.label),
                                  onPressed: () => ExternalLauncher.openUrl(
                                    context,
                                    s.url,
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _DaySummaryTile extends StatelessWidget {
  const _DaySummaryTile({required this.breakdown});

  final TripDayBreakdown breakdown;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AtmosphericGlassCard(
      glowColor: AppTheme.frostSlate,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            breakdown.dayLabel,
            style: AppTheme.displayStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Snow: ${breakdown.snowCm.toStringAsFixed(1)} cm',
            style: AppTheme.telemetryStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppTheme.iceCyan,
            ),
          ),
          Text(
            'Peak Gust: ${breakdown.peakGustMph != null ? '${breakdown.peakGustMph!.round()} mph' : '--'}',
            style: AppTheme.telemetryStyle(
              fontSize: 11.5,
              color: colors.onSurfaceVariant,
            ),
          ),
          Text(
            'Freeze: ${TripPlannerEngine.formatFreezingLevel(breakdown.avgFreezeM, prefix: false)} • ${breakdown.visibility.label}',
            style: AppTheme.telemetryStyle(
              fontSize: 11.5,
              color: colors.onSurfaceVariant,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _HourlyLiftStrip extends StatelessWidget {
  const _HourlyLiftStrip({required this.title, required this.points});

  final String title;
  final List<dynamic> points;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: AppTheme.bodyStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: points.map((pt) {
              return Container(
                margin: const EdgeInsets.only(right: 6),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Column(
                  children: [
                    Text(
                      DateFormat('HH:mm').format(pt.time),
                      style: AppTheme.telemetryStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      pt.summitGustMph != null
                          ? '${pt.summitGustMph!.round()}mph'
                          : '--',
                      style: AppTheme.telemetryStyle(
                        fontSize: 10.5,
                        color: (pt.summitGustMph ?? 0) >= 45
                            ? AppTheme.crimsonAlert
                            : colors.onSurface,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}
