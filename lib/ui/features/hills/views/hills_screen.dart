import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/data/services/lift_status_service.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/models/travel_origin.dart';
import 'package:scotsnow/domain/use_cases/trip_planner_engine.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/utils/external_launcher.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/atmospheric_glass.dart';
import 'package:scotsnow/ui/core/widgets/instrument_panel.dart';
import 'package:scotsnow/ui/core/widgets/resort_logo_avatar.dart';
import 'package:scotsnow/ui/core/widgets/scotsnow_brand_logo.dart';
import 'package:scotsnow/ui/core/widgets/scotsnow_drawer.dart';
import 'package:scotsnow/ui/core/widgets/status_badges.dart';
import 'package:scotsnow/ui/features/trip_planner/widgets/trip_sheet_modal.dart';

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

        return Scaffold(
          drawer: ScotSnowDrawer(viewModel: viewModel),
          appBar: AppBar(
            titleSpacing: 4,
            leading: Builder(
              builder: (ctx) => IconButton(
                tooltip: 'Menu',
                icon: const Icon(Icons.menu_rounded),
                onPressed: () => Scaffold.of(ctx).openDrawer(),
              ),
            ),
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
                            if (viewModel.isOffline) ...[
                              const Icon(
                                Icons.cloud_off_rounded,
                                size: 14,
                                color: AppTheme.stormSlate,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  viewModel.offlineStatusLabel ??
                                      'Offline • Cached',
                                  style: AppTheme.telemetryStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0,
                                    color: AppTheme.stormSlate,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ]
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
                                  borderRadius: BorderRadius.circular(
                                    AppTheme.controlRadius,
                                  ),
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
                        InstrumentSegmentedBar<HillFilterMode>(
                          segments: HillFilterMode.values
                              .map(
                                (mode) => InstrumentSegment(
                                  value: mode,
                                  label: mode.label,
                                ),
                              )
                              .toList(),
                          selected: viewModel.filterMode,
                          onSelected: viewModel.setFilterMode,
                        ),
                      ],
                    ),
                  ),
                ),
                if (items.isEmpty)
                  const SliverFillRemaining(
                    child: Center(
                      child: Text(
                        'No hills available in this category.',
                      ),
                    ),
                  )
                else if (viewModel.sortMode == HillSortMode.customOrder)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                    sliver: SliverReorderableList(
                      itemCount: items.length,
                      onReorderItem: (oldIndex, newIndex) =>
                          viewModel.reorderVisibleHills(
                        oldIndex,
                        newIndex,
                        adjustForRemoval: false,
                      ),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        final route = viewModel.routeEstimateFor(item.hill.id);
                        return ReorderableDelayedDragStartListener(
                          key: ValueKey('reorder_${item.hill.id}'),
                          index: index,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _HillHeroCard(
                              showDragHint: true,
                              item: item,
                              routeEstimate: route,
                              liveLiftStatus:
                                  viewModel.liveLiftStatusFor(item.hill.id),
                              hasOrigin: viewModel.origin != null,
                              onTap: () =>
                                  context.push('/hills/${item.hill.id}'),
                              onToggleFavourite: () =>
                                  viewModel.toggleFavourite(item.hill.id),
                              onTapDriveTime: () =>
                                  _openQuickTripSheet(context, item, route),
                            ),
                          ),
                        );
                      },
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                    sliver: SliverList.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        final route = viewModel.routeEstimateFor(item.hill.id);
                        return StaggeredEntrance(
                          key: ValueKey(
                            '${viewModel.filterMode.name}_${item.hill.id}',
                          ),
                          index: index,
                          child: _HillHeroCard(
                            showDragHint: false,
                            item: item,
                            routeEstimate: route,
                            liveLiftStatus:
                                viewModel.liveLiftStatusFor(item.hill.id),
                            hasOrigin: viewModel.origin != null,
                            onTap: () => context.push('/hills/${item.hill.id}'),
                            onToggleFavourite: () =>
                                viewModel.toggleFavourite(item.hill.id),
                            onTapDriveTime: () =>
                                _openQuickTripSheet(context, item, route),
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

  void _openQuickTripSheet(
    BuildContext context,
    HillSummaryItem item,
    RouteEstimate? route,
  ) {
    final window = TripPlannerEngine.resolveWeekends(DateTime.now()).thisWeekend;
    final eval = TripPlannerEngine.evaluateResort(
      hill: item.hill,
      forecast: item.forecast,
      window: window,
      routeEstimate: route,
    );
    showTripSheetModal(
      context: context,
      viewModel: viewModel,
      evaluation: eval,
    );
  }
}

class _HillHeroCard extends StatelessWidget {
  const _HillHeroCard({
    required this.showDragHint,
    required this.item,
    required this.routeEstimate,
    required this.liveLiftStatus,
    required this.hasOrigin,
    required this.onTap,
    required this.onToggleFavourite,
    required this.onTapDriveTime,
  });

  final bool showDragHint;
  final HillSummaryItem item;
  final RouteEstimate? routeEstimate;
  final ResortLiftStatus? liveLiftStatus;
  final bool hasOrigin;
  final VoidCallback onTap;
  final VoidCallback onToggleFavourite;
  final VoidCallback onTapDriveTime;

  static const Color _darkCyan = Color(0xFF1EE3CF);
  static const Color _lightTeal = Color(0xFF0F766E);

  @override
  Widget build(BuildContext context) {
    final hill = item.hill;
    final cov = item.coverage;
    final fc = item.forecast;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final snow72 = fc?.consensus72hSnowCm ?? 0.0;
    final snow24 = fc?.consensus24hSnowCm ?? 0.0;
    final freezeM = fc?.currentFreezingLevelM;
    final baseTemp = fc?.baseCurrent.tempC;
    final summitTemp = fc?.summitCurrent.tempC;
    final summitWind = fc?.summitCurrent.gustMph ?? fc?.summitCurrent.windMph;
    final lightState = fc?.currentSummitLightState;
    final wmoCondition = fc?.currentCondition ?? WmoWeatherCondition.unknown;

    final agreementLabel = fc == null
        ? 'Forecast pending'
        : switch (fc.agreement72h) {
            SnowModelAgreement.agree => 'UKMO/ECMWF/GFS Agree',
            SnowModelAgreement.spread => 'UKMO/ECMWF/GFS Spread',
            SnowModelAgreement.trace => 'Light / Trace',
          };

    final accentColor = isDark ? _darkCyan : _lightTeal;
    final titleColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final mutedColor =
        isDark ? Colors.white.withValues(alpha: 0.78) : const Color(0xFF334155);
    final telemetryColor =
        isDark ? Colors.white.withValues(alpha: 0.94) : const Color(0xFF0F172A);
    final borderColor =
        isDark ? AppTheme.darkBorderSubtle : AppTheme.lightBorderSubtle;
    final textShadows = isDark
        ? const [Shadow(color: Colors.black87, blurRadius: 4)]
        : null;

    final bool isOpenStatus = liveLiftStatus != null
        ? !liveLiftStatus!.isClosed
        : cov.operationStatus.name == 'open' ||
            cov.operationStatus.name == 'partial';
    final String inlineStatusLabel = liveLiftStatus != null
        ? (liveLiftStatus!.isClosed
            ? 'Closed'
            : '${liveLiftStatus!.liftsOpen}/${liveLiftStatus!.liftsTotal} Lifts Open')
        : item.assessment.shortVerdictLabel;
    final Color inlineStatusColor = isOpenStatus
        ? AppTheme.emeraldOpen
        : (liveLiftStatus?.isClosed == true
            ? (isDark ? const Color(0xFFFB7185) : const Color(0xFFDC2626))
            : mutedColor);

    final String? driveLabel = hasOrigin
        ? (routeEstimate != null
            ? '${routeEstimate!.formattedDuration} • ${routeEstimate!.distanceMiles} mi'
            : (item.assessment.distanceMiles != null
                ? '~${item.assessment.distanceMiles} mi'
                : null))
        : null;

    final String freshCallout = snow24 >= 1.0
        ? ' +${snow24.toStringAsFixed(1)}cm Fresh'
        : (snow72 >= 5.0 ? ' • Fresh Snow' : '');

    return TactilePressScale(
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppTheme.cardRadius),
              border: Border.all(color: borderColor, width: 1),
              color: isDark ? AppTheme.alpineSurface : const Color(0xFFEAF2F8),
            ),
            child: Stack(
              children: [
                if (hill.pisteMapAsset != null)
                  Positioned.fill(
                    child: Image.asset(
                      hill.pisteMapAsset!,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      cacheWidth: 960,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.0, 0.45, 1.0],
                        colors: isDark
                            ? const [
                                Color(0x88070C12),
                                Color(0x28070C12),
                                Color(0xDD070C12),
                              ]
                            : const [
                                Color(0xCCF4F8FB),
                                Color(0x52F4F8FB),
                                Color(0xEAF4F8FB),
                              ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header: Logo + Title + Inline Status Subtitle + Star
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (showDragHint) ...[
                            Padding(
                              padding: const EdgeInsets.only(top: 8, right: 6),
                              child: Icon(
                                Icons.drag_indicator_rounded,
                                size: 20,
                                color: mutedColor,
                              ),
                            ),
                          ],
                          ResortLogoAvatar(hill: hill, size: 38),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  hill.name,
                                  style: AppTheme.displayStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.45,
                                    color: titleColor,
                                  ).copyWith(shadows: textShadows),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text.rich(
                                  TextSpan(
                                    style: AppTheme.bodyStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: mutedColor,
                                    ).copyWith(shadows: textShadows),
                                    children: [
                                      TextSpan(
                                        text:
                                            '${hill.region} • Summit ${hill.summitElevationM}m • ',
                                      ),
                                      TextSpan(
                                        text: '● $inlineStatusLabel',
                                        style: TextStyle(
                                          color: inlineStatusColor,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              item.isFavourite
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              size: 22,
                              color: item.isFavourite
                                  ? AppTheme.amberWarn
                                  : mutedColor,
                            ),
                            onPressed: onToggleFavourite,
                            tooltip: item.isFavourite
                                ? 'Unpin from top'
                                : 'Pin to top',
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),

                      // Clean breathing space over 3D piste artwork (no middle pill boxes)
                      SizedBox(height: hill.pisteMapAsset != null ? 44 : 18),

                      // Bottom Telemetry Row: Left Snowfall + Right Single Summit Block
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: '${snow72.toStringAsFixed(1)} cm',
                                        style: AppTheme.telemetryStyle(
                                          fontSize: 24,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: -0.5,
                                          color: accentColor,
                                        ).copyWith(shadows: textShadows),
                                      ),
                                      if (freshCallout.isNotEmpty)
                                        TextSpan(
                                          text: freshCallout,
                                          style: AppTheme.bodyStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w800,
                                            color: AppTheme.emeraldOpen,
                                          ).copyWith(shadows: textShadows),
                                        ),
                                    ],
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  agreementLabel,
                                  style: AppTheme.bodyStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: mutedColor,
                                  ).copyWith(shadows: textShadows),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    StatusPill.iconForWmoCondition(wmoCondition),
                                    size: 14,
                                    color: telemetryColor,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${summitTemp != null ? '${summitTemp.round()}°C' : '--'} • ${summitWind != null ? '${summitWind.round()} mph' : '--'}',
                                    maxLines: 1,
                                    style: AppTheme.telemetryStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: telemetryColor,
                                    ).copyWith(shadows: textShadows),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 1),
                              Text(
                                lightState?.label ?? '--',
                                maxLines: 1,
                                style: AppTheme.bodyStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: accentColor,
                                ).copyWith(shadows: textShadows),
                              ),
                              Text(
                                hill.category.isRealSnow && freezeM != null
                                    ? 'Base ${baseTemp != null ? '${baseTemp.round()}°C' : '--'} • ${TripPlannerEngine.formatFreezingLevel(freezeM)}'
                                    : 'Base ${baseTemp != null ? '${baseTemp.round()}°C' : '--'}',
                                maxLines: 1,
                                style: AppTheme.telemetryStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: mutedColor,
                                ).copyWith(shadows: textShadows),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Divider(
                        height: 1,
                        thickness: 1,
                        color: (isDark ? Colors.white : Colors.black)
                            .withValues(alpha: 0.14),
                      ),
                      const SizedBox(height: 8),

                      // Footer: Live Report + Drive Time / Verify Gate
                      Row(
                        children: [
                          GestureDetector(
                            onTap: () => ExternalLauncher.openUrl(
                              context,
                              hill.snowReportUrl,
                            ),
                            child: Text(
                              'Live Report ›',
                              style: AppTheme.displayStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: accentColor,
                              ).copyWith(shadows: textShadows),
                            ),
                          ),
                          const Spacer(),
                          if (driveLabel != null) ...[
                            InkWell(
                              borderRadius: BorderRadius.circular(
                                AppTheme.controlRadius,
                              ),
                              onTap: onTapDriveTime,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 2,
                                ),
                                child: Text(
                                  driveLabel,
                                  style: AppTheme.telemetryStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: mutedColor,
                                  ).copyWith(shadows: textShadows),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          if (hill.category.isRealSnow)
                            GestureDetector(
                              onTap: () => ExternalLauncher.openUrl(
                                context,
                                hill.roadAccess.trafficUrl,
                              ),
                              child: Text(
                                '${cov.roadStatus.label} ›',
                                style: AppTheme.bodyStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: mutedColor,
                                ).copyWith(shadows: textShadows),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
