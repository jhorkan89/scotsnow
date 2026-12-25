import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/core/theme/app_theme.dart';
import '../ui/core/view_models/app_state_view_model.dart';
import '../ui/core/widgets/atmospheric_glass.dart';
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
        builder: (context, state) =>
            PostcodeOnboardingScreen(viewModel: appState),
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
  bool _isProgrammaticJump = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialTab;
    _pageController = PageController(initialPage: widget.initialTab);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onPageChanged(int index) {
    if (_currentIndex != index) {
      setState(() => _currentIndex = index);
      if (!_isProgrammaticJump) {
        HapticFeedback.selectionClick();
      }
    }
  }

  Future<void> _onTapTab(int index) async {
    if (index == _currentIndex) return;
    HapticFeedback.selectionClick();
    setState(() {
      _currentIndex = index;
      _isProgrammaticJump = true;
    });
    await _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
    if (mounted) {
      _isProgrammaticJump = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        return Scaffold(
          extendBody: true,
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
                    onPageChanged: _onPageChanged,
                    children: [
                      _KeepAlivePage(
                        child: HillsScreen(viewModel: widget.viewModel),
                      ),
                      _KeepAlivePage(
                        child: SnowTrackerScreen(viewModel: widget.viewModel),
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
                    final selected = _currentIndex == index;
                    final activeColor = colors.primary;
                    final idleColor = colors.onSurfaceVariant;

                    return Expanded(
                      child: Semantics(
                        selected: selected,
                        button: true,
                        label: tab.label,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => _onTapTab(index),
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
                                      color: selected ? activeColor : idleColor,
                                    ),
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
