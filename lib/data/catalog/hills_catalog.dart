import '../../domain/models/hill_coverage.dart';
import '../../domain/models/radar_and_news.dart';
import '../../domain/models/ski_hill.dart';

/// Complete 14-venue roster covering the Scottish Big 5, Real-Snow Club Hills,
/// and Year-Round Dry Slopes, with verified social/report links & resort logos.
class HillsCatalog {
  const HillsCatalog._();

  static const List<SkiHill> allHills = [
    // --- SCOTTISH BIG 5 ---
    SkiHill(
      id: 'cairngorm',
      name: 'Cairngorm Mountain',
      region: 'Aviemore, Highlands',
      category: HillCategory.scottishBig5,
      latitude: 57.1336,
      longitude: -3.6703,
      pisteCenterLat: 57.1255,
      pisteCenterLon: -3.6580,
      pistePreviewZoom: 12.5,
      baseElevationM: 655,
      midElevationM: 920,
      summitElevationM: 1245,
      windHoldMph: 45,
      windHoldLabel: 'Upper Tows',
      exposedDirections: ['W', 'NW', 'SW'],
      totalLifts: 13,
      totalRuns: 34,
      websiteUrl: 'https://www.cairngormmountain.co.uk/',
      snowReportUrl:
          'https://www.cairngormmountain.co.uk/weather-webcams/mountain-report/',
      facebookUrl: 'https://www.facebook.com/cairngormmountainscotlandltd/',
      instagramUrl: 'https://www.instagram.com/cairngormmountain/',
      logoUrl:
          'https://www.cairngormmountain.co.uk/wp-content/uploads/2020/06/Favicon-150x150.png',
      monogram: 'CG',
      brandColorValue: 0xFF0284C7,
      pisteMapUrl:
          'https://www.cairngormmountain.co.uk/wp-content/uploads/2023/10/CM-Piste-Map-2023.pdf',
      pisteMapAsset: 'assets/images/resorts/cairngorm_3d_piste.jpeg',
      primaryRoadLabel: 'A9',
      saisRegionName: 'Northern Cairngorms',
      saisUrl: 'https://www.sais.gov.uk/northern-cairngorms/',
      mwisUrl:
          'https://www.mwis.org.uk/forecasts/scottish/cairngorms-np-and-monadhliath',
      metOfficeUrl: 'https://weather.metoffice.gov.uk/forecast/gfjkvjeuz',
      webcams: [
        WebcamFeed(
          title: 'Base Station',
          imageUrl:
              'https://www.cairngormmountain.co.uk/wp-content/uploads/webcams/BaseStation-full.jpg',
          pageUrl: 'https://www.cairngormmountain.co.uk/live-webcams/',
        ),
        WebcamFeed(
          title: 'Lower Slopes',
          imageUrl:
              'https://www.cairngormmountain.co.uk/wp-content/uploads/webcams/cottamsway-full.jpg',
          pageUrl: 'https://www.cairngormmountain.co.uk/live-webcams/',
        ),
        WebcamFeed(
          title: 'Fiacaill Ridge',
          imageUrl:
              'https://www.cairngormmountain.co.uk/wp-content/uploads/webcams/fiacaillridge-full.jpg',
          pageUrl: 'https://www.cairngormmountain.co.uk/live-webcams/',
        ),
        WebcamFeed(
          title: 'Gunbarrel',
          imageUrl:
              'https://www.cairngormmountain.co.uk/wp-content/uploads/webcams/gunbarrel-full.jpg',
          pageUrl: 'https://www.cairngormmountain.co.uk/live-webcams/',
        ),
        WebcamFeed(
          title: 'Loch Morlich',
          imageUrl:
              'https://www.cairngormmountain.co.uk/wp-content/uploads/webcams/morlich-full.jpg',
          pageUrl: 'https://www.cairngormmountain.co.uk/live-webcams/',
        ),
        WebcamFeed(
          title: 'Lower Carpark',
          imageUrl:
              'https://www.cairngormmountain.co.uk/wp-content/uploads/webcams/lowercarpark-full.jpg',
          pageUrl: 'https://www.cairngormmountain.co.uk/live-webcams/',
        ),
        WebcamFeed(
          title: 'Main Carpark',
          imageUrl:
              'https://www.cairngormmountain.co.uk/wp-content/uploads/webcams/maincarpark-full.jpg',
          pageUrl: 'https://www.cairngormmountain.co.uk/live-webcams/',
        ),
        WebcamFeed(
          title: 'Zigzags',
          imageUrl:
              'https://www.cairngormmountain.co.uk/wp-content/uploads/webcams/zigzags-full.jpg',
          pageUrl: 'https://www.cairngormmountain.co.uk/live-webcams/',
        ),
        WebcamFeed(
          title: 'White Lady',
          imageUrl:
              'https://www.cairngormmountain.co.uk/wp-content/uploads/webcams/whitelady-full.jpg',
          pageUrl: 'https://www.cairngormmountain.co.uk/live-webcams/',
        ),
        WebcamFeed(
          title: 'Sunkid',
          imageUrl:
              'https://www.cairngormmountain.co.uk/wp-content/uploads/webcams/sunkid-full.jpg',
          pageUrl: 'https://www.cairngormmountain.co.uk/live-webcams/',
        ),
      ],
      roadAccess: RoadAccessInfo(
        routeName: 'B970 Ski Road',
        gateName: 'Glenmore Snow Gate',
        statusSummary: 'Check Traffic Scotland & winter tyres above Glenmore',
        trafficUrl: 'https://www.traffic.gov.scot/traffic-cameras',
      ),
    ),
    SkiHill(
      id: 'glenshee',
      name: 'Glenshee Ski Centre',
      region: 'Braemar / Blairgowrie',
      category: HillCategory.scottishBig5,
      latitude: 56.8872,
      longitude: -3.4150,
      pisteCenterLat: 56.8865,
      pisteCenterLon: -3.3993,
      pistePreviewZoom: 12.1,
      baseElevationM: 650,
      midElevationM: 840,
      summitElevationM: 1068,
      windHoldMph: 45,
      windHoldLabel: 'Exposed Ridges',
      exposedDirections: ['SW', 'W', 'S'],
      totalLifts: 22,
      totalRuns: 36,
      websiteUrl: 'https://www.ski-glenshee.co.uk/',
      snowReportUrl: 'https://www.ski-glenshee.co.uk/Glenshee-Lift-Status',
      facebookUrl: 'https://www.facebook.com/GlensheeSkiCentre',
      instagramUrl: 'https://www.instagram.com/glenshee_ski_centre/',
      logoUrl: 'https://www.ski-glenshee.co.uk/apple-touch-icon.png',
      monogram: 'GS',
      brandColorValue: 0xFF0EA5E9,
      pisteMapUrl: 'https://www.ski-glenshee.co.uk/',
      pisteMapAsset: 'assets/images/resorts/glenshee_3d_piste.jpeg',
      primaryRoadLabel: 'A93',
      saisRegionName: 'Southern Cairngorms',
      saisUrl: 'https://www.sais.gov.uk/southern-cairngorms/',
      mwisUrl:
          'https://www.mwis.org.uk/forecasts/scottish/southeastern-highlands',
      metOfficeUrl: 'https://weather.metoffice.gov.uk/forecast/gfjed570x',
      webcams: [
        WebcamFeed(
          title: 'Glenshee Live Slope Cam',
          pageUrl: 'https://app.webcam-hd.com/ski-scotland/glenshee?lang=en',
        ),
        WebcamFeed(
          title: 'A93 Spittal of Glenshee & Snowroads',
          pageUrl: 'https://www.ski-glenshee.co.uk/Snowroad-webcams',
          isRoadCam: true,
        ),
        WebcamFeed(
          title: 'A93 Braemar Snow Gate',
          imageUrl: 'https://www.snowgatecameras.co.uk/braemar/image.jpg',
          pageUrl: 'https://www.snowgatecameras.co.uk/',
          isRoadCam: true,
        ),
      ],
      roadAccess: RoadAccessInfo(
        routeName: 'A93 Cairnwell Pass',
        gateName: 'Spittal & Braemar Snow Gates',
        statusSummary: 'Check A93 Spittal & Braemar snow gates before travel',
        trafficUrl: 'https://www.traffic.gov.scot/traffic-cameras',
      ),
    ),
    SkiHill(
      id: 'glencoe',
      name: 'Glencoe Mountain Resort',
      region: 'Rannoch Moor',
      category: HillCategory.scottishBig5,
      latitude: 56.6328,
      longitude: -4.8278,
      pisteCenterLat: 56.6218,
      pisteCenterLon: -4.8364,
      pistePreviewZoom: 12.6,
      baseElevationM: 360,
      midElevationM: 850,
      summitElevationM: 1108,
      windHoldMph: 35,
      windHoldLabel: 'Access Chair',
      exposedDirections: ['SW', 'W', 'SSW'],
      totalLifts: 8,
      totalRuns: 20,
      websiteUrl: 'https://www.glencoemountain.co.uk/',
      snowReportUrl: 'https://www.glencoemountain.co.uk/snow-report/',
      facebookUrl: 'https://www.facebook.com/GlencoeMountain/',
      instagramUrl: 'https://www.instagram.com/glencoemountain/',
      logoUrl:
          'https://www.glencoemountain.co.uk/wp-content/uploads/2026/12/cropped-android-chrome-512x512-1-192x192.png',
      monogram: 'GC',
      brandColorValue: 0xFF6366F1,
      pisteMapUrl:
          'https://www.glencoemountain.co.uk/wp-content/uploads/2026/11/A4-PisteMapdownload.pdf',
      pisteMapAsset: 'assets/images/resorts/glencoe_3d_piste.jpeg',
      primaryRoadLabel: 'A82',
      saisRegionName: 'Glencoe',
      saisUrl: 'https://www.sais.gov.uk/glencoe/',
      mwisUrl: 'https://www.mwis.org.uk/forecasts/scottish/west-highlands',
      metOfficeUrl: 'https://weather.metoffice.gov.uk/forecast/gfhd4hnq0',
      webcams: [
        WebcamFeed(
          title: 'Flypaper & East Ridge',
          imageUrl:
              'https://www.winterhighland.info/cams/glencoe/flypaper.jpeg',
          pageUrl: 'https://www.glencoemountain.co.uk/webcams/',
        ),
        WebcamFeed(
          title: 'Base of Access Chair & Downhill Bike Tracks',
          imageUrl: 'https://www.winterhighland.info/cams/glencoe/base.jpeg',
          pageUrl: 'https://www.glencoemountain.co.uk/webcams/',
        ),
        WebcamFeed(
          title: 'Base of Access Chair (366m)',
          imageUrl:
              'https://www.winterhighland.info/cams/glencoe/base1200.jpeg',
          pageUrl: 'https://www.glencoemountain.co.uk/webcams/',
        ),
        WebcamFeed(
          title: 'Plateau Cafe Sledge Park (717m)',
          imageUrl: 'https://www.winterhighland.info/cams/glencoe/sledge.jpeg',
          pageUrl: 'https://www.glencoemountain.co.uk/webcams/',
        ),
        WebcamFeed(
          title: 'Dryslope & Creag Dhubh',
          imageUrl:
              'https://www.winterhighland.info/cams/glencoe/dryslope.jpeg',
          pageUrl: 'https://www.glencoemountain.co.uk/webcams/',
        ),
        WebcamFeed(
          title: 'Cliffhanger Chair & Canyon',
          imageUrl: 'https://www.winterhighland.info/cams/glencoe/cliffy.jpeg',
          pageUrl: 'https://www.glencoemountain.co.uk/webcams/',
        ),
        WebcamFeed(
          title: 'Rannoch Chairlift & East Ridge',
          imageUrl:
              'https://www.winterhighland.info/cams/glencoe/newchair.jpeg',
          pageUrl: 'https://www.glencoemountain.co.uk/webcams/',
        ),
        WebcamFeed(
          title: 'Top of the Access (671m)',
          imageUrl:
              'https://www.winterhighland.info/cams/glencoe/access2200.jpeg',
          pageUrl: 'https://www.glencoemountain.co.uk/webcams/',
        ),
        WebcamFeed(
          title: 'The Wall & Wall T-bar',
          imageUrl: 'https://www.winterhighland.info/cams/glencoe/wall.jpeg',
          pageUrl: 'https://www.glencoemountain.co.uk/webcams/',
        ),
        WebcamFeed(
          title: 'The Spring Run',
          imageUrl: 'https://www.winterhighland.info/cams/glencoe/spring.jpeg',
          pageUrl: 'https://www.glencoemountain.co.uk/webcams/',
        ),
        WebcamFeed(
          title: 'The Main Basin',
          imageUrl:
              'https://www.winterhighland.info/cams/glencoe/mainbasin.jpeg',
          pageUrl: 'https://www.glencoemountain.co.uk/webcams/',
        ),
        WebcamFeed(
          title: 'Top of the Rannoch Triple (792m)',
          imageUrl: 'https://www.winterhighland.info/cams/glencoe/rannoch.jpeg',
          pageUrl: 'https://www.glencoemountain.co.uk/webcams/',
        ),
      ],
      roadAccess: RoadAccessInfo(
        routeName: 'A82 Rannoch Moor',
        gateName: 'A82 Moorland Approach',
        statusSummary: 'Exposed to crosswinds & drifting over Rannoch Moor',
        trafficUrl: 'https://www.traffic.gov.scot/traffic-cameras',
      ),
    ),
    SkiHill(
      id: 'nevis_range',
      name: 'Nevis Range',
      region: 'Fort William, Lochaber',
      category: HillCategory.scottishBig5,
      latitude: 56.8511,
      longitude: -4.9628,
      pisteCenterLat: 56.8275,
      pisteCenterLon: -4.9625,
      pistePreviewZoom: 12.5,
      baseElevationM: 650,
      midElevationM: 890,
      summitElevationM: 1190,
      windHoldMph: 38,
      windHoldLabel: 'Gondola',
      exposedDirections: ['SW', 'W', 'NW'],
      totalLifts: 12,
      totalRuns: 35,
      websiteUrl: 'https://www.nevisrange.co.uk/',
      snowReportUrl: 'https://www.nevisrange.co.uk/mountain-report/',
      facebookUrl: 'https://www.facebook.com/NevisRange/',
      instagramUrl: 'https://www.instagram.com/nevisrange/',
      logoUrl:
          'https://www.google.com/s2/favicons?sz=128&domain=nevisrange.co.uk',
      monogram: 'NR',
      brandColorValue: 0xFF8B5CF6,
      pisteMapUrl:
          'https://www.nevisrange.co.uk/wp-content/uploads/2026/02/WhatsApp-Image-2026-02-07-at-15.02.38.jpeg',
      pisteMapAsset: 'assets/images/resorts/nevis_range_3d_piste.jpeg',
      primaryRoadLabel: 'A82',
      saisRegionName: 'Lochaber',
      saisUrl: 'https://www.sais.gov.uk/lochaber/',
      mwisUrl: 'https://www.mwis.org.uk/forecasts/scottish/west-highlands',
      metOfficeUrl: 'https://weather.metoffice.gov.uk/forecast/gfh7qfg88',
      webcams: [
        WebcamFeed(
          title: 'Nevis Range Official Webcams',
          pageUrl: 'https://www.nevisrange.co.uk/webcams/',
        ),
        WebcamFeed(
          title: 'Nevis Range Winterhighland Cams',
          pageUrl: 'https://www.winterhighland.info/cams/nevisrange/',
        ),
      ],
      roadAccess: RoadAccessInfo(
        routeName: 'A82 / Torlundy',
        gateName: 'Torlundy Car Park',
        statusSummary: 'Low-level access to Gondola base',
        trafficUrl: 'https://www.traffic.gov.scot/traffic-cameras',
      ),
    ),
    SkiHill(
      id: 'lecht',
      name: 'The Lecht 2090',
      region: 'Strathdon / Tomintoul',
      category: HillCategory.scottishBig5,
      latitude: 57.1997,
      longitude: -3.2494,
      pisteCenterLat: 57.2011,
      pisteCenterLon: -3.2532,
      pistePreviewZoom: 13.4,
      baseElevationM: 637,
      midElevationM: 705,
      summitElevationM: 775,
      windHoldMph: 42,
      windHoldLabel: 'Main Tows',
      exposedDirections: ['W', 'NW', 'SW'],
      totalLifts: 14,
      totalRuns: 20,
      websiteUrl: 'https://www.lecht.co.uk/',
      snowReportUrl: 'https://www.lecht.co.uk/mountain-report',
      facebookUrl: 'https://www.facebook.com/Lecht-2090-232608636779207',
      instagramUrl: 'https://www.instagram.com/lecht2090/',
      logoUrl: 'https://www.google.com/s2/favicons?sz=128&domain=lecht.co.uk',
      monogram: 'LT',
      brandColorValue: 0xFF06B6D4,
      pisteMapUrl: 'https://static.visitscotland.com/pdf/lecht-piste-map.pdf',
      pisteMapAsset: 'assets/images/resorts/lecht_3d_piste.jpeg',
      primaryRoadLabel: 'A939',
      saisRegionName: 'Southern Cairngorms',
      saisUrl: 'https://www.sais.gov.uk/southern-cairngorms/',
      mwisUrl:
          'https://www.mwis.org.uk/forecasts/scottish/cairngorms-np-and-monadhliath',
      metOfficeUrl: 'https://weather.metoffice.gov.uk/forecast/gfjtmxtts',
      webcams: [
        WebcamFeed(
          title: 'Upper Chairlift',
          imageUrl: 'https://www.lecht.co.uk/feeds/webcams/ski-lifts',
          pageUrl: 'https://www.lecht.co.uk/webcams',
        ),
        WebcamFeed(
          title: 'Lower Chairlift',
          imageUrl: 'https://www.lecht.co.uk/feeds/webcams/car-park',
          pageUrl: 'https://www.lecht.co.uk/webcams',
        ),
        WebcamFeed(
          title: 'Magic Carpets',
          imageUrl: 'https://www.lecht.co.uk/feeds/webcams/webcam-3',
          pageUrl: 'https://www.lecht.co.uk/webcams',
        ),
        WebcamFeed(
          title: 'A939 Cock Bridge / Strathdon Snow Gate',
          imageUrl: 'https://www.snowgatecameras.co.uk/strathdon/image.jpg',
          pageUrl: 'https://www.snowgatecameras.co.uk/',
          isRoadCam: true,
        ),
      ],
      roadAccess: RoadAccessInfo(
        routeName: 'A939 Lecht Pass',
        gateName: 'Cock Bridge & Tomintoul Gates',
        statusSummary: 'Check A939 snow gates before attempting the 20% hill',
        trafficUrl: 'https://www.traffic.gov.scot/traffic-cameras',
      ),
    ),

    // --- REAL-SNOW CLUB HILLS ---
    SkiHill(
      id: 'lowther_hills',
      name: 'Lowther Hills Ski Club',
      region: 'Wanlockhead, Dumfries & Galloway',
      category: HillCategory.clubHills,
      latitude: 55.3831,
      longitude: -3.7664,
      baseElevationM: 530,
      summitElevationM: 732,
      totalLifts: 2,
      totalRuns: 4,
      websiteUrl: 'https://www.lowtherhills.scot/',
      snowReportUrl: 'https://www.lowtherhills.scot/',
      facebookUrl: 'https://www.facebook.com/lowtherhillsskiclub/',
      instagramUrl: null,
      logoUrl:
          'https://www.google.com/s2/favicons?sz=128&domain=lowtherhills.scot',
      monogram: 'LH',
      brandColorValue: 0xFF10B981,
      pisteMapUrl: 'https://www.lowtherhills.scot/',
      saisRegionName: null,
      saisUrl: null,
      mwisUrl: 'https://www.mwis.org.uk/forecasts/scottish/southern-uplands',
      metOfficeUrl:
          'https://www.metoffice.gov.uk/weather/specialist-forecasts/mountain/southern-uplands',
      webcams: [],
      roadAccess: RoadAccessInfo(
        routeName: 'B797 Mennock Pass / Wanlockhead',
        gateName: 'Wanlockhead Village Approach',
        statusSummary: 'Check club Facebook & site before setting off',
        trafficUrl: 'https://www.traffic.gov.scot/',
      ),
    ),
    SkiHill(
      id: 'weardale',
      name: 'Weardale Ski Club',
      region: 'Swinhope Moor, Co. Durham',
      category: HillCategory.clubHills,
      latitude: 54.7897,
      longitude: -2.1844,
      baseElevationM: 510,
      summitElevationM: 630,
      totalLifts: 2,
      totalRuns: 3,
      websiteUrl: 'https://www.skiweardale.com/',
      snowReportUrl: 'https://www.skiweardale.com/',
      facebookUrl: 'https://www.facebook.com/groups/49959985138/',
      instagramUrl: 'https://www.instagram.com/skiweardale/',
      logoUrl:
          'https://www.google.com/s2/favicons?sz=128&domain=skiweardale.com',
      monogram: 'WD',
      brandColorValue: 0xFF14B8A6,
      pisteMapUrl: 'https://www.skiweardale.com/',
      saisRegionName: null,
      saisUrl: null,
      mwisUrl: 'https://www.mwis.org.uk/forecasts/english-and-welsh',
      metOfficeUrl:
          'https://www.metoffice.gov.uk/weather/specialist-forecasts/mountain/yorkshire-dales-and-pennines',
      webcams: [
        WebcamFeed(
          title: 'Swinhope Moor Tow Line',
          pageUrl: 'https://www.skiweardale.com/ski/current.aspx',
        ),
        WebcamFeed(
          title: 'Durham CC Killhope Cross (A689)',
          pageUrl: 'https://www.durham.gov.uk/weathercameras',
          isRoadCam: true,
        ),
      ],
      roadAccess: RoadAccessInfo(
        routeName: 'A689 / Swinhope Moor Track',
        gateName: 'St John’s Chapel / Swinhope',
        statusSummary: '4x4 / winter tyres helpful on moorland track',
        trafficUrl: 'https://www.durham.gov.uk/weathercameras',
      ),
    ),
    SkiHill(
      id: 'yad_moss',
      name: 'Yad Moss',
      region: 'Alston, North Pennines',
      category: HillCategory.clubHills,
      latitude: 54.7406,
      longitude: -2.3567,
      baseElevationM: 595,
      summitElevationM: 720,
      totalLifts: 1,
      totalRuns: 4,
      websiteUrl: 'https://www.yadmoss.co.uk/',
      snowReportUrl: 'https://www.yadmoss.co.uk/',
      facebookUrl: 'https://www.facebook.com/groups/49230960115/',
      instagramUrl: null,
      logoUrl: 'https://www.google.com/s2/favicons?sz=128&domain=yadmoss.co.uk',
      monogram: 'YM',
      brandColorValue: 0xFF3B82F6,
      pisteMapUrl: 'https://www.yadmoss.co.uk/',
      saisRegionName: null,
      saisUrl: null,
      mwisUrl: 'https://www.mwis.org.uk/forecasts/english-and-welsh',
      metOfficeUrl:
          'https://www.metoffice.gov.uk/weather/specialist-forecasts/mountain/yorkshire-dales-and-pennines',
      webcams: [
        WebcamFeed(
          title: 'Yad Moss Poma Tow & Moor',
          pageUrl: 'https://yadmoss.co.uk/webcams',
        ),
      ],
      roadAccess: RoadAccessInfo(
        routeName: 'B6277 Alston – Middleton',
        gateName: 'Yad Moss Roadside Layby',
        statusSummary: 'High exposed moorland road — check gritters',
        trafficUrl: 'https://www.durham.gov.uk/weathercameras',
      ),
    ),
    SkiHill(
      id: 'allenheads',
      name: 'Ski-Allenheads',
      region: 'Northumberland',
      category: HillCategory.clubHills,
      latitude: 54.7994,
      longitude: -2.2211,
      baseElevationM: 430,
      summitElevationM: 510,
      totalLifts: 2,
      totalRuns: 3,
      websiteUrl: 'https://www.ski-allenheads.co.uk/',
      snowReportUrl: 'https://www.ski-allenheads.co.uk/',
      facebookUrl: 'https://www.facebook.com/SkiAllenheads/',
      instagramUrl: null,
      logoUrl:
          'https://ski-allenheads.co.uk/wp-content/uploads/2021/01/logo-2010-small-for-web-1-150x147.jpg',
      monogram: 'AH',
      brandColorValue: 0xFF22C55E,
      pisteMapUrl: 'https://www.ski-allenheads.co.uk/',
      saisRegionName: null,
      saisUrl: null,
      mwisUrl: 'https://www.mwis.org.uk/forecasts/english-and-welsh',
      metOfficeUrl:
          'https://www.metoffice.gov.uk/weather/specialist-forecasts/mountain/yorkshire-dales-and-pennines',
      webcams: [],
      roadAccess: RoadAccessInfo(
        routeName: 'B6295 Allenheads Village',
        gateName: 'Allenheads Moor Approach',
        statusSummary: 'Park cleanly in village / club spaces',
        trafficUrl: 'https://www.northumberland.gov.uk/',
      ),
    ),
    SkiHill(
      id: 'raise',
      name: 'Lake District Ski Club (Raise)',
      region: 'Glenridding, Cumbria',
      category: HillCategory.clubHills,
      latitude: 54.5442,
      longitude: -3.0114,
      baseElevationM: 730,
      summitElevationM: 883,
      totalLifts: 1,
      totalRuns: 4,
      websiteUrl: 'https://www.ldscsnowski.co.uk/',
      snowReportUrl: 'https://www.ldscsnowski.co.uk/',
      facebookUrl: 'https://www.facebook.com/LakeDistrictSkiClub/',
      instagramUrl: null,
      logoUrl: 'https://www.ldscsnowski.co.uk/files/logo-lw-scaled.jpg.png',
      monogram: 'LD',
      brandColorValue: 0xFFF59E0B,
      pisteMapUrl: 'https://www.ldscsnowski.co.uk/',
      saisRegionName: null,
      saisUrl: null,
      mwisUrl: 'https://www.mwis.org.uk/forecasts/english-and-welsh/lake-district',
      metOfficeUrl:
          'https://www.metoffice.gov.uk/weather/specialist-forecasts/mountain/lake-district',
      webcams: [
        WebcamFeed(
          title: 'Raise Hut & Tow (Requires 1hr Hike-In)',
          pageUrl: 'https://www.ldscsnowski.co.uk/news',
        ),
      ],
      roadAccess: RoadAccessInfo(
        routeName: 'A592 Kirkstone / Glenridding',
        gateName: 'Greenside Mines Car Park',
        statusSummary: 'Hike-in from Greenside Mines (~60 mins)',
        trafficUrl: 'https://www.cumbria.gov.uk/',
      ),
    ),

    // --- DRY SLOPES ---
    SkiHill(
      id: 'hillend',
      name: 'Midlothian (Hillend)',
      region: 'Edinburgh Pentlands',
      category: HillCategory.drySlopes,
      latitude: 55.8861,
      longitude: -3.2147,
      baseElevationM: 245,
      summitElevationM: 385,
      totalLifts: 4,
      totalRuns: 5,
      websiteUrl: 'https://www.midlothian.gov.uk/snowsports',
      snowReportUrl: 'https://www.midlothian.gov.uk/snowsports',
      facebookUrl: 'https://www.facebook.com/MidlothianCouncil',
      instagramUrl: null,
      logoUrl:
          'https://www.google.com/s2/favicons?sz=128&domain=midlothian.gov.uk',
      monogram: 'HL',
      brandColorValue: 0xFF0284C7,
      pisteMapUrl: 'https://www.midlothian.gov.uk/snowsports',
      saisRegionName: null,
      saisUrl: null,
      mwisUrl: null,
      webcams: [],
      roadAccess: RoadAccessInfo(
        routeName: 'A702 Biggar Road',
        gateName: 'Hillend Car Park',
        statusSummary: 'Open year-round — floodlit evenings',
        trafficUrl: 'https://www.traffic.gov.scot/',
      ),
    ),
    SkiHill(
      id: 'aberdeen',
      name: 'Aberdeen Snowsports',
      region: 'Garthdee, Aberdeen',
      category: HillCategory.drySlopes,
      latitude: 57.1189,
      longitude: -2.1489,
      baseElevationM: 25,
      summitElevationM: 55,
      totalLifts: 3,
      totalRuns: 3,
      websiteUrl: 'https://www.sportaberdeen.co.uk/activities/snowsports/',
      snowReportUrl: 'https://www.sportaberdeen.co.uk/activities/snowsports/',
      facebookUrl: 'https://www.facebook.com/SportAberdeen',
      instagramUrl: 'https://www.instagram.com/sportaberdeen/',
      logoUrl:
          'https://www.google.com/s2/favicons?sz=128&domain=sportaberdeen.co.uk',
      monogram: 'AB',
      brandColorValue: 0xFFEC4899,
      pisteMapUrl: 'https://www.sportaberdeen.co.uk/activities/snowsports/',
      saisRegionName: null,
      saisUrl: null,
      mwisUrl: null,
      webcams: [],
      roadAccess: RoadAccessInfo(
        routeName: 'Garthdee Road, Aberdeen',
        gateName: 'Venue Car Park',
        statusSummary: 'Open daily — Dendex dry slope',
        trafficUrl: 'https://www.traffic.gov.scot/',
      ),
    ),
    SkiHill(
      id: 'bearsden',
      name: 'Bearsden Ski Club',
      region: 'East Dunbartonshire, Glasgow',
      category: HillCategory.drySlopes,
      latitude: 55.9258,
      longitude: -4.3311,
      baseElevationM: 65,
      summitElevationM: 95,
      totalLifts: 2,
      totalRuns: 2,
      websiteUrl: 'https://www.skibearsden.co.uk/',
      snowReportUrl: 'https://www.skibearsden.co.uk/',
      facebookUrl: 'https://www.facebook.com/bearsdenskiclub',
      instagramUrl: null,
      logoUrl:
          'https://www.google.com/s2/favicons?sz=128&domain=skibearsden.co.uk',
      monogram: 'BD',
      brandColorValue: 0xFF0EA5E9,
      pisteMapUrl: 'https://www.skibearsden.co.uk/',
      saisRegionName: null,
      saisUrl: null,
      mwisUrl: null,
      webcams: [],
      roadAccess: RoadAccessInfo(
        routeName: 'Stockiemuir Road, Bearsden',
        gateName: 'Clubhouse Parking',
        statusSummary: 'Open for club & public sessions',
        trafficUrl: 'https://www.traffic.gov.scot/',
      ),
    ),
    SkiHill(
      id: 'silksworth',
      name: 'Silksworth Ski Slope',
      region: 'Sunderland, Tyne & Wear',
      category: HillCategory.drySlopes,
      latitude: 54.8783,
      longitude: -1.4258,
      baseElevationM: 85,
      summitElevationM: 120,
      totalLifts: 3,
      totalRuns: 3,
      websiteUrl:
          'https://www.everyoneactive.com/centre/silksworth-sports-complex-and-ski-slope/',
      snowReportUrl:
          'https://www.everyoneactive.com/centre/silksworth-sports-complex-and-ski-slope/',
      facebookUrl: 'https://www.facebook.com/everyoneactive',
      instagramUrl: 'https://www.instagram.com/everyoneactive/',
      logoUrl: 'https://www.everyoneactive.com/apple-touch-icon.png',
      monogram: 'SW',
      brandColorValue: 0xFFE11D48,
      pisteMapUrl:
          'https://www.everyoneactive.com/centre/silksworth-sports-complex-and-ski-slope/',
      saisRegionName: null,
      saisUrl: null,
      mwisUrl: null,
      webcams: [],
      roadAccess: RoadAccessInfo(
        routeName: 'A690 / Silksworth Lane',
        gateName: 'Sports Complex Car Park',
        statusSummary: 'Open daily — pre-trip warm-up legs',
        trafficUrl: 'https://www.sunderland.gov.uk/',
      ),
    ),
  ];

