import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/domain/models/travel_origin.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/atmospheric_glass.dart';
import 'package:scotsnow/ui/core/widgets/qa_simulation_banner.dart';
import 'package:scotsnow/ui/features/hills/widgets/alpine_card_backdrop.dart';

/// Fast single-screen Atmospheric Glass onboarding to capture the user's UK
/// origin postcode.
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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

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
                      padding: const EdgeInsets.all(22),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 430),
                        child: StaggeredEntrance(
                          index: 0,
                          child: AtmosphericGlassCard(
                            glowColor: AppTheme.iceCyan,
                            borderRadius: 28,
                            child: AlpineCardBackdrop(
                              seedKey: 'scotsnow_onboarding_glenshee',
                              tintColor: AppTheme.iceCyan,
                              borderRadius: 27,
                              child: Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(24, 30, 24, 24),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Center(
                                      child: Container(
                                        width: 72,
                                        height: 72,
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                            colors: [
                                              colors.primary
                                                  .withValues(alpha: 0.26),
                                              colors.primary
                                                  .withValues(alpha: 0.10),
                                            ],
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(22),
                                          border: Border.all(
                                            color: colors.primary
                                                .withValues(alpha: 0.50),
                                          ),
                                          boxShadow: isDark
                                              ? [
                                                  BoxShadow(
                                                    color: colors.primary
                                                        .withValues(
                                                            alpha: 0.22),
                                                    blurRadius: 18,
                                                    offset: const Offset(0, 4),
                                                  ),
                                                ]
                                              : null,
                                        ),
                                        child: Icon(
                                          Icons.downhill_skiing,
                                          size: 36,
                                          color: colors.primary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 18),
                                    Text(
                                      'ScotSnow',
                                      textAlign: TextAlign.center,
                                      style: AppTheme.displayStyle(
                                        fontSize: 30,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.7,
                                        color: colors.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      'Enter your UK postcode to calculate drive times, sort resorts by distance, and power the Send It calculator.',
                                      textAlign: TextAlign.center,
                                      style: AppTheme.bodyStyle(
                                        fontSize: 14,
                                        height: 1.45,
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(height: 26),
                                    TextField(
                                      key: const ValueKey(
                                        'onboarding_postcode_field',
                                      ),
                                      controller: _controller,
                                      textCapitalization:
                                          TextCapitalization.characters,
                                      autocorrect: false,
                                      style: AppTheme.telemetryStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.5,
                                        color: colors.onSurface,
                                      ),
                                      textInputAction: TextInputAction.done,
                                      onSubmitted: (_) => _isSubmitting
                                          ? null
                                          : _saveAndContinue(),
                                      onChanged: (value) {
                                        final trimmed = value.trim();
                                        if (trimmed.isEmpty) {
                                          if (_errorText != null) {
                                            setState(() => _errorText = null);
                                          }
                                          return;
                                        }
                                        if (TravelOrigin.isValidUkPostcode(
                                            trimmed)) {
                                          if (_errorText != null) {
                                            setState(() => _errorText = null);
                                          }
                                        }
                                      },
                                      decoration: InputDecoration(
                                        labelText: 'UK Postcode',
                                        hintText: 'e.g. NE6 5XX',
                                        errorText: _errorText,
                                        filled: true,
                                        fillColor: isDark
                                            ? AppTheme.abyssBg
                                                .withValues(alpha: 0.55)
                                            : AppTheme.glacialSurfaceHigh
                                                .withValues(alpha: 0.6),
                                        border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                        prefixIcon: Icon(
                                          Icons.location_on_outlined,
                                          color: colors.primary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 18),
                                    FilledButton(
                                      key: const ValueKey(
                                        'onboarding_save_button',
                                      ),
                                      onPressed: _isSubmitting
                                          ? null
                                          : _saveAndContinue,
                                      style: FilledButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 15,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                      ),
                                      child: _isSubmitting
                                          ? const SizedBox(
                                              width: 20,
                                              height: 20,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2.2,
                                              ),
                                            )
                                          : Text(
                                              'Save & Check the Hills',
                                              style: AppTheme.displayStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: -0.2,
                                              ),
                                            ),
                                    ),
                                    const SizedBox(height: 10),
                                    TextButton(
                                      key: const ValueKey(
                                        'onboarding_skip_button',
                                      ),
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
