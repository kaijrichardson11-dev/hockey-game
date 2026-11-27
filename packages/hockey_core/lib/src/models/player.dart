import 'contract.dart';

enum Position {
  c('C', 'Center'),
  lw('LW', 'Left Wing'),
  rw('RW', 'Right Wing'),
  d('D', 'Defense'),
  g('G', 'Goalie');

  const Position(this.code, this.label);
  final String code;
  final String label;

  bool get isForward => this == c || this == lw || this == rw;
}

enum Role {
  sharpshooter('Sharpshooter', 'SNP', 'Excellent shooting and finishing.'),
  playmaker('Playmaker', 'PLY', 'Creates chances through passing and vision.'),
  powerForward('Power Forward', 'PWF', 'Uses strength to create space.'),
  enforcer('Enforcer', 'ENF', 'Disrupts opponents and protects teammates.'),
  speedster('Speedster', 'SPD', 'Creates chances with pace.'),
  twoWay('Two-Way Forward', '2WY', 'Contributes at both ends.'),
  defensiveForward('Defensive Forward', 'DFW', 'Backchecks and wins pucks.'),
  netFront('Net-Front Specialist', 'NET', 'Screens goalies, finds rebounds.'),
  grinder('Grinder', 'GRD', 'Outworks opponents for loose pucks.'),
  offensiveD('Offensive Defenseman', 'OFD', 'Joins attacks from the blue line.'),
  defensiveD('Defensive Defenseman', 'DFD', 'Positioning and shot blocking.'),
  puckMover('Puck-Moving Defenseman', 'PMD', 'Starts attacks with quick exits.'),
  twoWayD('Two-Way Defenseman', '2WD', 'Reliable at both ends.'),
  bruiserD('Bruiser Defenseman', 'BRD', 'Punishes anyone who comes near.'),
  reflexG('Reflex Goalie', 'RFX', 'Relies on quick reactions.'),
  positioningG('Positioning Goalie', 'POS', 'Relies on angles and reads.'),
  hybridG('Hybrid Goalie', 'HYB', 'Mixes reflexes and positioning.');

  const Role(this.label, this.code, this.description);
  final String label;
  final String code;
  final String description;

  static const forwards = [
    sharpshooter,
    playmaker,
    powerForward,
    enforcer,
    speedster,
    twoWay,
    defensiveForward,
    netFront,
    grinder,
  ];
  static const defense = [
    offensiveD,
    defensiveD,
    puckMover,
    twoWayD,
    bruiserD,
  ];
  static const goalies = [reflexG, positioningG, hybridG];
}

enum Trait {
  leader('Leader'),
  clutch('Clutch'),
  consistent('Consistent'),
  hothead('Hothead'),
  workhorse('Workhorse'),
  injuryProne('Injury-prone'),
  teamPlayer('Team Player'),
  superstar('Superstar');

  const Trait(this.label);
  final String label;
}

/// Public, box-score statistics. Everything here is observable by any manager.
class StatLine {
  int gp = 0;
  int goals = 0;
  int assists = 0;
  int shots = 0;
  int plusMinus = 0;
  int pim = 0;
  int hits = 0;
  int blocks = 0;
  int toiSeconds = 0;
  int faceoffsWon = 0;
  int faceoffsTaken = 0;

  // Goaltending.
  int wins = 0;
  int losses = 0;
  int otLosses = 0;
  int shotsAgainst = 0;
  int goalsAgainst = 0;
  int shutouts = 0;

  int get points => goals + assists;
  int get saves => shotsAgainst - goalsAgainst;
  double get shootingPct => shots == 0 ? 0 : goals * 100 / shots;
  double get savePct => shotsAgainst == 0 ? 0 : saves / shotsAgainst;
  double get goalsAgainstAverage =>
      toiSeconds == 0 ? 0 : goalsAgainst * 3600 / toiSeconds;
  String get toiPerGame {
    if (gp == 0) return '0:00';
    final s = toiSeconds ~/ gp;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  void add(StatLine o) {
    gp += o.gp;
    goals += o.goals;
    assists += o.assists;
    shots += o.shots;
    plusMinus += o.plusMinus;
    pim += o.pim;
    hits += o.hits;
    blocks += o.blocks;
    toiSeconds += o.toiSeconds;
    faceoffsWon += o.faceoffsWon;
    faceoffsTaken += o.faceoffsTaken;
    wins += o.wins;
    losses += o.losses;
    otLosses += o.otLosses;
    shotsAgainst += o.shotsAgainst;
    goalsAgainst += o.goalsAgainst;
    shutouts += o.shutouts;
  }
}

class SeasonRecord {
  SeasonRecord(this.seasonLabel, this.teamName, this.stats);
  final String seasonLabel;
  final String teamName;
  final StatLine stats;
}

/// What every manager may know about a player. Ability ratings are not here:
/// they live in a private vault that only the simulation reads.
class Player {
  Player({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.age,
    required this.number,
    required this.position,
    required this.role,
    required this.traits,
  });

  final String id;
  final String firstName;
  final String lastName;
  int age;
  int number;
  final Position position;
  final Role role;
  final Set<Trait> traits;

  final List<SeasonRecord> history = [];
  StatLine season = StatLine();
  StatLine playoffs = StatLine();

  /// Freshness between games, 0-100.
  double condition = 100;

  /// Salaries and terms are public, like real hockey.
  Contract contract = Contract(minSalary, 1);

  /// What this player wants in a new deal. Only their own club is told.
  ContractTerms? asking;

  /// Overall ability from 1 to 99. The attributes behind it are never shown.
  int overall = 0;

  /// First league round (0 based) in which the player can play again.
  int returnRound = 0;
  String? injury;

  /// Consecutive games started, for goalie rotation.
  int consecutiveStarts = 0;

  String get name => '$firstName $lastName';
  String get shortName => '${firstName[0]}. $lastName';

  String get conditionLabel => condition >= 90
      ? 'Fresh'
      : condition >= 75
          ? 'Good'
          : condition >= 60
              ? 'Tired'
              : 'Exhausted';
}
