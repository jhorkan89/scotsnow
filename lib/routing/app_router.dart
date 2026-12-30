import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/core/theme/app_theme.dart';
import '../ui/core/view_models/app_state_view_model.dart';
import '../ui/core/widgets/qa_simulation_banner.dart';
import '../ui/features/about/views/about_screen.dart';
import '../ui/features/hills/views/hill_detail_screen.dart';
import '../ui/features/hills/views/hills_screen.dart';
import '../ui/features/onboarding/views/postcode_onboarding_screen.dart';
import '../ui/features/snow_tracker/views/snow_tracker_screen.dart';
import '../ui/features/trails/view_models/trails_view_model.dart';
import '../ui/features/trails/views/trail_map_pois_screen.dart';
import '../ui/features/trails/views/trail_trip_planner_screen.dart';
import '../ui/features/trails/views/trails_screen.dart';
import '../ui/features/trip_planner/views/trip_planner_screen.dart';

/// Declarative GoRouter configuration with a 3-tab persistent navigation shell.
/// Users land straight in the app without a blocking postcode prompt on launch;
/// `/onboarding` is only entered via explicit QA First-Time Setup testing.
GoRouter createAppRouter({
  required AppStateViewModel appState,
  TrailsViewModel? trailsViewModel,
}) {
  final effectiveTrailsVm = trailsViewModel ??
      TrailsViewModel(preferencesService: appState.preferencesService);
  return GoRouter(
    initialLocation: appState.isTrailsMode ? '/trails' : '/hills',
    refreshListenable: appState,
    redirect: (context, state) {
      final qaOnboarding = appState.qaForceFirstTimeSetup;
      final atOnboarding = state.matchedLocation == '/onboarding';
      if (qaOnboarding && !atOnboarding) {
        return '/onboarding';
      }
      if (!qaOnboarding && atOnboarding) {
        return appState.isTrailsMode ? '/trails' : '/hills';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/onboarding',
        builder: (context, state) =>
            PostcodeOnboardingScreen(viewModel: appState),
      ),
      GoRoute(
        path: '/hills',
        builder: (context, state) {
          final tabParam = int.tryParse(state.uri.queryParameters['tab'] ?? '');
          return _ScotSnowShell(
            viewModel: appState,
            trailsViewModel: effectiveTrailsVm,
            initialTab: (tabParam != null && tabParam >= 0 && tabParam <= 2)
                ? tabParam
                : 0,
          );
        },
      ),
      GoRoute(
        path: '/snow',
        redirect: (_, _) => '/hills?tab=1',
      ),
      GoRoute(
        path: '/trip-planner',
        redirect: (_, _) => '/hills?tab=2',
      ),
      GoRoute(
        path: '/hills/:id',
        builder: (context, state) {
          final tabParam =
              int.tryParse(state.uri.queryParameters['tab'] ?? '') ?? 0;
          return HillDetailScreen(
            hillId: state.pathParameters['id']!,
            viewModel: appState,
            initialTab: tabParam,
          );
        },
      ),
      GoRoute(
        path: '/trails',
        builder: (context, state) => _ScotSnowShell(
          viewModel: appState,
          trailsViewModel: effectiveTrailsVm,
          initialTab: 0,
        ),
      ),
      GoRoute(
        path: '/trails/plan',
        builder: (context, state) => _ScotSnowShell(
          viewModel: appState,
          trailsViewModel: effectiveTrailsVm,
          initialTab: 2,
        ),
      ),
      GoRoute(
        path: '/trails/:id',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          if (effectiveTrailsVm.activeTrailId != id) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              effectiveTrailsVm.selectActiveTrail(id);
            });
          }
          return _ScotSnowShell(
            viewModel: appState,
            trailsViewModel: effectiveTrailsVm,
            initialTab: 1,
          );
        },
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

class _ScotSnowShell extends StatefulWidget {
  const _ScotSnowShell({
    required this.viewModel,
    required this.trailsViewModel,
    this.initialTab = 0,
  });

