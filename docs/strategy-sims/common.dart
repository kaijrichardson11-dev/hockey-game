// ignore_for_file: avoid_print
/// Shared helpers for the strategy simulations. Everything here runs in memory:
/// it builds clubs with the same generator the server uses, plays matches with
/// MatchSim and prints numbers. It never reads or writes server/data and never
/// changes game code.
///
/// Run a script from the project root, for example:
///   dart run docs/strategy-sims/tactics_pairs.dart
import 'dart:math' as math;

import 'package:hockey_core/src/generator.dart';
import 'package:hockey_core/src/match_data.dart';
import 'package:hockey_core/src/models/player.dart';
import 'package:hockey_core/src/models/ratings.dart';
import 'package:hockey_core/src/models/team.dart';
import 'package:hockey_core/src/rng.dart';
import 'package:hockey_core/src/sim/match.dart';

/// The leagues used in every experiment. Each secret gives a different set of
/// 16 clubs, so results are averaged over several rosters, not one.
const leagueSecrets = ['strat-1', 'strat-2', 'strat-3', 'strat-4'];

/// Sixteen clubs made the way the server makes them: [generateLeague] for the
/// players and hidden ratings, then coaching styles drawn from the same stream
/// as League.create. No staff are hired, so staff effects are zero unless an
/// experiment adds them.
class Field {
  Field(this.secret, this.teams, this.vault);

  final String secret;
  final List<Team> teams;
  final RatingsVault vault;

  factory Field.make(String secret) {
    final generated = generateLeague(secret, 16);
    final rng = Rng.keyed(secret, 'coaches');
    for (final team in generated.teams) {
      final t = team.plan.tactics;
      t.offense = rng.pick(OffenseSystem.values);
      t.defense = rng.pick(DefenseSystem.values);
      t.pressure = rng.range(2, 4);
      t.physicality = rng.range(1, 3);
      t.usage = rng.pick(LineUsage.values);
    }
    return Field(secret, generated.teams, generated.vault);
  }
}

/// One game seen from the subject club's side.
class Row {
  Row({
    required this.gf,
    required this.ga,
    required this.won,
    required this.ot,
    required this.shotsFor,
    required this.shotsAgainst,
    required this.pim,
    required this.injuries,
    required this.goalieShots,
    required this.goalieGoals,
    required this.ppChances,
    required this.ppGoals,
    required this.hits,
  });

  final int gf;
  final int ga;
  final bool won;
  final bool ot;
  final int shotsFor;
  final int shotsAgainst;
  final int pim;
  final int injuries;
  final int goalieShots;
  final int goalieGoals;
  final int ppChances;
  final int ppGoals;
  final int hits;

  int get diff => gf - ga;
}

int _shootoutGoals(MatchData d, String teamId) => d.shootout
    .where((s) => s.teamId == teamId && s.result == ShotResult.goal)
    .length;

/// Plays one match. [key] fixes the random stream, so a run with a change and a
/// run without it see the same dice wherever the change does not alter a call.
MatchData playMatch(Team home, Team away, RatingsVault vault, String key,
    {int round = 0, bool playoff = false}) {
  final sim = MatchSim(
    id: key,
    home: home,
    away: away,
    vault: vault,
    rng: Rng.keyed('strategy-sims', key),
    round: round,
    isPlayoff: playoff,
  )..runToEnd();
  return sim.snapshot();
}

/// Plays [subject] against every other club in [field], [perOpponent] games
/// each, alternating home and away. Only [subject] is changed by [change], and
/// it is the only club whose plan is altered, so the other fifteen clubs are the
/// same in every condition.
List<Row> subjectGames(Field field, int subjectIndex, int perOpponent,
    {void Function(Team subject)? change}) {
  final rows = <Row>[];
  final subject = field.teams[subjectIndex];
  change?.call(subject);
  for (var j = 0; j < field.teams.length; j++) {
    if (j == subjectIndex) continue;
    final other = field.teams[j];
    for (var g = 0; g < perOpponent; g++) {
      final subjectHome = g.isEven;
      final home = subjectHome ? subject : other;
      final away = subjectHome ? other : subject;
      final key = '${field.secret}:s$subjectIndex:o$j:g$g';
      final d = playMatch(home, away, field.vault, key);
      final mine = subjectHome ? d.home : d.away;
      final theirs = subjectHome ? d.away : d.home;
      final gf = mine.goals;
      final ga = theirs.goals;
      var won = gf > ga;
      if (gf == ga) {
        won = _shootoutGoals(d, subject.id) > _shootoutGoals(d, other.id);
      }
      var pim = 0, hits = 0, injuries = 0, gShots = 0, gGoals = 0;
      for (final p in subject.roster) {
        final line = d.stats[p.id];
        if (line != null) {
          pim += line.pim;
          hits += line.hits;
          if (p.position == Position.g) {
            gShots += line.shotsAgainst;
            gGoals += line.goalsAgainst;
          }
        }
        if (d.injuries.containsKey(p.id)) injuries++;
      }
      rows.add(Row(
        gf: gf,
        ga: ga,
        won: won,
        ot: d.wentToOvertime,
        shotsFor: mine.shotsOnGoal,
        shotsAgainst: theirs.shotsOnGoal,
        pim: pim,
        injuries: injuries,
        goalieShots: gShots,
        goalieGoals: gGoals,
        ppChances: mine.ppChances,
        ppGoals: mine.ppGoals,
        hits: hits,
      ));
    }
  }
  return rows;
}

