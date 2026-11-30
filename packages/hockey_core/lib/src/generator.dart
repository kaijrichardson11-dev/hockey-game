// Creates a new world's clubs and players, and each draft class, with their hidden
// ratings. Also the people clubs can hire. Server only.
import 'dart:math' as math;

import 'league/contracts.dart';
import 'lineup.dart';
import 'models/contract.dart';
import 'models/identity.dart';
import 'models/operations.dart';
import 'models/player.dart';
import 'models/ratings.dart';
import 'models/scouting.dart';
import 'models/team.dart';
import 'rng.dart';
import 'rules.dart' show rosterDefense, rosterForwards, rosterGoalies;

const _firstNames = [
  'Aaron', 'Adam', 'Adrian', 'Aidan', 'Alek', 'Alexei', 'Anders', 'Andrei',
  'Anton', 'Arvid', 'Austin', 'Ben', 'Blake', 'Brady', 'Brandon', 'Brennan',
  'Brock', 'Brody', 'Caleb', 'Cam', 'Carl', 'Carter', 'Casey', 'Cedric',
  'Chase', 'Cole', 'Connor', 'Dane', 'Dmitri', 'Dylan', 'Eetu', 'Eli', 'Elias',
  'Emil', 'Emmett', 'Erik', 'Ethan', 'Evan', 'Fabian', 'Felix', 'Filip', 'Gabe',
  'Gavin', 'Gordon', 'Graham', 'Grant', 'Hayden', 'Henrik', 'Hugo', 'Hunter',
  'Ilya', 'Isaac', 'Ivan', 'Jace', 'Jack', 'Jaden', 'Jakob', 'Jakub', 'Jared',
  'Jesse', 'Jonas', 'Jordan', 'Jules', 'Karl', 'Kasper', 'Kieran', 'Kristian',
  'Kyle', 'Landon', 'Lars', 'Leo', 'Liam', 'Logan', 'Luca', 'Lucas', 'Lukas',
  'Maksim', 'Marcus', 'Mason', 'Mats', 'Matthias', 'Max', 'Micah', 'Mikael',
  'Milan', 'Miles', 'Mitchell', 'Nate', 'Nico', 'Niklas', 'Noah', 'Nolan',
  'Olli', 'Oskar', 'Owen', 'Parker', 'Patrik', 'Pavel', 'Quinn', 'Rasmus',
  'Reid', 'Riley', 'Robbie', 'Roman', 'Ryan', 'Sami', 'Sean', 'Sebastian',
  'Shane', 'Simon', 'Stefan', 'Tanner', 'Taylor', 'Teemu', 'Thomas', 'Tobias',
  'Travis', 'Trevor', 'Tyler', 'Viktor', 'Vincent', 'Wade', 'Waylon', 'Wyatt',
  'Xavier', 'Yannick', 'Zach', 'Zane',
];