  final AppStateViewModel viewModel;
  final TrailsViewModel trailsViewModel;
  final int initialTab;

  @override
  State<_ScotSnowShell> createState() => _ScotSnowShellState();
}

class _ScotSnowShellState extends State<_ScotSnowShell> {
  static const List<_DockTabSpec> _tabs = [
    _DockTabSpec(
      label: 'Resorts',
      icon: Icons.landscape_outlined,
      selectedIcon: Icons.landscape,
    ),
    _DockTabSpec(
      label: 'Snow Forecast',
      icon: Icons.ac_unit_outlined,
      selectedIcon: Icons.ac_unit,
    ),
    _DockTabSpec(
      label: 'Trip Planner',
      icon: Icons.calendar_month_outlined,
      selectedIcon: Icons.calendar_month,
    ),
  ];

  static const List<_DockTabSpec> _trailsTabs = [
    _DockTabSpec(
      label: 'Trails',
      icon: Icons.hiking_outlined,
      selectedIcon: Icons.hiking_rounded,
    ),
    _DockTabSpec(
      label: 'Map & POIs',
      icon: Icons.map_outlined,
      selectedIcon: Icons.map_rounded,
    ),
    _DockTabSpec(
      label: 'Mission Plan',
      icon: Icons.event_note_outlined,
      selectedIcon: Icons.event_note_rounded,
    ),
  ];

  late final PageController _pageController;
  late int _currentIndex;
  int _programmaticJumpToken = 0;
  bool _isMapOpen = false;

  String _routeForTab(int index, bool isTrailsMode) {
    if (isTrailsMode) {
      switch (index) {
        case 1:
          return '/trails/${widget.trailsViewModel.activeTrailId}';
        case 2:
          return '/trails/plan';
        default:
          return '/trails';
      }
    }
    switch (index) {
      case 1:
        return '/hills?tab=1';
      case 2:
        return '/hills?tab=2';
      default:
        return '/hills';
    }
  }

