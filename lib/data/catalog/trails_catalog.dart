import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../../domain/models/trail_models.dart';

/// Curated UK Thru-Hikes & starter Mountain Peaks catalog + lazy JSON track loader.
class TrailsCatalog {
  const TrailsCatalog._();

  static final Map<String, List<TrailTrackPoint>> _trackCache = {};

  static List<TrailMonthProfile> _ukStandardSeason({
    required bool highlandMidges,
    required bool coastalMild,
  }) {
    const labels = ['J', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D'];
    return List.generate(12, (idx) {
      final m = idx + 1;
      final suitability = (m >= 4 && m <= 10)
          ? TrailSeasonSuitability.ideal
          : ((m == 3 || m == 11)
              ? TrailSeasonSuitability.shoulder
              : TrailSeasonSuitability.winter);
      final midge = (m >= 6 && m <= 9)
          ? (highlandMidges ? MidgeRisk.high : MidgeRisk.moderate)
          : (m == 5
              ? (highlandMidges ? MidgeRisk.moderate : MidgeRisk.low)
              : MidgeRisk.low);
      final temp = coastalMild
          ? switch (m) {
              1 || 2 || 12 => '3–7°C',
              3 || 4 || 11 => '6–11°C',
              5 || 10 => '10–14°C',
              _ => '13–18°C',
            }
          : switch (m) {
              1 || 2 || 12 => '0–5°C',
              3 || 4 || 11 => '4–10°C',
              5 || 10 => '8–14°C',
              _ => '12–17°C',
            };
      final daylight = switch (m) {
        1 || 12 => '7–8h',
        2 || 11 => '8–10h',
        3 || 10 => '10–12h',
        4 || 9 => '13–15h',
        5 || 8 => '15–17h',
        _ => '17–18h',
      };
      final cue = switch (suitability) {
        TrailSeasonSuitability.ideal => midge == MidgeRisk.high
            ? 'Pack Smidge + headnet; long daylight for big ridge days.'
            : 'Prime hiking window; waterproofs + light midlayer.',
        TrailSeasonSuitability.shoulder =>
          'Crisp quiet trails; pack warm camp layer & headtorch.',
        TrailSeasonSuitability.winter =>
          'Short daylight & freeze risk; full winter shell + 0°C bag.',
      };
      return TrailMonthProfile(
        monthIndex: m,
        shortLabel: labels[idx],
        suitability: suitability,
        midgeRisk: midge,
        typicalTempLabel: temp,
        daylightLabel: daylight,
        gearCue: cue,
      );
    });
  }

  static final List<TrailRoute> bundledRoutes = [
    TrailRoute(
      id: 'west_highland_way',
      name: 'West Highland Way',
      subtitle: 'Milngavie → Fort William',
      category: TrailCategory.thruHike,
      waymarkerType: TrailWaymarkerType.thistle,
      region: 'Scottish Highlands',
      distanceKm: 154.0,
      ascentM: 3150,
      highPointM: 550,
      defaultDays: 7,
      synopsis:
          'Scotland’s classic 96-mile traverse from Glasgow’s edge past Loch Lomond and across Rannoch Moor to the foot of Ben Nevis.',
      typicalDaysLabel: '5–8d',
      annualHikersLabel: '~36k/yr',
      bestMonthsLabel: 'Best: Apr–Oct',
      microBadges: const ['⛺ Wild OK', '🛒 Shops', '💧 Burns', '🎟️ Permit Mar–Sep'],
      monthlySeason: _ukStandardSeason(highlandMidges: true, coastalMild: false),
      posterAssetPath: 'assets/images/trails/west_highland_way_topo.jpeg',
      trackAssetPath: 'assets/trails/west_highland_way.json',
      mwisUrl: 'https://www.mwis.org.uk/scottish-forecast/WH',
      metOfficeUrl:
          'https://www.metoffice.gov.uk/weather/specialist-forecasts/mountain/west-highlands',
      saisUrl: 'https://www.sais.gov.uk/lochaber/',
      startPoint: const TrailEndpoint(
        name: 'Milngavie',
        lat: 55.9417,
        lon: -4.3168,
        nearestHub: 'Milngavie Rail Station',
        publicTransportReturnNote:
            'ScotRail West Highland Line runs Fort William → Glasgow Queen St (3h 50m), or Citylink 915/916 bus.',
      ),
      endPoint: const TrailEndpoint(
        name: 'Fort William',
        lat: 56.8198,
        lon: -5.1052,
        nearestHub: 'Fort William Rail & Bus',
        publicTransportReturnNote:
            'Direct ScotRail trains & Citylink 915/916 coaches back to Glasgow / Milngavie.',
      ),
      stops: const [
        TrailStop(id: 'whw_start', name: 'Milngavie', km: 0.0, eleM: 52, lat: 55.9417, lon: -4.3168, defaultStayType: TrailStayType.roof),
        TrailStop(id: 'whw_drymen', name: 'Drymen', km: 19.3, eleM: 65, lat: 56.0658, lon: -4.4480, defaultStayType: TrailStayType.site),
        TrailStop(id: 'whw_rowardennan', name: 'Rowardennan', km: 43.5, eleM: 22, lat: 56.1538, lon: -4.6365, defaultStayType: TrailStayType.roof),
        TrailStop(id: 'whw_inverarnan', name: 'Inverarnan', km: 65.0, eleM: 42, lat: 56.3192, lon: -4.7254, defaultStayType: TrailStayType.site),
        TrailStop(id: 'whw_tyndrum', name: 'Tyndrum', km: 85.3, eleM: 240, lat: 56.4335, lon: -4.7120, defaultStayType: TrailStayType.site),
        TrailStop(id: 'whw_bridge_of_orchy', name: 'Bridge of Orchy', km: 96.0, eleM: 175, lat: 56.5172, lon: -4.7697, defaultStayType: TrailStayType.wild),
        TrailStop(id: 'whw_kingshouse', name: 'Kingshouse', km: 115.5, eleM: 245, lat: 56.6522, lon: -4.8384, defaultStayType: TrailStayType.wild),
        TrailStop(id: 'whw_kinlochleven', name: 'Kinlochleven', km: 129.8, eleM: 25, lat: 56.7147, lon: -4.9623, defaultStayType: TrailStayType.site),
        TrailStop(id: 'whw_fort_william', name: 'Fort William', km: 154.0, eleM: 10, lat: 56.8198, lon: -5.1052, defaultStayType: TrailStayType.roof),
      ],
      pois: const [
        TrailPoi(
          id: 'whw_poi_balmaha',
          name: 'Balmaha (Oak Tree Inn & Shop)',
          km: 31.0,
          lat: 56.0835,
          lon: -4.5390,
          eleM: 20,
          category: TrailPoiCategory.pub,
          note: 'Oak Tree Inn, village shop & public water tap before Loch Lomond’s east shore.',
          tags: ['🍺 Pub', '🛒 Shop', '💧 Tap'],
        ),
        TrailPoi(
          id: 'whw_poi_ll_permit',
          name: 'Loch Lomond Camping Management Zone',
          km: 36.0,
          lat: 56.1180,
          lon: -4.5880,
          eleM: 35,
          category: TrailPoiCategory.warning,
          note: 'Permit required 1 Mar–30 Sep along east Loch Lomond shore — book ahead online.',
          bookAhead: true,
          tags: ['🎟️ Permit', 'Book Ahead'],
        ),
        TrailPoi(
          id: 'whw_poi_inversnaid',
          name: 'Inversnaid Hotel',
          km: 54.0,
          lat: 56.2450,
          lon: -4.6820,
          eleM: 45,
          category: TrailPoiCategory.water,
          note: 'Hotel bar, food & water refill halfway along the rugged lochside path.',
          tags: ['🍺 Bar', '💧 Water'],
        ),
        TrailPoi(
          id: 'whw_poi_tyndrum',
          name: 'Tyndrum (Green Welly Stop)',
          km: 85.3,
          lat: 56.4335,
          lon: -4.7120,
          eleM: 240,
          category: TrailPoiCategory.shop,
          note: 'Green Welly Stop & camping shop — main resupply & fuel stop before Rannoch Moor.',
          tags: ['🛒 Resupply', '⛽ Gas', '🛏️ Bunkhouse'],
        ),
        TrailPoi(
          id: 'whw_poi_kingshouse',
          name: 'Kingshouse Hotel & Bunkhouse',
          km: 115.5,
          lat: 56.6522,
          lon: -4.8384,
          eleM: 245,
          category: TrailPoiCategory.hostel,
          note: 'Iconic Glen Coe hotel, walkers’ bar & wild-camp pitches by the River Etive (book rooms early).',
          bookAhead: true,
          tags: ['🍺 Bar', '⛺ Wild', '🛏️ Bunkhouse'],
        ),
        TrailPoi(
          id: 'whw_poi_kinlochleven',
          name: 'Kinlochleven (Co-op & Pubs)',
          km: 129.8,
          lat: 56.7147,
          lon: -4.9623,
          eleM: 25,
          category: TrailPoiCategory.shop,
          note: 'Co-op supermarket, Blackwater Hostel & pubs — last resupply before Fort William.',
          tags: ['🛒 Co-op', '🍺 Pubs', '🛏️ Hostels'],
        ),
      ],
    ),
    TrailRoute(
      id: 'great_glen_way',
      name: 'Great Glen Way',
      subtitle: 'Fort William → Inverness',
      category: TrailCategory.thruHike,
      waymarkerType: TrailWaymarkerType.lochRidge,
      region: 'Great Glen',
      distanceKm: 127.0,
      ascentM: 1850,
      highPointM: 435,
      defaultDays: 5,
      synopsis:
          'Coast-to-coast Highland fault line linking Caledonian Canal towpaths with panoramic forestry & high ridges above Loch Ness.',
      typicalDaysLabel: '4–6d',
      annualHikersLabel: '~4.5k/yr',
      bestMonthsLabel: 'Best: Apr–Oct',
      microBadges: const ['⛺ Wild OK', '🛒 Gaps', '💧 Canal/Burns', '⛰️ High Opt'],
      monthlySeason: _ukStandardSeason(highlandMidges: true, coastalMild: false),
      posterAssetPath: 'assets/images/trails/great_glen_way_topo.jpeg',
      trackAssetPath: 'assets/trails/great_glen_way.json',
      mwisUrl: 'https://www.mwis.org.uk/scottish-forecast/NW',
      metOfficeUrl:
          'https://www.metoffice.gov.uk/weather/specialist-forecasts/mountain/nw-highlands',
      variant: const TrailVariantSpec(
        id: 'ggw_high_route',
        startStopId: 'ggw_fort_augustus',
        endStopId: 'ggw_drumnadrochit',
        lowLabel: 'Low Route',
        highLabel: 'High Route',
        highExtraKm: 3.5,
        highExtraAscentM: 310,
        highPointEleM: 435,
      ),
      startPoint: const TrailEndpoint(
        name: 'Fort William',
        lat: 56.8198,
        lon: -5.1052,
        nearestHub: 'Fort William Rail & Bus',
        publicTransportReturnNote:
            'Citylink 919 coach links Inverness Bus Station ↔ Fort William along Loch Ness (approx. 1h 55m).',
      ),
      endPoint: const TrailEndpoint(
        name: 'Inverness',
        lat: 57.4778,
        lon: -4.2247,
        nearestHub: 'Inverness Rail & Bus',
        publicTransportReturnNote:
            'Citylink 919 direct back to Fort William; ScotRail Highland Main Line south.',
      ),
      stops: const [
        TrailStop(id: 'ggw_start', name: 'Fort William', km: 0.0, eleM: 10, lat: 56.8198, lon: -5.1052, defaultStayType: TrailStayType.roof),
        TrailStop(id: 'ggw_gairlochy', name: 'Gairlochy', km: 17.5, eleM: 35, lat: 56.9125, lon: -4.9912, defaultStayType: TrailStayType.wild),
        TrailStop(id: 'ggw_clunes', name: 'Clunes', km: 27.0, eleM: 45, lat: 56.9820, lon: -4.9250, defaultStayType: TrailStayType.wild),
        TrailStop(id: 'ggw_laggan', name: 'Laggan Locks', km: 39.5, eleM: 48, lat: 57.0820, lon: -4.7810, defaultStayType: TrailStayType.site),
        TrailStop(id: 'ggw_fort_augustus', name: 'Fort Augustus', km: 52.0, eleM: 42, lat: 57.1450, lon: -4.6810, defaultStayType: TrailStayType.roof),
        TrailStop(id: 'ggw_invermoriston', name: 'Invermoriston', km: 64.5, eleM: 65, lat: 57.2180, lon: -4.5850, defaultStayType: TrailStayType.site),
        TrailStop(id: 'ggw_drumnadrochit', name: 'Drumnadrochit', km: 93.0, eleM: 45, lat: 57.3350, lon: -4.4760, defaultStayType: TrailStayType.roof),
        TrailStop(id: 'ggw_abriachan', name: 'Abriachan', km: 108.0, eleM: 245, lat: 57.3880, lon: -4.3950, defaultStayType: TrailStayType.wild),
        TrailStop(id: 'ggw_inverness', name: 'Inverness', km: 127.0, eleM: 12, lat: 57.4778, lon: -4.2247, defaultStayType: TrailStayType.roof),
      ],
      pois: const [
        TrailPoi(
          id: 'ggw_poi_gairlochy',
          name: 'Gairlochy Canal Facilities',
          km: 17.5,
          lat: 56.9125,
          lon: -4.9912,
          eleM: 35,
          category: TrailPoiCategory.water,
          note: 'No shop · Scottish Canals key unlocks showers & drying room; good canal-side camp pitches.',
          tags: ['🚫 No Shop', '🚿 Key Shower', '⛺ Wild'],
        ),
        TrailPoi(
          id: 'ggw_poi_laggan',
          name: 'Laggan Locks & Eagle Barge Inn',
          km: 39.5,
          lat: 57.0820,
          lon: -4.7810,
          eleM: 48,
          category: TrailPoiCategory.pub,
          note: 'The Eagle Barge Inn — great food & dogs; no grocery shop · Saddle Mountain Hostel nearby.',
          bookAhead: true,
          tags: ['🍺 Eagle Barge', '🚫 No Shop', '🛏️ Hostel'],
        ),
        TrailPoi(
          id: 'ggw_poi_fort_augustus',
          name: 'Fort Augustus',
          km: 52.0,
          lat: 57.1450,
          lon: -4.6810,
          eleM: 42,
          category: TrailPoiCategory.shop,
          note: 'Co-op, cafes, hostels, and canal facilities at the southern tip of Loch Ness.',
          tags: ['🛒 Co-op', '☕ Cafes', '🛏️ Hostels'],
        ),
        TrailPoi(
          id: 'ggw_poi_invermoriston',
          name: 'Invermoriston',
          km: 64.5,
          lat: 57.2180,
          lon: -4.5850,
          eleM: 65,
          category: TrailPoiCategory.pub,
          note: 'Village shop & Glenmoriston Arms pub; junction for the High Route ridge option.',
          tags: ['🛒 Shop', '🍺 Pub', '⛰️ High Route'],
        ),
        TrailPoi(
          id: 'ggw_poi_drumnadrochit',
          name: 'Drumnadrochit',
          km: 93.0,
          lat: 57.3350,
          lon: -4.4760,
          eleM: 45,
          category: TrailPoiCategory.shop,
          note: 'Co-op supermarket, Loch Ness Backpackers hostel, and B&Bs.',
          tags: ['🛒 Co-op', '🛏️ Hostels'],
        ),
      ],
    ),
    TrailRoute(
      id: 'pennine_way_south',
      name: 'Pennine Way — South',
      subtitle: 'Edale → Horton-in-Ribblesdale',
      category: TrailCategory.thruHike,
      waymarkerType: TrailWaymarkerType.acorn,
      region: 'Peak District & Dales',
      distanceKm: 132.0,
      ascentM: 3420,
      highPointM: 694,
      defaultDays: 5,
      synopsis:
          'Peat-moorland gritstone spine across Kinder Scout, Bleaklow, and the Yorkshire Dales limestone finishing under Pen-y-ghent.',
      typicalDaysLabel: '4–6d',
      annualHikersLabel: '~10k/yr',
      bestMonthsLabel: 'Best: May–Sep',
      microBadges: const ['⛺ Wild High', '🛒 Sparse', '🥾 Peat Moor'],
      monthlySeason: _ukStandardSeason(highlandMidges: false, coastalMild: false),
      posterAssetPath: 'assets/images/trails/pennine_way_south_topo.jpeg',
      trackAssetPath: 'assets/trails/pennine_way_south.json',
      mwisUrl: 'https://www.mwis.org.uk/english-welsh-forecast/PD',
      metOfficeUrl:
          'https://www.metoffice.gov.uk/weather/specialist-forecasts/mountain/peak-district',
      startPoint: const TrailEndpoint(
        name: 'Edale',
        lat: 53.3652,
        lon: -1.8165,
        nearestHub: 'Edale Rail Station',
        publicTransportReturnNote:
            'Settle–Carlisle line from Horton-in-Ribblesdale → Leeds, then Northern Hope Valley line to Edale.',
      ),
      endPoint: const TrailEndpoint(
        name: 'Horton-in-Ribblesdale',
        lat: 54.1485,
        lon: -2.2950,
        nearestHub: 'Horton-in-Ribblesdale Rail',
        publicTransportReturnNote:
            'Direct Settle–Carlisle trains south to Leeds & Sheffield.',
      ),
      stops: const [
        TrailStop(id: 'pws_start', name: 'Edale', km: 0.0, eleM: 255, lat: 53.3652, lon: -1.8165, defaultStayType: TrailStayType.roof),
        TrailStop(id: 'pws_crowden', name: 'Crowden', km: 26.0, eleM: 230, lat: 53.4898, lon: -1.8425, defaultStayType: TrailStayType.site),
        TrailStop(id: 'pws_standedge', name: 'Standedge', km: 42.5, eleM: 410, lat: 53.6120, lon: -1.9750, defaultStayType: TrailStayType.wild),
        TrailStop(id: 'pws_hebden', name: 'Hebden Bridge', km: 64.0, eleM: 115, lat: 53.7418, lon: -2.0112, defaultStayType: TrailStayType.roof),
        TrailStop(id: 'pws_gargrave', name: 'Gargrave', km: 98.0, eleM: 145, lat: 53.9820, lon: -2.0780, defaultStayType: TrailStayType.roof),
        TrailStop(id: 'pws_malham', name: 'Malham', km: 110.0, eleM: 205, lat: 54.0610, lon: -2.1540, defaultStayType: TrailStayType.site),
        TrailStop(id: 'pws_horton', name: 'Horton-in-Ribblesdale', km: 132.0, eleM: 245, lat: 54.1485, lon: -2.2950, defaultStayType: TrailStayType.roof),
      ],
      pois: const [
        TrailPoi(
          id: 'pws_poi_edale',
          name: 'Edale (YHA & Penny Pot Cafe)',
          km: 0.0,
          lat: 53.3652,
          lon: -1.8165,
          eleM: 255,
          category: TrailPoiCategory.hostel,
          note: 'Old Nag’s Head official start, YHA Edale & station cafe.',
          tags: ['🛏️ YHA', '☕ Cafe'],
        ),
        TrailPoi(
          id: 'pws_poi_crowden',
          name: 'Crowden Campsite',
          km: 26.0,
          lat: 53.4898,
          lon: -1.8425,
          eleM: 230,
          category: TrailPoiCategory.wildCamp,
          note: 'No village shop between Edale and Marsden/Hebden Bridge — carry 24h rations.',
          tags: ['⛺ Site', '🚫 No Shop'],
        ),
        TrailPoi(
          id: 'pws_poi_hebden',
          name: 'Hebden Bridge',
          km: 64.0,
          lat: 53.7418,
          lon: -2.0112,
          eleM: 115,
          category: TrailPoiCategory.shop,
          note: 'Full valley resupply: Co-op, outdoor gear shops, cafes & hostels.',
          tags: ['🛒 Co-op', '🍺 Pubs'],
        ),
        TrailPoi(
          id: 'pws_poi_malham',
          name: 'Malham (YHA & Buck Inn)',
          km: 110.0,
          lat: 54.0610,
          lon: -2.1540,
          eleM: 205,
          category: TrailPoiCategory.hostel,
          note: 'YHA Malham, pubs & campsite below Malham Cove — book summer weekends early.',
          bookAhead: true,
          tags: ['🛏️ YHA', '🍺 Pub', '💧 Tap'],
        ),
      ],
    ),
    TrailRoute(
      id: 'pennine_way_north',
      name: 'Pennine Way — North',
      subtitle: 'Middleton-in-Teesdale → Kirk Yetholm',
      category: TrailCategory.thruHike,
      waymarkerType: TrailWaymarkerType.acorn,
      region: 'North Pennines & Cheviots',
      distanceKm: 185.0,
      ascentM: 3890,
      highPointM: 893,
      defaultDays: 7,
      synopsis:
          'Remote northern backbone over High Cup Nick, Cross Fell (893m), Hadrian’s Wall crags, and the border Cheviot ridge.',
      typicalDaysLabel: '6–8d',
      annualHikersLabel: '~10k/yr',
      bestMonthsLabel: 'Best: May–Sep',
      microBadges: const ['🏚️ Bothy', '🛒 Sparse', '💧 Carry 2L+'],
      monthlySeason: _ukStandardSeason(highlandMidges: false, coastalMild: false),
      posterAssetPath: 'assets/images/trails/pennine_way_north_topo.jpeg',
      trackAssetPath: 'assets/trails/pennine_way_north.json',
      mwisUrl: 'https://www.mwis.org.uk/english-welsh-forecast/YD',
      metOfficeUrl:
          'https://www.metoffice.gov.uk/weather/specialist-forecasts/mountain/yorkshire-dales',
      startPoint: const TrailEndpoint(
        name: 'Middleton-in-Teesdale',
        lat: 54.6238,
        lon: -2.0792,
        nearestHub: 'Darlington Rail + Bus 95',
        publicTransportReturnNote:
            'Borders Buses 67 from Kirk Yetholm → Kelso/Berwick, then LNER East Coast Main Line south.',
      ),
      endPoint: const TrailEndpoint(
        name: 'Kirk Yetholm',
        lat: 55.5458,
        lon: -2.2845,
        nearestHub: 'Kelso / Berwick-upon-Tweed',
        publicTransportReturnNote:
            'Borders Buses 67 to Kelso & Berwick-upon-Tweed for rail connections.',
      ),
      stops: const [
        TrailStop(id: 'pwn_start', name: 'Middleton-in-Teesdale', km: 0.0, eleM: 225, lat: 54.6238, lon: -2.0792, defaultStayType: TrailStayType.roof),
        TrailStop(id: 'pwn_dufton', name: 'Dufton', km: 34.0, eleM: 210, lat: 54.6185, lon: -2.4820, defaultStayType: TrailStayType.roof),
        TrailStop(id: 'pwn_alston', name: 'Alston', km: 66.0, eleM: 290, lat: 54.8120, lon: -2.4410, defaultStayType: TrailStayType.roof),
        TrailStop(id: 'pwn_greenhead', name: 'Greenhead', km: 92.0, eleM: 165, lat: 54.9850, lon: -2.5150, defaultStayType: TrailStayType.site),
        TrailStop(id: 'pwn_once_brewed', name: 'Once Brewed', km: 103.5, eleM: 295, lat: 55.0010, lon: -2.3850, defaultStayType: TrailStayType.roof),
        TrailStop(id: 'pwn_bellingham', name: 'Bellingham', km: 124.0, eleM: 130, lat: 55.1420, lon: -2.2560, defaultStayType: TrailStayType.site),
        TrailStop(id: 'pwn_byrness', name: 'Byrness', km: 148.0, eleM: 220, lat: 55.2980, lon: -2.4480, defaultStayType: TrailStayType.wild),
        TrailStop(id: 'pwn_kirk_yetholm', name: 'Kirk Yetholm', km: 185.0, eleM: 115, lat: 55.5458, lon: -2.2845, defaultStayType: TrailStayType.roof),
      ],
      pois: const [
        TrailPoi(
          id: 'pwn_poi_gregs_hut',
          name: "Greg's Hut Bothy (Cross Fell)",
          km: 52.0,
          lat: 54.7180,
          lon: -2.4780,
          eleM: 685,
          category: TrailPoiCategory.bothy,
          note: 'MBA stone bothy on Cross Fell’s north shoulder — lifesaver in clag/gales, no shop.',
          tags: ['🏚️ Bothy', '💧 Stream'],
        ),
        TrailPoi(
          id: 'pwn_poi_alston',
          name: 'Alston (Spar & YHA)',
          km: 66.0,
          lat: 54.8120,
          lon: -2.4410,
          eleM: 290,
          category: TrailPoiCategory.shop,
          note: 'Key resupply town (Spar, bakery, pubs & YHA Alston).',
          tags: ['🛒 Spar', '🛏️ YHA', '🍺 Pub'],
        ),
        TrailPoi(
          id: 'pwn_poi_once_brewed',
          name: 'The Sill / YHA Once Brewed',
          km: 103.5,
          lat: 55.0010,
          lon: -2.3850,
          eleM: 295,
          category: TrailPoiCategory.hostel,
          note: 'Modern YHA, cafe, drying room & Twice Brewed Inn nearby.',
          bookAhead: true,
          tags: ['🛏️ YHA', '🍺 Pub', '💧 Tap'],
        ),
        TrailPoi(
          id: 'pwn_poi_cheviots_water',
          name: 'Cheviots Waterless Ridge (Byrness → Kirk Yetholm)',
          km: 164.0,
          lat: 55.3950,
          lon: -2.2920,
          eleM: 520,
          category: TrailPoiCategory.warning,
          note: '27-mile Cheviot ridge has no shops & scarce reliable water — carry 2L+ from Byrness; two small refuge huts only.',
          tags: ['💧 Carry 2L+', '🚫 No Shop', '🏚️ Refuge'],
        ),
      ],
    ),
    TrailRoute(
      id: 'st_cuthberts_way',
      name: "St Cuthbert's Way",
      subtitle: 'Melrose → Lindisfarne',
      category: TrailCategory.thruHike,
      waymarkerType: TrailWaymarkerType.cross,
      region: 'Scottish Borders & Northumberland',
      distanceKm: 100.5,
      ascentM: 1960,
      highPointM: 368,
      defaultDays: 5,
      synopsis:
          'Rolling Borders pilgrimage from Melrose Abbey over the Eildons and Cheviot foothills to Holy Island’s tidal causeway.',
      typicalDaysLabel: '4–5d',
      annualHikersLabel: '~3k/yr',
      bestMonthsLabel: 'Best: Apr–Oct',
      microBadges: const ['⛺ Wild OK', '🛒 Towns', '🌊 Tide Finish'],
      monthlySeason: _ukStandardSeason(highlandMidges: false, coastalMild: true),
      posterAssetPath: 'assets/images/trails/st_cuthberts_way_topo.jpeg',
      trackAssetPath: 'assets/trails/st_cuthberts_way.json',
      mwisUrl: 'https://www.mwis.org.uk/scottish-forecast/SU',
      metOfficeUrl:
          'https://www.metoffice.gov.uk/weather/specialist-forecasts/mountain',
      startPoint: const TrailEndpoint(
        name: 'Melrose',
        lat: 55.5985,
        lon: -2.7225,
        nearestHub: 'Tweedbank Rail (Borders Railway)',
        publicTransportReturnNote:
            'Borders Buses 477 from Holy Island (tide-dependent) → Berwick-upon-Tweed, then bus/train.',
      ),
      endPoint: const TrailEndpoint(
        name: 'Lindisfarne',
        lat: 55.6710,
        lon: -1.8015,
        nearestHub: 'Berwick-upon-Tweed Rail',
        publicTransportReturnNote:
            'Check Lindisfarne Causeway safe crossing times; bus 477 links Holy Island to Berwick Rail.',
      ),
      stops: const [
        TrailStop(id: 'scw_start', name: 'Melrose', km: 0.0, eleM: 105, lat: 55.5985, lon: -2.7225, defaultStayType: TrailStayType.roof),
        TrailStop(id: 'scw_st_boswells', name: 'St Boswells', km: 9.0, eleM: 75, lat: 55.5735, lon: -2.6520, defaultStayType: TrailStayType.site),
        TrailStop(id: 'scw_jedburgh', name: 'Jedburgh', km: 26.5, eleM: 95, lat: 55.4775, lon: -2.5555, defaultStayType: TrailStayType.roof),
        TrailStop(id: 'scw_morebattle', name: 'Morebattle', km: 43.0, eleM: 110, lat: 55.5020, lon: -2.3750, defaultStayType: TrailStayType.site),
        TrailStop(id: 'scw_kirk_yetholm', name: 'Kirk Yetholm', km: 55.5, eleM: 115, lat: 55.5458, lon: -2.2845, defaultStayType: TrailStayType.roof),
        TrailStop(id: 'scw_wooler', name: 'Wooler', km: 75.5, eleM: 85, lat: 55.5465, lon: -2.0150, defaultStayType: TrailStayType.site),
        TrailStop(id: 'scw_fenwick', name: 'Fenwick', km: 91.0, eleM: 45, lat: 55.6435, lon: -1.8725, defaultStayType: TrailStayType.wild),
        TrailStop(id: 'scw_lindisfarne', name: 'Lindisfarne', km: 100.5, eleM: 8, lat: 55.6710, lon: -1.8015, defaultStayType: TrailStayType.roof),
      ],
      pois: const [
        TrailPoi(
          id: 'scw_poi_harestanes',
          name: 'Harestanes Countryside Visitor Centre',
          km: 21.0,
          lat: 55.5120,
          lon: -2.5920,
          eleM: 110,
          category: TrailPoiCategory.pub,
          note: 'Cafe, toilets & water tap along the River Teviot before Jedburgh.',
          tags: ['☕ Cafe', '💧 Tap'],
        ),
        TrailPoi(
          id: 'scw_poi_wooler',
          name: 'Wooler (Co-op & YHA)',
          km: 75.5,
          lat: 55.5465,
          lon: -2.0150,
          eleM: 85,
          category: TrailPoiCategory.shop,
          note: 'Last supermarket resupply & YHA Wooler before the coastal push to Lindisfarne.',
          tags: ['🛒 Co-op', '🛏️ YHA', '🍺 Pubs'],
        ),
        TrailPoi(
          id: 'scw_poi_causeway',
          name: 'Lindisfarne Tidal Causeway',
          km: 97.5,
          lat: 55.6620,
          lon: -1.8350,
          eleM: 5,
          category: TrailPoiCategory.warning,
          note: 'Causeway tide window required — check Northumberland County Council safe crossing times & book island B&Bs early.',
          bookAhead: true,
          tags: ['🌊 Tide Window', 'Book Ahead'],
        ),
      ],
    ),
    TrailRoute(
      id: 'hadrians_wall_path',
      name: "Hadrian's Wall Path",
      subtitle: 'Wallsend → Bowness-on-Solway',
      category: TrailCategory.thruHike,
      waymarkerType: TrailWaymarkerType.wallTurret,
      region: 'Hadrianic Frontier',
      distanceKm: 135.0,
      ascentM: 1580,
      highPointM: 345,
      defaultDays: 6,
      synopsis:
          'Coast-to-coast Roman frontier trail across Newcastle, rolling Whin Sill crags at Steel Rigg, and the Solway Firth marshes.',
      typicalDaysLabel: '5–7d',
      annualHikersLabel: '~12k/yr',
      bestMonthsLabel: 'Best: Apr–Oct',
      microBadges: const ['🛏️ Hostels', '🛒 Frequent', '💧 Taps'],
      monthlySeason: _ukStandardSeason(highlandMidges: false, coastalMild: true),
      posterAssetPath: 'assets/images/trails/hadrians_wall_path_topo.jpeg',
      trackAssetPath: 'assets/trails/hadrians_wall_path.json',
      mwisUrl: 'https://www.mwis.org.uk/english-welsh-forecast/LD',
      metOfficeUrl:
          'https://www.metoffice.gov.uk/weather/specialist-forecasts/mountain',
      startPoint: const TrailEndpoint(
        name: 'Wallsend',
        lat: 54.9892,
        lon: -1.5315,
        nearestHub: 'Wallsend Metro & Newcastle Central',
        publicTransportReturnNote:
            'Stagecoach 93 from Bowness-on-Solway → Carlisle, then Northern Tyne Valley Rail to Newcastle.',
      ),
      endPoint: const TrailEndpoint(
        name: 'Bowness-on-Solway',
        lat: 54.9485,
        lon: -3.2145,
        nearestHub: 'Carlisle Rail Station',
        publicTransportReturnNote:
            'Bus 93 to Carlisle, then hourly Tyne Valley Rail east to Newcastle & Wallsend Metro.',
      ),
      stops: const [
        TrailStop(id: 'hwp_start', name: 'Wallsend', km: 0.0, eleM: 25, lat: 54.9892, lon: -1.5315, defaultStayType: TrailStayType.roof),
        TrailStop(id: 'hwp_heddon', name: 'Heddon-on-the-Wall', km: 24.0, eleM: 135, lat: 54.9965, lon: -1.7870, defaultStayType: TrailStayType.site),
        TrailStop(id: 'hwp_chollerford', name: 'Chollerford', km: 48.0, eleM: 65, lat: 55.0275, lon: -2.1325, defaultStayType: TrailStayType.roof),
        TrailStop(id: 'hwp_once_brewed', name: 'Once Brewed', km: 68.0, eleM: 295, lat: 55.0020, lon: -2.3850, defaultStayType: TrailStayType.roof),
        TrailStop(id: 'hwp_walton', name: 'Walton', km: 95.0, eleM: 95, lat: 54.9585, lon: -2.7520, defaultStayType: TrailStayType.site),
        TrailStop(id: 'hwp_carlisle', name: 'Carlisle', km: 112.0, eleM: 25, lat: 54.8925, lon: -2.9360, defaultStayType: TrailStayType.roof),
        TrailStop(id: 'hwp_bowness', name: 'Bowness-on-Solway', km: 135.0, eleM: 12, lat: 54.9485, lon: -3.2145, defaultStayType: TrailStayType.roof),
      ],
      pois: const [
        TrailPoi(
          id: 'hwp_poi_chollerford',
          name: 'Chollerford (George Hotel & Shop)',
          km: 48.0,
          lat: 55.0275,
          lon: -2.1325,
          eleM: 65,
          category: TrailPoiCategory.pub,
          note: 'River North Tyne crossing with hotel bar, village shop & Humshaugh nearby.',
          tags: ['🍺 Hotel', '🛒 Shop'],
        ),
        TrailPoi(
          id: 'hwp_poi_once_brewed',
          name: 'Once Brewed / The Sill',
          km: 68.0,
          lat: 55.0020,
          lon: -2.3850,
          eleM: 295,
          category: TrailPoiCategory.hostel,
          note: 'YHA Once Brewed, The Sill visitor centre cafe & Twice Brewed Inn right below Steel Rigg.',
          bookAhead: true,
          tags: ['🛏️ YHA', '🍺 Inn', '💧 Tap'],
        ),
        TrailPoi(
          id: 'hwp_poi_carlisle',
          name: 'Carlisle City Centre',
          km: 112.0,
          lat: 54.8925,
          lon: -2.9360,
          eleM: 25,
          category: TrailPoiCategory.shop,
          note: 'Full supermarkets, gear shops, rail hub & hotels before the Solway Firth finale.',
          tags: ['🛒 Supermarkets', '🚆 Rail'],
        ),
      ],
    ),
    TrailRoute(
      id: 'ben_nevis_cmd',
      name: 'Ben Nevis via CMD Arête',
      subtitle: 'North Face Car Park → 1,345m Loop',
      category: TrailCategory.peak,
      waymarkerType: TrailWaymarkerType.mountainPin,
      region: 'Lochaber',
      distanceKm: 17.5,
      ascentM: 1505,
      highPointM: 1345,
      defaultDays: 1,
      synopsis:
          'Britain’s finest big-mountain ridge day: granite scrambling along the Carn Mor Dearg Arête onto the 1,345m Ben Nevis summit plateau.',
      typicalDaysLabel: '1d (7–9h)',
      annualHikersLabel: '~15k/yr',
      bestMonthsLabel: 'Best: May–Sep',
      microBadges: const ['⛰️ Grade 1 Scramble', '💧 Lower Burns', '❄️ Winter Ice'],
      monthlySeason: _ukStandardSeason(highlandMidges: true, coastalMild: false),
      posterAssetPath: 'assets/images/trails/ben_nevis_cmd_topo.jpeg',
      trackAssetPath: 'assets/trails/ben_nevis_cmd.json',
      mwisUrl: 'https://www.mwis.org.uk/scottish-forecast/WH',
      metOfficeUrl:
          'https://www.metoffice.gov.uk/weather/specialist-forecasts/mountain/west-highlands',
      saisUrl: 'https://www.sais.gov.uk/lochaber/',
      startPoint: const TrailEndpoint(
        name: 'North Face Car Park',
        lat: 56.8350,
        lon: -5.0338,
        nearestHub: 'Fort William Rail & Bus',
        publicTransportReturnNote:
            'Circular mountain route returning to North Face Car Park (10 min drive from Fort William).',
      ),
      endPoint: const TrailEndpoint(
        name: 'North Face Car Park',
        lat: 56.8350,
        lon: -5.0338,
        nearestHub: 'Fort William Rail & Bus',
        publicTransportReturnNote:
            'Local taxi or Shiel Buses N41 from Torlundy back into Fort William.',
      ),
      stops: const [
        TrailStop(id: 'ben_start', name: 'North Face Car Park', km: 0.0, eleM: 95, lat: 56.8350, lon: -5.0338, defaultStayType: TrailStayType.site),
        TrailStop(id: 'ben_cic', name: 'CIC Hut', km: 4.5, eleM: 680, lat: 56.8050, lon: -5.0080, defaultStayType: TrailStayType.wild),
        TrailStop(id: 'ben_cmd', name: 'Carn Mor Dearg', km: 7.2, eleM: 1220, lat: 56.8055, lon: -4.9865, defaultStayType: TrailStayType.wild),
        TrailStop(id: 'ben_summit', name: 'Ben Nevis Summit', km: 9.8, eleM: 1345, lat: 56.7969, lon: -5.0036, defaultStayType: TrailStayType.wild),
        TrailStop(id: 'ben_end', name: 'North Face Car Park', km: 17.5, eleM: 95, lat: 56.8350, lon: -5.0338, defaultStayType: TrailStayType.roof),
      ],
      pois: const [
        TrailPoi(
          id: 'ben_poi_cic',
          name: 'CIC Memorial Hut',
          km: 4.5,
          lat: 56.8050,
          lon: -5.0080,
          eleM: 680,
          category: TrailPoiCategory.bothy,
          note: 'Private SMC climbing hut (not an open bothy) — last reliable Allt a’ Mhuilinn water fill.',
          tags: ['💧 Water', '🚫 Private Hut'],
        ),
        TrailPoi(
          id: 'ben_poi_summit',
          name: 'Ben Nevis Summit Shelter',
          km: 9.8,
          lat: 56.7969,
          lon: -5.0036,
          eleM: 1345,
          category: TrailPoiCategory.warning,
          note: '1,345m plateau can hold snow patches into July; strict compass bearings needed off summit in clag.',
          tags: ['🧭 Nav in Clag', '❄️ Late Snow'],
        ),
      ],
    ),
    TrailRoute(
      id: 'helvellyn_striding_edge',
      name: 'Helvellyn via Striding Edge',
      subtitle: 'Glenridding → 950m Ridge Loop',
      category: TrailCategory.peak,
      waymarkerType: TrailWaymarkerType.mountainPin,
      region: 'Lake District',
      distanceKm: 14.5,
      ascentM: 915,
      highPointM: 950,
      defaultDays: 1,
      synopsis:
          'Classic Lake District horseshoe ascending narrow Striding Edge to Helvellyn’s 950m summit and descending Swirral Edge past Red Tarn.',
      typicalDaysLabel: '1d (5–6h)',
      annualHikersLabel: '~100k/yr',
      bestMonthsLabel: 'Best: Apr–Oct',
      microBadges: const ['⛰️ Grade 1 Scramble', '🍺 Glenridding', '💧 Red Tarn'],
      monthlySeason: _ukStandardSeason(highlandMidges: false, coastalMild: false),
      posterAssetPath: 'assets/images/trails/helvellyn_striding_edge_topo.jpeg',
      trackAssetPath: 'assets/trails/helvellyn_striding_edge.json',
      mwisUrl: 'https://www.mwis.org.uk/english-welsh-forecast/LD',
      metOfficeUrl:
          'https://www.metoffice.gov.uk/weather/specialist-forecasts/mountain/lake-district',
      startPoint: const TrailEndpoint(
        name: 'Glenridding',
        lat: 54.5446,
        lon: -2.9502,
        nearestHub: 'Penrith Rail + Stagecoach 508',
        publicTransportReturnNote:
            'Circular ridge loop returning to Glenridding. Stagecoach 508 links Penrith ↔ Glenridding ↔ Windermere.',
      ),
      endPoint: const TrailEndpoint(
        name: 'Glenridding',
        lat: 54.5446,
        lon: -2.9502,
        nearestHub: 'Penrith Rail + Stagecoach 508',
        publicTransportReturnNote:
            'Stagecoach 508 departs Glenridding Car Park for Penrith & Windermere.',
      ),
      stops: const [
        TrailStop(id: 'hel_start', name: 'Glenridding', km: 0.0, eleM: 150, lat: 54.5446, lon: -2.9502, defaultStayType: TrailStayType.roof),
        TrailStop(id: 'hel_hole', name: 'Hole-in-the-Wall', km: 4.4, eleM: 775, lat: 54.5190, lon: -2.9990, defaultStayType: TrailStayType.wild),
        TrailStop(id: 'hel_summit', name: 'Helvellyn Summit', km: 6.8, eleM: 950, lat: 54.5270, lon: -3.0165, defaultStayType: TrailStayType.wild),
        TrailStop(id: 'hel_red_tarn', name: 'Red Tarn', km: 8.8, eleM: 720, lat: 54.5320, lon: -3.0010, defaultStayType: TrailStayType.wild),
        TrailStop(id: 'hel_end', name: 'Glenridding', km: 14.5, eleM: 150, lat: 54.5446, lon: -2.9502, defaultStayType: TrailStayType.roof),
      ],
      pois: const [
        TrailPoi(
          id: 'hel_poi_glenridding',
          name: 'Glenridding (Travellers Rest & Shop)',
          km: 0.0,
          lat: 54.5446,
          lon: -2.9502,
          eleM: 150,
          category: TrailPoiCategory.pub,
          note: 'Village shop, gear store, cafes & pubs at the trailhead.',
          tags: ['🛒 Shop', '🍺 Pub', '☕ Cafe'],
        ),
        TrailPoi(
          id: 'hel_poi_striding',
          name: 'Striding Edge Crest',
          km: 5.5,
          lat: 54.5235,
          lon: -3.0080,
          eleM: 860,
          category: TrailPoiCategory.warning,
          note: 'Exposed Grade 1 knife-edge arête — avoid or take lower path in >35 mph gusts or ice.',
          tags: ['⚠️ Exposed Crest', 'Grade 1'],
        ),
      ],
    ),
  ];

  static TrailRoute? findById(
    String id, {
    List<TrailRoute> customRoutes = const [],
  }) {
    for (final r in bundledRoutes) {
      if (r.id == id) return r;
    }
    for (final r in customRoutes) {
      if (r.id == id) return r;
    }
    return null;
  }

  /// Loads and caches route track points (either inline GPX or bundled JSON).
  static Future<List<TrailTrackPoint>> loadTrackPoints(
    TrailRoute route, {
    bool useHighVariant = false,
  }) async {
    if (route.inlinePoints != null && route.inlinePoints!.isNotEmpty) {
      return route.inlinePoints!;
    }
    final cacheKey = '${route.id}_${useHighVariant ? 'high' : 'low'}';
    final cached = _trackCache[cacheKey];
    if (cached != null) return cached;

    final assetPath = route.trackAssetPath;
    if (assetPath == null) return const [];

    try {
      final raw = await rootBundle.loadString(assetPath);
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final rawList = (useHighVariant && decoded['highPoints'] is List)
          ? decoded['highPoints'] as List<dynamic>
          : decoded['points'] as List<dynamic>? ?? const [];

      final parsed = _buildCumulativeTrack(rawList);
      _trackCache[cacheKey] = parsed;
      return parsed;
    } catch (_) {
      return const [];
    }
  }

  static List<TrailTrackPoint> _buildCumulativeTrack(List<dynamic> rawList) {
    final out = <TrailTrackPoint>[];
    var cumKm = 0.0;
    double? prevLat;
    double? prevLon;

    for (final item in rawList) {
      if (item is! List || item.length < 2) continue;
      final lat = (item[0] as num).toDouble();
      final lon = (item[1] as num).toDouble();
      final ele = item.length > 2 ? (item[2] as num).toDouble() : 0.0;
      final surf = item.length > 3
          ? TrailSurfaceType.fromCode(item[3]?.toString())
          : TrailSurfaceType.hillPath;
      if (prevLat != null && prevLon != null) {
        cumKm += haversineKm(prevLat, prevLon, lat, lon);
      }
      out.add(
        TrailTrackPoint(
          lat: lat,
          lon: lon,
          eleM: ele,
          cumulativeKm: cumKm,
          surfaceType: surf,
        ),
      );
      prevLat = lat;
      prevLon = lon;
    }
    return out;
  }

  static double haversineKm(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const earthRadiusKm = 6371.0;
    final dLat = _degToRad(lat2 - lat1);
    final dLon = _degToRad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degToRad(lat1)) *
            math.cos(_degToRad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  static double _degToRad(double deg) => deg * math.pi / 180.0;
}