const _lastNames = [
  'Abbott', 'Abernathy', 'Ahlgren', 'Aldana', 'Allard', 'Auclair', 'Babineau',
  'Bannister', 'Barrow', 'Beaulieu', 'Belanger', 'Berglund', 'Bishop',
  'Blackwood', 'Bolduc', 'Bouchard', 'Boucher', 'Brandt', 'Brekke', 'Brisebois',
  'Brodeaux', 'Burke', 'Calloway', 'Carlsson', 'Castellan', 'Cermak',
  'Chartrand', 'Chisholm', 'Corrigan', 'Cote', 'Crane', 'Dahl', 'Delorme',
  'Desrosiers', 'Dostal', 'Drummond', 'Dufresne', 'Dvorak', 'Ekberg', 'Estrada',
  'Fairbanks', 'Ferraro', 'Fiala', 'Fontaine', 'Forsman', 'Fortin', 'Gagnon',
  'Gallant', 'Gaudet', 'Gilmore', 'Gorski', 'Granlund', 'Hakala', 'Hallberg',
  'Halvorsen', 'Hanley', 'Hartley', 'Hebert', 'Hollis', 'Holm', 'Hradek',
  'Hutchings', 'Ivanov', 'Jankowski', 'Jensen', 'Kallio', 'Keller', 'Kerrigan',
  'Kilian', 'Kinnunen', 'Kohler', 'Kowalczyk', 'Kraus', 'Kuznetsov', 'Kvist',
  'Lachance', 'Lagace', 'Laine', 'Lamarche', 'Larkin', 'Lassen', 'Leclair',
  'Lehtonen', 'Lemieux', 'Levesque', 'Lindgren', 'Lindqvist', 'MacAllister',
  'Macek', 'Maki', 'Malone', 'Marchetti', 'Mattsson', 'Melnik', 'Mercer',
  'Mikkelsen', 'Moravec', 'Morin', 'Nadeau', 'Nilsen', 'Novak', 'Nyberg',
  'Okafor', 'Olander', 'Ostrowski', 'Ouellet', 'Paquette', 'Pelletier',
  'Pemberton', 'Perreault', 'Petrov', 'Pietila', 'Pilon', 'Prokop', 'Quesnel',
  'Rautio', 'Reinholt', 'Renaud', 'Riopel', 'Rosen', 'Rousseau', 'Sabourin',
  'Salonen', 'Sandberg', 'Schaefer', 'Shaw', 'Sorokin', 'Stahl', 'Stanhope',
  'Strand', 'Sutherland', 'Svoboda', 'Tanaka', 'Thibault', 'Thorsen', 'Tomasek',
  'Torres', 'Tremblay', 'Ulmer', 'Vachon', 'Vance', 'Varga', 'Vesely', 'Vinter',
  'Voigt', 'Wahlstrom', 'Wendel', 'Westlund', 'Whitlock', 'Wilde', 'Winther',
  'Wolfe', 'Yakovlev', 'Yates', 'Zelinka', 'Zeman',
];

const _franchises = [
  ('Aurora Bay', 'Wardens', 'ABW', 0xFF1565C0),
  ('Black Harbor', 'Krakens', 'BHK', 0xFF00695C),
  ('Cedar Falls', 'Lumberjacks', 'CFL', 0xFF6D4C41),
  ('Duluth Point', 'Ice Hawks', 'DPH', 0xFFC62828),
  ('Eastport', 'Mariners', 'EPM', 0xFF283593),
  ('Frostburg', 'Yetis', 'FBY', 0xFF0097A7),
  ('Granite City', 'Rams', 'GCR', 0xFF546E7A),
  ('Hollow Lake', 'Loons', 'HLL', 0xFF2E7D32),
  ('Iron Ridge', 'Forge', 'IRF', 0xFFE65100),
  ('Juniper', 'Foxes', 'JNF', 0xFFD84315),
  ('Kingsmere', 'Royals', 'KMR', 0xFF6A1B9A),
  ('Lakehead', 'Voyageurs', 'LHV', 0xFF00838F),
  ('Northgate', 'Sentinels', 'NGS', 0xFF37474F),
  ('Port Sterling', 'Comets', 'PSC', 0xFFAD1457),
  ('Redstone', 'Wolves', 'RSW', 0xFF8E2424),
  ('Summit', 'Avalanche Kings', 'SAK', 0xFF4527A0),
  ('Thunder Valley', 'Bison', 'TVB', 0xFF5D4037),
  ('Union Cross', 'Pilots', 'UCP', 0xFF0277BD),
  ('Vesper', 'Nighthawks', 'VNH', 0xFF311B92),
  ('Westbrook', 'Badgers', 'WBB', 0xFF455A64),
];

/// Former clubs shown in career histories, with how strong each one was.
const _formerClubs = [
  ('Moose River Miners', -1.0),
  ('Quarry Town Flyers', -.7),
  ('Saltfleet Sailors', -.4),
  ('Pine Hollow Owls', -.1),
  ('Brackenridge Bulls', .2),
  ('Marlow Monarchs', .5),
  ('Calder Heights Storm', .8),
  ('Ashford Generals', 1.0),
];

/// The share of skaters with a second skill.
const dualSkillRate = .04;