  static SkiHill? findById(String id) {
    for (final hill in allHills) {
      if (hill.id == id) return hill;
    }
    return null;
  }

  /// Honest initial coverage for Phase 1/v0.2.0:
  /// Natural-snow hills default to `LiftOperationStatus.unverified` (zero fake
  /// lift counts) until Phase 2 live resort scrapers connect via Firestore.
  static Map<String, HillCoverage> seedCoverage() {
    final now = DateTime.now();

    HillCoverage unverifiedHill(SkiHill hill, String roadNote) {
      return HillCoverage(
        hillId: hill.id,
        operationStatus: LiftOperationStatus.unverified,
        liftsOpen: 0,
        liftsTotal: hill.totalLifts,
        runsOpen: 0,
        runsTotal: hill.totalRuns,
        baseDepthCm: 0,
        upperDepthCm: 0,
        surfaceSummary:
            'Weather, gusts, snow forecast & radar are 100% live — tap Official Snow Report for today\'s live lift list.',
        reporterNote:
            'Live lift & run scraping arrives in Phase 2 (no fake placeholder lift counts shown).',
        roadStatus: RoadGateStatus.unknown,
        roadNote: roadNote,
        updatedAt: now,
      );
    }

    HillCoverage drySlopeOpen(SkiHill hill, String note, String roadNote) {
      return HillCoverage(
        hillId: hill.id,
        operationStatus: LiftOperationStatus.open,
        liftsOpen: hill.totalLifts,
        liftsTotal: hill.totalLifts,
        runsOpen: hill.totalRuns,
        runsTotal: hill.totalRuns,
        baseDepthCm: 0,
        upperDepthCm: 0,
        surfaceSummary: 'Artificial dry slope — open daily',
        reporterNote: note,
        roadStatus: RoadGateStatus.open,
        roadNote: roadNote,
        updatedAt: now,
      );
    }

    final map = <String, HillCoverage>{};
    for (final hill in allHills) {
      if (hill.category == HillCategory.drySlopes) {
        map[hill.id] = drySlopeOpen(
          hill,
          'Check venue booking page for open-practice / tubing hours.',
          hill.roadAccess.statusSummary,
        );
      } else {
        map[hill.id] = unverifiedHill(hill, hill.roadAccess.statusSummary);
      }
    }
    return map;
  }

