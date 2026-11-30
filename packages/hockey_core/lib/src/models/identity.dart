/// The names a club can be built from: a city and a mascot. Every city, mascot,
/// code and colour belongs to one club at a time, so the first manager to take
/// one keeps it. Pure data: the app draws the icons.
library;

/// Thirty-two cities, for the front of the name.
const cities = [
  'Aurora Bay', 'Cedar Falls', 'Black Harbor', 'Silver Creek', 'Northgate',
  'Red Mesa', 'Frostholm', 'Port Alder', 'Maple Ridge', 'Granite Falls',
  'Coastal Point', 'Iron Valley', 'Pine Hollow', 'Stone Harbor', 'Redwater',
  'Eastmoor', 'Westbrook', 'Lake Harlow', 'Summit City', 'Harbor Mist',
  'Glenwood', 'Crescent Bay', 'Brightwater', 'Timberline', 'Copper Bend',
  'Ashford', 'Fairhaven', 'Highbury', 'Oakridge', 'Silverton', 'Storm Lake',
  'Bayview',
];

/// A club's three letter code: the first letter of its city, then the first two
/// letters of its mascot's code. Aurora Bay Avalanche is ABA; Dusktown Maples
/// would be DMP.
String clubCode(String city, Mascot mascot) =>
    '${city[0]}${mascot.code.substring(0, 2)}';

/// A mascot: the back of the name, its three letter code, the icon the app
/// draws for it and where its colour sits on the wheel.
class Mascot {
  const Mascot(this.name, this.code, this.icon, this.hue);

  final String name;

  /// Unique three letter code. A club's abbreviation is built from it with its
  /// city, see [clubCode].
  final String code;

  /// Which emblem the app draws. Unique to the mascot.
  final String icon;

  /// Position around the colour wheel, 0 to 359, unique to the mascot.
  final int hue;

  /// The club's main colour, ARGB: very bright, because these are sports teams.
  int get primary => _hslToArgb(hue.toDouble(), .92, .55);
}

/// Thirty-two mascots, for the back of the name. Hues are spread so that every
/// mascot has a colour of its own.
const mascots = [
  Mascot('Avalanche', 'AVA', 'mountain', 0),
  Mascot('Royals', 'ROY', 'crown', 11),
  Mascot('Wolves', 'WOL', 'paw', 22),
  Mascot('Bears', 'BRS', 'bear', 34),
  Mascot('Hawks', 'HAW', 'wings', 45),
  Mascot('Storm', 'STM', 'bolt', 56),
  Mascot('Pirates', 'PIR', 'anchor', 67),
  Mascot('Knights', 'KNI', 'sword', 79),
  Mascot('Miners', 'MIN', 'pickaxe', 90),
  Mascot('Lumberjacks', 'LUM', 'axe', 101),
  Mascot('Falcons', 'FAL', 'arrow', 112),
  Mascot('Comets', 'COM', 'comet', 124),
  Mascot('Volcanoes', 'VOL', 'volcano', 135),
  Mascot('Tornadoes', 'TOR', 'spiral', 146),
  Mascot('Sharks', 'SHK', 'fin', 157),
  Mascot('Stallions', 'STL', 'horseshoe', 169),
  Mascot('Beacons', 'BCN', 'lighthouse', 180),
  Mascot('Pioneers', 'PIO', 'compass', 191),
  Mascot('Rockets', 'RCK', 'rocket', 202),
  Mascot('Titans', 'TIT', 'column', 214),
  Mascot('Vikings', 'VIK', 'helmet', 225),
  Mascot('Wildcats', 'WLD', 'claws', 236),
  Mascot('Ironclads', 'IRN', 'gear', 247),
  Mascot('Maples', 'MPL', 'leaf', 259),
  Mascot('Mariners', 'MAR', 'waves', 270),
  Mascot('Glaciers', 'GLA', 'snowflake', 281),
  Mascot('Suns', 'SUN', 'sun', 292),
  Mascot('Hornets', 'HOR', 'hexagon', 304),
  Mascot('Mammoths', 'MAM', 'tusks', 315),
  Mascot('Cougars', 'COU', 'eye', 326),
  Mascot('Ravens', 'RAV', 'feather', 338),
  Mascot('Stags', 'STG', 'antlers', 349),
];

/// The mascot called [name], if there is one.
Mascot? mascotNamed(String name) =>
    mascots.where((m) => m.name == name).firstOrNull;

/// The mascots that have a picture logo, which is now all of them. Only these
/// can be chosen in a new league, so leave a mascot out until its picture is
/// made.
const logoMascots = {
  'Avalanche', 'Royals', 'Wolves', 'Bears', 'Hawks', 'Storm', 'Pirates',
  'Knights', 'Miners', 'Lumberjacks', 'Falcons', 'Comets', 'Volcanoes',
  'Tornadoes', 'Sharks', 'Stallions', 'Beacons', 'Pioneers', 'Rockets',
  'Titans', 'Vikings', 'Wildcats', 'Ironclads', 'Maples', 'Mariners',
  'Glaciers', 'Suns', 'Hornets', 'Mammoths', 'Cougars', 'Ravens', 'Stags',
};

/// The name a club has before a manager builds it or the first round opens.
const openClubName = 'Open club';

/// Four colours derived from a mascot's main colour: the main colour itself, a
/// deep shade for the detail and edges, a light tint for the rim and bands, and
/// an accent turned a third of the way around the wheel. All of them are bright.
List<int> paletteOf(Mascot mascot) {
  final (h, s, l) = _hsl(mascot.primary);
  return [
    _hslToArgb(h, s, l),
    _hslToArgb(h, s, (l * .5).clamp(.14, 1.0).toDouble()),
    _hslToArgb(h, s * .6, .9),
    _hslToArgb((h + 120) % 360, s, .6),
  ];
}

/// Hue, saturation and lightness of an ARGB colour: hue in degrees.
(double, double, double) _hsl(int argb) {
  final r = ((argb >> 16) & 0xFF) / 255;
  final g = ((argb >> 8) & 0xFF) / 255;
  final b = (argb & 0xFF) / 255;
  final max = [r, g, b].reduce((a, c) => a > c ? a : c);
  final min = [r, g, b].reduce((a, c) => a < c ? a : c);
  final l = (max + min) / 2;
  if (max == min) return (0, 0, l);
  final d = max - min;
  final s = l > .5 ? d / (2 - max - min) : d / (max + min);
  final double h;
  if (max == r) {
    h = ((g - b) / d + (g < b ? 6 : 0)) * 60;
  } else if (max == g) {
    h = ((b - r) / d + 2) * 60;
  } else {
    h = ((r - g) / d + 4) * 60;
  }
  return (h, s, l);
}

/// An opaque ARGB colour from hue (degrees), saturation and lightness.
int _hslToArgb(double hue, double sat, double light) {
  final h = (((hue % 360) + 360) % 360) / 360;
  final q = light < .5 ? light * (1 + sat) : light + sat - light * sat;
  final p = 2 * light - q;
  double channel(double t) {
    var x = t;
    if (x < 0) x += 1;
    if (x > 1) x -= 1;
    if (x < 1 / 6) return p + (q - p) * 6 * x;
    if (x < 1 / 2) return q;
    if (x < 2 / 3) return p + (q - p) * (2 / 3 - x) * 6;
    return p;
  }

  int to8(double v) => (v.clamp(0.0, 1.0) * 255).round();
  final r = to8(channel(h + 1 / 3));
  final g = to8(channel(h));
  final b = to8(channel(h - 1 / 3));
  return 0xFF000000 | (r << 16) | (g << 8) | b;
}
