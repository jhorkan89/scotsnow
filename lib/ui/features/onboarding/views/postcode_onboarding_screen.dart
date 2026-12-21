import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/domain/models/travel_origin.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/qa_simulation_banner.dart';

/// Fast single-screen onboarding to capture the user's UK origin postcode.
class PostcodeOnboardingScreen extends StatefulWidget {
  const PostcodeOnboardingScreen({
    super.key,
    required this.viewModel,
    this.onFinished,
  });

  final AppStateViewModel viewModel;
  final VoidCallback? onFinished;

  @override
  State<PostcodeOnboardingScreen> createState() =>
      _PostcodeOnboardingScreenState();
}

class _PostcodeOnboardingScreenState extends State<PostcodeOnboardingScreen> {
  final TextEditingController _controller = TextEditingController();
  bool _isSubmitting = false;
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _saveAndContinue() async {
    final raw = _controller.text;
    if (!TravelOrigin.isValidUkPostcode(raw)) {
      setState(() {
        _errorText = 'Enter a valid UK postcode (e.g. NE6 5XX or EH1 1AA).';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorText = null;
    });

    final result = await widget.viewModel.lookupPostcode(raw);
    if (!mounted) return;

    if (!result.isSuccess) {
      setState(() {
        _isSubmitting = false;
        _errorText = result.errorMessage ?? 'Could not verify postcode.';
      });
      return;
    }

    await widget.viewModel.completeOnboardingWithOrigin(result.origin!);
    if (!mounted) return;
    widget.onFinished?.call();
  }

  Future<void> _skip() async {
    if (_isSubmitting) return;
    await widget.viewModel.skipOnboarding();
    if (!mounted) return;
    widget.onFinished?.call();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        return Scaffold(
          body: Column(
            children: [
              QaSimulationBanner(
                viewModel: widget.viewModel,
                includeTopSafeArea: true,
              ),
              Expanded(
                child: SafeArea(
                  top: !widget.viewModel.isSimulating,
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                              child: Container(
                                width: 68,
                                height: 68,
                                decoration: BoxDecoration(
                                  color: colors.primaryContainer,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: AppTheme.iceCyan.withValues(alpha: 0.45),
                                  ),
                                ),
                                child: const Icon(
                                  Icons.downhill_skiing,
                                  size: 36,
                                  color: AppTheme.iceCyan,
                                ),
                              ),
                            ),
                            const SizedBox(height: 18),
                            const Text(
                              'ScotSnow',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.5,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Enter your UK postcode to calculate drive times, sort resorts by distance, and power the Send It calculator.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 14,
                                height: 1.4,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 28),
                            TextField(
                              key: const ValueKey('onboarding_postcode_field'),
                              controller: _controller,
                              textCapitalization: TextCapitalization.characters,
                              autocorrect: false,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) =>
                                  _isSubmitting ? null : _saveAndContinue(),
                              onChanged: (value) {
                                final trimmed = value.trim();
                                if (trimmed.isEmpty) {
                                  if (_errorText != null) {
                                    setState(() => _errorText = null);
                                  }
                                  return;
                                }
                                if (TravelOrigin.isValidUkPostcode(trimmed)) {
                                  if (_errorText != null) {
                                    setState(() => _errorText = null);
                                  }
                                }
                              },
                              decoration: InputDecoration(
                                labelText: 'UK Postcode',
                                hintText: 'e.g. NE6 5XX',
                                errorText: _errorText,
                                border: const OutlineInputBorder(),
                                prefixIcon:
                                    const Icon(Icons.location_on_outlined),
                              ),
                            ),
                            const SizedBox(height: 16),
                            FilledButton(
                              key: const ValueKey('onboarding_save_button'),
                              onPressed: _isSubmitting ? null : _saveAndContinue,
                              style: FilledButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                              ),
                              child: _isSubmitting
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                      ),
                                    )
                                  : const Text(
                                      'Save & Check the Hills',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                            ),
                            const SizedBox(height: 10),
                            TextButton(
                              key: const ValueKey('onboarding_skip_button'),
                              onPressed: _isSubmitting ? null : _skip,
                              child: const Text('Skip for now'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
