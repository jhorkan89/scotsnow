import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final verdictColor = StatusPill.forVerdict(item.assessment.verdictLabel);
    final liftColor = StatusPill.forLiftStatus(cov.operationStatus);
    final windColor = StatusPill.forWindRisk(item.assessment.windRisk);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  ResortLogoAvatar(hill: hill, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      hill.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      item.isFavourite ? Icons.star : Icons.star_border,
                      color: item.isFavourite
                          ? AppTheme.amberWarn
                          : colors.onSurfaceVariant,
                    ),
                    onPressed: onToggleFavourite,
                    tooltip: 'Favourite hill',
                  ),
                ],
              ),
              const SizedBox(height: 10),
              StatusPill(
                label: item.assessment.verdictLabel,
                color: verdictColor,
                icon: Icons.bolt,
              ),
              const SizedBox(height: 14),
              if (fc != null)
                Row(
                  children: [
                    _MetricTile(
                      label: 'Base Temp',
                      value: fc.baseCurrent.tempC != null
                          ? '${fc.baseCurrent.tempC!.round()}°C'
                          : '--',
                    ),
                    _MetricTile(
                      label: '72h Snow',
                      value:
                          '${fc.consensus72hSnowCm.toStringAsFixed(1)} cm',
                      valueColor: fc.consensus72hSnowCm >= 5
                          ? colors.primary
                          : null,
                    ),
                    _MetricTile(
                      label: 'Wind',
                      value: fc.summitCurrent.gustMph != null
                          ? '${fc.summitCurrent.gustMph!.round()} mph'
                          : '--',
                      valueColor: windColor,
                    ),
                  ],
                )
              else
                Text(
                  'Weather data pending — pull to refresh when online.',
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              const Divider(height: 20),
              Row(
                children: [
                  Expanded(
                    child: cov.hasLiveLiftData
                        ? Text(
                            '${cov.operationStatus.label} (${cov.liftsOpen}/${cov.liftsTotal} lifts)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: liftColor,
                            ),
                            overflow: TextOverflow.ellipsis,
                          )
                        : Align(
                            alignment: Alignment.centerLeft,
                            child: GestureDetector(
                              onTap: () => ExternalLauncher.openUrl(
                                context,
                                hill.snowReportUrl,
                              ),
                              child: Text(
                                'Lifts: Check Live Report ↗',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: liftColor,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                  ),
                  if (hill.category.isRealSnow) ...[
                    const SizedBox(width: 12),
                    Row(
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
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: StatusPill.forRoadStatus(cov.roadStatus),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: colors.onSurfaceVariant,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: valueColor ?? colors.onSurface,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
