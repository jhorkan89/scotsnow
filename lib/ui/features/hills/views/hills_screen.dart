import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/domain/use_cases/send_it_calculator.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/utils/external_launcher.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/postcode_picker_sheet.dart';
import 'package:scotsnow/ui/core/widgets/resort_logo_avatar.dart';
import 'package:scotsnow/ui/core/widgets/status_badges.dart';
import 'package:scotsnow/ui/features/hills/widgets/alpine_card_backdrop.dart';

enum _HillsUtilityAction {
  saveOfflinePack,
  pinWidget,
}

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
        final colors = Theme.of(context).colorScheme;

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
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: ActionChip(
                  avatar: const Icon(Icons.location_on_outlined, size: 15),
                  label: Text(
                    viewModel.originLabel,
                    style: const TextStyle(fontSize: 12),
                  ),
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Origin UK postcode',
                  onPressed: () => showPostcodePickerSheet(context, viewModel),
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
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                viewModel.isFromCache
                                    ? 'Cached • $timeLabel'
                                    : 'Weather Live • $timeLabel',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: viewModel.isFromCache
                                      ? AppTheme.amberWarn
                                      : colors.onSurfaceVariant,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (viewModel.isLoading ||
                                viewModel.isDownloadingPack)
                              const Padding(
                                padding: EdgeInsets.only(right: 6),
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
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.surface,
                                  borderRadius: BorderRadius.circular(8),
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
                                    const SizedBox(width: 4),
                                    Text(
                                      viewModel.sortMode.label,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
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
                        if (viewModel.errorMessage != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4, bottom: 2),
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
                                  showCheckmark: false,
                                  label: Text(
                                    mode.label,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w600,
                                      color: selected
                                          ? colors.onPrimary
                                          : colors.onSurface,
                                    ),
                                  ),
                                  onSelected: (_) =>
                                      viewModel.setFilterMode(mode),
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
    final backdropTint = _backdropTint(item);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: AlpineCardBackdrop(
        seedKey: hill.id,
        tintColor: backdropTint,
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
                  ResortLogoAvatar(hill: hill, size: 34),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hill.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${hill.baseElevationM}m–${hill.summitElevationM}m',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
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
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: 6),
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
      ),
    );
  }

  static Color _backdropTint(HillSummaryItem item) {
    final windRisk = item.assessment.windRisk;
    final snow72 = item.forecast?.consensus72hSnowCm ?? 0.0;
    if (windRisk == WindHoldRisk.high) {
      return const Color(0xFFF0B35A);
    }
    if (snow72 >= 5.0) {
      return AppTheme.iceCyan;
    }
    if (windRisk == WindHoldRisk.moderate) {
      return const Color(0xFFF0B35A);
    }
    return const Color(0xFFA8C4D0);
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
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: colors.onSurfaceVariant,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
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
