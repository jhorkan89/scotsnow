import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../view_models/app_state_view_model.dart';

/// High-visibility banner pinned whenever an in-memory QA simulation preset is active.
class QaSimulationBanner extends StatelessWidget {
  const QaSimulationBanner({
    super.key,
    required this.viewModel,
    this.includeTopSafeArea = false,
  });

  final AppStateViewModel viewModel;
  final bool includeTopSafeArea;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        if (!viewModel.isSimulating) {
          return const SizedBox.shrink();
        }
        return Material(
          color: AppTheme.crimsonAlert,
          child: SafeArea(
            top: includeTopSafeArea,
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  const Icon(
                    Icons.science_outlined,
                    color: Colors.white,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'SIMULATED DATA — NOT LIVE (${viewModel.qaPreset.label})',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.3,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () =>
                        viewModel.setQaPreset(QaSimulationPreset.live),
                    style: TextButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppTheme.crimsonAlert,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(
                      'Exit',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