/// Attributes each role tends to be better or worse at.
const Map<Role, Map<Attr, double>> _roleProfile = {
  Role.sharpshooter: {
    Attr.shotAccuracy: 13, Attr.shotPower: 10, Attr.defPositioning: -7,
    Attr.strength: -3,
  },
  Role.playmaker: {
    Attr.passAccuracy: 12, Attr.vision: 13, Attr.passPower: 7,
    Attr.shotPower: -6, Attr.strength: -4,
  },
  Role.powerForward: {
    Attr.strength: 13, Attr.balance: 10, Attr.shotPower: 5, Attr.speed: -5,
    Attr.agility: -4,
  },
  Role.enforcer: {
    Attr.strength: 16, Attr.balance: 7, Attr.discipline: -18,
    Attr.shotAccuracy: -10, Attr.passAccuracy: -8, Attr.vision: -7,
  },
  Role.speedster: {
    Attr.speed: 15, Attr.acceleration: 14, Attr.agility: 10,
    Attr.strength: -9, Attr.defPositioning: -4,
  },
  Role.twoWay: {
    Attr.defPositioning: 6, Attr.interceptions: 5, Attr.endurance: 6,
    Attr.passAccuracy: 2, Attr.shotAccuracy: 1,
  },
  Role.defensiveForward: {
    Attr.defPositioning: 13, Attr.interceptions: 12, Attr.blocking: 8,
    Attr.faceoff: 6, Attr.shotAccuracy: -8, Attr.vision: -4,
  },
  Role.netFront: {
    Attr.balance: 12, Attr.strength: 8, Attr.shotAccuracy: 6,
    Attr.speed: -8, Attr.passPower: -4,
  },
  Role.offensiveD: {
    Attr.passAccuracy: 10, Attr.vision: 8, Attr.shotPower: 9,
    Attr.speed: 4, Attr.defPositioning: -6, Attr.blocking: -5,
  },
  Role.defensiveD: {
    Attr.defPositioning: 12, Attr.blocking: 13, Attr.interceptions: 7,
    Attr.strength: 6, Attr.shotAccuracy: -9, Attr.vision: -5,
  },
  Role.grinder: {
    Attr.endurance: 11, Attr.strength: 6, Attr.interceptions: 4,
    Attr.vision: -6, Attr.shotAccuracy: -5,
  },
  Role.puckMover: {
    Attr.passAccuracy: 9, Attr.passPower: 8, Attr.speed: 7, Attr.agility: 5,
    Attr.strength: -6, Attr.blocking: -5,
  },
  Role.ironManD: {
    Attr.endurance: 20, Attr.balance: 5, Attr.defPositioning: 3,
    Attr.speed: -3, Attr.shotPower: -4,
  },
  Role.bruiserD: {
    Attr.strength: 14, Attr.balance: 8, Attr.blocking: 7,
    Attr.defPositioning: 4, Attr.discipline: -7, Attr.passAccuracy: -3,
    Attr.vision: -3, Attr.speed: -2,
  },
  Role.twoWayD: {
    Attr.defPositioning: 8, Attr.interceptions: 6, Attr.endurance: 6,
    Attr.passAccuracy: 4, Attr.shotPower: 3, Attr.blocking: 2,
  },
  Role.goalie: {},
};

/// One draft class, with the prospect in each slot at the level in [levels].
/// There are [copies] of each minor league's players. The keys that make them
/// begin with [tag] and the season, and the first copy keeps the keys it always
/// had.
List<Prospect> _draftClass({
  required String secret,
  required int season,
  required Iterable<Team> teams,
  required RatingsVault vault,
  required List<double> levels,
  int copies = 1,
  String tag = '',
}) {
  final names = {
    for (final t in teams)
      for (final p in [...t.roster, ...t.prospects]) p.name
  };
  final result = <Prospect>[];
  for (var copy = 0; copy < copies; copy++) {
    for (var league = 0; league < minorLeagues.length; league++) {
      for (var i = 0; i < _classPositions.length; i++) {
        final key = copy == 0
            ? 'class:$season$tag:$league:$i'
            : 'class:$season$tag:$copy:$league:$i';
        final position = _classPositions[i];
        final spread = Rng.keyed(secret, '$key:level');
        final slot =
            (copy * minorLeagues.length + league) * _classPositions.length + i;
        final player = _createPlayer(
          secret: secret,
          identity: Rng.keyed(secret, key),
          position: position,
          fixedRole: position == Position.d
              ? Rng.keyed(secret, '$key:role').pick(Role.defense)
              : null,
          level: levels[slot],
          age: (identity) => identity.range(17, 19),
          nameIsFree: (first, last) => names.add('$first $last'),
          idIsFree: (id) => !vault.containsKey(id),
          vault: vault,
        )..history.clear();
        player.number = spread.range(2, 98);
        result.add(Prospect(
            player, league, minorLeagues[league].clubs[i % 4]));
      }
    }
  }
  return result;
}

