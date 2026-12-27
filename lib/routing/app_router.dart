import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/core/theme/app_theme.dart';
import '../ui/core/view_models/app_state_view_model.dart';
import '../ui/core/widgets/desktop_frame.dart';
import '../ui/core/widgets/qa_simulation_banner.dart';
import '../ui/features/about/views/about_screen.dart';
import '../ui/features/hills/views/hill_detail_screen.dart';
import '../ui/features/hills/views/hills_screen.dart';
import '../ui/features/onboarding/views/postcode_onboarding_screen.dart';
import '../ui/features/snow_tracker/views/snow_tracker_screen.dart';
import '../ui/features/trip_planner/views/trip_planner_screen.dart';

/// Declarative GoRouter configuration with a 3-tab persistent navigation shell.
GoRouter createAppRouter({
  required AppStateViewModel appState,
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
        builder: (context, state) => DesktopResponsiveFrame(
          child: PostcodeOnboardingScreen(viewModel: appState),
        ),
      ),
      GoRoute(
        path: '/hills',
        builder: (context, state) {
          final tabParam = int.tryParse(state.uri.queryParameters['tab'] ?? '');
          return _ScotSnowShell(
            viewModel: appState,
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
        builder: (context, state) => DesktopResponsiveFrame(
          child: HillDetailScreen(
            hillId: state.pathParameters['id']!,
            viewModel: appState,
          ),
        ),
      ),
      GoRoute(
        path: '/about',
        builder: (context, state) => DesktopResponsiveFrame(
          child: AboutScreen(viewModel: appState),
        ),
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
    this.initialTab = 0,
  });

  final AppStateViewModel viewModel;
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

  late final PageController _pageController;
  late int _currentIndex;
  int _programmaticJumpToken = 0;
  bool _snowMapExpanded = false;

  static String _routeForTab(int index) {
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
    final target = _routeForTab(index);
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
        _snowMapExpanded = false;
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
          _snowMapExpanded = false;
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
        _snowMapExpanded = false;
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
        final isMapFullWidth = _currentIndex == 1 && _snowMapExpanded;
        return DesktopResponsiveFrame(
          fullWidth: isMapFullWidth,
          child: Scaffold(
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
                    physics: isMapFullWidth
                        ? const NeverScrollableScrollPhysics()
                        : null,
                    onPageChanged: _onPageChanged,
                    children: [
                      _KeepAlivePage(
                        child: HillsScreen(viewModel: widget.viewModel),
                      ),
                      _KeepAlivePage(
                        child: SnowTrackerScreen(
                          viewModel: widget.viewModel,
                          isActiveTab: _currentIndex == 1,
                          onFullWidthMapChanged: (expanded) {
                            final effective = _currentIndex == 1 && expanded;
                            if (_snowMapExpanded != effective) {
                              setState(() => _snowMapExpanded = effective);
                            }
                          },
                        ),
                      ),
                      _KeepAlivePage(
                        child: TripPlannerScreen(viewModel: widget.viewModel),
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
                children: List.generate(_tabs.length, (index) {
                  final tab = _tabs[index];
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
        ),
        );
      },
    );
  }
}

class _KeepAlivePage extends StatefulWidget {
  const _KeepAlivePage({required this.child});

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
