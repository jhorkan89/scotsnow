import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/repositories/hills_repository.dart';
import '../ui/core/theme/app_theme.dart';
import '../ui/core/view_models/app_state_view_model.dart';
import '../ui/core/widgets/atmospheric_glass.dart';
import '../ui/core/widgets/qa_simulation_banner.dart';
import '../ui/features/about/views/about_screen.dart';
import '../ui/features/hills/views/hill_detail_screen.dart';
import '../ui/features/hills/views/hills_screen.dart';
import '../ui/features/news/views/news_screen.dart';
import '../ui/features/onboarding/views/postcode_onboarding_screen.dart';
import '../ui/features/radar/views/radar_screen.dart';
import '../ui/features/snow_tracker/views/snow_tracker_screen.dart';

/// Declarative GoRouter configuration with a 4-tab persistent navigation shell.
GoRouter createAppRouter({
  required AppStateViewModel appState,
  required RadarRepository radarRepository,
}) {
  return GoRouter(
    initialLocation: appState.shouldShowOnboarding ? '/onboarding' : '/hills',
    refreshListenable: appState,
    redirect: (context, state) {
      final needsOnboarding = appState.shouldShowOnboarding;
      final atOnboarding = state.matchedLocation == '/onboarding';
      if (needsOnboarding && !atOnboarding) {
        return '/onboarding';
      }
      if (!needsOnboarding && atOnboarding) {
        return '/hills';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/onboarding',
        builder: (context, state) =>
            PostcodeOnboardingScreen(viewModel: appState),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return _ScotSnowShell(
            navigationShell: navigationShell,
            viewModel: appState,
          );
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/hills',
                builder: (context, state) => HillsScreen(viewModel: appState),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/snow',
                builder: (context, state) =>
                    SnowTrackerScreen(viewModel: appState),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/radar',
                builder: (context, state) => RadarScreen(
                  viewModel: appState,
                  radarRepository: radarRepository,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/news',
                builder: (context, state) => NewsScreen(viewModel: appState),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/hills/:id',
        builder: (context, state) => HillDetailScreen(
          hillId: state.pathParameters['id']!,
          viewModel: appState,
        ),
      ),
      GoRoute(
        path: '/about',
        builder: (context, state) => AboutScreen(viewModel: appState),
      ),
    ],
  );
}

class _DockTabSpec {
  const _DockTabSpec({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

class _ScotSnowShell extends StatelessWidget {
  const _ScotSnowShell({
    required this.navigationShell,
    required this.viewModel,
  });

  final StatefulNavigationShell navigationShell;
  final AppStateViewModel viewModel;

  static const List<_DockTabSpec> _tabs = [
    _DockTabSpec(
      label: 'Hills',
      icon: Icons.landscape_outlined,
      selectedIcon: Icons.landscape,
    ),
    _DockTabSpec(
      label: 'Snow Tracker',
      icon: Icons.ac_unit_outlined,
      selectedIcon: Icons.ac_unit,
    ),
    _DockTabSpec(
      label: 'Radar',
      icon: Icons.radar_outlined,
      selectedIcon: Icons.radar,
    ),
    _DockTabSpec(
      label: 'News',
      icon: Icons.newspaper_outlined,
      selectedIcon: Icons.newspaper,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        return Scaffold(
          extendBody: true,
          body: Column(
            children: [
              QaSimulationBanner(
                viewModel: viewModel,
                includeTopSafeArea: true,
              ),
              Expanded(
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: viewModel.isSimulating,
                  child: navigationShell,
                ),
              ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: FrostedGlassBar(
                borderRadius: 26,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                child: Row(
                  children: List.generate(_tabs.length, (index) {
                    final tab = _tabs[index];
                    final selected = navigationShell.currentIndex == index;
                    final activeColor = colors.primary;
                    final idleColor = colors.onSurfaceVariant;

                    return Expanded(
                      child: Semantics(
                        selected: selected,
                        button: true,
                        label: tab.label,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () {
                            navigationShell.goBranch(
                              index,
                              initialLocation:
                                  index == navigationShell.currentIndex,
                            );
                          },
                          child: AnimatedContainer(
                            duration: AppTheme.motionBase,
                            curve: AppTheme.motionCurve,
                            padding: const EdgeInsets.symmetric(
                              vertical: 8,
                              horizontal: 4,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(20),
                              color: selected
                                  ? activeColor.withValues(
                                      alpha: isDark ? 0.18 : 0.14,
                                    )
                                  : Colors.transparent,
                              border: Border.all(
                                color: selected
                                    ? activeColor.withValues(alpha: 0.36)
                                    : Colors.transparent,
                                width: 1,
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AnimatedScale(
                                  scale: selected ? 1.08 : 1.0,
                                  duration: AppTheme.motionFast,
                                  curve: AppTheme.motionCurve,
                                  child: Icon(
                                    selected ? tab.selectedIcon : tab.icon,
                                    size: 21,
                                    color: selected ? activeColor : idleColor,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  tab.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.bodyStyle(
                                    fontSize: 11,
                                    fontWeight: selected
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                    color: selected ? activeColor : idleColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
