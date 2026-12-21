import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'postcode_onboarding_screen.dart';

/// Root startup gate that reads onboarding completion from [SharedPreferences]
/// before showing either [PostcodeOnboardingScreen] or [homeChild], preventing
/// any flash of the main feed on first launch.
class StartupGate extends StatefulWidget {
  const StartupGate({
    super.key,
    required this.viewModel,
    required this.homeChild,
    this.readStartupReady,
  });

  final AppStateViewModel viewModel;
  final Widget homeChild;

  /// Optional async hook for reading `origin_postcode` and
  /// `has_completed_onboarding` (used when StartupGate resolves asynchronously).
  final Future<bool> Function()? readStartupReady;

  @override
  State<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<StartupGate> {
  late bool _resolved;

  @override
  void initState() {
    super.initState();
    _resolved = widget.readStartupReady == null;
    if (!_resolved) {
      _resolveStartup();
    }
  }

  Future<void> _resolveStartup() async {
    if (widget.readStartupReady != null) {
      await widget.readStartupReady!();
    } else {
      final prefs = await SharedPreferences.getInstance();
      prefs.getString('origin_postcode');
      prefs.getBool('has_completed_onboarding');
    }
    if (!mounted) return;
    setState(() => _resolved = true);
  }

  @override
  Widget build(BuildContext context) {
    if (!_resolved) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      );
    }

    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        if (widget.viewModel.shouldShowOnboarding) {
          return PostcodeOnboardingScreen(viewModel: widget.viewModel);
        }
        return widget.homeChild;
      },
    );
  }
}
