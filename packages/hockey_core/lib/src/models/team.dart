import 'player.dart';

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
  balanced('Roll four lines', [.28, .26, .24, .22]),
  topHeavy('Lean on top lines', [.33, .29, .22, .16]),
  ride('Ride the stars', [.38, .31, .20, .11]);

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

  /// Own forward line (0-3) to send out against the opponent's top line.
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
    ..shadowLine = j['shadowLine'] as int?
    ..pullGoalieAt = j['pullGoalieAt'] as int;
}

/// Rules applied before each game, including while the manager is away.
class Automation {
  /// Scratch players below this condition if a replacement exists. 0 = off.
  int restBelowCondition = 60;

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

/// Saved lines, tactics and automation. Empty string marks an unfilled slot.
class GamePlan {
  GamePlan({
    required this.forwardLines,
    required this.defensePairs,
    required this.goalies,
    required this.powerPlay,
    required this.penaltyKill,
    Tactics? tactics,
    Automation? automation,
  })  : tactics = tactics ?? Tactics(),
        automation = automation ?? Automation();

  /// Four lines ordered LW, C, RW.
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
  final String city;
  final String nickname;
  final String abbreviation;

  /// ARGB.
  final int color;
  final List<Player> roster;

  late GamePlan plan;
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
