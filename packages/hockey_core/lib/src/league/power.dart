/// The power rankings: how good each club looks, beyond its place in the table.
///
/// A club's score starts from its games. Each goal margin counts for more
/// against a good opponent than against a poor one, so who beat whom matters.
/// While a club has played few games, its roster strength carries much of the
/// score; the more it plays, the less that matters. The last five results add
/// a little, and a small chance shakes the order every round. Server only.
library;

import 'dart:math' as math;

import '../models/team.dart';
import '../rng.dart';
import 'trades.dart' show lineupStrength;

/// One regular-season game, with the goals each club scored.
typedef PowerGame = ({String home, String away, int homeGoals, int awayGoals});

/// How many times to repeat the rating adjustment. It settles well before this.
const _ratingRounds = 50;

/// Games played at which a club's results and its roster count equally.
const _rosterGames = 4.0;

/// Goals per game for each standard deviation of roster strength.
const _goalsPerSd = 0.25;

/// Goals per game that the last five results are worth at most.
const _formGoals = 0.15;

/// How far chance can shake a score each round, in goals per game.
const _chance = 0.08;

/// Every club, best first, by the power rankings. [games] are the regular
/// season's results, in the order they were played.
List<String> powerRanking({
  required String secret,
  required int season,
  required List<Team> teams,
  required List<PowerGame> games,
}) {
  final rating = _simpleRatings(teams, games);
  final roster = _rosterScores(teams);
  double scoreOf(Team t) {
    final played = t.record.gp;
    final strength = roster[t.id]! * _goalsPerSd;
    final fromGames = (played * rating[t.id]! + _rosterGames * strength) /
        (played + _rosterGames);
    final form = _form(games, t.id) * _formGoals;
    // Chance is keyed to the games played, so the order holds between rounds.
    final shake = Rng.keyed(secret, 'power:$season:$played:${t.id}')
        .gaussian(0, _chance);
    return fromGames + form + shake;
  }

  final scores = {for (final t in teams) t.id: scoreOf(t)};
  final order = [...teams]..sort((a, b) {
      final d = scores[b.id]!.compareTo(scores[a.id]!);
      return d != 0 ? d : a.id.compareTo(b.id);
    });
  return [for (final t in order) t.id];
}

/// Each club's goal margin per game, adjusted for how good its opponents are.
/// A club that beats good clubs rates higher than one that beats poor ones.
/// Each round uses the last round's ratings, and then the ratings are centred
/// so they keep a fixed average.
Map<String, double> _simpleRatings(List<Team> teams, List<PowerGame> games) {
  final margins = {for (final t in teams) t.id: <(String, double)>[]};
  for (final g in games) {
    final margin = (g.homeGoals - g.awayGoals).toDouble();
    margins[g.home]!.add((g.away, margin));
    margins[g.away]!.add((g.home, -margin));
  }
  final average = {
    for (final t in teams)
      t.id: _mean([for (final m in margins[t.id]!) m.$2]),
  };
  var rating = {for (final t in teams) t.id: 0.0};
  for (var round = 0; round < _ratingRounds; round++) {
    final next = {
      for (final t in teams)
        t.id: average[t.id]! +
            _mean([for (final m in margins[t.id]!) rating[m.$1]!]),
    };
    final centre = _mean(next.values);
    rating = {for (final e in next.entries) e.key: e.value - centre};
  }
  return rating;
}

/// Each club's roster strength, in standard deviations from the league's
/// average.
Map<String, double> _rosterScores(List<Team> teams) {
  final raw = {
    for (final t in teams)
      t.id: lineupStrength(t.roster, (p) => p.overall.toDouble()),
  };
  final mean = _mean(raw.values);
  final sd = _mean([for (final v in raw.values) (v - mean) * (v - mean)]);
  final deviation = sd == 0 ? 1.0 : math.sqrt(sd);
  return {for (final e in raw.entries) e.key: (e.value - mean) / deviation};
}

/// The last five results of [id], wins counted +1 and losses -1, out of five.
/// Fewer games count for less.
double _form(List<PowerGame> games, String id) {
  var sum = 0;
  var count = 0;
  for (final g in games.reversed) {
    if (g.home != id && g.away != id) continue;
    final home = g.home == id;
    final mine = home ? g.homeGoals : g.awayGoals;
    final theirs = home ? g.awayGoals : g.homeGoals;
    sum += mine > theirs ? 1 : -1;
    count++;
    if (count == 5) break;
  }
  return sum / 5;
}

double _mean(Iterable<double> values) {
  final list = values.toList();
  if (list.isEmpty) return 0;
  return list.reduce((a, b) => a + b) / list.length;
}
