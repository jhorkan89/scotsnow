/// Lift infrastructure types across the 5 main Scottish resorts.
enum LiftType {
  funicular('Funicular', 'assets/icons/lift_funicular.svg'),
  gondola('Gondola', 'assets/icons/lift_gondola.svg'),
  chairlift('Chairlift', 'assets/icons/lift_chairlift.svg'),
  tBar('T-Bar', 'assets/icons/lift_tbar.svg'),
  poma('Poma', 'assets/icons/lift_poma.svg'),
  carpet('Magic Carpet', 'assets/icons/lift_magic_carpet.svg');

  const LiftType(this.label, this.svgAssetPath);
  final String label;
  final String svgAssetPath;
}

class ResortLiftSpec {
  const ResortLiftSpec({
    required this.name,
    required this.type,
    required this.elevationRange,
  });

  final String name;
  final LiftType type;
  final String elevationRange;
}

class ResortRunCounts {
  const ResortRunCounts({
    required this.green,
    required this.blue,
    required this.red,
    required this.black,
  });

  final int green;
  final int blue;
  final int red;
  final int black;

  int get total => green + blue + red + black;
}

class ResortInventory {
  const ResortInventory({
    required this.lifts,
    required this.runs,
    required this.trunkRoadPass,
  });

  final List<ResortLiftSpec> lifts;
  final ResortRunCounts runs;
  final String trunkRoadPass;
}

/// Static lift & run inventories + trunk road pass labels for the Big 5 resorts.
class ResortInventoryCatalog {
  const ResortInventoryCatalog._();

  static ResortInventory? forHill(String hillId) => _byHill[hillId];

