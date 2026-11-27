/// JSON for public hockey data. Used both on the wire and in the database.
/// Fields marked private are written only when the viewer manages that club.
library;

import 'models/contract.dart';
import 'models/player.dart';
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
      if (private) ...{'rejections': c.rejections, 'letGo': c.letGo},
    };

Contract _contractFromJson(Map<String, dynamic> j) =>
    Contract(j['salary'] as int, j['years'] as int)
      ..extension = _termsFromJson(j['extension'])
      ..rejections = j['rejections'] as int? ?? 0
      ..letGo = j['letGo'] as bool? ?? false;

/// Private: personality, exact condition, rotation state and asking price.
Map<String, dynamic> playerToJson(Player p, {required bool private}) => {
      'contract': _contractToJson(p.contract, private: private),
      if (private && p.asking != null) 'asking': _termsToJson(p.asking!),
      'id': p.id,
      'first': p.firstName,
      'last': p.lastName,
      'age': p.age,
      'number': p.number,
      'pos': p.position.name,
      'role': p.role.name,
      'overall': p.overall,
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
    role: Role.values.byName(j['role'] as String),
    traits: {
      for (final t in (j['traits'] as List?) ?? const [])
        Trait.values.byName(t as String)
    },
  )
    ..overall = j['overall'] as int? ?? 0
    ..asking = _termsFromJson(j['asking'])
    ..season = statsFromJson(j['season'])
    ..playoffs = statsFromJson(j['playoffs'])
    ..returnRound = j['returnRound'] as int
    ..injury = j['injury'] as String?
    ..condition = (j['condition'] as num?)?.toDouble() ?? 100
    ..consecutiveStarts = j['starts'] as int? ?? 0;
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
      'championships': t.championships,
      'record': recordToJson(t.record),
      'roster': [
        for (final p in t.roster) playerToJson(p, private: private)
      ],
      if (private) 'plan': t.plan.toJson(),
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
    ..record = recordFromJson(j['record']);
  final plan = j['plan'];
  if (plan != null) {
    team.plan = GamePlan.fromJson((plan as Map).cast<String, dynamic>());
  }
  return team;
}
