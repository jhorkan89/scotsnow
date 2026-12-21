import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../data/repositories/hills_repository.dart';
import '../ui/core/view_models/app_state_view_model.dart';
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

class _ScotSnowShell extends StatelessWidget {
  const _ScotSnowShell({
    required this.navigationShell,
    required this.viewModel,
  });

  final StatefulNavigationShell navigationShell;
  final AppStateViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        return Scaffold(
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
          bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: (index) {
          navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          );
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.landscape_outlined),
            selectedIcon: Icon(Icons.landscape),
            label: 'Hills',
          ),
          NavigationDestination(
            icon: Icon(Icons.ac_unit_outlined),
            selectedIcon: Icon(Icons.ac_unit),
            label: 'Snow Tracker',
          ),
          NavigationDestination(
            icon: Icon(Icons.radar_outlined),
            selectedIcon: Icon(Icons.radar),
            label: 'Radar',
          ),
            NavigationDestination(
              icon: Icon(Icons.newspaper_outlined),
              selectedIcon: Icon(Icons.newspaper),
              label: 'News',
            ),
          ],
        ),
      );
    },
  );
}
}
