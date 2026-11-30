/// JSON for public hockey data. Used both on the wire and in the database.
/// Fields marked private are written only when the viewer manages that club.
library;

import 'models/contract.dart';
import 'models/operations.dart';
import 'models/player.dart';
import 'models/scouting.dart';
import 'models/team.dart';

List<int> statsToJson(StatLine s) => [
      s.gp, s.goals, s.assists, s.shots, s.plusMinus, s.pim, s.hits, //
      s.blocks, s.toiSeconds, s.faceoffsWon, s.faceoffsTaken, s.wins,
      s.losses, s.otLosses, s.shotsAgainst, s.goalsAgainst, s.shutouts,
    ];

StatLine statsFromJson(Object? json) {
  final v = (json as List).cast<int>();
  return StatLine()
    ..gp = v[0]
    ..goals = v[1]
    ..assists = v[2]
    ..shots = v[3]
    ..plusMinus = v[4]
    ..pim = v[5]
    ..hits = v[6]
    ..blocks = v[7]
    ..toiSeconds = v[8]
    ..faceoffsWon = v[9]
    ..faceoffsTaken = v[10]
    ..wins = v[11]
    ..losses = v[12]
    ..otLosses = v[13]
    ..shotsAgainst = v[14]
    ..goalsAgainst = v[15]
    ..shutouts = v[16];
}

List<int> recordToJson(TeamRecord r) => [
      r.wins,
      r.losses,
      r.otLosses,
      r.goalsFor,
      r.goalsAgainst,
      r.ppGoals,
      r.ppChances,
    ];

TeamRecord recordFromJson(Object? json) {
  final v = (json as List).cast<int>();
  return TeamRecord()
    ..wins = v[0]
    ..losses = v[1]
    ..otLosses = v[2]
    ..goalsFor = v[3]
    ..goalsAgainst = v[4]
    ..ppGoals = v[5]
    ..ppChances = v[6];
}

List<int> _termsToJson(ContractTerms t) => [t.salary, t.years];

ContractTerms? _termsFromJson(Object? json) {
  if (json == null) return null;
  final v = (json as List).cast<int>();
  return ContractTerms(v[0], v[1]);
}

/// One club's free agent bids, by player id.
Map<String, ContractTerms> bidsFromJson(Map<String, dynamic> j) =>
    {for (final e in j.entries) e.key: _termsFromJson(e.value)!};

/// Private: how talks are going, which only the player's own club knows.
Map<String, dynamic> _contractToJson(Contract c, {required bool private}) => {
      'salary': c.salary,
      'years': c.years,
      'extension':
          c.extension == null ? null : _termsToJson(c.extension!),
      if (private) ...{
        'rejections': c.rejections,
        'letGo': c.letGo,
        if (c.movingOn) 'movingOn': true,
        'insults': c.insults,
        'talksOver': c.talksOver,
        'turnedDown': [for (final t in c.turnedDown) _termsToJson(t)],
      },
    };

Contract _contractFromJson(Map<String, dynamic> j) {
  final contract = Contract(j['salary'] as int, j['years'] as int)
    ..extension = _termsFromJson(j['extension'])
    ..rejections = j['rejections'] as int? ?? 0
    ..letGo = j['letGo'] as bool? ?? false
    ..movingOn = j['movingOn'] as bool? ?? false
    ..insults = j['insults'] as int? ?? 0
    ..talksOver = j['talksOver'] as bool? ?? false;
  for (final t in (j['turnedDown'] as List?) ?? const []) {
    contract.turnedDown.add(_termsFromJson(t)!);
  }
  return contract;
}

/// Private: personality, exact condition, rotation state and talks. What a
/// player is asking is never written at all.
Map<String, dynamic> playerToJson(Player p, {required bool private}) => {
      'contract': _contractToJson(p.contract, private: private),
      'previousSalary': p.previousSalary,
      if (p.movedOnFrom != null) 'movedOnFrom': p.movedOnFrom,
      'id': p.id,
      'first': p.firstName,
      'last': p.lastName,
      'age': p.age,
      'number': p.number,
      'pos': p.position.name,
      'role': p.role.name,
      'second': p.secondRole?.name,
      'overall': p.overall,
      'startOverall': p.startOverall,
      'ratingHistory': [
        for (final (season, overall) in p.ratingHistory) [season, overall]
      ],
      'history': [
        for (final h in p.history)
          [h.seasonLabel, h.teamName, statsToJson(h.stats)]
      ],
      'season': statsToJson(p.season),
      'playoffs': statsToJson(p.playoffs),
      'returnRound': p.returnRound,
      'injury': p.injury,
      if (private) ...{
        'traits': [for (final t in p.traits) t.name],
        'condition': p.condition,
        'starts': p.consecutiveStarts,
        'morale': p.morale,
        'wantsTrade': p.wantsTrade,
        'games': [p.healthyGames, p.dressedGames],
      },
    };

