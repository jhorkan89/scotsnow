/// Public transit & Fri–Sun accommodation metadata for the 5 main Scottish resorts.
class TransitActionLink {
  const TransitActionLink({
    required this.label,
    required this.url,
  });

  final String label;
  final String url;
}

class PublicTransitInfo {
  const PublicTransitInfo({
    required this.summary,
    required this.steps,
    required this.links,
    this.cautionNote,
  });

  final String summary;
  final List<String> steps;
  final List<TransitActionLink> links;
  final String? cautionNote;

  static const String under22Note =
      'Under-22s with a Scottish Young Scot NEC travel free on Stagecoach, Citylink & Shiel Buses.';
}

class StayOption {
  const StayOption({
    required this.label,
    required this.subtitle,
    required this.url,
  });

  final String label;
  final String subtitle;
  final String url;
}

class ResortTravelCatalog {
  const ResortTravelCatalog._();

  static const PublicTransitInfo _defaultFallback = PublicTransitInfo(
    summary: 'Plan via Traveline Scotland',
    steps: ['Check regional rail & bus connections on Traveline Scotland.'],
    links: [
      TransitActionLink(
        label: 'Traveline Scotland',
        url: 'https://www.travelinescotland.com/',
      ),
    ],
  );

  static PublicTransitInfo transitFor(String hillId) {
    switch (hillId) {
      case 'cairngorm':
        return const PublicTransitInfo(
          summary: 'ScotRail / LNER to Aviemore + Stagecoach Bus 30',
          steps: [
            'Train: ScotRail or LNER direct to Aviemore Station.',
            'Bus: Stagecoach Route 30 directly from Aviemore Station to Coire Cas / Day Lodge (22 mins, hourly).',
          ],
          links: [
            TransitActionLink(
              label: 'ScotRail',
              url: 'https://www.scotrail.co.uk/',
            ),
            TransitActionLink(
              label: 'Stagecoach 30',
              url: 'https://www.stagecoachbus.com/',
            ),
            TransitActionLink(
              label: 'Traveline Scotland',
              url: 'https://www.travelinescotland.com/',
            ),
          ],
        );
      case 'glencoe':
        return const PublicTransitInfo(
          summary: 'Scottish Citylink 914 / 915 direct from Glasgow',
          steps: [
            'Coach: Scottish Citylink 914 or 915 direct from Glasgow Buchanan St to "Glencoe Ski Area" road end on A82.',
            'Final leg: Short walk or resort shuttle up to the Access Chair base.',
          ],
          links: [
            TransitActionLink(
              label: 'Citylink 914/915',
              url: 'https://www.citylink.co.uk/',
            ),
            TransitActionLink(
              label: 'Traveline Scotland',
              url: 'https://www.travelinescotland.com/',
            ),
          ],
        );
      case 'nevis_range':
        return const PublicTransitInfo(
          summary: 'West Highland Line / Sleeper + Shiel Buses Route 41',
          steps: [
            'Train: ScotRail West Highland Line or Caledonian Sleeper to Fort William.',
            'Bus: Shiel Buses Route 41 directly to Nevis Range / Torlundy Gondola base.',
          ],
          links: [
            TransitActionLink(
              label: 'ScotRail',
              url: 'https://www.scotrail.co.uk/',
            ),
            TransitActionLink(
              label: 'Shiel Buses 41',
              url: 'https://www.shielbuses.co.uk/',
            ),
            TransitActionLink(
              label: 'Traveline Scotland',
              url: 'https://www.travelinescotland.com/',
            ),
          ],
        );
      case 'glenshee':
        return const PublicTransitInfo(
          summary: 'ScotRail / Ember Coach to Perth or Dundee + Stagecoach 57',
          steps: [
            'Train / Coach: ScotRail or Ember Electric Coach to Perth or Dundee.',
            'Bus: Stagecoach Route 57 to Blairgowrie, then Glenshee Ski Shuttle or local taxi share up A93.',
          ],
          links: [
            TransitActionLink(
              label: 'ScotRail',
              url: 'https://www.scotrail.co.uk/',
            ),
            TransitActionLink(
              label: 'Ember Coach',
              url: 'https://www.ember.to/',
            ),
            TransitActionLink(
              label: 'Traveline Scotland',
              url: 'https://www.travelinescotland.com/',
            ),
          ],
        );
      case 'lecht':
        return const PublicTransitInfo(
          summary: 'Train to Aviemore / Elgin + Stagecoach to Tomintoul',
          steps: [
            'Train: ScotRail to Aviemore or Elgin.',
            'Bus + Taxi: Stagecoach to Tomintoul, then local taxi up A939 to The Lecht.',
          ],
          cautionNote: 'Transit limited; self-drive recommended.',
          links: [
            TransitActionLink(
              label: 'ScotRail',
              url: 'https://www.scotrail.co.uk/',
            ),
            TransitActionLink(
              label: 'Traveline Scotland',
              url: 'https://www.travelinescotland.com/',
            ),
          ],
        );
      default:
        return _defaultFallback;
    }
  }

  static List<StayOption> staysFor({
    required String hillId,
    required String fridayIso,
    required String sundayIso,
  }) {
    final town = switch (hillId) {
      'cairngorm' => 'Aviemore',
      'glencoe' => 'Glencoe',
      'nevis_range' => 'Fort William',
      'glenshee' => 'Braemar',
      'lecht' => 'Tomintoul',
      _ => 'Scottish Highlands',
    };

    final hostelUrl = switch (hillId) {
      'cairngorm' => 'https://www.hostellingscotland.org.uk/hostels/aviemore/',
      'glencoe' => 'https://www.hostellingscotland.org.uk/hostels/glencoe/',
      'nevis_range' => 'https://www.hostellingscotland.org.uk/hostels/glen-nevis/',
      'glenshee' => 'https://www.hostellingscotland.org.uk/hostels/braemar/',
      'lecht' => 'https://www.hostellingscotland.org.uk/hostels/',
      _ => 'https://www.hostellingscotland.org.uk/hostels/',
    };

    final podUrl = switch (hillId) {
      'glencoe' => 'https://www.glencoemountain.co.uk/accommodation/',
      'nevis_range' => 'https://www.nevisrange.co.uk/stay/',
      'cairngorm' => 'https://www.glenmorelodge.org.uk/',
      _ =>
        'https://www.booking.com/searchresults.html?ss=${Uri.encodeComponent(town)}&checkin=$fridayIso&checkout=$sundayIso',
    };

    final encodedTown = Uri.encodeComponent('$town, Scotland');
    return [
      StayOption(
        label: 'Hotels & B&Bs',
        subtitle: '$town (Fri–Sun)',
        url:
            'https://www.booking.com/searchresults.html?ss=$encodedTown&checkin=$fridayIso&checkout=$sundayIso',
      ),
      StayOption(
        label: 'Hostels & Bunkhouses',
        subtitle: 'Hostelling Scotland',
        url: hostelUrl,
      ),
      StayOption(
        label: 'Self-Catering / Cottages',
        subtitle: '$town holiday homes',
        url:
            'https://www.booking.com/searchresults.html?ss=$encodedTown&checkin=$fridayIso&checkout=$sundayIso&nflt=ht_id%3D220',
      ),
      StayOption(
        label: 'On-Mountain / Pods',
        subtitle: hillId == 'glencoe'
            ? 'Glencoe Microlodges'
            : (hillId == 'nevis_range' ? 'Nevis Range Base' : 'Mountain Base'),
        url: podUrl,
      ),
    ];
  }
}
