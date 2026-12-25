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
      'Under-22s with a Scottish Young Scot NEC travel free on Stagecoach, Citylink & Ember.';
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
              url:
                  'https://www.stagecoachbus.com/routes/north-scotland/30/cairngorm-car-park-aviemore/xafo030.i',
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
          summary: 'Scottish Citylink / West Highland Line to Fort William',
          steps: [
            'Coach / Train: Scottish Citylink to Fort William or ScotRail West Highland Line / Caledonian Sleeper.',
            'Final leg: Check local Fort William – Torlundy connections on Traveline Scotland.',
          ],
          links: [
            TransitActionLink(
              label: 'Scottish Citylink',
              url: 'https://www.citylink.co.uk/',
            ),
            TransitActionLink(
              label: 'Traveline Scotland',
              url: 'https://www.travelinescotland.com/',
            ),
            TransitActionLink(
              label: 'ScotRail',
              url: 'https://www.scotrail.co.uk/',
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
          cautionNote: 'Rural bus access is limited — self-drive recommended.',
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

  static String stayAreaSubtitle(String hillId) {
    return switch (hillId) {
      'glencoe' =>
        'Within ~30 mins drive (Ballachulish • Glencoe Village • Kinlochleven)',
      'nevis_range' =>
        'Within ~30 mins drive (Fort William • Spean Bridge)',
      'cairngorm' =>
        'Within ~30 mins drive (Aviemore • Boat of Garten • Carrbridge)',
      'glenshee' =>
        'Within ~30 mins drive (Braemar • Blairgowrie • Pitlochry)',
      'lecht' =>
        'Within ~30 mins drive (Tomintoul • Grantown-on-Spey • Ballater)',
      _ => 'Within ~30 mins drive',
    };
  }

  static List<StayOption> staysFor({
    required String hillId,
    String? checkInIso,
    String? checkOutIso,
    String? fridayIso,
    String? sundayIso,
  }) {
    final resolvedCheckIn = checkInIso ?? fridayIso ?? '';
    final resolvedCheckOut = checkOutIso ?? sundayIso ?? '';
    final searchArea = switch (hillId) {
      'glencoe' => 'Ballachulish, Glencoe, Kinlochleven',
      'nevis_range' => 'Fort William, Spean Bridge',
      'cairngorm' => 'Aviemore, Boat of Garten, Carrbridge',
      'glenshee' => 'Braemar, Blairgowrie, Pitlochry',
      'lecht' => 'Tomintoul, Grantown-on-Spey, Ballater',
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
        'https://www.booking.com/searchresults.html?ss=${Uri.encodeComponent(searchArea)}&checkin=$resolvedCheckIn&checkout=$resolvedCheckOut',
    };

    final encodedArea = Uri.encodeComponent('$searchArea, Scotland');
    return [
      StayOption(
        label: 'Hotels & B&Bs',
        subtitle: searchArea,
        url:
            'https://www.booking.com/searchresults.html?ss=$encodedArea&checkin=$resolvedCheckIn&checkout=$resolvedCheckOut',
      ),
      StayOption(
        label: 'Hostels & Bunkhouses',
        subtitle: 'Hostelling Scotland',
        url: hostelUrl,
      ),
      StayOption(
        label: 'Self-Catering / Cottages',
        subtitle: searchArea,
        url:
            'https://www.booking.com/searchresults.html?ss=$encodedArea&checkin=$resolvedCheckIn&checkout=$resolvedCheckOut&nflt=ht_id%3D220',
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
