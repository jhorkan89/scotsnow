import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/data/services/lift_status_service.dart';
import 'package:scotsnow/domain/models/hill_coverage.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/models/travel_origin.dart';
import 'package:scotsnow/domain/use_cases/send_it_calculator.dart';
import 'package:scotsnow/domain/use_cases/trip_planner_engine.dart';
import 'package:scotsnow/domain/use_cases/wind_direction_helper.dart';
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
              if (!kIsWeb)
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
          body: LayoutBuilder(
            builder: (context, constraints) {
              final isDesktopGrid = constraints.maxWidth >= 900.0;
              final isWideDesktop = constraints.maxWidth >= 1280.0;
              final desktopCardExtent = isWideDesktop ? 350.0 : 330.0;
              final horizontalPad = isDesktopGrid ? 12.0 : 16.0;
              return RefreshIndicator(
                onRefresh: () => viewModel.refresh(forceRefresh: true),
                child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(horizontalPad, 4, horizontalPad, 10),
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
                            _SquareIconButton(
                              key: const ValueKey('home_sort_button'),
                              tooltip: 'Sort & Filter',
                              icon: Icons.tune_rounded,
                              showActiveDot: viewModel.sortMode !=
                                  HillSortMode.incomingSnow,
                              onTap: () => _showSortSheet(context),
                            ),
                            const SizedBox(width: 6),
                            _SquareIconButton(
                              tooltip: 'Refresh weather',
                              icon: Icons.refresh_rounded,
                              onTap: viewModel.isLoading
                                  ? null
                                  : () => viewModel.refresh(forceRefresh: true),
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
                        if (viewModel.filterMode == HillFilterMode.resorts &&
                            items.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          _HighlandStrikeBriefCard(
                            viewModel: viewModel,
                            items: items,
                          ),
                        ],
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
                        final card = _HillHeroCard(
                          showDragHint: true,
                          item: item,
                          routeEstimate: route,
                          liveLiftStatus:
                              viewModel.liveLiftStatusFor(item.hill.id),
                          hasOrigin: viewModel.origin != null,
                          onTap: () =>
                              context.push('/hills/${item.hill.id}'),
                          onTapCams: item.hill.category.isRealSnow
                              ? () => context
                                  .push('/hills/${item.hill.id}?tab=2')
                              : null,
                          onToggleFavourite: () =>
                              viewModel.toggleFavourite(item.hill.id),
                          onTapDriveTime: () =>
                              _openQuickTripSheet(context, item, route),
                        );
                        return ReorderableDelayedDragStartListener(
                          key: ValueKey('reorder_${item.hill.id}'),
                          index: index,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: isDesktopGrid
                                ? Center(
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 720,
                                      ),
                                      child: card,
                                    ),
                                  )
                                : card,
                          ),
                        );
                      },
                    ),
                  )
                else if (isDesktopGrid)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(horizontalPad, 6, horizontalPad, 24),
                    sliver: SliverGrid.builder(
                      key: const ValueKey('hills_desktop_grid'),
                      gridDelegate:
                          SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 16,
                        mainAxisSpacing: 16,
                        mainAxisExtent: desktopCardExtent,
                      ),
                      itemCount: items.length,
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
                            expandForGrid: true,
                            item: item,
                            routeEstimate: route,
                            liveLiftStatus:
                                viewModel.liveLiftStatusFor(item.hill.id),
                            hasOrigin: viewModel.origin != null,
                            onTap: () =>
                                context.push('/hills/${item.hill.id}'),
                            onTapCams: item.hill.category.isRealSnow
                                ? () => context
                                    .push('/hills/${item.hill.id}?tab=2')
                                : null,
                            onToggleFavourite: () =>
                                viewModel.toggleFavourite(item.hill.id),
                            onTapDriveTime: () =>
                                _openQuickTripSheet(context, item, route),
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
                            onTapCams: item.hill.category.isRealSnow
                                ? () =>
                                    context.push('/hills/${item.hill.id}?tab=2')
                                : null,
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
          );
        },
      ),
        );
      },
    );
  }

  void _showSortSheet(BuildContext context) {
    final options = const [
      (HillSortMode.incomingSnow, '72h Snow', 'Highest forecast snowfall first'),
      (HillSortMode.shortestDrive, 'Drive Time', 'Closest resorts from postcode'),
      (HillSortMode.lowestWind, 'Lowest Wind', 'Calmest mid-mountain gusts first'),
      (HillSortMode.openLifts, 'Open Lifts', 'Most spinning lifts first'),
      (HillSortMode.customOrder, 'Custom Order', 'Drag cards into your own order'),
    ];
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) {
        final colors = Theme.of(ctx).colorScheme;
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Sort Venues',
                  style: AppTheme.displayStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                    border: Border.all(
                      color: isDark
                          ? AppTheme.darkBorderSubtle
                          : AppTheme.lightBorderSubtle,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (var i = 0; i < options.length; i++) ...[
                        if (i > 0)
                          Divider(
                            height: 1,
                            thickness: 1,
                            color: isDark
                                ? AppTheme.darkBorderSubtle
                                : AppTheme.lightBorderSubtle,
                          ),
                        ListTile(
                          dense: true,
                          title: Text(
                            options[i].$2,
                            style: AppTheme.displayStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Text(
                            options[i].$3,
                            style: AppTheme.bodyStyle(
                              fontSize: 11.5,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          trailing: viewModel.sortMode == options[i].$1
                              ? Icon(
                                  Icons.check_rounded,
                                  size: 18,
                                  color: colors.primary,
                                )
                              : null,
                          onTap: () {
                            viewModel.setSortMode(options[i].$1);
                            Navigator.of(ctx).pop();
                          },
                        ),
                      ],
                    ],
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
    this.expandForGrid = false,
    required this.item,
    required this.routeEstimate,
    required this.liveLiftStatus,
    required this.hasOrigin,
    required this.onTap,
    this.onTapCams,
    required this.onToggleFavourite,
    required this.onTapDriveTime,
  });

  final bool showDragHint;
  final bool expandForGrid;
  final HillSummaryItem item;
  final RouteEstimate? routeEstimate;
  final ResortLiftStatus? liveLiftStatus;
  final bool hasOrigin;
  final VoidCallback onTap;
  final VoidCallback? onTapCams;
  final VoidCallback onToggleFavourite;
  final VoidCallback onTapDriveTime;

  static const Color _darkCyan = AppTheme.vividGlacialCyan;
  static const Color _lightTeal = AppTheme.deepGlacialCyan;

  @override
  Widget build(BuildContext context) {
    final hill = item.hill;
    final cov = item.coverage;
    final fc = item.forecast;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;

    final snow72 = fc?.consensus72hSnowCm ?? 0.0;
    final snow24 = fc?.consensus24hSnowCm ?? 0.0;
    final freezeM = fc?.currentFreezingLevelM;
    final baseTemp = fc?.baseCurrent.tempC;
    final summitTemp = fc?.summitCurrent.tempC;
    final slopesSnap = fc?.slopesCurrent;
    final slopesTemp = slopesSnap?.tempC;
    final slopesWind = slopesSnap?.gustMph ?? slopesSnap?.windMph;
    final slopesWindDir = slopesSnap?.windDirectionDeg;
    final lightState = fc?.currentSlopesLightState;
    final wmoCondition = fc?.currentSlopesCondition ?? WmoWeatherCondition.unknown;

    final agreementLabel = fc == null
        ? 'Forecast pending'
        : switch (fc.agreement72h) {
            SnowModelAgreement.agree => 'UKMO/ECMWF/GFS Agree',
            SnowModelAgreement.spread => 'UKMO/ECMWF/GFS Spread',
            SnowModelAgreement.trace => 'Light / Trace',
          };

    final accentColor = isDark ? _darkCyan : _lightTeal;
    final freshColor =
        isDark ? const Color(0xFF34E8B5) : AppTheme.emeraldSemantic(false);
    final titleColor = isDark ? AppTheme.darkPrimaryText : AppTheme.lightInkPrimary;
    final mutedColor =
        isDark ? AppTheme.darkMutedText : AppTheme.lightInkMuted;
    final telemetryColor =
        isDark ? AppTheme.darkPrimaryText : AppTheme.lightInkPrimary;
    final borderColor =
        isDark ? AppTheme.darkBorderSubtle : AppTheme.lightBorderSubtle;
    final textShadows = isDark
        ? const [Shadow(color: Colors.black87, blurRadius: 5)]
        : null;

    // Live lift & wind-hold pills
    final int openLifts = liveLiftStatus?.liftsOpen ?? cov.liftsOpen;
    final int totalLifts = liveLiftStatus?.liftsTotal ?? hill.totalLifts;
    final bool isWindHeld =
        cov.operationStatus == LiftOperationStatus.windHold ||
            (liveLiftStatus?.isWindHold ?? false) ||
            (liveLiftStatus?.status.toLowerCase().contains('hold') ?? false);
    final String? liftPillText = openLifts > 0
        ? '$openLifts/$totalLifts Lifts'
        : (isWindHeld ? 'Wind Hold' : null);
    final Color liftPillColor = openLifts > 0
        ? AppTheme.emeraldSemantic(isDark)
        : AppTheme.crimsonSemantic(isDark);

    // Live gate status pill (only when real snow & explicitly reported)
    final bool showGatePill = hill.category.isRealSnow &&
        cov.roadStatus != RoadGateStatus.unknown;
    final Color gatePillColor = switch (cov.roadStatus) {
      RoadGateStatus.open => AppTheme.emeraldSemantic(isDark),
      RoadGateStatus.caution => AppTheme.amberSemantic(isDark),
      RoadGateStatus.closed => AppTheme.crimsonSemantic(isDark),
      RoadGateStatus.unknown => AppTheme.neutralStatusColor(isDark),
    };

    // Exception-only snow gate footer link
    final bool showGateException = hill.category.isRealSnow &&
        (cov.roadStatus == RoadGateStatus.closed ||
            cov.roadStatus == RoadGateStatus.caution);

    final String? driveLabel = hasOrigin
        ? (routeEstimate != null
            ? '${routeEstimate!.formattedDuration} • ${routeEstimate!.distanceMiles} mi'
            : (item.assessment.distanceMiles != null
                ? '~${item.assessment.distanceMiles} mi'
                : null))
        : null;

    final String snow24Callout = snow24 >= 1.0
        ? '+${snow24.toStringAsFixed(1)} cm · 24h'
        : '';

    return TactilePressScale(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppTheme.cardRadius),
          boxShadow: AppTheme.cardShadows(isDark),
        ),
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
                color: isDark ? AppTheme.alpineSurface : AppTheme.glacialSurface,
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
                                  Color(0xB8080E14),
                                  Color(0x66080E14),
                                  Color(0xF2080E14),
                                ]
                              : const [
                                  Color(0xE8EFF4F6),
                                  Color(0xB5E7EEF1),
                                  Color(0xF5EFF4F6),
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
                        // Header: Logo + Title + Subtitle + Favourite Star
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
                                      fontSize: expandForGrid ? 19.5 : 18,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.45,
                                      color: titleColor,
                                    ).copyWith(shadows: textShadows),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${hill.region} • Slopes ${hill.slopesElevationM}m',
                                    style: AppTheme.bodyStyle(
                                      fontSize: expandForGrid ? 12 : 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: mutedColor,
                                    ).copyWith(shadows: textShadows),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (liftPillText != null || showGatePill) ...[
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        if (liftPillText != null)
                                          AlpinePillBadge(
                                            label: liftPillText,
                                            color: liftPillColor,
                                            showDot: true,
                                            compact: true,
                                          ),
                                        if (showGatePill)
                                          AlpinePillBadge(
                                            label: cov.roadStatus.label,
                                            color: gatePillColor,
                                            icon: Icons.traffic_outlined,
                                            compact: true,
                                          ),
                                      ],
                                    ),
                                  ],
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

                        // Breathing space over piste watermark
                        if (expandForGrid) ...[
                          const SizedBox(height: 10),
                          const Spacer(),
                        ] else
                          SizedBox(height: hill.pisteMapAsset != null ? 30 : 14),

                        // Bottom Telemetry Row: Left Snowfall + Right Summit Block
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    spacing: 6,
                                    runSpacing: 3,
                                    children: [
                                      Text(
                                        '${snow72.toStringAsFixed(1)} cm',
                                        style: AppTheme.telemetryStyle(
                                          fontSize: expandForGrid ? 28 : 24,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: -0.5,
                                          color: accentColor,
                                        ).copyWith(shadows: textShadows),
                                      ),
                                      Container(
                                        padding: EdgeInsets.symmetric(
                                          horizontal: expandForGrid ? 6.5 : 5.5,
                                          vertical: expandForGrid ? 2.5 : 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? AppTheme.abyssBg.withValues(alpha: 0.78)
                                              : _lightTeal.withValues(alpha: 0.88),
                                          borderRadius: BorderRadius.circular(5),
                                          border: Border.all(
                                            color: isDark
                                                ? accentColor.withValues(alpha: 0.65)
                                                : _lightTeal,
                                          ),
                                        ),
                                        child: Text(
                                          '72h fcst',
                                          style: AppTheme.telemetryStyle(
                                            fontSize: expandForGrid ? 10.5 : 10,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0,
                                            color: isDark ? accentColor : Colors.white,
                                          ),
                                        ),
                                      ),
                                      if (snow24Callout.isNotEmpty)
                                        Text(
                                          snow24Callout,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTheme.telemetryStyle(
                                            fontSize: expandForGrid ? 12.5 : 11.5,
                                            fontWeight: FontWeight.w800,
                                            color: freshColor,
                                          ).copyWith(shadows: textShadows),
                                        ),
                                    ],
                                  ),
                                  Text(
                                    agreementLabel,
                                    style: AppTheme.bodyStyle(
                                      fontSize: expandForGrid ? 11 : 10.5,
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
                                      StatusPill.iconForWmoCondition(
                                        wmoCondition,
                                      ),
                                      size: expandForGrid ? 15 : 14,
                                      color: telemetryColor,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${slopesTemp != null ? '${slopesTemp.round()}°C' : '--'} • ${WindDirectionHelper.formatInlineWind(slopesWind, slopesWindDir)}',
                                      maxLines: 1,
                                      style: AppTheme.telemetryStyle(
                                        fontSize: expandForGrid ? 14 : 12.5,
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
                                    fontSize: expandForGrid ? 12 : 11,
                                    fontWeight: FontWeight.w700,
                                    color: accentColor,
                                  ).copyWith(shadows: textShadows),
                                ),
                              ],
                            ),
                          ],
                        ),

                        // Compact 3-Zone Elevation Thermometer Strip
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? AppTheme.alpineSurfaceHigh.withValues(alpha: 0.85)
                                : AppTheme.glacialSurfaceHigh
                                    .withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(
                              AppTheme.controlRadius,
                            ),
                            border: Border.all(color: borderColor, width: 1),
                          ),
                          child: Row(
                            children: [
                              _ThermoCell(
                                label: 'Top',
                                tempC: summitTemp,
                                isDark: isDark,
                              ),
                              _ThermoDivider(color: borderColor),
                              Expanded(
                                child: Text(
                                  hill.category.isRealSnow && freezeM != null
                                      ? TripPlannerEngine.formatFreezingLevel(
                                          freezeM,
                                        )
                                      : 'Slopes ${slopesTemp != null ? '${slopesTemp.round()}°C' : '--'}',
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.telemetryStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              _ThermoDivider(color: borderColor),
                              _ThermoCell(
                                label: 'Base',
                                tempC: baseTemp,
                                isDark: isDark,
                                alignEnd: true,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),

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
                            if (onTapCams != null) ...[
                              const SizedBox(width: 10),
                              InkWell(
                                key: ValueKey('cams_shortcut_${hill.id}'),
                                borderRadius: BorderRadius.circular(
                                  AppTheme.controlRadius,
                                ),
                                onTap: onTapCams,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: (isDark
                                            ? AppTheme.alpineSurfaceHigh
                                            : AppTheme.glacialSurfaceHigh)
                                        .withValues(alpha: 0.9),
                                    borderRadius: BorderRadius.circular(
                                      AppTheme.controlRadius,
                                    ),
                                    border: Border.all(
                                      color: borderColor,
                                      width: 1,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.videocam_outlined,
                                        size: 13,
                                        color: accentColor,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Cams',
                                        style: AppTheme.displayStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                          color: accentColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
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
                            if (showGateException)
                              GestureDetector(
                                onTap: () => ExternalLauncher.openUrl(
                                  context,
                                  hill.roadAccess.trafficUrl,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 8),
                                  child: Text(
                                    '${cov.roadStatus.label} ›',
                                    style: AppTheme.bodyStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: cov.roadStatus ==
                                              RoadGateStatus.closed
                                          ? AppTheme.crimsonSemantic(isDark)
                                          : AppTheme.amberSemantic(isDark),
                                    ).copyWith(shadows: textShadows),
                                  ),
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
      ),
    );
  }
}

class _HighlandStrikeBriefCard extends StatelessWidget {
  const _HighlandStrikeBriefCard({
    required this.viewModel,
    required this.items,
  });

  final AppStateViewModel viewModel;
  final List<HillSummaryItem> items;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // 1. Best upcoming snow / condition window across the Big 5
    HillSummaryItem? topSnowItem;
    for (final item in items) {
      if (topSnowItem == null ||
          (item.forecast?.consensus72hSnowCm ?? 0.0) >
              (topSnowItem.forecast?.consensus72hSnowCm ?? 0.0)) {
        topSnowItem = item;
      }
    }
    final topSnowCm = topSnowItem?.forecast?.consensus72hSnowCm ?? 0.0;
    final bestOutlook = (topSnowItem != null && topSnowItem.forecast != null)
        ? SendItCalculator.bestDayOutlook(
            hill: topSnowItem.hill,
            forecast: topSnowItem.forecast!,
            coverage: topSnowItem.coverage,
            liveAssessment: topSnowItem.assessment,
          )
        : null;

    // 2. Dominant wind & freezing level across Big 5
    final gusts = <double>[];
    final dirs = <double>[];
    final freezes = <double>[];
    var totalOpenLifts = 0;
    var totalLifts = 0;
    var windHoldCount = 0;

    for (final item in items) {
      final fc = item.forecast;
      final slopes = fc?.slopesCurrent;
      final g = slopes?.gustMph ?? slopes?.windMph;
      if (g != null) gusts.add(g);
      if (slopes?.windDirectionDeg != null) dirs.add(slopes!.windDirectionDeg!);
      if (fc?.currentFreezingLevelM != null) {
        freezes.add(fc!.currentFreezingLevelM!);
      }
      final live = viewModel.liveLiftStatusFor(item.hill.id);
      totalOpenLifts += live?.liftsOpen ?? item.coverage.liftsOpen;
      totalLifts += live?.liftsTotal ?? item.hill.totalLifts;
      final held = item.coverage.operationStatus == LiftOperationStatus.windHold ||
          (live?.isWindHold ?? false) ||
          (live?.status.toLowerCase().contains('hold') ?? false);
      if (held) windHoldCount++;
    }

    gusts.sort();
    freezes.sort();
    final medianGust = gusts.isNotEmpty ? gusts[gusts.length ~/ 2] : null;
    final medianDir = dirs.isNotEmpty ? dirs[dirs.length ~/ 2] : null;
    final medianFreeze =
        freezes.isNotEmpty ? freezes[freezes.length ~/ 2] : null;

    final strikeText = topSnowItem == null
        ? 'Fetching Highland snow telemetry…'
        : (topSnowCm >= 1.0
            ? '${topSnowItem.hill.name}: ${topSnowCm.toStringAsFixed(1)} cm 72h'
                '${bestOutlook != null ? ' • Best ${bestOutlook.dayLabel}' : ''}'
            : 'Dry / light flurries (${topSnowItem.hill.name} ${topSnowCm.toStringAsFixed(1)} cm 72h)'
                '${bestOutlook != null ? ' • Best ${bestOutlook.dayLabel}' : ''}');

    return AtmosphericGlassCard(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.explore_outlined,
                size: 14,
                color: colors.primary,
              ),
              const SizedBox(width: 6),
              Text(
                'HIGHLAND STRIKE BRIEF',
                style: AppTheme.telemetryStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.7,
                  color: colors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            strikeText,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.displayStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              AlpinePillBadge(
                label:
                    'Wind ${WindDirectionHelper.formatInlineWind(medianGust, medianDir)}',
                color: (medianGust ?? 0) >= 35
                    ? AppTheme.amberSemantic(isDark)
                    : AppTheme.neutralStatusColor(isDark),
                icon: Icons.air_rounded,
                compact: true,
              ),
              AlpinePillBadge(
                label: TripPlannerEngine.formatFreezingLevel(medianFreeze),
                color: AppTheme.heavySnowColor(isDark),
                icon: Icons.ac_unit_rounded,
                compact: true,
              ),
              AlpinePillBadge(
                label: '$totalOpenLifts/$totalLifts Lifts',
                color: totalOpenLifts > 0
                    ? AppTheme.emeraldSemantic(isDark)
                    : AppTheme.neutralStatusColor(isDark),
                showDot: true,
                compact: true,
              ),
              if (windHoldCount > 0)
                AlpinePillBadge(
                  label: '$windHoldCount Wind Hold',
                  color: AppTheme.crimsonSemantic(isDark),
                  showDot: true,
                  compact: true,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ThermoCell extends StatelessWidget {
  const _ThermoCell({
    required this.label,
    required this.tempC,
    required this.isDark,
    this.alignEnd = false,
  });

  final String label;
  final double? tempC;
  final bool isDark;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dotColor = tempC == null
        ? AppTheme.neutralStatusColor(isDark)
        : (tempC! <= 0.0
            ? AppTheme.heavySnowColor(isDark)
            : AppTheme.amberSemantic(isDark));
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment:
          alignEnd ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          '$label ${tempC != null ? '${tempC!.round()}°C' : '--'}',
          style: AppTheme.telemetryStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: colors.onSurface,
          ),
        ),
      ],
    );
  }
}

class _ThermoDivider extends StatelessWidget {
  const _ThermoDivider({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 12,
      margin: const EdgeInsets.symmetric(horizontal: 8),
      color: color,
    );
  }
}

class _SquareIconButton extends StatelessWidget {
  const _SquareIconButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.showActiveDot = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onTap;
  final bool showActiveDot;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppTheme.alpineSurfaceHigh : AppTheme.glacialSurfaceHigh;
    final border =
        isDark ? AppTheme.darkBorderSubtle : AppTheme.lightBorderSubtle;

    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(AppTheme.controlRadius),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.controlRadius),
          onTap: onTap,
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppTheme.controlRadius),
              border: Border.all(color: border, width: 1),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  icon,
                  size: 17,
                  color: onTap == null
                      ? colors.onSurfaceVariant.withValues(alpha: 0.45)
                      : colors.onSurface,
                ),
                if (showActiveDot)
                  Positioned(
                    top: 5,
                    right: 5,
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: colors.primary,
                      ),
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
