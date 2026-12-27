import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/use_cases/trip_planner_engine.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/atmospheric_glass.dart';
import 'package:scotsnow/ui/core/widgets/instrument_panel.dart';
import 'package:scotsnow/ui/core/widgets/postcode_picker_sheet.dart';
import 'package:scotsnow/ui/core/widgets/resort_logo_avatar.dart';
import 'package:scotsnow/ui/features/trip_planner/widgets/trip_sheet_modal.dart';

enum _TripDateMode {
  thisWknd,
  nextWknd,
  custom,
}

/// Tab 3: Flexible 14-Day Scottish Trip Planner.
class TripPlannerScreen extends StatefulWidget {
  const TripPlannerScreen({super.key, required this.viewModel});

  final AppStateViewModel viewModel;

  @override
  State<TripPlannerScreen> createState() => _TripPlannerScreenState();
}

class _TripPlannerScreenState extends State<TripPlannerScreen> {
  _TripDateMode _dateMode = _TripDateMode.thisWknd;
  DateTimeRange? _customRange;

  Future<void> _pickCustomDates() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final maxDate = today.add(const Duration(days: 13));
    final initialRange = _customRange ??
        DateTimeRange(
          start: today.add(const Duration(days: 1)),
          end: today.add(const Duration(days: 2)),
        );

    final picked = await showDateRangePicker(
      context: context,
      firstDate: today,
      lastDate: maxDate,
      initialDateRange: DateTimeRange(
        start: initialRange.start.isBefore(today) ? today : initialRange.start,
        end: initialRange.end.isAfter(maxDate) ? maxDate : initialRange.end,
      ),
      helpText: 'SELECT 1–7 RIDING DAYS (14-DAY HORIZON)',
      builder: (ctx, child) {
        final baseTheme = Theme.of(ctx);
        final isDark = baseTheme.brightness == Brightness.dark;
        return Theme(
          data: baseTheme.copyWith(
            datePickerTheme: DatePickerThemeData(
              backgroundColor:
                  isDark ? AppTheme.alpineSurface : AppTheme.glacialSurface,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppTheme.cardRadius),
              ),
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked == null || !mounted) return;
    final spanDays = picked.end.difference(picked.start).inDays + 1;
    final clampedEnd = spanDays > 7
        ? picked.start.add(const Duration(days: 6))
        : picked.end;
    if (spanDays > 7) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Trip Planner supports up to 7 riding days at a time.'),
        ),
      );
    }
    setState(() {
      _customRange = DateTimeRange(start: picked.start, end: clampedEnd);
      _dateMode = _TripDateMode.custom;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final vm = widget.viewModel;
        final pendingDate = vm.pendingTripDate;
        if (pendingDate != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            vm.clearPendingTripDate();
            setState(() {
              _customRange = DateTimeRange(start: pendingDate, end: pendingDate);
              _dateMode = _TripDateMode.custom;
            });
          });
        }
        final now = DateTime.now();
        final windows = TripPlannerEngine.resolveWeekends(now);
        final WeekendWindowSpec activeWindow;
        switch (_dateMode) {
          case _TripDateMode.thisWknd:
            activeWindow = windows.thisWeekend;
          case _TripDateMode.nextWknd:
            activeWindow = windows.nextWeekend;
          case _TripDateMode.custom:
            final range = _customRange;
            activeWindow = range != null
                ? WeekendWindowSpec.customRange(
                    startDate: range.start,
                    endDate: range.end,
                    today: now,
                  )
                : windows.thisWeekend;
        }

        final forecastsByHill = <String, HillForecast>{};
        for (final h in vm.allHills) {
          final summary = vm.getHillSummary(h.id);
          if (summary?.forecast != null) {
            forecastsByHill[h.id] = summary!.forecast!;
          }
        }

        final evaluations = TripPlannerEngine.evaluateAll(
          hills: vm.allHills,
          forecastsByHill: forecastsByHill,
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
                    const SizedBox(height: 8),
                    // 3-Way Flexible 14-Day Segmented Bar
                    InstrumentSegmentedBar<_TripDateMode>(
                      dense: true,
                      segments: [
                        InstrumentSegment(
                          value: _TripDateMode.thisWknd,
                          label: 'This Wknd',
                          sublabel: windows.thisWeekend.dateRangeLabel,
                        ),
                        InstrumentSegment(
                          value: _TripDateMode.nextWknd,
                          label: 'Next Wknd',
                          sublabel: windows.nextWeekend.dateRangeLabel,
                        ),
                        InstrumentSegment(
                          value: _TripDateMode.custom,
                          icon: Icons.calendar_today_outlined,
                          label: 'Custom Dates',
                          sublabel: _customRange != null
                              ? WeekendWindowSpec.customRange(
                                  startDate: _customRange!.start,
                                  endDate: _customRange!.end,
                                  today: now,
                                ).dateRangeLabel
                              : '14-Day Picker',
                        ),
                      ],
                      selected: _dateMode,
                      onSelected: (mode) {
                        if (mode == _TripDateMode.custom) {
                          _pickCustomDates();
                        } else {
                          setState(() => _dateMode = mode);
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            activeWindow.dateRangeLabel,
                            style: AppTheme.telemetryStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: colors.onSurface,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(
                          activeWindow.isLongRange
                              ? 'Extended Outlook (ECMWF/GFS)'
                              : 'UKMO / ECMWF / GFS',
                          style: AppTheme.bodyStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: activeWindow.isLongRange
                                ? AppTheme.powderViolet
                                : colors.primary,
                          ),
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
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: evaluations.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, idx) {
                      final eval = evaluations[idx];
                      final isDark =
                          Theme.of(context).brightness == Brightness.dark;
                      final verdictColor = _verdictColor(eval.verdict, isDark);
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
                          '${activeWindow.weekendStartIso}_${activeWindow.weekendEndIso}_${eval.hill.id}',
                        ),
                        index: idx,
                        child: TactilePressScale(
                          child: AtmosphericGlassCard(
                            onTap: () => showTripSheetModal(
                              context: context,
                              viewModel: vm,
                              evaluation: eval,
                            ),
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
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
                                              fontSize: 15.5,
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
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(right: 6),
                                        child: Icon(
                                          Icons.notifications_active,
                                          size: 17,
                                          color: colors.primary,
                                        ),
                                      ),
                                    AlpinePillBadge(
                                      label: eval.verdict.label,
                                      color: verdictColor,
                                      showDot: true,
                                      compact: true,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  '${eval.expectedTripSnowCm.toStringAsFixed(1)} cm snow • '
                                  '${eval.avgSlopesTempC != null ? '${eval.avgSlopesTempC!.round()}°C slopes • ' : ''}'
                                  '${eval.peakDaytimeGustMph != null ? '${eval.peakDaytimeGustMph!.round()} mph • ' : ''}'
                                  '${eval.dominantLightState.shortLabel} • '
                                  '${TripPlannerEngine.formatFreezingLevel(eval.avgDaytimeFreezeM)}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.telemetryStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                                if (driveText != null) ...[
                                  const Divider(height: 16),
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
                                            fontSize: 11.5,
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

  static Color _verdictColor(TripVerdict verdict, bool isDark) {
    return switch (verdict) {
      TripVerdict.prime => AppTheme.emeraldSemantic(isDark),
      TripVerdict.good => AppTheme.heavySnowColor(isDark),
      TripVerdict.marginal => AppTheme.neutralStatusColor(isDark),
      TripVerdict.thawRisk => AppTheme.amberSemantic(isDark),
      TripVerdict.windHold => AppTheme.crimsonSemantic(isDark),
    };
  }
}