/// Plays [subjectGames] for every club in every league in [leagueSecrets] and
/// pools the rows. [change] is applied to a freshly made field each time, so
/// conditions never leak into each other.
List<Row> pooledGames(int perOpponent,
    {void Function(Team subject)? change}) {
  final rows = <Row>[];
  for (final secret in leagueSecrets) {
    for (var i = 0; i < 16; i++) {
      final field = Field.make(secret);
      rows.addAll(subjectGames(field, i, perOpponent, change: change));
    }
  }
  return rows;
}

class Stat {
  Stat(this.mean, this.se, this.n);
  final double mean;
  final double se;
  final int n;

  String get show => '${mean.toStringAsFixed(3)} ± ${(1.96 * se).toStringAsFixed(3)}';
}

Stat meanOf(Iterable<num> xs) {
  final list = xs.map((x) => x.toDouble()).toList();
  final n = list.length;
  final mean = list.fold(0.0, (a, b) => a + b) / n;
  final sd = n < 2
      ? 0.0
      : math.sqrt(list.fold(0.0, (a, b) => a + (b - mean) * (b - mean)) /
          (n - 1));
  return Stat(mean, sd / math.sqrt(n), n);
}

/// Mean of [pick] over the rows, with a 95% interval.
Stat statOf(List<Row> rows, num Function(Row) pick) =>
    meanOf(rows.map(pick));

/// Paired difference (alt minus base) of [pick] over rows that line up one for
/// one, with a 95% interval.
Stat pairedDiff(List<Row> base, List<Row> alt, num Function(Row) pick) {
  assert(base.length == alt.length);
  final d = [
    for (var i = 0; i < base.length; i++) pick(alt[i]) - pick(base[i]),
  ];
  return meanOf(d);
}

double winPct(List<Row> rows) =>
    rows.where((r) => r.won).length * 100 / rows.length;

/// One summary line for a condition.
String summary(String label, List<Row> rows) {
  final gd = statOf(rows, (r) => r.diff);
  final gf = statOf(rows, (r) => r.gf);
  final ga = statOf(rows, (r) => r.ga);
  final sv = rows.fold<int>(0, (a, r) => a + r.goalieShots - r.goalieGoals) *
      100 /
      math.max(1, rows.fold<int>(0, (a, r) => a + r.goalieShots));
  return '$label: n=${rows.length}, GF ${gf.mean.toStringAsFixed(2)}, '
      'GA ${ga.mean.toStringAsFixed(2)}, GD ${gd.show}, '
      'win ${winPct(rows).toStringAsFixed(1)}%, save '
      '${sv.toStringAsFixed(1)}%';
}

/// Paired comparison of an alternative condition with the baseline.
String compare(String label, List<Row> base, List<Row> alt) {
  final gd = pairedDiff(base, alt, (r) => r.diff);
  final win = pairedDiff(base, alt, (r) => r.won ? 1 : 0);
  final gfd = pairedDiff(base, alt, (r) => r.gf);
  final gad = pairedDiff(base, alt, (r) => r.ga);
  return '$label: goal diff change ${gd.show} per game '
      '(GF ${gfd.mean >= 0 ? '+' : ''}${gfd.mean.toStringAsFixed(3)}, '
      'GA ${gad.mean >= 0 ? '+' : ''}${gad.mean.toStringAsFixed(3)}), '
      'win change ${(win.mean * 100).toStringAsFixed(2)} ± '
      '${(win.se * 196).toStringAsFixed(2)} points';
}