/// A season's draft class: sixteen young players in each minor league. Each
/// prospect is aimed at an overall by their place in the class, dealt out at
/// random so the leagues tell nothing about who is good.
List<Prospect> generateDraftClass({
  required String secret,
  required int season,
  required Iterable<Team> teams,
  required RatingsVault vault,
  int copies = 1,
  String tag = '',
}) {
  final classSize = copies * minorLeagues.length * _classPositions.length;
  final places = [for (var i = 0; i < classSize; i++) i];
  Rng.keyed(secret, 'class:$season$tag:places').shuffle(places);
  final noise = Rng.keyed(secret, 'class:$season$tag:aim');
  final aims = [
    for (final place in places)
      _classTarget(place, classSize) + noise.gaussian(0, 3),
  ];
  // Ratings come out wider than the levels they are made from. One trial of the
  // class shows how far each prospect lands from their aim, and the levels are
  // corrected by that much.
  final trial = _draftClass(
      secret: secret,
      season: season,
      teams: teams,
      vault: Map.of(vault),
      levels: aims,
      copies: copies,
      tag: tag);
  return _draftClass(
      secret: secret,
      season: season,
      teams: teams,
      vault: vault,
      copies: copies,
      tag: tag,
      levels: [
        for (var slot = 0; slot < classSize; slot++)
          aims[slot] + (aims[slot] - trial[slot].player.overall),
      ]);
}

/// The overall a prospect in [place] of a class of [classSize] aims for. Only a
/// handful at the top are in the 70s, a few more in the 60s, and the rest of
/// the class falls away to the low 50s, so good players are rare.
double _classTarget(int place, int classSize) {
  final rest = 1 - place / classSize;
  final squared = rest * rest;
  final fourth = squared * squared;
  return 50 + 36 * fourth * fourth;
}

/// Three prospects a club gains as each season begins. Most are well short of
/// the pros. About one in five has the potential to become a star.
List<Player> generateClubProspects({
  required String secret,
  required int season,
  required Team team,
  required Iterable<Team> teams,
  required RatingsVault vault,
}) {
  final names = {
    for (final t in teams)
      for (final p in [...t.roster, ...t.prospects]) p.name
  };
  final result = <Player>[];
  for (var i = 0; i < 3; i++) {
    final key = 'club-prospect:$season:${team.id}:$i';
    final spread = Rng.keyed(secret, '$key:level');
    final bright = spread.chance(.2);
    final position = Rng.keyed(secret, '$key:pos').pick(_classPositions);
    final player = _createPlayer(
      secret: secret,
      identity: Rng.keyed(secret, key),
      position: position,
      fixedRole: position == Position.d
          ? Rng.keyed(secret, '$key:role').pick(Role.defense)
          : null,
      level: bright ? 49 + spread.gaussian(0, 2) : 43 + spread.gaussian(0, 3),
      age: (identity) => identity.range(18, 19),
      nameIsFree: (first, last) => names.add('$first $last'),
      idIsFree: (id) => !vault.containsKey(id),
      vault: vault,
    )..history.clear();
    if (bright) {
      final raw = vault[player.id]!;
      vault[player.id] =
          raw.withPotential(math.max(raw.potential, 80 + spread.nextDouble() * 8));
    }
    player.number = spread.range(2, 98);
    result.add(player);
  }
  return result;
}

const _classPositions = [
  Position.c, Position.lw, Position.rw, Position.c, Position.lw, //
  Position.rw, Position.c, Position.lw, Position.rw, Position.d,
  Position.d, Position.d, Position.d, Position.d, Position.g, Position.g,
];