  /// Starter news & condition check cards until Phase 2 live news scrapers.
  static List<NewsItem> seedNews() {
    final now = DateTime.now();
    return [
      NewsItem(
        id: 'n1',
        hillId: 'glenshee',
        hillName: 'Glenshee Ski Centre',
        category: 'Scottish Big 5',
        title: 'Glenshee live morning report & A93 snow gates',
        summary:
            'Check Glenshee\'s official homepage, Instagram (@glenshee_ski_centre), and A93 Spittal snow gate cameras before leaving the house.',
        publishedAt: now.subtract(const Duration(hours: 2)),
        sourceLabel: 'Glenshee Official',
        sourceUrl: 'https://www.ski-glenshee.co.uk/',
      ),
      NewsItem(
        id: 'n2',
        hillId: 'cairngorm',
        hillName: 'Cairngorm Mountain',
        category: 'Scottish Big 5',
        title: 'Cairngorm mountain report, webcams & SAIS',
        summary:
            'Verify live lift holds on Cairngorm\'s mountain report and SAIS Northern Cairngorms alongside our 3-model summit forecast.',
        publishedAt: now.subtract(const Duration(hours: 4)),
        sourceLabel: 'Mountain Report',
        sourceUrl: 'https://www.cairngormmountain.co.uk/mountain-report/',
      ),
      NewsItem(
        id: 'n3',
        hillId: 'weardale',
        hillName: 'Weardale Ski Club',
        category: 'Club Hills',
        title: 'North Pennines volunteer tow alerts',
        summary:
            'Weardale and Yad Moss announce short-notice tow openings in their Facebook Groups (and @skiweardale on Instagram).',
        publishedAt: now.subtract(const Duration(hours: 6)),
        sourceLabel: 'Weardale Facebook Group',
        sourceUrl: 'https://www.facebook.com/groups/49959985138/',
      ),
      NewsItem(
        id: 'n4',
        hillId: 'yad_moss',
        hillName: 'Yad Moss',
        category: 'Club Hills',
        title: 'Yad Moss Facebook Group & Snow Tracker watch',
        summary:
            'Use the UK Met Office vs ECMWF snowfall comparison in the Snow Tracker tab to catch the next Pennine northerly.',
        publishedAt: now.subtract(const Duration(hours: 9)),
        sourceLabel: 'Yad Moss Facebook Group',
        sourceUrl: 'https://www.facebook.com/groups/49230960115/',
      ),
    ];
  }
}
