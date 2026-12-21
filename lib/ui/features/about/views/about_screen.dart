import 'package:material_ui/material_ui.dart';

import 'package:scotsnow/ui/core/theme/app_theme.dart';
import 'package:scotsnow/ui/core/utils/external_launcher.dart';
import 'package:scotsnow/ui/core/view_models/app_state_view_model.dart';
import 'package:scotsnow/ui/core/widgets/qa_simulation_banner.dart';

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
        'RainViewer',
        'Past 2-hour live precipitation radar tile overlay.',
        'https://www.rainviewer.com/',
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
                  padding: const EdgeInsets.all(16),
                  children: [
                    GestureDetector(
                      key: const ValueKey('about_disclaimer_card'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _handleDisclaimerTap,
                      child: const Card(
                        child: Padding(
                          padding: EdgeInsets.all(14),
                          child: Text(
                            'ScotSnow v1.3.0 is a free, non-commercial Scottish & Northern UK snow-chaser companion. '
                            'Always verify avalanche forecasts (SAIS) and live road snow gates before mountain travel.',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                      ),
                    ),
                    if (showQaCard) ...[
                      const SizedBox(height: 12),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(
                                    Icons.science_outlined,
                                    size: 18,
                                    color: AppTheme.powderViolet,
                                  ),
                                  SizedBox(width: 8),
                                  Text(
                                    'QA Scenario Simulator',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'In-memory only — never overwrites cached data, home widgets, or alerts.',
                                style: TextStyle(fontSize: 12),
                              ),
                              const SizedBox(height: 10),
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
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                key: const ValueKey('qa_test_onboarding_button'),
                                onPressed: () =>
                                    widget.viewModel.startQaFirstTimeSetup(),
                                icon: const Icon(Icons.pin_drop_outlined, size: 16),
                                label: const Text(
                                  'Test First-Time Postcode Setup',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    ...credits.map(
                      (c) => Card(
                        child: ListTile(
                          title: Text(
                            c.$1,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(c.$2),
                          trailing: const Icon(Icons.open_in_new, size: 18),
                          onTap: () => ExternalLauncher.openUrl(context, c.$3),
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
