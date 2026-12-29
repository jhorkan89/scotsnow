import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/trail_models.dart';
import '../../../../domain/use_cases/trail_trip_planner_engine.dart';
import '../../../../domain/use_cases/trail_weather_analytics.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/external_launcher.dart';
import '../../../core/view_models/app_state_view_model.dart';
import '../../../core/widgets/atmospheric_glass.dart';
import '../../../core/widgets/postcode_picker_sheet.dart';
import '../../../core/widgets/scotsnow_drawer.dart';
import '../view_models/trails_view_model.dart';
import '../widgets/trail_chrome.dart';
import '../widgets/trail_theme.dart';

/// Tab 3 in Trails Mode: "How do I actually do this trip?"
/// Clunk-free inline dropdowns (no standalone Edit modal), Naismith smart stop
/// slicing, 1-tap `Wild | Site | Roof` toggle, GGW High/Low variant toggle,
/// daylight / Headtorch Risk check, and Start/Finish travel logistics.
class TrailTripPlannerScreen extends StatefulWidget {
  const TrailTripPlannerScreen({
    super.key,
    required this.appState,
    required this.trailsViewModel,
  });

  final AppStateViewModel appState;
  final TrailsViewModel trailsViewModel;

  @override
  State<TrailTripPlannerScreen> createState() => _TrailTripPlannerScreenState();
}

