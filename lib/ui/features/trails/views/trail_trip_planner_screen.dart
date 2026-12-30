import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/trail_models.dart';
import '../../../../domain/use_cases/trail_trip_planner_engine.dart';
import '../../../core/utils/external_launcher.dart';
import '../../../core/view_models/app_state_view_model.dart';
import '../../../core/widgets/atmospheric_glass.dart';
import '../../../core/widgets/instrument_panel.dart';
import '../../../core/widgets/scotsnow_drawer.dart';
import '../view_models/trails_view_model.dart';
import '../widgets/trail_chrome.dart';
import '../widgets/trail_theme.dart';

/// Tab 3 in Trails Mode: `Mission Plan` — Ultra-tight Day-by-Day Itinerary.
class TrailTripPlannerScreen extends StatelessWidget {
  const TrailTripPlannerScreen({
    super.key,
    required this.appState,
    required this.trailsViewModel,
  });

  final AppStateViewModel appState;
  final TrailsViewModel trailsViewModel;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([appState, trailsViewModel]),
      builder: (context, _) {
        final vm = trailsViewModel;
        final route = vm.activeRoute;
        final plan = vm.planFor(route.id);
        final points = vm.trackFor(
          route.id,
          useHighVariant: plan.useHighVariant,
        );
        final briefing = vm.briefingFor(route.id);

        final stages = TrailTripPlannerEngine.evaluatePlan(
          route: route,
          plan: plan,
          points: points,
          briefing: briefing,
        );

        final colors = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final border = TrailColors.border(context);

        return Scaffold(
          drawer: ScotSnowDrawer(viewModel: appState),
          appBar: const TrailsAppBar(titleText: 'Mission Plan'),
          body: LayoutBuilder(
            builder: (context, constraints) {
              final isDesktop = constraints.maxWidth >= 900.0;
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1200),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
                    children: [
                      // Slim dismissible non-blocking postcode nudge
                      if (appState.origin == null && !vm.postcodeNudgeDismissed)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Container(
                            key: const ValueKey('planner_postcode_nudge'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: TrailColors.cardSurface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: TrailColors.ukmoCyan
                                    .withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.directions_car_outlined,
                                  size: 16,
                                  color: TrailColors.ukmoCyan,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Add your postcode in the side menu to see drive times to the trailhead.',
                                    style: TrailTypography.label(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w500,
                                      color: colors.onSurface,
                                    ),
                                  ),
                                ),
                                Builder(
                                  builder: (ctx) => TextButton(
                                    onPressed: () =>
                                        Scaffold.of(ctx).openDrawer(),
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                      minimumSize: const Size(0, 28),
                                    ),
                                    child: const Text('Menu'),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Dismiss',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.close, size: 15),
                                  onPressed: vm.dismissPostcodeNudge,
                                ),
                              ],
                            ),
                          ),
                        ),

                      // Compact Controls: Route + Start Day + Pace/Duration
                      AtmosphericGlassCard(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                _CompactDropdown<String>(
                                  key: const ValueKey(
                                    'planner_route_dropdown',
                                  ),
                                  label: 'ROUTE',
                                  value: route.id,
                                  expand: true,
                                  items: vm.allRoutes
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
                                    if (id != null) vm.selectActiveTrail(id);
                                  },
                                ),
                                _CompactDropdown<int>(
                                  key: const ValueKey(
                                    'planner_start_day_dropdown',
                                  ),
                                  label: 'START',
                                  value: plan.startDayOffset,
                                  items: List.generate(7, (offset) {
                                    final d = DateTime.now()
                                        .add(Duration(days: offset));
                                    final label = offset == 0
                                        ? 'Today'
                                        : (offset == 1
                                            ? 'Tomorrow'
                                            : DateFormat('EEE d').format(d));
                                    return DropdownMenuItem<int>(
                                      value: offset,
                                      child: Text(label),
                                    );
                                  }),
                                  onChanged: (o) {
                                    if (o != null) {
                                      vm.changePlanStartDay(route.id, o);
                                    }
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: InstrumentSegmentedBar<TrailPace>(
                                    dense: true,
                                    segments: TrailPace.values
                                        .map(
                                          (p) => InstrumentSegment(
                                            value: p,
                                            label:
                                                '${p.label} (${TrailTripPlannerEngine.recommendedDaysForPace(route, p)}d)',
                                          ),
                                        )
                                        .toList(),
                                    selected: plan.pace,
                                    onSelected: (p) =>
                                        vm.changePlanPace(route.id, p),
                                  ),
                                ),
                                if (route.variant != null) ...[
                                  const SizedBox(width: 8),
                                  ChoiceChip(
                                    label: Text(
                                      plan.useHighVariant
                                          ? route.variant!.highLabel
                                          : route.variant!.lowLabel,
                                    ),
                                    selected: plan.useHighVariant,
                                    onSelected: (_) =>
                                        vm.togglePlanHighVariant(route.id),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 10),

                      // Day Cards (2-column grid on >= 900px, single column on mobile)
                      if (isDesktop)
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            for (final stage in stages)
                              SizedBox(
                                width:
                                    ((constraints.maxWidth.clamp(0, 1200) - 40) /
                                        2),
                                child: _CompactDayCard(
                                  route: route,
                                  stage: stage,
                                  isDark: isDark,
                                  colors: colors,
                                  border: border,
                                  onCycleStay: () => vm.cycleStageStayType(
                                    route.id,
                                    stage.dayNumber,
                                  ),
                                  onOpenMap: () {
                                    vm.selectActiveTrail(
                                      route.id,
                                      focusPoiId: stage.endStopPois.isNotEmpty
                                          ? stage.endStopPois.first.id
                                          : null,
                                      scrubKm: stage.endStop.km,
                                    );
                                    context.go('/trails/${route.id}');
                                  },
                                ),
                              ),
                          ],
                        )
                      else
                        for (final stage in stages) ...[
                          _CompactDayCard(
                            route: route,
                            stage: stage,
                            isDark: isDark,
                            colors: colors,
                            border: border,
                            onCycleStay: () => vm.cycleStageStayType(
                              route.id,
                              stage.dayNumber,
                            ),
                            onOpenMap: () {
                              vm.selectActiveTrail(
                                route.id,
                                focusPoiId: stage.endStopPois.isNotEmpty
                                    ? stage.endStopPois.first.id
                                    : null,
                                scrubKm: stage.endStop.km,
                              );
                              context.go('/trails/${route.id}');
                            },
                          ),
                          const SizedBox(height: 10),
                        ],

