import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/domain/use_cases/weekend_planner.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/atmospheric_glass.dart';
import 'package:scotsnow/ui/core/widgets/postcode_picker_sheet.dart';
import 'package:scotsnow/ui/core/widgets/resort_logo_avatar.dart';
import 'package:scotsnow/ui/core/widgets/status_badges.dart';

/// Opens the Weekend "Send It" Planner bottom sheet ranking the 5 main resorts.
Future<void> showWeekendPlannerSheet(
  BuildContext context,
  AppStateViewModel viewModel,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _WeekendPlannerSheet(viewModel: viewModel),
  );
}

class _WeekendPlannerSheet extends StatelessWidget {
  const _WeekendPlannerSheet({required this.viewModel});

  final AppStateViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final now = DateTime.now();

    final forecastsByHill = <String, dynamic>{};
    for (final h in viewModel.allHills) {
      final summary = viewModel.getHillSummary(h.id);
      if (summary?.forecast != null) {
        forecastsByHill[h.id] = summary!.forecast!;
      }
    }

    final plans = WeekendPlanner.plan(
      now: now,
      hills: viewModel.allHills,
      forecastsByHill: forecastsByHill.cast(),
      routeForHill: viewModel.routeEstimateFor,
    );

    final origin = viewModel.origin;
    final windowTitle = now.weekday <= DateTime.friday
        ? 'Upcoming Weekend (Fri–Sun)'
        : 'Weekend Window (Sat–Mon)';

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.94,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: isDark ? AppTheme.abyssBg : colors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(
              top: BorderSide(color: colors.outlineVariant),
            ),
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
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Weekend "Send It" Planner',
                            style: AppTheme.displayStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            origin != null
                                ? '$windowTitle • Leave-By from ${origin.postcode}'
                                : '$windowTitle • Set postcode for Leave-By times',
                            style: AppTheme.bodyStyle(
                              fontSize: 12,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (origin == null)
                      TextButton(
                        onPressed: () {
                          Navigator.of(context).pop();
                          showPostcodePickerSheet(context, viewModel);
                        },
                        child: const Text('Set Postcode'),
                      ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.separated(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                  itemCount: plans.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, idx) {
                    final plan = plans[idx];
                    final isTop = idx == 0 && plan.score > 0;
                    return AtmosphericGlassCard(
                      glowColor:
                          isTop ? AppTheme.iceCyan : AppTheme.frostSlate,
                      padding: const EdgeInsets.all(14),
                      onTap: () {
                        Navigator.of(context).pop();
                        context.push('/hills/${plan.hill.id}');
                      },
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 13,
                                backgroundColor: isTop
                                    ? AppTheme.iceCyan.withValues(alpha: 0.22)
                                    : colors.surfaceContainerHighest,
                                child: Text(
                                  '${idx + 1}',
                                  style: AppTheme.telemetryStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: isTop
                                        ? AppTheme.iceCyan
                                        : colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              ResortLogoAvatar(hill: plan.hill, size: 32),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      plan.hill.name,
                                      style: AppTheme.displayStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      '${plan.bestDayLabel} • ${plan.bestWindowLabel}',
                                      style: AppTheme.telemetryStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: colors.primary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              StatusPill(
                                label:
                                    '${plan.weekendSnowCm.toStringAsFixed(1)} cm',
                                color: plan.weekendSnowCm >= 5
                                    ? AppTheme.iceCyan
                                    : AppTheme.frostSlate,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              if (plan.leaveByLabel != null)
                                StatusPill(
                                  icon: Icons.directions_car_outlined,
                                  label: 'Leave by ${plan.leaveByLabel}',
                                  color: AppTheme.emeraldOpen,
                                ),
                              StatusPill(
                                icon: Icons.ac_unit_rounded,
                                label: plan.surfaceLabel,
                                color: AppTheme.powderViolet,
                              ),
                              if (plan.overnightCarParkTempC != null)
                                StatusPill(
                                  icon: Icons.nights_stay_outlined,
                                  label:
                                      'Overnight base ${plan.overnightCarParkTempC!.toStringAsFixed(0)}°C',
                                  color: AppTheme.frostSlate,
                                ),
                              if (plan.maxWindowGustMph != null)
                                StatusPill(
                                  icon: Icons.air_rounded,
                                  label:
                                      'Gusts ${plan.maxWindowGustMph!.round()} mph',
                                  color: plan.maxWindowGustMph! >= 40
                                      ? AppTheme.amberWarn
                                      : AppTheme.frostSlate,
                                ),
                            ],
                          ),
                        ],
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
}