class _TrailTripPlannerScreenState extends State<TrailTripPlannerScreen> {
  Future<void> _showCustomPinDialog({
    required TrailRoute route,
    required TrailTripPlan plan,
    required int dayNumber,
    required double minKm,
    required double maxKm,
  }) async {
    final minMi = TrailUnits.kmToMiles(minKm).clamp(0.1, 999.0);
    final maxMi = TrailUnits.kmToMiles(maxKm).clamp(minMi + 0.5, 999.0);
    var chosenMi = (minMi + maxMi) * 0.5;
    final nameCtrl = TextEditingController(text: 'Wild Camp Pin');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: const Text('Pin Custom Overnight'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Stop / Camp Name',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Distance along route: ${chosenMi.toStringAsFixed(1)} mi',
                    style: AppTheme.telemetryStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Slider(
                    value: chosenMi.clamp(minMi, maxMi),
                    min: minMi,
                    max: maxMi,
                    onChanged: (v) => setDialogState(() => chosenMi = v),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(true),
                  child: const Text('Pin Stop'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || !mounted) {
      nameCtrl.dispose();
      return;
    }

    final targetKm = TrailUnits.milesToKm(chosenMi);
    final points = widget.trailsViewModel.trackFor(
      route.id,
      useHighVariant: plan.useHighVariant,
    );
    final pt = TrailWeatherAnalytics.interpolateTrackPoint(points, targetKm);
    final customStop = TrailStop(
      id: 'pin_${route.id}_${dayNumber}_${DateTime.now().millisecondsSinceEpoch}',
      name: nameCtrl.text.trim().isEmpty
          ? 'Wild Camp (${chosenMi.toStringAsFixed(1)} mi)'
          : '${nameCtrl.text.trim()} (${chosenMi.toStringAsFixed(1)} mi)',
      km: targetKm,
      eleM: pt?.eleM.round() ?? 250,
      lat: pt?.lat ?? route.startPoint.lat,
      lon: pt?.lon ?? route.startPoint.lon,
      defaultStayType: TrailStayType.wild,
      isCustomPin: true,
    );
    nameCtrl.dispose();

    await widget.trailsViewModel.changeStageStop(
      trailId: route.id,
      dayNumber: dayNumber,
      newStop: customStop,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.appState, widget.trailsViewModel]),
      builder: (context, _) {
        final vm = widget.trailsViewModel;
        final route =
            vm.routeById(vm.activePlannerTrailId) ?? vm.allRoutes.first;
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
          drawer: ScotSnowDrawer(viewModel: widget.appState),
          appBar: TrailsAppBar(
            titleText: 'Trip Planner',
            sosTrailName: route.name,
            sosFallbackPoint: vm.activeSosTrailPoint,
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: [
                  // Top inline dropdown controls (NO standalone Edit modals)
                  AtmosphericGlassCard(
                    padding: const EdgeInsets.all(12),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _InlineDropdownBox<String>(
                          key: const ValueKey('planner_route_dropdown'),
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
                            if (id != null) vm.selectPlannerTrail(id);
                          },
                        ),
                        _InlineDropdownBox<int>(
                          key: const ValueKey('planner_start_day_dropdown'),
                          label: 'START',
                          value: plan.startDayOffset,
                          items: List.generate(7, (offset) {
                            final d = DateTime.now().add(Duration(days: offset));
                            final dayLabel = offset == 0
                                ? 'Today'
                                : (offset == 1
                                    ? 'Tomorrow'
                                    : DateFormat('EEE d').format(d));
                            final rating = _dayWeatherRating(briefing, offset);
                            return DropdownMenuItem<int>(
                              value: offset,
                              child: Text('$dayLabel · $rating'),
                            );
                          }),
                          onChanged: (offset) {
                            if (offset != null) {
                              vm.changePlanStartDay(route.id, offset);
                            }
                          },
                        ),
                        _InlineDropdownBox<int>(
                          key: const ValueKey('planner_days_dropdown'),
                          label: 'DURATION',
                          value: plan.numDays.clamp(1, 8),
                          items: List.generate(8, (i) {
                            final days = i + 1;
                            return DropdownMenuItem<int>(
                              value: days,
                              child: Text('$days ${days == 1 ? 'Day' : 'Days'}'),
                            );
                          }),
                          onChanged: (days) {
                            if (days != null) vm.changePlanDays(route.id, days);
                          },
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Day-by-Day Stage & Overnight Cards
                  for (final stage in stages) ...[
                    _StageCard(
                      route: route,
                      plan: plan,
                      stage: stage,
                      isDark: isDark,
                      colors: colors,
                      border: border,
                      onSelectStop: (newStop) {
                        if (newStop.id == '__custom_pin__') {
                          _showCustomPinDialog(
                            route: route,
                            plan: plan,
                            dayNumber: stage.dayNumber,
                            minKm: stage.startStop.km + 1.0,
                            maxKm: route.distanceKm - 0.5,
                          );
                        } else {
                          vm.changeStageStop(
                            trailId: route.id,
                            dayNumber: stage.dayNumber,
                            newStop: newStop,
                          );
                        }
                      },
                      onCycleStayType: () =>
                          vm.cycleStageStayType(route.id, stage.dayNumber),
                      onToggleHighVariant: () =>
                          vm.togglePlanHighVariant(route.id),
                    ),
                    const SizedBox(height: 10),
                  ],

                  // Start & Finish Travel Logistics Card
                  _TravelLogisticsCard(
                    appState: widget.appState,
                    route: route,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  String _dayWeatherRating(TrailForecastBriefing? briefing, int offset) {
    final anchor = briefing?.highAnchor;
    if (anchor == null || offset >= anchor.daily.length) return 'Check';
    final d = anchor.daily[offset];
    final rain = d.consensusRainMm;
    if (rain < 3.0 && d.dayMaxGustMph < 25.0) return 'Dry';
    if (rain >= 12.0 || d.dayMaxGustMph >= 38.0) return 'Rough';
    return 'Mixed';
  }
}

class _InlineDropdownBox<T> extends StatelessWidget {
  const _InlineDropdownBox({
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
        style: AppTheme.telemetryStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
          color: colors.onSurface,
        ),
        items: items,
        onChanged: onChanged,
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: TrailColors.bg(context),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: [
          Text(
            label,
            style: AppTheme.telemetryStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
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

class _StageCard extends StatelessWidget {
  const _StageCard({
    required this.route,
    required this.plan,
    required this.stage,
    required this.isDark,
    required this.colors,
    required this.border,
    required this.onSelectStop,
    required this.onCycleStayType,
    required this.onToggleHighVariant,
  });

  final TrailRoute route;
  final TrailTripPlan plan;
  final TrailPlannedStage stage;
  final bool isDark;
  final ColorScheme colors;
  final Color border;
  final ValueChanged<TrailStop> onSelectStop;
  final VoidCallback onCycleStayType;
  final VoidCallback onToggleHighVariant;

  @override
  Widget build(BuildContext context) {
    final candidateStops = [
      ...route.stops.where((s) => s.km > stage.startStop.km + 0.3),
      if (stage.endStop.isCustomPin &&
          !route.stops.any((s) => s.id == stage.endStop.id))
        stage.endStop,
    ];
    final pinSentinel = TrailStop(
      id: '__custom_pin__',
      name: 'Pin on map / mi…',
      km: stage.endStop.km,
      eleM: stage.endStop.eleM,
      lat: stage.endStop.lat,
      lon: stage.endStop.lon,
      defaultStayType: TrailStayType.wild,
      isCustomPin: true,
    );

    final stay = stage.overnight.stayType;
    final stayColor = switch (stay) {
      TrailStayType.wild => TrailColors.gfsGreen,
      TrailStayType.site => TrailColors.ukmoCyan,
      TrailStayType.roof => TrailColors.ecmwfPurple,
    };

    return AtmosphericGlassCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Day N · Start → [ Destination ▾ ] + 1-tap Wild | Site | Roof pill
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Day ${stage.dayNumber} · ${stage.startStop.name} →',
                      style: AppTheme.displayStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 210),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: TrailColors.bg(context),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: border),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: stage.endStop.id,
                            isDense: true,
                            isExpanded: true,
                            style: AppTheme.telemetryStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: TrailColors.ukmoCyan,
                            ),
                            items: [
                              for (final s in candidateStops)
                                DropdownMenuItem<String>(
                                  value: s.id,
                                  child: Text(
                                    '${s.name} (${TrailUnits.formatMiles(s.km)})',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              DropdownMenuItem<String>(
                                value: pinSentinel.id,
                                child: Text(
                                  pinSentinel.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          onChanged: (selectedId) {
                            if (selectedId == null) return;
                            if (selectedId == pinSentinel.id) {
                              onSelectStop(pinSentinel);
                            } else {
                              final match = candidateStops.firstWhere(
                                (s) => s.id == selectedId,
                                orElse: () => stage.endStop,
                              );
                              onSelectStop(match);
                            }
                          },
                        ),
                      ),
                    ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                key: ValueKey('stage_stay_pill_${stage.dayNumber}'),
                borderRadius: BorderRadius.circular(6),
                onTap: onCycleStayType,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: stayColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: stayColor.withValues(alpha: 0.55),
                    ),
                  ),
                  child: Text(
                    stay.label,
                    style: AppTheme.telemetryStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: stayColor,
                    ),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          // Stage stats: mi, +m, Naismith time, Temp, Gusts
          Wrap(
            spacing: 10,
            runSpacing: 6,
            children: [
              _StageChip(
                text: TrailUnits.formatMiles(stage.distanceKm),
                color: TrailColors.ukmoCyan,
              ),
              _StageChip(
                text: TrailUnits.formatAscentM(stage.ascentM),
                color: colors.onSurface,
              ),
              _StageChip(
                text:
                    'Naismith ${TrailTripPlannerEngine.formatMovingTime(stage.naismithHours)}',
                color: colors.onSurface,
              ),
              _StageChip(
                text:
                    '${TrailUnits.formatTempC(stage.dayTempC)} · Gusts ${TrailUnits.formatWindMph(stage.dayMaxGustMph)}',
                color: stage.dayMaxGustMph >= 35.0
                    ? TrailColors.amberWarn
                    : colors.onSurfaceVariant,
              ),
            ],
          ),

          const SizedBox(height: 8),

          // Daylight Window + Headtorch Risk check
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Daylight: ${stage.sunriseLabel}–${stage.sunsetLabel} (Twilight ${stage.twilightLabel})',
                style: AppTheme.telemetryStyle(
                  fontSize: 11,
                  color: colors.onSurfaceVariant,
                ),
              ),
              if (stage.hasHeadtorchRisk)
                Container(
                  key: ValueKey('headtorch_risk_${stage.dayNumber}'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: TrailColors.amberWarn.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: TrailColors.amberWarn.withValues(alpha: 0.55),
                    ),
                  ),
                  child: Text(
                    'Headtorch Risk',
                    style: AppTheme.telemetryStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: TrailColors.amberWarn,
                    ),
                  ),
                ),
            ],
          ),

          // Optional High Route | Low Route variant toggle (e.g. Great Glen Way)
          if (stage.supportsHighVariant && route.variant != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ChoiceChip(
                  label: Text(
                    stage.usingHighVariant
                        ? route.variant!.highLabel
                        : route.variant!.lowLabel,
                  ),
                  selected: stage.usingHighVariant,
                  onSelected: (_) => onToggleHighVariant(),
                ),
                if (stage.highVariantNudge != null)
                  Text(
                    stage.highVariantNudge!,
                    style: AppTheme.bodyStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: TrailColors.amberWarn,
                    ),
                  ),
              ],
            ),
          ],

          const SizedBox(height: 10),

          // 3-model rain spread + leg-pinned Windy button
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TrailModelRainBars(
                  ukmoRainMm: stage.ukmoRainMm,
                  ecmwfRainMm: stage.ecmwfRainMm,
                  gfsRainMm: stage.gfsRainMm,
                  dayOffset: (plan.startDayOffset + stage.dayNumber - 1)
                      .clamp(0, 6),
                  compact: true,
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: () {
                  final url =
                      'https://www.windy.com/${stage.midLat.toStringAsFixed(3)}/${stage.midLon.toStringAsFixed(3)}?wind,${stage.midLat.toStringAsFixed(3)},${stage.midLon.toStringAsFixed(3)},10';
                  ExternalLauncher.openUrl(context, url);
                },
                icon: const Icon(Icons.air_rounded, size: 15),
                label: const Text('Windy'),
              ),
            ],
          ),