  static const Map<String, ResortInventory> _byHill = {
    'cairngorm': ResortInventory(
      trunkRoadPass: 'A9 Slochd / Drumochter',
      runs: ResortRunCounts(green: 15, blue: 10, red: 7, black: 2),
      lifts: [
        ResortLiftSpec(
          name: 'Cairngorm Mountain Railway',
          type: LiftType.funicular,
          elevationRange: '655–1097m',
        ),
        ResortLiftSpec(
          name: 'Daylodge Poma',
          type: LiftType.poma,
          elevationRange: '655–760m',
        ),
        ResortLiftSpec(
          name: 'Car Park T-Bar',
          type: LiftType.tBar,
          elevationRange: '655–780m',
        ),
        ResortLiftSpec(
          name: 'Fiacaill Ridge Poma',
          type: LiftType.poma,
          elevationRange: '760–1030m',
        ),
        ResortLiftSpec(
          name: 'M1 Poma',
          type: LiftType.poma,
          elevationRange: '780–1090m',
        ),
        ResortLiftSpec(
          name: 'Coire Cas T-Bar',
          type: LiftType.tBar,
          elevationRange: '790–1110m',
        ),
        ResortLiftSpec(
          name: 'Ptarmigan Tow',
          type: LiftType.tBar,
          elevationRange: '1080–1205m',
        ),
        ResortLiftSpec(
          name: 'Ciste T-Bar',
          type: LiftType.tBar,
          elevationRange: '810–1140m',
        ),
        ResortLiftSpec(
          name: 'West Wall Poma',
          type: LiftType.poma,
          elevationRange: '850–1150m',
        ),
        ResortLiftSpec(
          name: 'Polar Express Trainer Lift',
          type: LiftType.poma,
          elevationRange: '655–700m',
        ),
        ResortLiftSpec(
          name: 'Sunkid Tow',
          type: LiftType.tBar,
          elevationRange: '655–685m',
        ),
        ResortLiftSpec(
          name: 'Snowbadger Magic Carpet 1',
          type: LiftType.carpet,
          elevationRange: '655–675m',
        ),
        ResortLiftSpec(
          name: 'Snowbadger Magic Carpet 2',
          type: LiftType.carpet,
          elevationRange: '655–675m',
        ),
      ],
    ),
    'glenshee': ResortInventory(
      trunkRoadPass: 'A93 Spittal of Glenshee',
      runs: ResortRunCounts(green: 8, blue: 13, red: 13, black: 2),
      lifts: [
        ResortLiftSpec(
          name: 'Cairnwell Chairlift',
          type: LiftType.chairlift,
          elevationRange: '650–933m',
        ),
        ResortLiftSpec(
          name: 'Sunnyside Chairlift',
          type: LiftType.chairlift,
          elevationRange: '660–840m',
        ),
        ResortLiftSpec(
          name: 'Baddoch Chairlift',
          type: LiftType.chairlift,
          elevationRange: '680–860m',
        ),
        ResortLiftSpec(
          name: 'Cairnwell T-Bar',
          type: LiftType.tBar,
          elevationRange: '660–910m',
        ),
        ResortLiftSpec(
          name: 'Butchart’s T-Bar',
          type: LiftType.tBar,
          elevationRange: '690–880m',
        ),
        ResortLiftSpec(
          name: 'Carn Aosda T-Bar',
          type: LiftType.tBar,
          elevationRange: '700–915m',
        ),
        ResortLiftSpec(
          name: 'Claybokie Poma',
          type: LiftType.poma,
          elevationRange: '650–720m',
        ),
        ResortLiftSpec(
          name: 'Dink Dink Poma',
          type: LiftType.poma,
          elevationRange: '650–710m',
        ),
        ResortLiftSpec(
          name: 'Plastic Slope Poma',
          type: LiftType.poma,
          elevationRange: '650–700m',
        ),
        ResortLiftSpec(
          name: 'Butchart’s Access Poma',
          type: LiftType.poma,
          elevationRange: '670–790m',
        ),
        ResortLiftSpec(
          name: 'Sunnyside Poma 1',
          type: LiftType.poma,
          elevationRange: '660–830m',
        ),
        ResortLiftSpec(
          name: 'Sunnyside Poma 2',
          type: LiftType.poma,
          elevationRange: '660–830m',
        ),
        ResortLiftSpec(
          name: 'Cluny Poma 1',
          type: LiftType.poma,
          elevationRange: '680–850m',
        ),
        ResortLiftSpec(
          name: 'Cluny Poma 2',
          type: LiftType.poma,
          elevationRange: '680–850m',
        ),
        ResortLiftSpec(
          name: 'Tom Dearg Poma',
          type: LiftType.poma,
          elevationRange: '740–880m',
        ),
        ResortLiftSpec(
          name: 'Beag Poma',
          type: LiftType.poma,
          elevationRange: '710–820m',
        ),
        ResortLiftSpec(
          name: 'Caenlochan Poma',
          type: LiftType.poma,
          elevationRange: '770–950m',
        ),
        ResortLiftSpec(
          name: 'Meall Odhar Poma',
          type: LiftType.poma,
          elevationRange: '760–920m',
        ),
        ResortLiftSpec(
          name: 'Coire Fionn Poma 1',
          type: LiftType.poma,
          elevationRange: '750–930m',
        ),
        ResortLiftSpec(
          name: 'Coire Fionn Poma 2',
          type: LiftType.poma,
          elevationRange: '750–930m',
        ),
        ResortLiftSpec(
          name: 'Glas Maol Poma',
          type: LiftType.poma,
          elevationRange: '780–1068m',
        ),
        ResortLiftSpec(
          name: 'Nursery Rope Tow',
          type: LiftType.carpet,
          elevationRange: '650–675m',
        ),
      ],
    ),
    'glencoe': ResortInventory(
      trunkRoadPass: 'A82 Rannoch Moor / Glen Coe',
      runs: ResortRunCounts(green: 3, blue: 6, red: 7, black: 4),
      lifts: [
        ResortLiftSpec(
          name: 'Access Chairlift',
          type: LiftType.chairlift,
          elevationRange: '360–671m',
        ),
        ResortLiftSpec(
          name: 'Rannoch Triple Chair',
          type: LiftType.chairlift,
          elevationRange: '670–792m',
        ),
        ResortLiftSpec(
          name: 'Cliffhanger Chairlift',
          type: LiftType.chairlift,
          elevationRange: '690–940m',
        ),
        ResortLiftSpec(
          name: 'Plateau Poma',
          type: LiftType.poma,
          elevationRange: '680–760m',
        ),
        ResortLiftSpec(
          name: 'Coire Pollach Tow',
          type: LiftType.tBar,
          elevationRange: '710–840m',
        ),
        ResortLiftSpec(
          name: 'Wall T-Bar',
          type: LiftType.tBar,
          elevationRange: '780–1030m',
        ),
        ResortLiftSpec(
          name: 'Main Basin T-Bar',
          type: LiftType.tBar,
          elevationRange: '790–1090m',
        ),
        ResortLiftSpec(
          name: 'Spring Run Tow',
          type: LiftType.poma,
          elevationRange: '860–1108m',
        ),
      ],
    ),
    'nevis_range': ResortInventory(
      trunkRoadPass: 'A82 Rannoch Moor / Glen Coe',
      runs: ResortRunCounts(green: 7, blue: 12, red: 11, black: 5),
      lifts: [
        ResortLiftSpec(
          name: 'Mountain Gondola',
          type: LiftType.gondola,
          elevationRange: '95–650m',
        ),
        ResortLiftSpec(
          name: 'Quad Chairlift',
          type: LiftType.chairlift,
          elevationRange: '650–890m',
        ),
        ResortLiftSpec(
          name: 'Great Glen Chairlift',
          type: LiftType.chairlift,
          elevationRange: '660–880m',
        ),
        ResortLiftSpec(
          name: 'Braveheart Chairlift',
          type: LiftType.chairlift,
          elevationRange: '720–1080m',
        ),
        ResortLiftSpec(
          name: 'Goose T-Bar',
          type: LiftType.tBar,
          elevationRange: '860–1120m',
        ),
        ResortLiftSpec(
          name: 'Rob Roy T-Bar',
          type: LiftType.tBar,
          elevationRange: '650–780m',
        ),
        ResortLiftSpec(
          name: 'Warren’s T-Bar',
          type: LiftType.tBar,
          elevationRange: '660–790m',
        ),
        ResortLiftSpec(
          name: 'Summit Button Tow',
          type: LiftType.poma,
          elevationRange: '1020–1190m',
        ),
        ResortLiftSpec(
          name: 'Alpha Button Tow',
          type: LiftType.poma,
          elevationRange: '650–820m',
        ),
        ResortLiftSpec(
          name: 'Linnhe Button Tow',
          type: LiftType.poma,
          elevationRange: '650–730m',
        ),
        ResortLiftSpec(
          name: 'Lochy Button Tow',
          type: LiftType.poma,
          elevationRange: '650–740m',
        ),
        ResortLiftSpec(
          name: 'Beginner Magic Carpet',
          type: LiftType.carpet,
          elevationRange: '650–670m',
        ),
      ],
    ),
    'lecht': ResortInventory(
      trunkRoadPass: 'A939 Lecht',
      runs: ResortRunCounts(green: 7, blue: 7, red: 5, black: 1),
      lifts: [
        ResortLiftSpec(
          name: 'Snowy Owl Triple Chairlift',
          type: LiftType.chairlift,
          elevationRange: '637–775m',
        ),
        ResortLiftSpec(
          name: 'Osprey Poma',
          type: LiftType.poma,
          elevationRange: '637–720m',
        ),
        ResortLiftSpec(
          name: 'Robin Magic Carpet',
          type: LiftType.carpet,
          elevationRange: '637–660m',
        ),
        ResortLiftSpec(
          name: 'Wren Magic Carpet',
          type: LiftType.carpet,
          elevationRange: '637–665m',
        ),
        ResortLiftSpec(
          name: 'Penguin Magic Carpet',
          type: LiftType.carpet,
          elevationRange: '637–655m',
        ),
        ResortLiftSpec(
          name: 'Eagle T-Bar',
          type: LiftType.tBar,
          elevationRange: '645–770m',
        ),
        ResortLiftSpec(
          name: 'Eaglet / Eagle 2 Poma',
          type: LiftType.poma,
          elevationRange: '645–745m',
        ),
        ResortLiftSpec(
          name: 'Falcon T-Bar',
          type: LiftType.tBar,
          elevationRange: '645–775m',
        ),
        ResortLiftSpec(
          name: 'Harrier Poma',
          type: LiftType.poma,
          elevationRange: '640–745m',
        ),
        ResortLiftSpec(
          name: 'Buzzard Poma',
          type: LiftType.poma,
          elevationRange: '640–755m',
        ),
        ResortLiftSpec(
          name: 'Grouse Poma',
          type: LiftType.poma,
          elevationRange: '650–760m',
        ),
        ResortLiftSpec(
          name: 'Kestrel Poma',
          type: LiftType.poma,
          elevationRange: '650–760m',
        ),
        ResortLiftSpec(
          name: 'Ptarmigan Poma',
          type: LiftType.poma,
          elevationRange: '645–735m',
        ),
        ResortLiftSpec(
          name: 'Nursery Magic Carpet',
          type: LiftType.carpet,
          elevationRange: '637–650m',
        ),
      ],
    ),
  };
}
