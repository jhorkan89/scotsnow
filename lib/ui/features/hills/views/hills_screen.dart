import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/domain/models/hill_coverage.dart';
import 'package:scotsnow/domain/models/hill_forecast.dart';
import 'package:scotsnow/domain/use_cases/send_it_calculator.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/utils/external_launcher.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/resort_logo_avatar.dart';
import 'package:scotsnow/ui/core/widgets/status_badges.dart';

/// Tab 1: 6:30 AM Hills Dashboard comparing all 14 Scottish & Northern hills.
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
        final timeLabel = updated != null
            ? DateFormat('HH:mm').format(updated)
            : '--:--';
        final packSavedAt = viewModel.offlinePackSavedAt;

        return Scaffold(
          appBar: AppBar(
            title: const Row(
              children: [
                Icon(Icons.downhill_skiing, color: AppTheme.iceCyan),
                SizedBox(width: 8),
                Text(
                  'ScotSnow',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            actions: [
              PopupMenuButton<HomeHub>(
                tooltip: 'Drive distance origin',
                onSelected: viewModel.setHomeHub,
                itemBuilder: (context) => HomeHub.presets
                    .map(
                      (hub) => PopupMenuItem(
                        value: hub,
                        child: Text('From ${hub.name}'),
                      ),
                    )
                    .toList(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Chip(
                    avatar: const Icon(Icons.directions_car, size: 16),
                    label: Text(
                      viewModel.homeHub.name,
                      style: const TextStyle(fontSize: 12),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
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
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            StatusPill(
                              label: viewModel.isFromCache
                                  ? 'Cached • $timeLabel'
                                  : 'Weather Live • $timeLabel',
                              color: viewModel.isFromCache
                                  ? AppTheme.amberWarn
                                  : AppTheme.emeraldOpen,
                              icon: viewModel.isFromCache
                                  ? Icons.offline_bolt
                                  : Icons.cloud_done,
                            ),
                            const SizedBox(width: 8),
                            if (viewModel.isLoading ||
                                viewModel.isDownloadingPack)
                              const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            const Spacer(),
                            TextButton.icon(
                              onPressed: viewModel.isLoading
                                  ? null
                                  : () => viewModel.refresh(forceRefresh: true),
                              icon: const Icon(Icons.refresh, size: 16),
                              label: const Text('Refresh'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              ActionChip(
                                avatar: Icon(
                                  packSavedAt != null
                                      ? Icons.offline_pin
                                      : Icons.download_for_offline_outlined,
                                  size: 16,
                                  color: packSavedAt != null
                                      ? AppTheme.emeraldOpen
                                      : AppTheme.iceCyan,
                                ),
                                label: Text(
                                  viewModel.isDownloadingPack
                                      ? 'Saving Offline Pack...'
                                      : (packSavedAt != null
                                          ? 'Offline Ready • ${DateFormat('HH:mm').format(packSavedAt)}'
                                          : 'Save Offline Pack'),
                                  style: const TextStyle(fontSize: 12),
                                ),
                                onPressed: viewModel.isDownloadingPack
                                    ? null
                                    : () async {
                                        final res =
                                            await viewModel.downloadOfflinePack();
                                        if (!context.mounted) return;
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              res.success
                                                  ? 'Offline pack saved (${res.tileCount} map tiles + 7-day forecasts).'
                                                  : 'Could not reach network — existing cache retained.',
                                            ),
                                          ),
                                        );
                                      },
                              ),
                              const SizedBox(width: 8),
                              ActionChip(
                                avatar: const Icon(
                                  Icons.widgets_outlined,
                                  size: 16,
                                  color: AppTheme.powderViolet,
                                ),
                                label: const Text(
                                  'Pin 6:30 AM Widget',
                                  style: TextStyle(fontSize: 12),
                                ),
                                onPressed: () async {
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
                                },
                              ),
                            ],
                          ),
                        ),
                        if (viewModel.errorMessage != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6, bottom: 4),
                            child: Text(
                              viewModel.errorMessage!,
                              style: const TextStyle(
                                color: AppTheme.amberWarn,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        const SizedBox(height: 6),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: HillFilterMode.values.map((mode) {
                              final selected = viewModel.filterMode == mode;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: FilterChip(
                                  selected: selected,
                                  label: Text(mode.label),
                                  onSelected: (_) =>
                                      viewModel.setFilterMode(mode),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              const Text(
                                'Sort: ',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              ...HillSortMode.values.map((sort) {
                                final selected = viewModel.sortMode == sort;
                                return Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: ChoiceChip(
                                    selected: selected,
                                    label: Text(
                                      sort.label,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    visualDensity: VisualDensity.compact,
                                    onSelected: (_) =>
                                        viewModel.setSortMode(sort),
                                  ),
                                );
                              }),
                            ],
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
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    sliver: SliverList.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return _HillComparisonCard(
                          item: item,
                          onTap: () => context.push('/hills/${item.hill.id}'),
                          onToggleFavourite: () =>
                              viewModel.toggleFavourite(item.hill.id),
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

class _HillComparisonCard extends StatelessWidget {
  const _HillComparisonCard({
    required this.item,
    required this.onTap,
    required this.onToggleFavourite,
  });

  final HillSummaryItem item;
  final VoidCallback onTap;
  final VoidCallback onToggleFavourite;

  @override
  Widget build(BuildContext context) {
    final hill = item.hill;
    final cov = item.coverage;
    final fc = item.forecast;
    final verdictColor = StatusPill.forVerdict(item.assessment.verdictLabel);
    final liftColor = StatusPill.forLiftStatus(cov.operationStatus);
    final windColor = StatusPill.forWindRisk(item.assessment.windRisk);
    final secondaryBadge = _pickSecondaryBadge(item);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  ResortLogoAvatar(hill: hill, size: 42),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Builder(
                          builder: (context) {
                            final outlook = SendItCalculator.bestDayOutlook(
                              hill: hill,
                              forecast: fc,
                              coverage: item.coverage,
                              liveAssessment: item.assessment,
                            );
                            final bestSuffix = outlook != null
                                ? ' • Best: ${outlook.dayLabel}'
                                : '';
                            return Text(
                              '${hill.category.label} • ${hill.region} • ${item.assessment.distanceMiles} mi$bestSuffix',
                              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withValues(alpha: 0.65),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 2),
                        Text(
                          hill.name,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      item.isFavourite ? Icons.star : Icons.star_border,
                      color: item.isFavourite
                          ? AppTheme.amberWarn
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    onPressed: onToggleFavourite,
                    tooltip: 'Favourite hill',
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  StatusPill(
                    label: item.assessment.verdictLabel,
                    color: verdictColor,
                    icon: Icons.bolt,
                  ),
                  if (cov.hasLiveLiftData)
                    StatusPill(
                      label:
                          '${cov.operationStatus.label} (${cov.liftsOpen}/${cov.liftsTotal} lifts)',
                      color: liftColor,
                    )
                  else
                    GestureDetector(
                      onTap: () =>
                          ExternalLauncher.openUrl(context, hill.snowReportUrl),
                      child: StatusPill(
                        label: 'Lifts: Check Live Report ↗',
                        color: liftColor,
                      ),
                    ),
                  if (hill.category.isRealSnow)
                    StatusPill(
                      label: cov.roadStatus.label,
                      color: StatusPill.forRoadStatus(cov.roadStatus),
                      icon: Icons.add_road,
                    ),
                  if (secondaryBadge != null)
                    StatusPill(
                      label: secondaryBadge.$1,
                      color: secondaryBadge.$2,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (fc != null)
                Builder(
                  builder: (context) {
                    final baseTemp = fc.baseCurrent.tempC;
                    final baseWind = fc.baseCurrent.windMph;
                    final summitTemp = fc.summitCurrent.tempC;
                    final summitGust = fc.summitCurrent.gustMph;
                    final freezeM = fc.currentFreezingLevelM;
                    return Row(
                      children: [
                        _MetricTile(
                          label: 'Base ${hill.baseElevationM}m',
                          value: baseTemp != null ? '${baseTemp.round()}°C' : '--',
                          sub: baseWind != null
                              ? '${baseWind.round()} mph'
                              : '-- mph',
                        ),
                        _MetricTile(
                          label: 'Summit ${hill.summitElevationM}m',
                          value: summitTemp != null
                              ? '${summitTemp.round()}°C'
                              : '--',
                          sub: summitGust != null
                              ? 'Gust ${summitGust.round()} mph'
                              : 'Gust --',
                          subColor: windColor,
                        ),
                        _MetricTile(
                          label: 'Freeze Lvl',
                          value: freezeM != null ? '${freezeM.round()}m' : '--',
                          sub: freezeM == null
                              ? 'Telemetry N/A'
                              : freezeM <= hill.baseElevationM
                                  ? 'Below base'
                                  : (freezeM <= hill.summitElevationM
                                      ? 'Mid-hill'
                                      : 'Above top'),
                        ),
                    _MetricTile(
                      label: '72h Snow',
                      value: '${fc.consensus72hSnowCm.toStringAsFixed(1)}cm',
                      valueColor: fc.consensus72hSnowCm >= 5
                          ? AppTheme.iceCyan
                          : null,
                      sub: fc.modelsAgreeOnDump ? 'Models agree' : '3-model avg',
                    ),
                  ],
                );
              },
            )
              else
                const Text(
                  'Weather data pending — pull to refresh when online.',
                  style: TextStyle(fontSize: 12),
                ),
            ],
          ),
        ),
      ),
    );
  }

  static (String, Color)? _pickSecondaryBadge(HillSummaryItem item) {
    const roadDuplicates = {
      'Verify Road Gate',
      'Verify Gate',
      'Road Caution',
      'Road Shut',
    };
    final isSeedUnverified = item.coverage.isSeedData &&
        item.coverage.operationStatus == LiftOperationStatus.unverified;

    final candidates = item.assessment.badges.where((b) {
      if (item.hill.category.isRealSnow && roadDuplicates.contains(b)) {
        return false;
      }
      if (isSeedUnverified && b == 'Report Down') {
        return false;
      }
      return true;
    }).toList();

    final fc = item.forecast;
    if (item.hill.category.isRealSnow &&
        fc != null &&
        fc.isPrecipitationForecast &&
        fc.snowLineForHill(item.hill).band == SnowLineBand.rainToSummit &&
        !candidates.contains('Rain to Summit')) {
      candidates.add('Rain to Summit');
    }

    if (candidates.isEmpty) return null;

    const priorityColors = <(String, Color)>[
      ('LOWER LIFTS POSSIBLE', AppTheme.iceCyan),
      ('Lifts Running / Road Shut', AppTheme.amberWarn),
      ('Lift Hold Active', AppTheme.amberWarn),
      ('Rain to Summit', AppTheme.crimsonAlert),
      ('Wind Telemetry Missing', Color(0xFF64748B)),
      ('High Wind Advisory', AppTheme.crimsonAlert),
      ('High Wind', AppTheme.crimsonAlert),
      ('Dump Incoming', AppTheme.iceCyan),
      ('Incoming Snow', AppTheme.iceCyan),
      ('Gusty — Surface Tows', AppTheme.amberWarn),
      ('Gusty', AppTheme.amberWarn),
      ('Check Club FB', AppTheme.powderViolet),
      ("Awaiting Today's Report", AppTheme.powderViolet),
      ('Pre-Open', AppTheme.powderViolet),
      ('Check Reopen', AppTheme.powderViolet),
    ];

    for (final entry in priorityColors) {
      if (candidates.contains(entry.$1)) {
        return entry;
      }
    }
    return (candidates.first, const Color(0xFF64748B));
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.sub,
    this.valueColor,
    this.subColor,
  });

  final String label;
  final String value;
  final String sub;
  final Color? valueColor;
  final Color? subColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.6),
            ),
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: valueColor,
            ),
          ),
          Text(
            sub,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: subColor ??
                  Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.7),
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