/// The scouts one club could hire in [year].
List<Scout> scoutCandidates(String secret, int year, String teamId) {
  final rng = Rng.keyed(secret, 'scouts:$year:$teamId');
  final used = <String>{};
  String name() {
    while (true) {
      final full = '${rng.pick(_firstNames)} ${rng.pick(_lastNames)}';
      if (used.add(full)) return full;
    }
  }

  const spread = [(1, 2), (1, 3), (2, 3), (2, 4), (2, 4), (3, 4), (3, 5), (4, 5)];
  assert(spread.length == scoutsOffered);
  return [
    for (final (i, (low, high)) in spread.indexed)
      Scout('s$year:$i', name(), rng.range(low, high))
  ];
}

/// The people one club could hire in [year]: three for each job, at a spread
/// of ratings. Every club has its own.
List<StaffMember> staffCandidates(String secret, int year, String teamId) {
  final rng = Rng.keyed(secret, 'staff:$year:$teamId');
  final used = <String>{};
  String name() {
    while (true) {
      final full = '${rng.pick(_firstNames)} ${rng.pick(_lastNames)}';
      if (used.add(full)) return full;
    }
  }

  return [
    for (final role in StaffRole.values)
      for (final (i, (low, high)) in const [(1, 2), (2, 4), (3, 5)].indexed)
        StaffMember(
            '$year:${role.name}:$i', name(), role, rng.range(low, high))
  ];
}

class GeneratedLeague {
  GeneratedLeague(this.teams, this.vault);
  final List<Team> teams;
  final RatingsVault vault;
}

/// Builds a league from a secret. Nothing a manager can see (ids, roster order,
/// shirt numbers) may hint at which players are the talented ones, and every
/// hidden value comes from its own random stream.
GeneratedLeague generateLeague(String secret, int teamCount,
    {int salaryCap = 104000, bool openClubs = false}) {
  assert(teamCount >= 2 &&
      teamCount <= (openClubs ? logoMascots.length : _franchises.length));
  Rng stream(String purpose) => Rng.keyed(secret, purpose);
  final vault = <String, Ratings>{};
  final usedNames = <String>{};
  final usedIds = <String>{};
  final teams = <Team>[];

  for (var t = 0; t < teamCount; t++) {
    final f = _franchises[t];
    final quality = stream('quality:$t').gaussian(0, 1.6);
    final roster = <Player>[];

    void add(Position position, Role? fixedRole, double tier) {
      roster.add(_createPlayer(
        secret: secret,
        identity: stream('identity:$t:${roster.length}'),
        position: position,
        fixedRole: fixedRole,
        level: 62 + tier + quality,
        age: (identity) => identity.gaussian(26, 4.5).round().clamp(18, 38),
        nameIsFree: (first, last) =>
            !roster.any((p) => p.lastName == last) &&
            usedNames.add('$first $last'),
        idIsFree: usedIds.add,
        vault: vault,
      ));
    }

    const forwardPositions = [Position.c, Position.lw, Position.rw];
    // Nine dress, which leaves five to rest the tired ones.
    for (var i = 0; i < rosterForwards; i++) {
      final tier = i < 3
          ? 7.0
          : i < 6
              ? 3.0
              : i < 9
                  ? -1.0
                  : -5.0;
      // The first nine cover every forward role; the rest are random.
      final role = i < Role.forwards.length
          ? Role.forwards[(i + t * 3) % Role.forwards.length]
          : null;
      add(forwardPositions[i % 3], role, tier);
    }
    for (var i = 0; i < rosterDefense; i++) {
      final tier = i < 2
          ? 5.0
          : i < 4
              ? 1.0
              : -4.0;
      // Every club has every kind of defenseman, in a different order.
      add(Position.d, Role.defense[(i + t * 2) % Role.defense.length], tier);
    }
    for (var i = 0; i < rosterGoalies; i++) {
      add(Position.g, null, const [5.0, -1.0, -7.0][i]);
    }

    // Creation order runs from best tier to worst, so it must not survive.
    roster.sort((a, b) => a.lastName.compareTo(b.lastName));
    final numbers = List.generate(97, (i) => i + 2);
    stream('numbers:$t').shuffle(numbers);
    for (var i = 0; i < roster.length; i++) {
      roster[i].number = numbers[i];
    }

    // In an open league a club has no name until the first round opens, when
    // the clubs nobody has built take the mascots nobody picked.
    final team = Team(
      id: 't$t',
      city: openClubs ? '' : f.$1,
      nickname: openClubs ? openClubName : f.$2,
      abbreviation: openClubs ? '---' : f.$3,
      color: openClubs ? 0xFF607D8B : f.$4,
      roster: roster,
    );
    team.plan = autoPlan(team);
    assignStartingContracts(secret, team, salaryCap);
    teams.add(team);
  }
  return GeneratedLeague(teams, vault);
}