          const Divider(height: 18),

          // Overnight Briefing (`Wild` / `Site` vs `Roof`)
          if (stage.overnight.isRoofedReset)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: TrailColors.ecmwfPurple.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: TrailColors.ecmwfPurple.withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.hotel_outlined,
                    size: 16,
                    color: TrailColors.ecmwfPurple,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Roofed Reset · Drying / Shower at ${stage.overnight.stopName}',
                      style: AppTheme.telemetryStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: TrailColors.ecmwfPurple,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            Wrap(
              spacing: 10,
              runSpacing: 6,
              children: [
                _StageChip(
                  text:
                      '02:00 AM ${TrailUnits.formatTempC(stage.overnight.camp02TempC)} (Feels ${TrailUnits.formatTempC(stage.overnight.camp02FeelsLikeC)})',
                  color: colors.onSurface,
                ),
                _StageChip(
                  text:
                      'Pitch Gusts ${TrailUnits.formatWindMph(stage.overnight.pitchGustMph)}',
                  color: stage.overnight.pitchGustMph >= 30.0
                      ? TrailColors.amberWarn
                      : colors.onSurfaceVariant,
                ),
                _StageChip(
                  text: 'Shelter: ${stage.overnight.shelterRating}',
                  color: colors.onSurfaceVariant,
                ),
                _StageChip(
                  text: 'Ground: ${stage.overnight.bogFactor.label}',
                  color: TrailColors.forBogFactor(
                    stage.overnight.bogFactor,
                    isDark: isDark,
                  ),
                ),
                if (stage.overnight.midgeRisk != null)
                  _StageChip(
                    text: 'Midges: ${stage.overnight.midgeRisk!.label}',
                    color: TrailColors.forMidgeRisk(
                      stage.overnight.midgeRisk!,
                      isDark: isDark,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _StageChip extends StatelessWidget {
  const _StageChip({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppTheme.telemetryStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        color: color,
      ),
    );
  }
}

class _TravelLogisticsCard extends StatelessWidget {
  const _TravelLogisticsCard({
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
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.directions_car_outlined,
                size: 18,
                color: TrailColors.ukmoCyan,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Start & Finish Travel Logistics',
                  style: AppTheme.displayStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => showPostcodePickerSheet(context, appState),
                child: Text(
                  origin != null ? origin.postcode : 'Set Postcode',
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _EndpointRow(
            title: 'Start: ${route.startPoint.name}',
            hub: route.startPoint.nearestHub,
            driveText: startDrive != null
                ? '${startDrive.distanceMiles} mi · ~${startDrive.etaLabel}'
                : 'Set postcode for drive ETA',
            onDirections: () => ExternalLauncher.openGoogleMapsNavigation(
              context,
              route.startPoint.lat,
              route.startPoint.lon,
            ),
          ),
          const Divider(height: 16),
          _EndpointRow(
            title: 'Finish: ${route.endPoint.name}',
            hub: route.endPoint.nearestHub,
            driveText: endDrive != null
                ? '${endDrive.distanceMiles} mi · ~${endDrive.etaLabel}'
                : 'Set postcode for drive ETA',
            onDirections: () => ExternalLauncher.openGoogleMapsNavigation(
              context,
              route.endPoint.lat,
              route.endPoint.lon,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: TrailColors.bg(context),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: TrailColors.border(context)),
            ),
            child: Text(
              route.startPoint.publicTransportReturnNote,
              style: AppTheme.bodyStyle(
                fontSize: 12,
                color: colors.onSurfaceVariant,
              ),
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
    required this.hub,
    required this.driveText,
    required this.onDirections,
  });

  final String title;
  final String hub;
  final String driveText;
  final VoidCallback onDirections;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppTheme.displayStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '$hub · $driveText',
                style: AppTheme.telemetryStyle(
                  fontSize: 11.5,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          onPressed: onDirections,
          icon: const Icon(Icons.directions_outlined, size: 15),
          label: const Text('Maps'),
        ),
      ],
    );
  }
}
