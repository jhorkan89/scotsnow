import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/utils/external_launcher.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/atmospheric_glass.dart';
import 'package:scotsnow/ui/core/widgets/qa_simulation_banner.dart';
import 'package:scotsnow/ui/core/widgets/scotsnow_brand_logo.dart';

/// Play Store–compliant data source credits and licensing attributions,
/// with a hidden 7-tap unlock for the in-memory QA Scenario Simulator.
class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key, required this.viewModel});

  final AppStateViewModel viewModel;

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  int _disclaimerTapCount = 0;
  bool _qaUnlocked = false;

  void _handleDisclaimerTap() {
    if (_qaUnlocked || widget.viewModel.isSimulating) return;
    setState(() {
      _disclaimerTapCount++;
      if (_disclaimerTapCount >= 7) {
        _qaUnlocked = true;
      }
    });
    if (_disclaimerTapCount == 7) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('QA Scenario Simulator unlocked (in-memory only).'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    const credits = [
      (
        'Open-Meteo Weather API (CC BY 4.0)',
        'Provides batched UK Met Office, ECMWF IFS, and NOAA GFS mountain forecasts.',
        'https://open-meteo.com/',
      ),
      (
        'UK Met Office / ECMWF / NOAA GFS',
        'Numerical weather prediction models accessed via Open-Meteo (OGL / CC BY).',
        'https://www.metoffice.gov.uk/',
      ),
      (
        'OpenStreetMap Contributors (ODbL)',
        'Base map tiles and regional geography.',
        'https://www.openstreetmap.org/copyright',
      ),
      (
        'OpenSnowMap',
        'Ski piste and lift map overlay derived from OpenStreetMap.',
        'https://www.opensnowmap.org/',
      ),
      (
        'SAIS & MWIS',
        'Scottish Avalanche Information Service and Mountain Weather Information Service.',
        'https://www.sais.gov.uk/',
      ),
      (
        'Traffic Scotland & Local Councils',
        'A93 / A939 snow gate updates and North Pennine pass cameras.',
        'https://www.traffic.gov.scot/',
      ),
      (
        'postcodes.io',
        'Open UK postcode geocoding used to resolve origin coordinates.',
        'https://postcodes.io/',
      ),
      (
        'OSRM (Open Source Routing Machine)',
        'Single-request driving distance and travel time estimates.',
        'https://project-osrm.org/',
      ),
    ];

    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final showQaCard = _qaUnlocked || widget.viewModel.isSimulating;
        return Scaffold(
          appBar: AppBar(title: const Text('Data Sources & Credits')),
          body: Column(
            children: [
              QaSimulationBanner(viewModel: widget.viewModel),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                  children: [
                    GestureDetector(
                      key: const ValueKey('about_disclaimer_card'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _handleDisclaimerTap,
                      child: AtmosphericGlassCard(
                        glowColor: AppTheme.iceCyan,
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const ScotSnowBrandLogo(size: 44, borderRadius: 10),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                'ScotSnow v2.0.0 is a free, non-commercial Scottish & Northern UK snow-chaser companion. '
                                'Always verify avalanche forecasts (SAIS) and live road snow gates before mountain travel.',
                                style: AppTheme.bodyStyle(
                                  fontSize: 13.5,
                                  height: 1.45,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (kIsWeb)
                      AtmosphericGlassCard(
                        glowColor: AppTheme.frostSlate,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.phone_android_rounded,
                              size: 18,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Home-screen widgets, offline map packs, and background push alerts are available on the Android app.',
                                style: AppTheme.bodyStyle(
                                  fontSize: 12.5,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FilledButton.tonalIcon(
                          onPressed: () async {
                            final ok = await widget.viewModel.pinHomeWidget();
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  ok
                                      ? 'Home screen widget prompt opened.'
                                      : 'Long-press your home screen → Widgets → ScotSnow to add it.',
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.widgets_outlined, size: 17),
                          label: const Text('Add Home Screen Widget'),
                        ),
                      ),
                      const SizedBox(height: 8),
                      AtmosphericGlassCard(
                        glowColor: AppTheme.frostSlate,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            'Quiet Hours (22:00–07:00)',
                            style: AppTheme.displayStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Text(
                            'Suppress custom snow alert notifications overnight.',
                            style: AppTheme.bodyStyle(
                              fontSize: 12,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                          ),
                          value: widget.viewModel.quietHoursEnabled,
                          onChanged: widget.viewModel.setQuietHoursEnabled,
                        ),
                      ),
                    ],
                    if (showQaCard) ...[
                      const SizedBox(height: 14),
                      AtmosphericGlassCard(
                        glowColor: AppTheme.powderViolet,
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.science_outlined,
                                  size: 18,
                                  color: AppTheme.powderViolet,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'QA Scenario Simulator',
                                  style: AppTheme.displayStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'In-memory only — never overwrites cached data, home widgets, or alerts.',
                              style: AppTheme.bodyStyle(fontSize: 12),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: QaSimulationPreset.values.map((preset) {
                                final selected =
                                    widget.viewModel.qaPreset == preset;
                                return ChoiceChip(
                                  label: Text(preset.label),
                                  selected: selected,
                                  onSelected: (_) =>
                                      widget.viewModel.setQaPreset(preset),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              key: const ValueKey('qa_test_onboarding_button'),
                              onPressed: () =>
                                  widget.viewModel.startQaFirstTimeSetup(),
                              icon: const Icon(
                                Icons.pin_drop_outlined,
                                size: 16,
                              ),
                              label: const Text(
                                'Test First-Time Postcode Setup',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    ...credits.map(
                      (c) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: AtmosphericGlassCard(
                          glowColor: AppTheme.frostSlate,
                          onTap: () => ExternalLauncher.openUrl(context, c.$3),
                          child: ListTile(
                            title: Text(
                              c.$1,
                              style: AppTheme.displayStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              c.$2,
                              style: AppTheme.bodyStyle(fontSize: 12.5),
                            ),
                            trailing: const Icon(Icons.open_in_new, size: 18),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
