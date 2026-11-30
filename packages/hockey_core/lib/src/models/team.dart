import 'contract.dart';
import 'operations.dart';
import 'player.dart';

/// Above this a player is fit to carry on: nobody is called tired, or rested
/// automatically unless a manager asks, until they drop below it.
const tiredBelow = 50;

/// How many shootout takers a manager names.
const shootoutPicks = 5;

/// How much of the usual tiredness an Iron Man Defenseman picks up.
const ironManTiring = .6;

/// How much ability a skater loses for each point of condition below full,
/// down to [tiredBelow], and for each point below that. At 75 they play 3%
/// worse, at 50, 6%, and at 30, nearly 12%.
const skaterTiring = .0012;
const exhaustedTiring = .0028;

/// How much ability a goalie gains or loses for each point of condition above
/// or below [goalieUsual], where starters usually are.
const goalieTiring = .0035;
const goalieUsual = 85;

/// A starting goalie below this at faceoff gives way to a fresher backup,
/// unless the manager has switched resting off.
const goalieRestBelow = 75;

enum OffenseSystem {
  balanced('Balanced', 'No clear strength or weakness.'),
  cycle('Cycle', 'Works the puck low for better chances. Weak against man-to-man.'),
  rush('Rush', 'Fast transitions. Strong against forecheckers, weak against the trap.'),
  shootOnSight('Shoot on Sight', 'High volume, lower quality. Gets pucks through passive zones.');

  const OffenseSystem(this.label, this.description);
  final String label;
  final String description;
}

enum DefenseSystem {
  zone('Passive Zone', 'Protects the slot and blocks shots. Concedes zone time.'),
  forecheck('Aggressive Forecheck', 'Forces turnovers up ice. Can be beaten by speed.'),
  trap('Neutral Zone Trap', 'Clogs the middle. Creates little offense of its own.'),
  manToMan('Man-to-Man', 'Disrupts passing and cycling. Gives up space when beaten.');

  const DefenseSystem(this.label, this.description);
  final String label;
  final String description;
}

enum LineUsage {
  balanced('Roll all three lines', [.36, .34, .30]),
  topHeavy('Lean on top lines', [.40, .35, .25]),
  ride('Ride the stars', [.45, .37, .18]);

  const LineUsage(this.label, this.shares);
  final String label;
  final List<double> shares;
}

class Tactics {
  OffenseSystem offense = OffenseSystem.balanced;
  DefenseSystem defense = DefenseSystem.zone;

  /// 1 (lock it down) to 5 (all-out attack).
  int pressure = 3;

  /// 1 (careful) to 3 (punishing).
  int physicality = 2;

  LineUsage usage = LineUsage.balanced;

  /// Own forward line (0-2) to send out against the opponent's top line.
  int? shadowLine;

  /// Seconds left in the third at which to pull the goalie when trailing.
  /// Zero means never pull automatically.
  int pullGoalieAt = 90;

  Map<String, dynamic> toJson() => {
        'offense': offense.name,
        'defense': defense.name,
        'pressure': pressure,
        'physicality': physicality,
        'usage': usage.name,
        'shadowLine': shadowLine,
        'pullGoalieAt': pullGoalieAt,
      };

  static Tactics fromJson(Map<String, dynamic> j) => Tactics()
    ..offense = OffenseSystem.values.byName(j['offense'] as String)
    ..defense = DefenseSystem.values.byName(j['defense'] as String)
    ..pressure = j['pressure'] as int
    ..physicality = j['physicality'] as int
    ..usage = LineUsage.values.byName(j['usage'] as String)
    // There used to be a fourth line.
    ..shadowLine = switch (j['shadowLine'] as int?) {
      null => null,
      final line => line > 2 ? 2 : line,
    }
    ..pullGoalieAt = j['pullGoalieAt'] as int;
}

/// Rules applied before each game, including while the manager is away.
class Automation {
  /// Scratch players below this condition if a replacement exists. 0 = off.
  int restBelowCondition = tiredBelow;

