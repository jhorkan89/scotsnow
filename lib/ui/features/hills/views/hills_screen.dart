import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/data/services/lift_status_service.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/models/travel_origin.dart';
import 'package:scotsnow/domain/use_cases/send_it_calculator.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/utils/external_launcher.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/atmospheric_glass.dart';
import 'package:scotsnow/ui/core/widgets/postcode_picker_sheet.dart';
import 'package:scotsnow/ui/core/widgets/resort_logo_avatar.dart';
import 'package:scotsnow/ui/core/widgets/scotsnow_brand_logo.dart';
import 'package:scotsnow/ui/core/widgets/status_badges.dart';
import 'package:scotsnow/ui/features/hills/widgets/alpine_card_backdrop.dart';

enum _HillsUtilityAction {
  saveOfflinePack,
  pinWidget,
}

/// Tab 1: 6:30 AM Hills Dashboard comparing all 14 Scottish & Northern hills
/// using Atmospheric Glass hero telemetry cards.
class HillsScreen extends StatelessWidget {
  const HillsScreen({super.key, required this.viewModel});

  final AppStateViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final items = viewModel.filteredAndSortedHills;
        final updated = viewModel.lastUpdated;
        final timeLabel =
            updated != null ? DateFormat('HH:mm').format(updated) : '--:--';
        final packSavedAt = viewModel.offlinePackSavedAt;
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final isDark = theme.brightness == Brightness.dark;

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 16,
            title: Row(
              children: [
                const ScotSnowBrandLogo(size: 34, borderRadius: 10),
                const SizedBox(width: 10),
                Text(
                  'ScotSnow',
                  style: AppTheme.displayStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.55,
                    color: colors.onSurface,
                  ),
                ),
              ],
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => showPostcodePickerSheet(context, viewModel),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      color: colors.primary.withValues(
                        alpha: isDark ? 0.14 : 0.10,
                      ),
                      border: Border.all(
                        color: colors.primary.withValues(alpha: 0.42),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          size: 14,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          viewModel.originLabel,
                          style: AppTheme.telemetryStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.1,
                            color: colors.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              PopupMenuButton<_HillsUtilityAction>(
                tooltip: 'Offline & Widget Tools',
                icon: Icon(
                  packSavedAt != null
                      ? Icons.offline_pin_outlined
                      : Icons.more_vert,
                  color: packSavedAt != null ? AppTheme.emeraldOpen : null,
                ),
                onSelected: (action) async {
                  switch (action) {
                    case _HillsUtilityAction.saveOfflinePack:
                      if (viewModel.isDownloadingPack) return;
                      final res = await viewModel.downloadOfflinePack();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            res.success
                                ? 'Offline pack saved (${res.tileCount} map tiles + 7-day forecasts).'
                                : 'Could not reach network — existing cache retained.',
                          ),
                        ),
                      );
                    case _HillsUtilityAction.pinWidget:
                      final ok = await viewModel.pinHomeWidget();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? 'Confirm adding the ScotSnow 6:30 AM widget on your home screen.'
                                : 'Long-press your Android home screen → Widgets → ScotSnow to add it.',
                          ),
                        ),
                      );
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: _HillsUtilityAction.saveOfflinePack,
                    enabled: !viewModel.isDownloadingPack,
                    child: Row(
                      children: [
                        Icon(
                          packSavedAt != null
                              ? Icons.offline_pin
                              : Icons.download_for_offline_outlined,
                          size: 18,
                          color: packSavedAt != null
                              ? AppTheme.emeraldOpen
                              : colors.primary,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          viewModel.isDownloadingPack
                              ? 'Saving Offline Pack...'
                              : (packSavedAt != null
                                  ? 'Offline Ready • ${DateFormat('HH:mm').format(packSavedAt)}'
                                  : 'Save Offline Pack'),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: _HillsUtilityAction.pinWidget,
                    child: Row(
                      children: [
                        Icon(
                          Icons.widgets_outlined,
                          size: 18,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 10),
                        const Text('Pin 6:30 AM Widget'),
                      ],
                    ),
                  ),
                ],
              ),
              IconButton(
                tooltip: viewModel.isDarkMode
                    ? 'Switch to Daylight Snow theme'
                    : 'Switch to Dark Alpine theme',
                icon: Icon(
                  viewModel.isDarkMode ? Icons.light_mode : Icons.dark_mode,
                ),
                onPressed: viewModel.toggleDarkMode,
              ),
              IconButton(
                tooltip: 'Data Sources & Credits',
                icon: const Icon(Icons.info_outline),
                onPressed: () => context.push('/about'),
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: () => viewModel.refresh(forceRefresh: true),
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (viewModel.isOffline)
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: StatusPill(
                                    icon: Icons.cloud_off_rounded,
                                    label: viewModel.offlineStatusLabel ??
                                        'Offline • Cached',
                                    color: AppTheme.stormSlate,
                                  ),
                                ),
                              )
                            else ...[
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: viewModel.isFromCache
                                      ? AppTheme.amberWarn
                                      : AppTheme.emeraldOpen,
                                ),
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  viewModel.isFromCache
                                      ? 'Cached • $timeLabel'
                                      : 'Weather Live • $timeLabel',
                                  style: AppTheme.telemetryStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0,
                                    color: viewModel.isFromCache
                                        ? AppTheme.amberWarn
                                        : colors.onSurfaceVariant,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                            if (viewModel.isLoading ||
                                viewModel.isDownloadingPack)
                              const Padding(
                                padding: EdgeInsets.only(right: 8),
                                child: SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              ),
                            PopupMenuButton<HillSortMode>(
                              tooltip: 'Sort hills',
                              initialValue: viewModel.sortMode,
                              onSelected: viewModel.setSortMode,
                              itemBuilder: (context) => HillSortMode.values
                                  .map(
                                    (sort) => PopupMenuItem(
                                      value: sort,
                                      child: Text(sort.label),
                                    ),
                                  )
                                  .toList(),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.surface,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: colors.outlineVariant,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.sort,
                                      size: 14,
                                      color: colors.primary,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      viewModel.sortMode.label,
                                      style: AppTheme.bodyStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: colors.onSurface,
                                      ),
                                    ),
                                    const SizedBox(width: 2),
                                    Icon(
                                      Icons.arrow_drop_down,
                                      size: 16,
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Refresh weather',
                              onPressed: viewModel.isLoading
                                  ? null
                                  : () => viewModel.refresh(forceRefresh: true),
                              icon: const Icon(Icons.refresh, size: 18),
                              visualDensity: VisualDensity.compact,
                            ),
                          ],
                        ),
                        if (!viewModel.isOffline &&
                            viewModel.errorMessage != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4, bottom: 2),
                            child: Text(
                              viewModel.errorMessage!,
                              style: AppTheme.bodyStyle(
                                color: AppTheme.amberWarn,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        const SizedBox(height: 10),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: HillFilterMode.values.map((mode) {
                              final selected = viewModel.filterMode == mode;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () => viewModel.setFilterMode(mode),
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
                                      mode.label,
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
                      ],
                    ),
                  ),
                ),
                if (items.isEmpty)
                  const SliverFillRemaining(
                    child: Center(
                      child: Text(
                        'No starred hills yet. Tap the star on any hill!',
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 112),
                    sliver: SliverList.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 16),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        final route = viewModel.routeEstimateFor(item.hill.id);
                        return StaggeredEntrance(
                          key: ValueKey(
                            '${viewModel.filterMode.name}_${item.hill.id}',
                          ),
                          index: index,
                          child: _HillHeroCard(
                            item: item,
                            routeEstimate: route,
                            liveLiftStatus:
                                viewModel.liveLiftStatusFor(item.hill.id),
                            hasOrigin: viewModel.origin != null,
                            onTap: () => context.push('/hills/${item.hill.id}'),
                            onToggleFavourite: () =>
                                viewModel.toggleFavourite(item.hill.id),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _HillHeroCard extends StatelessWidget {
  const _HillHeroCard({
    required this.item,
    required this.routeEstimate,
    required this.liveLiftStatus,
    required this.hasOrigin,
    required this.onTap,
    required this.onToggleFavourite,
  });

  final HillSummaryItem item;
  final RouteEstimate? routeEstimate;
  final ResortLiftStatus? liveLiftStatus;
  final bool hasOrigin;
  final VoidCallback onTap;
  final VoidCallback onToggleFavourite;

  @override
  Widget build(BuildContext context) {
    final hill = item.hill;
    final cov = item.coverage;
    final fc = item.forecast;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final verdictColor = StatusPill.forVerdict(item.assessment.verdictLabel);
    final liftColor = StatusPill.forLiftStatus(cov.operationStatus);
    final windColor = StatusPill.forWindRisk(item.assessment.windRisk);
    final glowColor = _conditionGlow(item);

    final baseTemp = fc?.baseCurrent.tempC;
    final summitTemp = fc?.summitCurrent.tempC;
    final snow72 = fc?.consensus72hSnowCm ?? 0.0;
    final snow24 = fc?.consensus24hSnowCm ?? 0.0;
    final summitGust = fc?.summitCurrent.gustMph;

    final tempBarColor = baseTemp == null
        ? AppTheme.stormSlate
        : (baseTemp <= 0
            ? AppTheme.iceCyan
            : (baseTemp <= 3 ? AppTheme.frostSlate : AppTheme.amberWarn));
    final tempBarFrac = baseTemp == null
        ? 0.25
        : ((8.0 - baseTemp) / 14.0).clamp(0.12, 1.0);
    final snowBarFrac = (snow72 / 24.0).clamp(0.08, 1.0);
    final windBarFrac =
        summitGust == null ? 0.12 : (summitGust / 55.0).clamp(0.10, 1.0);

    final String? driveLabel = hasOrigin
        ? (routeEstimate != null
            ? '${routeEstimate!.formattedDuration} • ${routeEstimate!.distanceMiles} mi'
            : (item.assessment.distanceMiles != null
                ? '~${item.assessment.distanceMiles} mi'
                : null))
        : null;

    return TactilePressScale(
      child: AtmosphericGlassCard(
        glowColor: glowColor,
        borderRadius: 24,
        onTap: onTap,
        child: AlpineCardBackdrop(
          seedKey: hill.id,
          tintColor: glowColor,
          borderRadius: 23,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // --- Unified Hero Header ---
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ResortLogoAvatar(hill: hill, size: 44),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            hill.name,
                            style: AppTheme.displayStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                              height: 1.15,
                              color: colors.onSurface,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 5),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.surfaceContainerHighest
                                      .withValues(alpha: isDark ? 0.72 : 0.9),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: colors.outlineVariant,
                                  ),
                                ),
                                child: Text(
                                  '${hill.baseElevationM}m–${hill.summitElevationM}m',
                                  style: AppTheme.telemetryStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.1,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              Text(
                                hill.region,
                                style: AppTheme.bodyStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              if (fc != null &&
                                  fc.currentCondition !=
                                      WmoWeatherCondition.unknown)
                                Tooltip(
                                  message: fc.currentCondition.label,
                                  child: Icon(
                                    StatusPill.iconForWmoCondition(
                                      fc.currentCondition,
                                    ),
                                    size: 15,
                                    color: colors.primary,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        item.isFavourite
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        size: 24,
                        color: item.isFavourite
                            ? AppTheme.amberWarn
                            : colors.onSurfaceVariant,
                      ),
                      onPressed: onToggleFavourite,
                      tooltip: 'Favourite hill',
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Flexible(
                      child: StatusPill(
                        label: item.assessment.shortVerdictLabel,
                        color: verdictColor,
                        icon: _verdictIcon(item.assessment.verdictLabel),
                        prominent: true,
                      ),
                    ),
                    if (liveLiftStatus != null) ...[
                      const SizedBox(width: 8),
                      StatusPill(
                        label: liveLiftStatus!.badgeLabel,
                        color: liveLiftStatus!.isClosed
                            ? AppTheme.crimsonAlert
                            : AppTheme.emeraldOpen,
                      ),
                    ],
                    if (driveLabel != null) ...[
                      const Spacer(),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.route_outlined,
                            size: 13,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            driveLabel,
                            style: AppTheme.telemetryStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 16),

                // --- Expressive Telemetry Strip ---
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppTheme.abyssBg.withValues(alpha: 0.42)
                        : AppTheme.glacialSurfaceHigh.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: 0.75),
                    ),
                  ),
                  child: fc != null
                      ? IntrinsicHeight(
                          child: Row(
                            children: [
                              _HeroMetricColumn(
                                label: 'BASE TEMP',
                                value: baseTemp != null
                                    ? '${baseTemp.round()}°C'
                                    : '--',
                                trendSymbol: fc.baseTempTrend.symbol,
                                trendColor: switch (fc.baseTempTrend) {
                                  TempMicroTrend.warming => AppTheme.amberWarn,
                                  TempMicroTrend.cooling => AppTheme.iceCyan,
                                  _ => colors.onSurfaceVariant,
                                },
                                subLabel: summitTemp != null
                                    ? 'Summit ${summitTemp.round()}°C'
                                    : 'Base station',
                                barFraction: tempBarFrac,
                                barColor: tempBarColor,
                              ),
                              VerticalDivider(
                                width: 20,
                                thickness: 1,
                                color: colors.outlineVariant
                                    .withValues(alpha: 0.65),
                              ),
                              _HeroMetricColumn(
                                label: '72H SNOW',
                                value: '${snow72.toStringAsFixed(1)} cm',
                                valueColor:
                                    snow72 >= 5 ? colors.primary : null,
                                subLabel: snow24 >= 0.5
                                    ? '24h: +${snow24.toStringAsFixed(1)} cm'
                                    : '3-model avg',
                                barFraction: snowBarFrac,
                                barColor: snow72 >= 5
                                    ? colors.primary
                                    : AppTheme.frostSlate,
                              ),
                              VerticalDivider(
                                width: 20,
                                thickness: 1,
                                color: colors.outlineVariant
                                    .withValues(alpha: 0.65),
                              ),
                              _HeroMetricColumn(
                                label: 'WIND',
                                value: summitGust != null
                                    ? '${summitGust.round()} mph'
                                    : '--',
                                valueColor: windColor,
                                subLabel: 'Summit gusts',
                                barFraction: windBarFrac,
                                barColor: windColor,
                              ),
                            ],
                          ),
                        )
                      : Row(
                          children: [
                            Icon(
                              Icons.cloud_sync_outlined,
                              size: 16,
                              color: colors.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Weather data pending — pull to refresh when online.',
                                style: AppTheme.bodyStyle(
                                  fontSize: 12.5,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                ),

                const SizedBox(height: 14),

                // --- Sleek Footer ---
                Row(
                  children: [
                    Expanded(
                      child: cov.hasLiveLiftData
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${cov.operationStatus.label} (${cov.liftsOpen}/${cov.liftsTotal} lifts)',
                                  style: AppTheme.telemetryStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0,
                                    color: liftColor,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 5),
                                SizedBox(
                                  width: 108,
                                  child: AnimatedTelemetryBar(
                                    fraction: cov.liftOpenFraction,
                                    color: liftColor,
                                    height: 4,
                                  ),
                                ),
                              ],
                            )
                          : Align(
                              alignment: Alignment.centerLeft,
                              child: GestureDetector(
                                onTap: () => ExternalLauncher.openUrl(
                                  context,
                                  hill.snowReportUrl,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.sensors,
                                      size: 13,
                                      color: liftColor,
                                    ),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        'Live Report ›',
                                        style: AppTheme.bodyStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: liftColor,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                    ),
                    if (hill.category.isRealSnow) ...[
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: StatusPill.forRoadStatus(cov.roadStatus)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: StatusPill.forRoadStatus(cov.roadStatus)
                                .withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.add_road,
                              size: 13,
                              color: StatusPill.forRoadStatus(cov.roadStatus),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              cov.roadStatus.label,
                              style: AppTheme.bodyStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: StatusPill.forRoadStatus(cov.roadStatus),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static IconData _verdictIcon(String verdict) {
    switch (verdict) {
      case 'SEND IT':
        return Icons.bolt_rounded;
      case 'WATCH THE DUMP':
        return Icons.ac_unit_rounded;
      case 'WIND-HOLD RISK':
        return Icons.air_rounded;
      case 'ROAD CLOSED':
        return Icons.block_rounded;
      case 'WORTH A LOOK':
      case 'DRY SLOPE SESSION':
        return Icons.explore_outlined;
      default:
        return Icons.fact_check_outlined;
    }
  }

  static Color _conditionGlow(HillSummaryItem item) {
    final verdict = item.assessment.verdictLabel;
    final windRisk = item.assessment.windRisk;
    final snow72 = item.forecast?.consensus72hSnowCm ?? 0.0;

    if (verdict == 'SEND IT') return AppTheme.emeraldOpen;
    if (verdict == 'ROAD CLOSED' || verdict == 'CLOSED / NO COVER') {
      return AppTheme.stormSlate;
    }
    if (verdict == 'WIND-HOLD RISK' || windRisk == WindHoldRisk.high) {
      return AppTheme.ochreGlow;
    }
    if (verdict == 'WATCH THE DUMP' || snow72 >= 5.0) {
      return AppTheme.iceCyan;
    }
    if (verdict == 'WORTH A LOOK' || windRisk == WindHoldRisk.moderate) {
      return AppTheme.ochreGlow;
    }
    return AppTheme.frostSlate;
  }
}

class _HeroMetricColumn extends StatelessWidget {
  const _HeroMetricColumn({
    required this.label,
    required this.value,
    required this.subLabel,
    required this.barFraction,
    required this.barColor,
    this.valueColor,
    this.trendSymbol = '',
    this.trendColor,
  });

  final String label;
  final String value;
  final String subLabel;
  final double barFraction;
  final Color barColor;
  final Color? valueColor;
  final String trendSymbol;
  final Color? trendColor;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTheme.bodyStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.75,
              color: colors.onSurfaceVariant,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 5),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  value,
                  style: AppTheme.telemetryStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: valueColor ?? colors.onSurface,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (trendSymbol.isNotEmpty) ...[
                const SizedBox(width: 3),
                Text(
                  trendSymbol,
                  style: AppTheme.telemetryStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0,
                    color: trendColor ?? colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 3),
          Text(
            subLabel,
            style: AppTheme.telemetryStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0,
              color: colors.onSurfaceVariant,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          AnimatedTelemetryBar(
            fraction: barFraction,
            color: barColor,
            height: 4.5,
          ),
        ],
      ),
    );
  }
}
