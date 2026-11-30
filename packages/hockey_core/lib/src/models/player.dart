// A player: position, role, traits, contract, statistics, condition and morale.
// The hidden ratings are kept apart, in ratings.dart.
import 'contract.dart';
import 'scouting.dart';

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
  sharpshooter('Sharpshooter', 'Excellent shooting and finishing.'),
  playmaker('Playmaker', 'Creates chances through passing and vision.'),
  powerForward('Power Forward', 'Uses strength to create space.'),
  enforcer('Enforcer', 'Disrupts opponents and protects teammates.'),
  speedster('Speedster', 'Creates chances with pace.'),
  twoWay('Two-Way Forward', 'Contributes at both ends.'),
  defensiveForward('Defensive Forward', 'Backchecks and wins pucks.'),
  netFront('Net-Front Specialist', 'Screens goalies, finds rebounds.'),
  grinder('Grinder', 'Outworks opponents for loose pucks.'),
  offensiveD('Offensive Defenseman', 'Joins attacks from the blue line.'),
  defensiveD('Defensive Defenseman', 'Positioning and shot blocking.'),
  puckMover('Puck-Moving Defenseman', 'Starts attacks with quick exits.'),
  twoWayD('Two-Way Defenseman', 'Defends well and joins the rush when it is on.'),
  // Also called a bruiser: the same job as the Enforcer up front.
  bruiserD('Enforcer Defenseman', 'Also called a bruiser. Hits anyone who comes near.'),
  ironManD('Iron Man Defenseman', 'Plays heavy minutes and barely tires.'),
  goalie('Goalie', 'Stops pucks.');

  const Role(this.label, this.description);
  final String label;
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
    ironManD,
  ];
  /// Goalies have no styles: there is just the one.
  static const goalies = [goalie];
}

/// Personality. Only a player's own club is told.
enum Trait {
  leader('Leader', 'Lifts the team in games and stays a little happier.'),
  clutch('Clutch', 'Better in playoffs and tight third periods.'),
  consistent('Consistent', 'Has fewer good and bad nights.'),
  hothead('Hothead', 'Takes more penalties and sours faster.'),
  workhorse('Workhorse', 'Improves faster and declines more slowly.'),
  injuryProne('Injury-prone', 'Gets hurt more often.'),
  teamPlayer('Team Player',
      'Helps line fit, asks for less and shrugs off setbacks.'),
  superstar('Superstar', 'Asks for more and hates sitting out.');

  const Trait(this.label, this.description);
  final String label;
  final String description;
}

/// How content a player is. It changes what they want to re-sign, and nothing
/// that happens on the ice.
const startingMorale = 60.0;

/// Below this, a player will not talk about a new deal.
const refusesBelow = 25;

/// At or above this, a player is pleased with the club and asks for less.
const pleasedFrom = 75;

/// Below this, a player is so unhappy that they ask to be traded. It takes
/// until morale is back above [tradeRequestCleared] for the request to lapse.
const tradeRequestBelow = 15;
const tradeRequestCleared = 35;

String moraleLabel(double morale) => morale >= 75
    ? 'Happy'
    : morale >= 50
        ? 'Content'
        : morale >= refusesBelow
            ? 'Unhappy'
            : 'Wants out';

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
  /// Fixed, except when an old world turns a forward into a defenseman.
  Position position;
  /// Fixed, except when an old world is given a role added since.
  Role role;

  /// A rare second skill: someone who does two jobs. Their lines get more from
  /// them. Null for almost everyone.
  Role? secondRole;
  final Set<Trait> traits;

  final List<SeasonRecord> history = [];
  StatLine season = StatLine();
  StatLine playoffs = StatLine();

  /// Freshness between games, 0-100.
  double condition = 100;

  /// Salaries and terms are public, like real hockey.
  Contract contract = Contract(minSalary, 1);

  /// What this player is hoping for. Server only: it is never sent to anyone,
  /// who have to find a price by making offers.
  ContractTerms? asking;

  /// What a free agent earned before. Public.
  int previousSalary = 0;

  /// The club a free agent chose to leave, which they will not go back to.
  /// Public, and cleared once free agency closes.
  String? movedOnFrom;

  /// Overall ability from 1 to 99, which only the server knows. In what a
  /// manager is sent, it is the middle of their scouts' estimate, or zero for
  /// someone nobody has watched.
  int overall = 0;

  /// How a manager's scouts see this player. In the app it is whatever was
  /// sent. On the server, [assess] works it out for a manager's own players;
  /// computer clubs have none.
  ScoutReport? Function()? assess;
  ScoutReport? sentReport;
  ScoutReport? get report => assess?.call() ?? sentReport;

  /// What the club that holds this player goes by when putting them in order,
  /// so that nothing gives away more than its scouts know.
  int get rank => report?.mid ?? overall;

  /// Overall when this season began, or when the player arrived since.
  int startOverall = 0;

  /// Overall as each earlier season began, as (season, overall).
  final List<(int, int)> ratingHistory = [];

  /// How far the overall has moved this season.
  int get change => overall - startOverall;

  /// 0 to 100. Private to the club, like the two counts below.
  double morale = startingMorale;

  /// So unhappy that they have asked to be traded. Private to the club.
  bool wantsTrade = false;

  /// Games this season the player was healthy for, and how many of those they
  /// dressed for.
  int healthyGames = 0;
  int dressedGames = 0;

  bool get refusesToResign => morale < refusesBelow;

  /// First league round (0 based) in which the player can play again.
  int returnRound = 0;
  String? injury;

  /// Consecutive games started, for goalie rotation.
  int consecutiveStarts = 0;

  String get name => '$firstName $lastName';
  String get shortName => '${firstName[0]}. $lastName';

  String get conditionLabel => condition >= 90
      ? 'Fresh'
      : condition >= 50
          ? 'Good'
          : condition >= 35
              ? 'Tired'
              : 'Exhausted';
}