  /// At the end of a season, re-sign expiring players at their asking price
  /// while the cap allows, unless they have been marked to leave.
  bool autoResign = true;

  /// Start the backup after this many straight starts. 0 = off.
  int rotateGoalieAfter = 4;

  Map<String, dynamic> toJson() =>
      {
        'rest': restBelowCondition,
        'rotate': rotateGoalieAfter,
        'resign': autoResign,
      };

  static Automation fromJson(Map<String, dynamic> j) => Automation()
    ..restBelowCondition = j['rest'] as int
    ..rotateGoalieAfter = j['rotate'] as int
    ..autoResign = j['resign'] as bool? ?? true;
}

/// The five jobs a manager hands out. Each works while its holder is on the
/// ice.
enum TeamRole {
  captain('Captain', 'C',
      'Everyone on the ice plays a little better. Most with a born leader.'),
  assistant1('Assistant captain', 'A',
      'A smaller lift to whoever is on the ice with them.'),
  assistant2('Assistant captain', 'A',
      'A smaller lift to whoever is on the ice with them.'),
  quarterback('Power-play quarterback', 'PP',
      'Leads the first power play, which moves the puck better with them.'),
  anchor('Penalty-kill anchor', 'PK',
      'Leads the first penalty kill, which gives up weaker shots with them.');

  const TeamRole(this.label, this.badge, this.description);
  final String label;
  final String badge;
  final String description;

  /// The captain and assistants wear letters, one to a player.
  bool get isLetter => this == captain || this == assistant1 || this == assistant2;
}

/// Saved lines, tactics and automation. Empty string marks an unfilled slot.
class GamePlan {
  GamePlan({
    required this.forwardLines,
    required this.defensePairs,
    required this.goalies,
    required this.powerPlay,
    required this.penaltyKill,
    Map<TeamRole, String>? roles,
    List<String>? shootout,
    Tactics? tactics,
    Automation? automation,
  })  : roles = roles ?? {},
        shootout = shootout ?? [],
        tactics = tactics ?? Tactics(),
        automation = automation ?? Automation();

  /// Role to the skater who holds it.
  final Map<TeamRole, String> roles;

  /// Who takes the shootout attempts, first to last. After these come the
  /// other dressed skaters.
  final List<String> shootout;

  /// Puts [playerId] at [place] in the shootout order. Someone already in the
  /// order swaps places.
  void giveShot(int place, String playerId) {
    final was = shootout.indexOf(playerId);
    while (shootout.length <= place) {
      shootout.add('');
    }
    if (was >= 0) shootout[was] = shootout[place];
    shootout[place] = playerId;
    shootout.removeWhere((id) => id.isEmpty);
  }

  /// Gives [role] to [playerId]. Nobody wears two letters: whoever takes a
  /// second one swaps.
  void giveRole(TeamRole role, String playerId) {
    if (role.isLetter) {
      for (final other in TeamRole.values) {
        if (other != role && other.isLetter && roles[other] == playerId) {
          final mine = roles[role];
          if (mine == null) {
            roles.remove(other);
          } else {
            roles[other] = mine;
          }
        }
      }
    }
    roles[role] = playerId;
  }

  /// Three lines ordered LW, C, RW.
  final List<List<String>> forwardLines;

  /// Three pairs ordered left, right.
  final List<List<String>> defensePairs;

  /// Starter then backup.
  final List<String> goalies;

  /// Two units of five.
  final List<List<String>> powerPlay;

  /// Two units of four: two forwards, then two defensemen.
  final List<List<String>> penaltyKill;

  final Tactics tactics;
  final Automation automation;

  Map<String, dynamic> toJson() => {
        'f': forwardLines,
        'd': defensePairs,
        'g': goalies,
        'pp': powerPlay,
        'pk': penaltyKill,
        'roles': {for (final e in roles.entries) e.key.name: e.value},
        'so': shootout,
        'tactics': tactics.toJson(),
        'auto': automation.toJson(),
      };