/// [level] is the ability the player's attributes are scattered around.
Player _createPlayer({
  required String secret,
  required Rng identity,
  required Position position,
  required Role? fixedRole,
  required double level,
  required int Function(Rng identity) age,
  required bool Function(String first, String last) nameIsFree,
  required bool Function(String id) idIsFree,
  required RatingsVault vault,
}) {
  String first, last;
  do {
    first = identity.pick(_firstNames);
    last = identity.pick(_lastNames);
  } while (!nameIsFree(first, last));
  String id;
  do {
    id = 'p${identity.nextInt(1 << 30).toRadixString(36)}';
  } while (!idIsFree(id));
  final Role role = fixedRole ??
      identity.pick<Role>(
          position == Position.g ? Role.goalies : Role.forwards);
  final years = age(identity);

  final traitRng = Rng.keyed(secret, 'traits:$id');
  final traits = <Trait>{};
  final traitCount = traitRng.chance(.55) ? (traitRng.chance(.2) ? 2 : 1) : 0;
  while (traits.length < traitCount) {
    traits.add(traitRng.pick(Trait.values));
  }
  // A rare few skaters have a second skill, from the same group of roles.
  final skills = Rng.keyed(secret, 'skills:$id');
  final Role? second = position == Position.g || !skills.chance(dualSkillRate)
      ? null
      : skills.pick([
          for (final r in position.isForward ? Role.forwards : Role.defense)
            if (r != role) r
        ]);
  final player = Player(
    id: id,
    firstName: first,
    lastName: last,
    age: years,
    number: 0,
    position: position,
    role: role,
    traits: traits,
  )..secondRole = second;
  final hidden = Rng.keyed(secret, 'ratings:$id');
  final base = level + hidden.gaussian(0, 5);
  // A two-skill player also has some of the second role's strengths.
  final profile = {
    for (final a in Attr.values)
      a: (_roleProfile[role]![a] ?? 0.0) +
          (second == null ? 0.0 : (_roleProfile[second]![a] ?? 0.0) * .5),
  };
  final values = [
    for (final a in Attr.values)
      (base + (profile[a] ?? 0) + hidden.gaussian(0, 6)).clamp(25.0, 98.0)
  ];
  final ratings = Ratings(values, potential: 0);
  final overall = ratings.overall(position);
  final headroom = math.max(0, 27 - years) * hidden.nextDouble() * 2.2;
  final wide =
      Ratings(values, potential: (overall + headroom).clamp(25.0, 99.0))
          .widened(position);
  vault[id] = wide;
  player.overall = wide.overallFor(position);
  player.startOverall = player.overall;
  // Past statistics come from before the widening, so that they stay
  // believable.
  _generateHistory(Rng.keyed(secret, 'history:$id'), player, ratings);
  return player;
}

