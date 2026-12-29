import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/trail_models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/view_models/app_state_view_model.dart';
import '../../../core/widgets/instrument_panel.dart';
import '../../../core/widgets/scotsnow_drawer.dart';
import '../view_models/trails_view_model.dart';
import '../widgets/trail_chrome.dart';
import '../widgets/trail_gpx_import_sheet.dart';
import '../widgets/trail_poster_card.dart';
import '../widgets/trail_theme.dart';

/// Tab 1 in Trails Mode: "What's this route like right now?"
class TrailsScreen extends StatelessWidget {
  const TrailsScreen({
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
        final routes = trailsViewModel.filteredRoutes;
        final colors = Theme.of(context).colorScheme;

        return Scaffold(
          drawer: ScotSnowDrawer(viewModel: appState),
          appBar: TrailsAppBar(
            sosTrailName: trailsViewModel.activeSosTrailName,
            sosFallbackPoint: trailsViewModel.activeSosTrailPoint,
            extraActions: [
              IconButton(
                tooltip: 'Refresh trail weather',
                onPressed: trailsViewModel.isLoadingOverview
                    ? null
                    : () => trailsViewModel.refreshOverview(forceRefresh: true),
                icon: trailsViewModel.isLoadingOverview
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          body: LayoutBuilder(
            builder: (context, constraints) {
              final isDesktop = constraints.maxWidth >= 900.0;
              final horizontalPad = isDesktop ? 20.0 : 16.0;

              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1200),
                  child: RefreshIndicator(
                    onRefresh: () =>
                        trailsViewModel.refreshOverview(forceRefresh: true),
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              horizontalPad,
                              6,
                              horizontalPad,
                              12,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (trailsViewModel.errorMessage != null)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Text(
                                      trailsViewModel.errorMessage!,
                                      style: AppTheme.bodyStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: TrailColors.amberWarn,
                                      ),
                                    ),
                                  ),
                                Row(
                                  children: [
                                    Expanded(
                                      child:
                                          InstrumentSegmentedBar<TrailCategory>(
                                        dense: true,
                                        segments: TrailCategory.values
                                            .map(
                                              (c) => InstrumentSegment(
                                                value: c,
                                                label: c.label,
                                              ),
                                            )
                                            .toList(),
                                        selected:
                                            trailsViewModel.filterCategory,
                                        onSelected:
                                            trailsViewModel.setFilterCategory,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    OutlinedButton.icon(
                                      key: const ValueKey('trails_import_gpx_btn'),
                                      onPressed: () => showTrailGpxImportSheet(
                                        context,
                                        trailsViewModel: trailsViewModel,
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 10,
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.upload_file_rounded,
                                        size: 16,
                                      ),
                                      label: const Text('Import .gpx'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (routes.isEmpty)
                          SliverFillRemaining(
                            hasScrollBody: false,
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.route_rounded,
                                    size: 40,
                                    color: colors.onSurfaceVariant,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    'No custom GPX routes yet',
                                    style: AppTheme.displayStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Import any OS Maps, Walkhighlands, or Komoot .gpx file to inspect clag, bog factor, and multi-day stages.',
                                    textAlign: TextAlign.center,
                                    style: AppTheme.bodyStyle(
                                      fontSize: 13,
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  FilledButton.icon(
                                    onPressed: () => showTrailGpxImportSheet(
                                      context,
                                      trailsViewModel: trailsViewModel,
                                    ),
                                    icon: const Icon(
                                      Icons.upload_file_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Import .gpx'),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else if (isDesktop)
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(
                              horizontalPad,
                              0,
                              horizontalPad,
                              24,
                            ),
                            sliver: SliverGrid.builder(
                              key: const ValueKey('trails_desktop_grid'),
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                crossAxisSpacing: 16,
                                mainAxisSpacing: 16,
                                mainAxisExtent: 238,
                              ),
                              itemCount: routes.length,
                              itemBuilder: (context, index) {
                                final route = routes[index];
                                return TrailPosterCard(
                                  route: route,
                                  points: trailsViewModel.trackFor(route.id),
                                  briefing:
                                      trailsViewModel.briefingFor(route.id),
                                  onTap: () =>
                                      context.push('/trails/${route.id}'),
                                  onDeleteCustom: route.isCustomGpx
                                      ? () => trailsViewModel
                                          .deleteImportedRoute(route.id)
                                      : null,
                                );
                              },
                            ),
                          )
                        else
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(
                              horizontalPad,
                              0,
                              horizontalPad,
                              24,
                            ),
                            sliver: SliverList.separated(
                              itemCount: routes.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 12),
                              itemBuilder: (context, index) {
                                final route = routes[index];
                                return TrailPosterCard(
                                  route: route,
                                  points: trailsViewModel.trackFor(route.id),
                                  briefing:
                                      trailsViewModel.briefingFor(route.id),
                                  onTap: () =>
                                      context.push('/trails/${route.id}'),
                                  onDeleteCustom: route.isCustomGpx
                                      ? () => trailsViewModel
                                          .deleteImportedRoute(route.id)
                                      : null,
                                );
                              },
                            ),
                          ),
                      ],
                    ),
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