  static GamePlan fromJson(Map<String, dynamic> j) {
    List<List<String>> grid(Object? o) => [
          for (final row in o as List) [...(row as List).cast<String>()]
        ];
    return GamePlan(
      forwardLines: grid(j['f']),
      defensePairs: grid(j['d']),
      goalies: [...(j['g'] as List).cast<String>()],
      powerPlay: grid(j['pp']),
      penaltyKill: grid(j['pk']),
      roles: {
        for (final e in ((j['roles'] as Map?) ?? const {}).entries)
          TeamRole.values.byName(e.key as String): e.value as String
      },
      shootout: [...((j['so'] as List?) ?? const []).cast<String>()],
      tactics: Tactics.fromJson((j['tactics'] as Map).cast()),
      automation: Automation.fromJson((j['auto'] as Map).cast()),
    );
  }

  GamePlan copy() => GamePlan.fromJson(toJson());

  /// Puts [playerId] into a slot. If they already hold another slot in the same
  /// group, the two players swap so nobody is listed twice.
  static void assign(List<List<String>> group, int row, int col, String playerId) {
    final displaced = group[row][col];
    for (final line in group) {
      final at = line.indexOf(playerId);
      if (at >= 0) line[at] = displaced;
    }
    group[row][col] = playerId;
  }
}

class TeamRecord {
  int wins = 0;
  int losses = 0;
  int otLosses = 0;
  int goalsFor = 0;
  int goalsAgainst = 0;
  int ppGoals = 0;
  int ppChances = 0;

  int get gp => wins + losses + otLosses;
  int get points => wins * 2 + otLosses;
  int get goalDiff => goalsFor - goalsAgainst;
  double get ppPct => ppChances == 0 ? 0 : ppGoals * 100 / ppChances;
}

class Team {
  Team({
    required this.id,
    required this.city,
    required this.nickname,
    required this.abbreviation,
    required this.color,
    required this.roster,
  });

  final String id;

  /// The name, which a manager may build when they take the club: see
  /// [mascots] and [cities].
  String city;
  String nickname;
  String abbreviation;

  /// The mascot the club was built from, once a manager has built it. Null for
  /// clubs from before the Team Builder, which keep their old look.
  String? mascot;

  /// The roster as the last season began, and how strong the projection made
  /// it. Private to the club: they show what changed in the offseason.
  List<String> lastRoster = [];
  double projectedStrength = 0;

  /// ARGB. The mascot's main colour once one is built.
  int color;
  final List<Player> roster;

  /// What cut players still cost. Public, like salaries.
  final List<DeadCap> deadCap = [];

  /// Drafted players not yet called up. Private to the club.
  final List<Player> prospects = [];

  late GamePlan plan;

  /// False for a club a manager has just taken over, until they have put its
  /// lines together: their lines screen starts with everyone on the bench.
  /// Until then [plan] holds the assistant coach's lines, picked from the
  /// club's own scouting. Private to the club.
  bool linesChosen = true;

  /// Lines for the next game only. Private to the club. Cleared once that game
  /// has been played, so the usual [plan] comes back afterwards.
  GamePlan? tonight;

  /// The plan a game would use right now. Only the lines and goalies can come
  /// from [tonight]: tactics, roles, the shootout order and automation always
  /// come from [plan].
  GamePlan get playingPlan {
    final t = tonight;
    if (t == null) return plan;
    return GamePlan(
      forwardLines: t.forwardLines,
      defensePairs: t.defensePairs,
      goalies: t.goalies,
      powerPlay: plan.powerPlay,
      penaltyKill: plan.penaltyKill,
      roles: plan.roles,
      shootout: plan.shootout,
      tactics: plan.tactics,
      automation: plan.automation,
    );
  }

  /// Staff, facilities and budget. Private to the club.
  Operations operations = Operations();
  TeamRecord record = TeamRecord();
  int championships = 0;

  String get name => '$city $nickname';

  Player player(String id) => roster.firstWhere((p) => p.id == id);
  Player? maybePlayer(String id) {
    for (final p in roster) {
      if (p.id == id) return p;
    }
    return null;
  }
}
