import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/data/catalog/resort_travel_catalog.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/use_cases/trip_planner_engine.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/utils/external_launcher.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/atmospheric_glass.dart';
import 'package:scotsnow/ui/core/widgets/desktop_frame.dart';
import 'package:scotsnow/ui/core/widgets/instrument_panel.dart';
import 'package:scotsnow/ui/core/widgets/postcode_picker_sheet.dart';
import 'package:scotsnow/ui/core/widgets/resort_logo_avatar.dart';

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
    constraints: kIsWeb
        ? const BoxConstraints(maxWidth: DesktopResponsiveFrame.standardMaxWidth)
        : null,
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

  static Color _liftRiskColor(LiftWindRisk risk) {
    return switch (risk) {
      LiftWindRisk.low => AppTheme.emeraldOpen,
      LiftWindRisk.moderate => AppTheme.amberWarn,
      LiftWindRisk.high => AppTheme.crimsonAlert,
      LiftWindRisk.unknown => AppTheme.stormSlate,
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final border =
        isDark ? AppTheme.darkBorderSubtle : AppTheme.lightBorderSubtle;
    final eval = widget.evaluation;
    final hill = eval.hill;
    final transit = ResortTravelCatalog.transitFor(hill.id);
    final stays = ResortTravelCatalog.staysFor(
      hillId: hill.id,
      checkInIso: eval.window.checkInIso,
      checkOutIso: eval.window.checkOutIso,
    );
    final checkInFormatted =
        DateFormat('EEE d MMM').format(eval.window.checkInDate);
    final checkOutFormatted =
        DateFormat('EEE d MMM').format(eval.window.checkOutDate);

    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final isWatching = widget.viewModel.isWatchingWeekend(
          hill.id,
          eval.window.weekendStartIso,
        );
        final verdictColor = switch (eval.verdict) {
          TripVerdict.prime => AppTheme.emeraldSemantic(isDark),
          TripVerdict.good => AppTheme.heavySnowColor(isDark),
          TripVerdict.marginal => AppTheme.neutralStatusColor(isDark),
          TripVerdict.thawRisk => AppTheme.amberSemantic(isDark),
          TripVerdict.windHold => AppTheme.crimsonSemantic(isDark),
        };
        final driveLabel = TripPlannerEngine.formatDriveBadge(
          hill,
          eval.routeEstimate,
        );
        final breakdowns = eval.effectiveDayBreakdowns;

        return DraggableScrollableSheet(
          initialChildSize: 0.88,
          minChildSize: 0.55,
          maxChildSize: 0.96,
          builder: (context, scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: isDark ? AppTheme.abyssBg : AppTheme.glacialBg,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppTheme.cardRadius),
                ),
                border: Border(top: BorderSide(color: border)),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 36,
                    height: 3,
                    decoration: BoxDecoration(
                      color: border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  // Sharp Header
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        ResortLogoAvatar(hill: hill, size: 36),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                hill.name,
                                style: AppTheme.displayStyle(
                                  fontSize: 17.5,
                                  fontWeight: FontWeight.w800,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text.rich(
                                TextSpan(
                                  style: AppTheme.telemetryStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: colors.onSurfaceVariant,
                                  ),
                                  children: [
                                    TextSpan(
                                      text: '${eval.window.dateRangeLabel} • ',
                                    ),
                                    TextSpan(
                                      text: '● ${eval.verdict.label}',
                                      style: TextStyle(color: verdictColor),
                                    ),
                                    TextSpan(
                                      text:
                                          ' • ${eval.expectedTripSnowCm.toStringAsFixed(1)} cm',
                                    ),
                                  ],
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        // High-contrast Watching button (crisp bell in both Dark & Light mode)
                        Material(
                          color: isWatching ? colors.primary : colors.surface,
                          borderRadius: BorderRadius.circular(
                            AppTheme.controlRadius,
                          ),
                          child: InkWell(
                            key: const ValueKey('watch_weekend_button'),
                            borderRadius: BorderRadius.circular(
                              AppTheme.controlRadius,
                            ),
                            onTap: () =>
                                widget.viewModel.toggleWatchWeekend(eval),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(
                                  AppTheme.controlRadius,
                                ),
                                border: Border.all(
                                  color: isWatching ? colors.primary : border,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    isWatching
                                        ? Icons.notifications_active
                                        : Icons.notifications_none,
                                    size: 16,
                                    color: isWatching
                                        ? colors.onPrimary
                                        : colors.primary,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    isWatching ? 'Watching' : 'Watch Trip',
                                    style: AppTheme.bodyStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: isWatching
                                          ? colors.onPrimary
                                          : colors.onSurface,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, thickness: 1, color: border),
                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 30),
                      children: [
                        // 1. De-cluttered Riding Window (09:00-16:00 Lift Hours)
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Riding Window (09:00–16:00)',
                                style: AppTheme.displayStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (eval.hasExtendedOutlookDays)
                              Text(
                                'Extended Outlook (ECMWF/GFS)',
                                style: AppTheme.bodyStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.powderViolet,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        AtmosphericGlassCard(
                          child: Column(
                            children: [
                              for (var i = 0; i < breakdowns.length; i++) ...[
                                if (i > 0)
                                  Divider(
                                    height: 1,
                                    thickness: 1,
                                    color: border,
                                  ),
                                Builder(
                                  builder: (context) {
                                    final day = breakdowns[i];
                                    final riskColor =
                                        _liftRiskColor(day.liftWindRisk);
                                    final tempText = day.avgSlopesTempC != null
                                        ? (day.avgSlopesFeelsLikeC != null &&
                                                (day.avgSlopesFeelsLikeC! -
                                                            day.avgSlopesTempC!)
                                                        .abs() >=
                                                    1.0
                                            ? '${day.avgSlopesTempC!.round()}°C (feels ${day.avgSlopesFeelsLikeC!.round()}°C)'
                                            : '${day.avgSlopesTempC!.round()}°C slopes')
                                        : 'Slopes --°C';
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 11,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  day.dayLabel,
                                                  style: AppTheme.displayStyle(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ),
                                              Text(
                                                '● ${day.liftWindRisk.label}',
                                                style: AppTheme.bodyStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: riskColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            '$tempText • ${day.compactWindTrendLabel}',
                                            style: AppTheme.telemetryStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: colors.onSurface,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${day.snowCm.toStringAsFixed(1)} cm snow • ${day.lightState.label} • ${TripPlannerEngine.formatFreezingLevel(day.avgFreezeM)}',
                                            style: AppTheme.telemetryStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                              color: colors.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),

                        const SizedBox(height: 18),

                        // 2. Travel & Getting There
                        Text(
                          'Travel & Getting There',
                          style: AppTheme.displayStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        InstrumentSegmentedBar<bool>(
                          dense: true,
                          segments: const [
                            InstrumentSegment(
                              value: false,
                              icon: Icons.directions_car_outlined,
                              label: 'Drive',
                            ),
                            InstrumentSegment(
                              value: true,
                              icon: Icons.directions_bus_outlined,
                              label: 'Public Transit',
                            ),
                          ],
                          selected: _showTransitTab,
                          onSelected: (v) => setState(() => _showTransitTab = v),
                        ),
                        const SizedBox(height: 10),
                        if (!_showTransitTab)
                          AtmosphericGlassCard(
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
                                const SizedBox(height: 4),
                                Text(
                                  '${hill.roadAccess.routeName} • ${hill.roadAccess.gateName}',
                                  style: AppTheme.bodyStyle(
                                    fontSize: 12,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                // 3 rounded navigation app mini-cards on ONE single row
                                Row(
                                  children: [
                                    Expanded(
                                      child: _NavAppMiniCard(
                                        svgAsset:
                                            'assets/icons/nav_traffic_scotland.svg',
                                        label: 'Traffic Scotland ↗',
                                        onTap: () => ExternalLauncher.openUrl(
                                          context,
                                          'https://www.traffic.gov.scot/traffic-cameras',
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: _NavAppMiniCard(
                                        svgAsset:
                                            'assets/icons/nav_google_maps.svg',
                                        label: 'Google Maps ↗',
                                        onTap: () => ExternalLauncher
                                            .openGoogleMapsNavigation(
                                          context,
                                          hill.latitude,
                                          hill.longitude,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: _NavAppMiniCard(
                                        svgAsset: 'assets/icons/nav_waze.svg',
                                        label: 'Waze ↗',
                                        onTap: () =>
                                            ExternalLauncher.openWazeNavigation(
                                          context,
                                          hill.latitude,
                                          hill.longitude,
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
                                  transit.summary,
                                  style: AppTheme.displayStyle(
                                    fontSize: 13.5,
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
                                        fontSize: 12,
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ),
                                if (transit.cautionNote != null) ...[
                                  const SizedBox(height: 4),
                                  InstrumentAccentCallout(
                                    accentColor: AppTheme.amberWarn,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 7,
                                    ),
                                    child: Text(
                                      transit.cautionNote!,
                                      style: AppTheme.bodyStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.amberWarn,
                                      ),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 8),
                                Text(
                                  PublicTransitInfo.under22Note,
                                  style: AppTheme.bodyStyle(
                                    fontSize: 11,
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
                                        (l) => OutlinedButton(
                                          onPressed: () =>
                                              ExternalLauncher.openUrl(
                                            context,
                                            l.url,
                                          ),
                                          child: Text('${l.label} ↗'),
                                        ),
                                      )
                                      .toList(),
                                ),
                              ],
                            ),
                          ),

                        const SizedBox(height: 18),

                        // 3. Places to Stay (Auto-Dates & <=30 min village hubs)
                        Text(
                          'Places to Stay',
                          style: AppTheme.displayStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${ResortTravelCatalog.stayAreaSubtitle(hill.id)}\nCheck-in $checkInFormatted • Check-out $checkOutFormatted',
                          style: AppTheme.bodyStyle(
                            fontSize: 11.5,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 8),
                        InstrumentLinkGroup(
                          rows: stays
                              .map(
                                (s) => InstrumentLinkRow(
                                  title: s.label,
                                  subtitle: s.subtitle,
                                  leading: Icon(
                                    Icons.hotel_outlined,
                                    size: 17,
                                    color: colors.primary,
                                  ),
                                  onTap: () =>
                                      ExternalLauncher.openUrl(context, s.url),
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

class _NavAppMiniCard extends StatelessWidget {
  const _NavAppMiniCard({
    required this.svgAsset,
    required this.label,
    required this.onTap,
  });

  final String svgAsset;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppTheme.alpineSurfaceHigh : AppTheme.glacialSurfaceHigh;
    final border =
        isDark ? AppTheme.darkBorderSubtle : AppTheme.lightBorderSubtle;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppTheme.buttonRadius),
            border: Border.all(color: border, width: 1),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SvgPicture.asset(
                svgAsset,
                width: 24,
                height: 24,
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  style: AppTheme.bodyStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: colors.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