  void _syncRouteForTab(int index) {
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    final target = _routeForTab(index, widget.viewModel.isTrailsMode);
    final current = router.routeInformationProvider.value.uri.toString();
    if (current != target) {
      router.go(target);
    }
  }

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialTab;
    _pageController = PageController(initialPage: widget.initialTab);
  }

  @override
  void didUpdateWidget(covariant _ScotSnowShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab &&
        widget.initialTab != _currentIndex) {
      _currentIndex = widget.initialTab;
      if (_currentIndex != 1) {
        _isMapOpen = false;
      }
      if (_pageController.hasClients) {
        final token = ++_programmaticJumpToken;
        _pageController.jumpToPage(widget.initialTab);
        if (_programmaticJumpToken == token) {
          _programmaticJumpToken = 0;
        }
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onPageChanged(int index) {
    if (_programmaticJumpToken != 0) return;
    if (_currentIndex != index) {
      setState(() {
        _currentIndex = index;
        if (index != 1) {
          _isMapOpen = false;
        }
      });
      HapticFeedback.selectionClick();
      _syncRouteForTab(index);
    }
  }

  Future<void> _onTapTab(int index) async {
    if (index == _currentIndex) return;
    HapticFeedback.selectionClick();
    final token = ++_programmaticJumpToken;
    setState(() {
      _currentIndex = index;
      if (index != 1) {
        _isMapOpen = false;
      }
    });
    _syncRouteForTab(index);
    try {
      if (_pageController.hasClients) {
        await _pageController.animateToPage(
          index,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
        );
      }
    } finally {
      if (mounted && _programmaticJumpToken == token) {
        _programmaticJumpToken = 0;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final isTrailsMode = widget.viewModel.isTrailsMode;
        if (isTrailsMode) {
          widget.trailsViewModel.initialize();
        }
        final activeTabs = isTrailsMode ? _trailsTabs : _tabs;
        final lockHorizontalSwipe =
            _currentIndex == 1 && (_isMapOpen || isTrailsMode);
        return Scaffold(
          extendBody: false,
          body: Column(
            children: [
              QaSimulationBanner(
                viewModel: widget.viewModel,
                includeTopSafeArea: true,
              ),
              Expanded(
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: widget.viewModel.isSimulating,
                  child: PageView(
                    controller: _pageController,
                    physics: lockHorizontalSwipe
                        ? const NeverScrollableScrollPhysics()
                        : null,
                    onPageChanged: _onPageChanged,
                    children: isTrailsMode
                        ? [
                            _KeepAlivePage(
                              key: const ValueKey('trails_tab_0'),
                              child: TrailsScreen(
                                appState: widget.viewModel,
                                trailsViewModel: widget.trailsViewModel,
                              ),
                            ),
                            _KeepAlivePage(
                              key: const ValueKey('trails_tab_1'),
                              child: TrailMapPoisScreen(
                                appState: widget.viewModel,
                                trailsViewModel: widget.trailsViewModel,
                                isActiveTab: _currentIndex == 1,
                                onMapModeChanged: (isMapOpen) {
                                  final effective =
                                      _currentIndex == 1 && isMapOpen;
                                  if (_isMapOpen != effective) {
                                    setState(() => _isMapOpen = effective);
                                  }
                                },
                              ),
                            ),
                            _KeepAlivePage(
                              key: const ValueKey('trails_tab_2'),
                              child: TrailTripPlannerScreen(
                                appState: widget.viewModel,
                                trailsViewModel: widget.trailsViewModel,
                              ),
                            ),
                          ]
                        : [
                            _KeepAlivePage(
                              key: const ValueKey('snow_tab_0'),
                              child: HillsScreen(viewModel: widget.viewModel),
                            ),
                            _KeepAlivePage(
                              key: const ValueKey('snow_tab_1'),
                              child: SnowTrackerScreen(
                                viewModel: widget.viewModel,
                                isActiveTab: _currentIndex == 1,
                                onMapModeChanged: (isMapOpen) {
                                  final effective =
                                      _currentIndex == 1 && isMapOpen;
                                  if (_isMapOpen != effective) {
                                    setState(() => _isMapOpen = effective);
                                  }
                                },
                              ),
                            ),
                            _KeepAlivePage(
                              key: const ValueKey('snow_tab_2'),
                              child:
                                  TripPlannerScreen(viewModel: widget.viewModel),
                            ),
                          ],
                  ),
                ),
              ),
            ],
          ),
          bottomNavigationBar: Container(
            key: const ValueKey('bottom_nav_bar'),
            decoration: BoxDecoration(
              color: isDark ? AppTheme.alpineSurface : AppTheme.glacialSurface,
              border: Border(
                top: BorderSide(
                  color: isDark
                      ? AppTheme.darkBorderSubtle
                      : AppTheme.lightBorderSubtle,
                  width: 1,
                ),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: List.generate(activeTabs.length, (index) {
                  final tab = activeTabs[index];
                  final selected = _currentIndex == index;
                  final activeColor = colors.primary;
                  final idleColor = colors.onSurfaceVariant;

                  return Expanded(
                    child: Semantics(
                      selected: selected,
                      button: true,
                      label: tab.label,
                      child: InkWell(
                        onTap: () => _onTapTab(index),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              height: 2.5,
                              color: selected
                                  ? activeColor
                                  : Colors.transparent,
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 8,
                                horizontal: 4,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    selected ? tab.selectedIcon : tab.icon,
                                    size: 21,
                                    color: selected ? activeColor : idleColor,
                                  ),
                                  const SizedBox(height: 3),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      tab.label,
                                      maxLines: 1,
                                      softWrap: false,
                                      style: AppTheme.bodyStyle(
                                        fontSize: 11,
                                        fontWeight: selected
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color:
                                            selected ? activeColor : idleColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _KeepAlivePage extends StatefulWidget {
  const _KeepAlivePage({super.key, required this.child});

  final Widget child;

  @override
  State<_KeepAlivePage> createState() => _KeepAlivePageState();
}

class _KeepAlivePageState extends State<_KeepAlivePage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