/// A replacement from outside the league rosters, young or a journeyman, on a cheap two
/// season contract. [key] must be different for every call-up.
Player generateCallUp({
  required String secret,
  required String key,
  required Position position,
  required Team team,
  required Iterable<Team> teams,
  required RatingsVault vault,
  double level = 55,
}) {
  final names = {
    for (final t in teams)
      for (final p in t.roster) p.name
  };
  final player = _createPlayer(
    secret: secret,
    identity: Rng.keyed(secret, 'callup:$key'),
    position: position,
    // Defensemen need a defense role; the others are picked as usual.
    fixedRole: position == Position.d
        ? Rng.keyed(secret, 'callup-role:$key').pick(Role.defense)
        : null,
    level: level,
    age: (identity) => identity.range(19, 27),
    nameIsFree: (first, last) =>
        !names.contains('$first $last') &&
        !team.roster.any((p) => p.lastName == last),
    idIsFree: (id) => !vault.containsKey(id),
    vault: vault,
  )..contract = Contract(minSalary, 2);
  // Nobody drafted them: few have much higher to go.
  final raw = vault[player.id]!;
  vault[player.id] = raw.withPotential(
      player.overall + (raw.potential - player.overall) * .4);
  final taken = {for (final p in team.roster) p.number};
  player.number = [for (var n = 2; n < 99; n++) n]
      .firstWhere((n) => !taken.contains(n));
  return player;
}

void _generateHistory(Rng rng, Player p, Ratings r) {
  final seasons = math.min(3, p.age - 18);
  var club = rng.pick(_formerClubs);
  for (var back = seasons; back >= 1; back--) {
    if (rng.chance(.25)) club = rng.pick(_formerClubs);
    final s = StatLine();
    // Ability this long ago, and how much the coach there actually used them.
    final youth = p.age - back < 24 ? back * 2.0 : 0.0;
    final usage = (1 + rng.gaussian(0, .28)).clamp(.45, 1.5);
    final strength = club.$2;

    if (p.position == Position.g) {
      s.gp = (14 * usage + rng.range(-3, 3)).round().clamp(2, 28);
      s.shotsAgainst = (s.gp * (29 - strength * 3.5 + rng.gaussian(0, 1))).round();
      final sv = (.903 +
              (r.goaltending - youth - 64) * .0012 +
              strength * .004 +
              rng.gaussian(0, .008))
          .clamp(.85, .94);
      s.goalsAgainst = (s.shotsAgainst * (1 - sv)).round();
      s.toiSeconds = s.gp * 3480;
      final winRate = (.5 + strength * .18 + (sv - .903) * 6).clamp(.1, .85);
      s.wins = (s.gp * winRate).round();
      s.otLosses = rng.range(0, math.min(3, s.gp - s.wins));
      s.losses = s.gp - s.wins - s.otLosses;
      s.shutouts = rng.chance(sv > .915 ? .7 : .2) ? rng.range(1, 2) : 0;
    } else {
      s.gp = rng.range(20, 30);
      final isD = p.position == Position.d;
      final team = 1 + strength * .18;
      final shotRate = (isD ? 1.5 : 2.3) *
          usage *
          team *
          math.exp((r.shooting - youth - 64) / 70);
      s.shots = math.max(1, (s.gp * shotRate + rng.gaussian(0, 5)).round());
      final pct = ((isD ? .055 : .105) *
              math.exp((r.shooting - youth - 64) / 38) *
              (1 + rng.gaussian(0, .22)))
          .clamp(.01, .24);
      s.goals = (s.shots * pct).round();
      final assistRate = (isD ? .36 : .42) *
          usage *
          team *
          math.exp((r.playmaking - youth - 64) / 28);
      s.assists =
          math.max(0, (s.gp * assistRate + rng.gaussian(0, 2.5)).round());
      s.plusMinus = (strength * 11 +
              (r.defending - youth - 64) * .3 +
              rng.gaussian(0, 5))
          .round();
      final temper = math.max(.1, (78 - r[Attr.discipline]) / 20);
      s.pim = math.max(0, (s.gp * .45 * temper + rng.gaussian(0, 3)).round());
      s.hits = math.max(
          0, (s.gp * 1.6 * math.exp((r.physical - 64) / 25)).round());
      s.blocks = math.max(
          0, (s.gp * (isD ? 1.4 : .5) * math.exp((r[Attr.blocking] - 64) / 30)).round());
      s.toiSeconds = (s.gp * (isD ? 1200 : 900) * usage).round();
    }
    p.history.add(SeasonRecord(
        back == 1 ? 'Last season' : '$back seasons ago', club.$1, s));
  }
}
