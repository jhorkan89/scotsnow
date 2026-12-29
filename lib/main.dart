import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/repositories/hills_repository.dart';
import 'data/services/home_widget_service.dart';
import 'data/services/open_meteo_service.dart';
import 'data/services/preferences_service.dart';
import 'routing/app_router.dart';
import 'ui/core/theme/app_theme.dart';
import 'ui/core/view_models/app_state_view_model.dart';
import 'ui/features/trails/view_models/trails_view_model.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final prefsService = PreferencesService(prefs);
  final hillsRepo = HillsRepository(
    openMeteoService: OpenMeteoService(),
    preferencesService: prefsService,
  );
  const homeWidgetService = HomeWidgetService();
  final appState = AppStateViewModel(
    hillsRepository: hillsRepo,
    preferencesService: prefsService,
    homeWidgetService: homeWidgetService,
  );
  appState.initialize();
  final trailsViewModel = TrailsViewModel(preferencesService: prefsService);
  if (appState.isTrailsMode) {
    trailsViewModel.initialize();
  }
  final initialHillId = await homeWidgetService.consumeInitialHillId();

  runApp(
    ScotSnowApp(
      appState: appState,
      trailsViewModel: trailsViewModel,
      initialHillId: initialHillId,
    ),
  );
}

class ScotSnowApp extends StatefulWidget {
  const ScotSnowApp({
    super.key,
    required this.appState,
    this.trailsViewModel,
    this.initialHillId,
  });

  final AppStateViewModel appState;
  final TrailsViewModel? trailsViewModel;
  final String? initialHillId;

  @override
  State<ScotSnowApp> createState() => _ScotSnowAppState();
}

class _ScotSnowAppState extends State<ScotSnowApp> {
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _router = createAppRouter(
      appState: widget.appState,
      trailsViewModel: widget.trailsViewModel,
    );
    final hillId = widget.initialHillId;
    if (hillId != null && hillId.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _router.push('/hills/$hillId');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.appState,
      builder: (context, _) {
        return MaterialApp.router(
          title: 'ScotSnow',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.daylightSnow(),
          darkTheme: AppTheme.darkAlpine(),
          themeMode:
              widget.appState.isDarkMode ? ThemeMode.dark : ThemeMode.light,
          routerConfig: _router,
        );
      },
    );
  }
}