                      const SizedBox(height: 4),

                      // Compact Trailhead & Return Logistics Footer
                      _CompactLogisticsCard(appState: appState, route: route),
                    ],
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

class _CompactDayCard extends StatelessWidget {
  const _CompactDayCard({
    required this.route,
    required this.stage,
    required this.isDark,
    required this.colors,
    required this.border,
    required this.onCycleStay,
    required this.onOpenMap,
  });

  final TrailRoute route;
  final TrailPlannedStage stage;
  final bool isDark;
  final ColorScheme colors;
  final Color border;
  final VoidCallback onCycleStay;
  final VoidCallback onOpenMap;

  @override
  Widget build(BuildContext context) {
    final skyColor = TrailColors.forSky(stage.skyCondition);
    final skyIcon = TrailColors.iconForSky(stage.skyCondition);
    final ufColor =
        TrailColors.forUnderfoot(stage.underfootState, isDark: isDark);

    return AtmosphericGlassCard(
      padding: const EdgeInsets.all(11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Row 1: Day N · Start → End + [Weather Icon] ShortWord
          Row(
            children: [
              Expanded(
                child: Text(
                  'Day ${stage.dayNumber} · ${stage.startStop.name} → ${stage.endStop.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TrailTypography.label(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: colors.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              if (stage.isForecastUncertain) ...[
                const ForecastUncertainBadge(),
                const SizedBox(width: 5),
              ],
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: skyColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: skyColor.withValues(alpha: 0.45)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(skyIcon, size: 11, color: skyColor),
                    const SizedBox(width: 3),
                    Text(
                      stage.skyCondition.shortWord,
                      style: TrailTypography.mono(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: skyColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),

          // Row 2: Distance · Ascent · Naismith + Daylight + optional Headtorch Risk
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${TrailUnits.formatMiles(stage.distanceKm)} · ${TrailUnits.formatAscentM(stage.ascentM)} · Naismith ${TrailTripPlannerEngine.formatMovingTime(stage.naismithHours)}',
                style: TrailTypography.mono(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: TrailColors.ukmoCyan,
                ),
              ),
              Text(
                '${stage.sunriseLabel}–${stage.sunsetLabel}',
                style: TrailTypography.mono(
                  fontSize: 10.5,
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (stage.hasHeadtorchRisk)
                Container(
                  key: ValueKey('headtorch_risk_${stage.dayNumber}'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: TrailColors.amberWarn.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: TrailColors.amberWarn.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    'Headtorch Risk',
                    style: TrailTypography.mono(
                      fontSize: 9.5,
                      color: TrailColors.amberWarn,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 7),

          // Row 3: 3 tight pills (Underfoot, Wind, 02:00 AM Camp Temp)
          Wrap(
            spacing: 6,
            runSpacing: 5,
            children: [
              _PillTag(
                icon: Icons.hiking_rounded,
                text: stage.underfootState.label,
                color: ufColor,
              ),
              _PillTag(
                icon: Icons.air_rounded,
                text:
                    'Gusts ${stage.dayMaxGustMph.round()} mph ${stage.windCompass}',
                color: stage.dayMaxGustMph >= 35
                    ? TrailColors.amberWarn
                    : colors.onSurface,
              ),
              _PillTag(
                icon: Icons.nightlight_round,
                text: '02:00: ${stage.camp02TempC.toStringAsFixed(1)}°C',
                color: stage.camp02TempC <= 1.0
                    ? TrailColors.freezingIceBlue
                    : colors.onSurfaceVariant,
              ),
            ],
          ),
          const SizedBox(height: 7),

          // Row 4: End-of-Day Stop Logistics + Stay Toggle + Map -> chip
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 5,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    InkWell(
                      onTap: onCycleStay,
                      borderRadius: BorderRadius.circular(4),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: TrailColors.emerald.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: TrailColors.emerald.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          stage.stayType.label,
                          style: TrailTypography.mono(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: TrailColors.emerald,
                          ),
                        ),
                      ),
                    ),
                    for (final poi in stage.endStopPois)
                      for (final tag in poi.tags.take(3))
                        Text(
                          tag,
                          style: TrailTypography.mono(
                            fontSize: 10,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                    if (stage.endStopPois.any((p) => p.bookAhead))
                      Text(
                        'Book Ahead',
                        style: TrailTypography.mono(
                          fontSize: 10,
                          color: TrailColors.amberWarn,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                onTap: onOpenMap,
                borderRadius: BorderRadius.circular(5),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: TrailColors.ukmoCyan.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: TrailColors.ukmoCyan.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    'Map →',
                    style: TrailTypography.mono(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: TrailColors.ukmoCyan,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PillTag extends StatelessWidget {
  const _PillTag({
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.36)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            style: TrailTypography.mono(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactDropdown<T> extends StatelessWidget {
  const _CompactDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.expand = false,
  });

  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final border = TrailColors.border(context);
    final dropdown = DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        value: value,
        isDense: true,
        isExpanded: expand,
        style: TrailTypography.mono(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: colors.onSurface,
        ),
        items: items,
        onChanged: onChanged,
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: TrailColors.bg(context),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: [
          Text(
            label,
            style: TrailTypography.mono(
              fontSize: 9,
              fontWeight: FontWeight.w800,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 6),
          if (expand) Expanded(child: dropdown) else Flexible(child: dropdown),
        ],
      ),
    );
  }
}

class _CompactLogisticsCard extends StatelessWidget {
  const _CompactLogisticsCard({
    required this.appState,
    required this.route,
  });

  final AppStateViewModel appState;
  final TrailRoute route;

  @override
  Widget build(BuildContext context) {
    final origin = appState.origin;
    final colors = Theme.of(context).colorScheme;
    final startDrive = origin != null
        ? TrailTripPlannerEngine.estimateDriveToEndpoint(
            origin,
            route.startPoint,
          )
        : null;
    final endDrive = origin != null
        ? TrailTripPlannerEngine.estimateDriveToEndpoint(
            origin,
            route.endPoint,
          )
        : null;

    return AtmosphericGlassCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'TRAILHEAD & RETURN LOGISTICS',
            style: TrailTypography.mono(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              color: TrailColors.ukmoCyan,
            ),
          ),
          const SizedBox(height: 6),
          _EndpointRow(
            title: 'Start: ${route.startPoint.name}',
            subtitle: startDrive != null
                ? '${route.startPoint.nearestHub} · ${startDrive.distanceMiles} mi (~${startDrive.etaLabel})'
                : route.startPoint.nearestHub,
            onDirections: () => ExternalLauncher.openGoogleMapsNavigation(
              context,
              route.startPoint.lat,
              route.startPoint.lon,
            ),
          ),
          const Divider(height: 14),
          _EndpointRow(
            title: 'Finish: ${route.endPoint.name}',
            subtitle: endDrive != null
                ? '${route.endPoint.nearestHub} · ${endDrive.distanceMiles} mi (~${endDrive.etaLabel})'
                : route.endPoint.nearestHub,
            onDirections: () => ExternalLauncher.openGoogleMapsNavigation(
              context,
              route.endPoint.lat,
              route.endPoint.lon,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            route.startPoint.publicTransportReturnNote,
            style: TrailTypography.label(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _EndpointRow extends StatelessWidget {
  const _EndpointRow({
    required this.title,
    required this.subtitle,
    required this.onDirections,
  });

  final String title;
  final String subtitle;
  final VoidCallback onDirections;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TrailTypography.label(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                subtitle,
                style: TrailTypography.mono(
                  fontSize: 10.5,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        OutlinedButton(
          onPressed: onDirections,
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: const Size(0, 30),
          ),
          child: const Text('Maps ↗'),
        ),
      ],
    );
  }
}