Player playerFromJson(Map<String, dynamic> j) {
  final player = Player(
    id: j['id'] as String,
    firstName: j['first'] as String,
    lastName: j['last'] as String,
    age: j['age'] as int,
    number: j['number'] as int,
    position: Position.values.byName(j['pos'] as String),
    role: _roleFromJson(j['role'] as String, j['id'] as String),
    traits: {
      for (final t in (j['traits'] as List?) ?? const [])
        Trait.values.byName(t as String)
    },
  )
    ..overall = j['overall'] as int? ?? 0
    ..sentReport = j['report'] == null
        ? null
        : ScoutReport.fromJson(j['report'])
    ..previousSalary = j['previousSalary'] as int? ?? 0
    ..movedOnFrom = j['movedOnFrom'] as String?
    ..season = statsFromJson(j['season'])
    ..playoffs = statsFromJson(j['playoffs'])
    ..returnRound = j['returnRound'] as int
    ..injury = j['injury'] as String?
    ..condition = (j['condition'] as num?)?.toDouble() ?? 100
    ..consecutiveStarts = j['starts'] as int? ?? 0
    ..secondRole = j['second'] == null
        ? null
        : Role.values.byName(j['second'] as String);
  // The defaults cover worlds saved before careers.
  player
    ..startOverall = j['startOverall'] as int? ?? player.overall
    ..morale = (j['morale'] as num?)?.toDouble() ?? startingMorale
    ..wantsTrade = j['wantsTrade'] as bool? ?? false;
  final games = (j['games'] as List?)?.cast<int>();
  if (games != null) {
    player
      ..healthyGames = games[0]
      ..dressedGames = games[1];
  }
  for (final row in (j['ratingHistory'] as List?) ?? const []) {
    player.ratingHistory.add(((row as List)[0] as int, row[1] as int));
  }
  final contract = j['contract'];
  if (contract != null) {
    player.contract = _contractFromJson((contract as Map).cast());
  }
  for (final h in j['history'] as List) {
    final row = h as List;
    player.history.add(SeasonRecord(
        row[0] as String, row[1] as String, statsFromJson(row[2])));
  }
  return player;
}

/// Private: the game plan, plus the private fields of every player.
Map<String, dynamic> teamToJson(Team t, {required bool private}) => {
      'id': t.id,
      'city': t.city,
      'nickname': t.nickname,
      'abbr': t.abbreviation,
      'color': t.color,
      'mascot': t.mascot,
      'championships': t.championships,
      'record': recordToJson(t.record),
      'roster': [
        for (final p in t.roster) playerToJson(p, private: private)
      ],
      'dead': [
        for (final d in t.deadCap) [d.name, d.amounts]
      ],
      if (private) 'plan': t.plan.toJson(),
      if (private && !t.linesChosen) 'linesChosen': false,
      if (private) 'tonight': t.tonight?.toJson(),
      if (private) 'lastRoster': t.lastRoster,
      if (private) 'projected': t.projectedStrength,
      if (private) 'ops': t.operations.toJson(),
      if (private)
        'prospects': [
          for (final p in t.prospects) playerToJson(p, private: true)
        ],
    };

Team teamFromJson(Map<String, dynamic> j) {
  final team = Team(
    id: j['id'] as String,
    city: j['city'] as String,
    nickname: j['nickname'] as String,
    abbreviation: j['abbr'] as String,
    color: j['color'] as int,
    roster: [
      for (final p in j['roster'] as List)
        playerFromJson((p as Map).cast<String, dynamic>())
    ],
  )
    ..championships = j['championships'] as int
    ..linesChosen = j['linesChosen'] as bool? ?? true
    ..mascot = j['mascot'] as String?
    ..lastRoster = [
      for (final id in (j['lastRoster'] as List?) ?? const []) id as String
    ]
    ..projectedStrength = (j['projected'] as num?)?.toDouble() ?? 0
    ..record = recordFromJson(j['record']);
  final plan = j['plan'];
  if (plan != null) {
    team.plan = GamePlan.fromJson((plan as Map).cast<String, dynamic>());
  }
  final tonight = j['tonight'];
  if (tonight != null) {
    team.tonight = GamePlan.fromJson((tonight as Map).cast<String, dynamic>());
  }
  final ops = j['ops'];
  if (ops != null) {
    team.operations = Operations.fromJson((ops as Map).cast<String, dynamic>());
  }
  for (final row in (j['dead'] as List?) ?? const []) {
    team.deadCap.add(DeadCap(
        (row as List)[0] as String, [...(row[1] as List).cast<int>()]));
  }
  for (final p in (j['prospects'] as List?) ?? const []) {
    team.prospects.add(playerFromJson((p as Map).cast<String, dynamic>()));
  }
  return team;
}

Role _roleFromJson(String name, String playerId) {
  // Goalies no longer come in styles.
  if (const {'reflexG', 'positioningG', 'hybridG'}.contains(name)) {
    return Role.goalie;
  }
  return Role.values.byName(name);
}
