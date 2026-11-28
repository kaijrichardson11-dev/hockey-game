/// What anyone can work out about a club from what happens in public: its
/// numbers, what it leans on and what is going on there. Nothing here uses a
/// plan, tactics or anything else only that club knows.
library;

import '../models/player.dart';
import '../models/team.dart';
import 'league_view.dart';

/// Games a club needs this season before its numbers say much.
const _enoughGames = 3;

/// How high in the league a number has to rank to count as a trait.
const _standsOut = 4;

/// One line of the team comparison.
class TeamStat {
  const TeamStat(this.label, this.value, this.rank);
  final String label;

  /// "-" before the club has played.
  final String value;

  /// 1 is the most of anything, or the best for goals and shots against.
  final int? rank;
}

class TeamProfile {
  const TeamProfile(this.stats, this.focus, this.stories);
  final List<TeamStat> stats;
  final List<String> focus;
  final List<String> stories;
}

double? _perGame(Team t, num total) =>
    t.record.gp == 0 ? null : total / t.record.gp;

int _sum(Team t, int Function(StatLine) of) =>
    t.roster.fold(0, (n, p) => n + of(p.season));

class _Measure {
  const _Measure(this.label, this.of,
      {this.fewerIsBetter = false, this.suffix = ''});
  final String label;
  final double? Function(Team) of;
  final bool fewerIsBetter;
  int get digits => 1;
  final String suffix;
}

final _measures = <_Measure>[
  _Measure('Goals a game', (t) => _perGame(t, t.record.goalsFor)),
  _Measure('Goals against', (t) => _perGame(t, t.record.goalsAgainst),
      fewerIsBetter: true),
  _Measure('Shots a game', (t) => _perGame(t, _sum(t, (s) => s.shots))),
  _Measure('Shots against', (t) => _perGame(t, _sum(t, (s) => s.shotsAgainst)),
      fewerIsBetter: true),
  _Measure(
      'Power play', (t) => t.record.ppChances == 0 ? null : t.record.ppPct,
      suffix: '%'),
  _Measure('Penalty minutes', (t) => _perGame(t, _sum(t, (s) => s.pim))),
  _Measure('Hits a game', (t) => _perGame(t, _sum(t, (s) => s.hits))),
  _Measure('Blocks a game', (t) => _perGame(t, _sum(t, (s) => s.blocks))),
];

String _ordinal(int n) => n % 100 >= 11 && n % 100 <= 13
    ? '${n}th'
    : switch (n % 10) {
        1 => '${n}st',
        2 => '${n}nd',
        3 => '${n}rd',
        _ => '${n}th',
      };

/// What a role says about a club that has several of them.
const _identities = {
  Role.sharpshooter: 'shooting',
  Role.playmaker: 'passing and set plays',
  Role.powerForward: 'size and strength',
  Role.enforcer: 'intimidation',
  Role.speedster: 'speed',
  Role.twoWay: 'two-way play',
  Role.defensiveForward: 'checking',
  Role.netFront: 'traffic in front of the net',
  Role.grinder: 'hard work on the boards',
};

