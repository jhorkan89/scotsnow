import 'package:material_ui/material_ui.dart';

import 'package:scotsnow/ui/core/utils/external_launcher.dart';

/// Play Store–compliant data source credits and licensing attributions.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final credits = [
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
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Data Sources & Credits')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'ScotSnow is a free, non-commercial Scottish & Northern UK snow-chaser companion. '
                'Always verify avalanche forecasts (SAIS) and live road snow gates before mountain travel.',
                style: TextStyle(fontSize: 13),
              ),
            ),
          ),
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
    );
  }
}