TeamProfile teamProfile(LeagueView league, Team team) {
  final played = team.record.gp;
  final ranks = <String, int>{};
  final stats = <TeamStat>[];
  for (final m in _measures) {
    final mine = m.of(team);
    if (mine == null) {
      stats.add(TeamStat(m.label, '-', null));
      continue;
    }
    var rank = 1;
    for (final other in league.teams) {
      final theirs = m.of(other);
      if (theirs == null) continue;
      if (m.fewerIsBetter ? theirs < mine : theirs > mine) rank++;
    }
    ranks[m.label] = rank;
    stats.add(TeamStat(
        m.label, '${mine.toStringAsFixed(m.digits)}${m.suffix}', rank));
  }

  // Nobody outside the club knows how good its players are, so they are put in
  // order by what they do: ice time this season, then past scoring.
  int past(Player p) => p.history.isEmpty ? 0 : p.history.last.stats.points;
  final skaters = [
    for (final p in team.roster)
      if (p.position != Position.g) p
  ]..sort((a, b) {
      if (a.season.toiSeconds != b.season.toiSeconds) {
        return b.season.toiSeconds - a.season.toiSeconds;
      }
      return past(b) != past(a) ? past(b) - past(a) : a.id.compareTo(b.id);
    });

  // ---- what they lean on
  final focus = <String>[];
  if (played >= _enoughGames) {
    void trait(String label, String text) {
      final rank = ranks[label];
      if (rank != null && rank <= _standsOut) {
        focus.add('$text (${_ordinal(rank)} in ${label.toLowerCase()}).');
      }
    }

    trait('Goals a game', 'All-out scoring');
    trait('Goals against', 'Defense first');
    trait('Shots a game', 'Shoot from everywhere');
    trait('Hits a game', 'A heavy, physical game');
    trait('Blocks a game', 'Getting in front of shots');
    trait('Power play', 'A dangerous power play');
    trait('Penalty minutes', 'Playing on the edge');
  }
  final forwards = [
    for (final p in skaters)
      if (p.position.isForward) p
  ].take(9);
  final counts = <Role, int>{};
  for (final p in forwards) {
    counts[p.role] = (counts[p.role] ?? 0) + 1;
  }
  final common = counts.entries.toList()
    ..sort((a, b) => b.value != a.value
        ? b.value - a.value
        : a.key.index - b.key.index);
  if (common.isNotEmpty && common.first.value >= 2) {
    final top = common.first;
    focus.add('Built on ${_identities[top.key]}: ${top.value} of their best '
        'nine forwards are ${top.key.label}s.');
  }
  final goals = _sum(team, (s) => s.goals);
  if (goals >= 10) {
    final byGoals = [for (final p in team.roster) p.season.goals]
      ..sort((a, b) => b - a);
    final share = byGoals.take(3).fold(0, (a, b) => a + b) / goals;
    if (share >= .45) {
      focus.add('Leans on its stars: three players have scored '
          '${(share * 100).round()}% of the goals.');
    } else if (share <= .32) {
      focus.add('Scoring from everywhere: the top three have only '
          '${(share * 100).round()}% of the goals.');
    }
  }
  if (skaters.isNotEmpty) {
    final now = skaters.any((p) => p.season.points > 0);
    int made(Player p) => now ? p.season.points : past(p);
    final star = skaters.reduce((a, b) => made(b) > made(a) ? b : a);
    focus.add('${now ? 'Leading scorer' : 'Top scorer last season'}: '
        '${star.name}, ${made(star)} points, ${star.role.label}.');
  }

  // ---- what is going on
  final stories = <String>[];
  final results = [
    for (final (_, f) in league.resultsFor(team.id))
      (f.homeId == team.id) == (f.homeGoals! > f.awayGoals!)
  ];
  if (results.isNotEmpty) {
    var run = 1;
    while (run < results.length && results[run] == results.first) {
      run++;
    }
    if (run >= 3) {
      stories.add(results.first
          ? 'On a roll: $run wins in a row.'
          : 'In a slump: $run straight losses.');
    }
  }
  final round = league.currentRound?.index ?? 0;
  final hurt = [
    for (final p in skaters.take(10))
      if (p.returnRound > round) p.name
  ];
  if (hurt.isNotEmpty && !league.phase.betweenSeasons) {
    stories.add('Without ${hurt.take(2).join(' and ')} through injury.');
  }
  final scorers = [...skaters]..sort((a, b) =>
      b.season.points != a.season.points
          ? b.season.points - a.season.points
          : a.id.compareTo(b.id));
  if (scorers.isNotEmpty) {
    final lead = scorers.first;
    if (lead.season.gp >= _enoughGames && lead.season.points >= lead.season.gp) {
      stories.add('${lead.name} is hot: ${lead.season.points} points in '
          '${lead.season.gp} games.');
    }
  }
  for (final p in scorers.take(5)) {
    if (p.season.points == 0) continue;
    if (p.age <= 21) {
      stories.add('Rookie watch: ${p.name}, ${p.age}, is among their top '
          'scorers with ${p.season.points} points.');
      break;
    }
    if (p.age >= 34) {
      stories.add('Still going: ${p.name}, ${p.age}, has '
          '${p.season.points} points.');
      break;
    }
  }
  for (final p in skaters.take(3)) {
    if (p.position.isForward && p.season.gp >= 6 && p.season.goals == 0) {
      stories.add('${p.name} is still looking for a first goal after '
          '${p.season.gp} games.');
      break;
    }
  }
  final goalies = [
    for (final p in team.roster)
      if (p.position == Position.g && p.season.gp >= _enoughGames) p
  ]..sort((a, b) => b.season.gp - a.season.gp);
  if (goalies.isNotEmpty) {
    final g = goalies.first;
    final pct = g.season.savePct;
    if (pct >= .915) {
      stories.add('${g.name} is in form, stopping '
          '${pct.toStringAsFixed(3)}.');
    } else if (pct <= .885) {
      stories.add('Trouble in goal: ${g.name} is stopping only '
          '${pct.toStringAsFixed(3)}.');
    }
  }
  if (stories.isEmpty) {
    stories.add(played == 0
        ? 'No games yet this season.'
        : 'Nothing much out of the ordinary lately.');
  }
  return TeamProfile(stats, focus, stories.take(4).toList());
}
