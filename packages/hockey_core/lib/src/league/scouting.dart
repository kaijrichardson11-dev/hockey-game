/// Minor league results, what scouts report and how picks are judged. Server
/// only: everything here reads hidden ratings.
library;

import 'dart:math' as math;

import '../models/player.dart';
import '../models/ratings.dart';
import '../models/scouting.dart';
import '../rng.dart';
import '../scale.dart';
import 'contracts.dart';


/// How tough each minor league is. A weak one flatters its statistics, which
/// is one thing a scout sees through.
const _toughness = [1.0, 0.0, -3.5, 2.0, 3.5, -2.0];

int _poisson(Rng rng, double mean) {
  final limit = math.exp(-mean);
  var count = 0;
  var product = rng.nextDouble();
  while (product > limit) {
    count++;
    product *= rng.nextDouble();
  }
  return count;
}

int _times(Rng rng, int tries, double chance) {
  var count = 0;
  for (var i = 0; i < tries; i++) {
    if (rng.chance(chance)) count++;
  }
  return count;
}

/// Plays one prospect's game in round [round] of [season] and adds it to their
/// statistics.
void playMinorGame(
    String secret, int season, int round, Prospect prospect, Ratings real) {
  // Junior scoring is worked out on the scale from before ratings widened.
  final r = real.shifted(-ratingLift);
  final p = prospect.player;
  final rng = Rng.keyed(secret, 'minor:$season:$round:${p.id}');
  final tough = _toughness[prospect.league];
  final s = StatLine();
  if (p.position == Position.g) {
    // A club's two goalies take turns.
    if (round % 2 != p.number % 2) return;
    s.gp = 1;
    s.shotsAgainst = math.max(15, 29 + rng.gaussian(0, 4).round());
    final save =
        (.895 + (r.goaltending - 53 - tough) * .0022).clamp(.82, .95);
    s.goalsAgainst = _times(rng, s.shotsAgainst, 1 - save);
    s.toiSeconds = 3600;
    final winning = rng.chance((.5 + (save - .895) * 8).clamp(.1, .9));
    if (winning) {
      s.wins = 1;
    } else {
      s.losses = 1;
    }
    if (s.goalsAgainst == 0) s.shutouts = 1;
  } else {
    final defense = p.position == Position.d;
    s.gp = 1;
    final shots = _poisson(
        rng,
        (defense ? 1.6 : 2.5) *
            math.exp((r.shooting - 53 - tough) / 40));
    final finish = ((defense ? .06 : .12) *
            math.exp((r.shooting - 53 - tough) / 30))
        .clamp(.02, .3);
    s.shots = shots;
    s.goals = _times(rng, shots, finish);
    s.assists = _poisson(
        rng,
        (defense ? .38 : .5) *
            math.exp((r.playmaking - 53 - tough) / 18));
    s.plusMinus =
        (rng.gaussian((r.defending - 53 - tough) / 18, 1.1)).round();
    s.pim = rng.chance(
            ((75 - r[Attr.discipline]) / 90).clamp(.03, .5))
        ? 2
        : 0;
    s.toiSeconds = (defense ? 1260 : 960) + rng.range(-120, 120);
  }
  p.season.add(s);
}

// ------------------------------------------------------------------ estimates

/// What a club's scouts have gathered on one player.
class Knowledge {
  Knowledge([this.visits = 0, this.points = 0, this.best = 0]);
  int visits;

  /// How much those visits taught. A better scout learns more from each.
  double points;

  /// The best scout to have had a look.
  int best;

  /// The range the scouts last reported, as [low, high, future low, future
  /// high], with the overall and potential it was for. A new look can only
  /// narrow it, unless the player has changed since.
  List<num>? held;

  void watched(int stars) {
    visits++;
    points += const [.6, .8, 1.0, 1.2, 1.45][stars - 1];
    if (stars > best) best = stars;
  }

  /// Records what the scouts now report, for the next look to narrow.
  void hold(ScoutReport report, {required num overall, required num potential}) {
    held = [
      report.low,
      report.high,
      report.futureLow,
      report.futureHigh,
      overall,
      potential,
    ];
  }

  List<num> toJson() => [visits, points, best, if (held != null) ...held!];

  static Knowledge fromJson(Object? json) {
    final v = json as List;
    final k = Knowledge(
        v[0] as int, (v[1] as num).toDouble(), v[2] as int);
    if (v.length > 3) k.held = [for (final x in v.skip(3)) x as num];
    return k;
  }
}

/// Two numbers from 0 to 1 that are always the same for a key. Estimates are
/// asked for every time players are put in order, so these are kept.
final Map<(String, String), (double, double)> _drawn = {};
(double, double) _luck(String secret, String key) =>
    _drawn.putIfAbsent((secret, key), () {
      final rng = Rng.keyed(secret, key);
      return (rng.nextDouble(), rng.nextDouble());
    });

/// Half the width of the narrowest range each quality of scout can reach.
const _narrowest = [3.0, 2.5, 2.0, 1.5, 1.0];

/// -1 to 1: how far a player's production is above or below what is usual,
/// this season or, before it starts, last season. Scouts are swayed by it.
double formOf(Player p) {
  final s = p.season.gp > 0
      ? p.season
      : p.history.isEmpty
          ? null
          : p.history.last.stats;
  if (s == null || s.gp == 0) return 0;
  // A few games say little.
  final weight = math.min(1.0, s.gp / 6);
  final double raw;
  if (p.position == Position.g) {
    if (s.shotsAgainst == 0) return 0;
    raw = (s.savePct - .897) / .022;
  } else {
    final usual = p.position == Position.d ? .35 : .55;
    raw = (s.points / s.gp - usual) / usual;
  }
  return raw.clamp(-1.0, 1.0) * weight;
}

List<(String, double)> _skills(Player p, Ratings r) => p.position == Position.g
    ? [
        ('Reflexes', r[Attr.reflexes]),
        ('Positioning', r[Attr.goaliePositioning]),
        ('Rebounds', r[Attr.reboundControl]),
      ]
    : [
        ('Shooting', r.shooting),
        ('Passing', r.playmaking),
        ('Skating', r.skating),
        ('Strength', r.physical),
        ('Defense', r.defending),
      ];

/// The part of [fresh] that is also inside [held]. Both always hold the truth,
/// so they overlap, and a later look can only narrow what was reported.
(int, int) _within((int, int) fresh, (int, int) held) {
  final low = math.max(fresh.$1, held.$1);
  final high = math.min(fresh.$2, held.$2);
  return low <= high ? (low, high) : fresh;
}

/// What a club reports about [p]. The truth is always inside each range,
/// rarely in the middle of it. Ranges start 10 to 16 points wide and close in
/// as scouts watch, further for better scouts. Strong play pushes a range up
/// and poor play pulls it down. With nothing [known], there is no view of
/// where the player is heading.
ScoutReport scoutReport(String secret, String teamId, Player p, Ratings r,
    Knowledge? known,
    {bool shortOfIceTime = false, bool mightMove = false}) {
  final visits = known?.visits ?? 0;
  final start = 5 +
      _luck(secret, 'width:$teamId:${p.id}').$1 * 3;
  final floor = known == null ? start : _narrowest[known.best - 1];
  // Each look takes at least a point off each side, down to the narrowest a
  // scout of that quality reaches. Rounding to whole points then always shows
  // a tighter range.
  final half = math.max(floor, start - (known?.points ?? 0) * 2.0);
  // The scouts' own lean shifts now and then as they see more.
  final lean = _luck(
      secret, 'report:$teamId:${p.id}:${(visits + 1) ~/ 2}');
  final form = formOf(p);
  (int, int) range(double truth, double width, double luck) {
    final center =
        truth + width * (.55 * (luck * 2 - 1) + .45 * form);
    return (
      (center - width).floor().clamp(25, 99),
      (center + width).ceil().clamp(25, 99),
    );
  }

  final fresh = range(p.overall.toDouble(), half, lean.$1);
  if (known == null) return ScoutReport(fresh.$1, fresh.$2, 0, 0, 0);
  final ceiling = math.max(p.overall.toDouble(), r.potential);
  final freshFuture = range(ceiling, half * 1.5 + 1, lean.$2);
  // A look only narrows what was reported before, while the player is the same.
  final held = known.held;
  final now = held != null && held[4] == p.overall && held[5] == r.potential
      ? _within(fresh, (held[0].toInt(), held[1].toInt()))
      : fresh;
  final future = held != null && held[4] == p.overall && held[5] == r.potential
      ? _within(freshFuture, (held[2].toInt(), held[3].toInt()))
      : freshFuture;

  // A better scout sees sooner which way someone is heading.
  final needed = known.best >= 5
      ? 1
      : known.best >= 3
          ? 2
          : 3;
  final trend = visits < needed
      ? Trend.unknown
      : p.change > 0 || (p.age <= 27 && ceiling - p.overall >= 5)
          ? Trend.rising
          : p.change < 0 || p.age >= 34
              ? Trend.falling
              : Trend.steady;
  final skills = _skills(p, r)..sort((a, b) => b.$2.compareTo(a.$2));
  final looked = visits >= 2;
  // One look is enough to see whether a player is unhappy, short of ice time,
  // or paid well. Trade targets are judged on these, so they must not wait for
  // a second look, which most players never get.
  final seen = visits >= 1;
  // Paid well under what the scouts think they are worth.
  final cheap = seen &&
      p.contract.salary < marketSalary((now.$1 + now.$2) ~/ 2, p.age) * .8;
  return ScoutReport(
    now.$1,
    now.$2,
    math.max(future.$1, now.$1),
    math.max(future.$2, now.$2),
    visits,
    trend: trend,
    strengths: looked ? [skills[0].$1, skills[1].$1] : const [],
    weakness: looked ? skills.last.$1 : null,
    shortOfIceTime: seen && shortOfIceTime,
    mightMove: seen && mightMove,
    goodValue: cheap,
  );
}

/// Today matters, and what a player may become matters a little more.
double _worth(double now, double future) => now * .45 + future * .55;

/// How well a club's scouts know each minor league before the starting draft,
/// as stars for the looks they take at its prospects (see [scoutReport]). Two
/// leagues are known well, two okay and two badly, and which ones is random
/// for each club.
List<int> startingCoverage(String secret, String teamId) {
  final stars = [5, 5, 3, 3, 1, 1];
  Rng.keyed(secret, 'start-coverage:$teamId').shuffle(stars);
  return stars;
}

/// How to rate [prospect] for a manager whose time ran out, using only what
/// that manager could see: a scout's report, or else the statistics.
double autoPickScore(Prospect prospect, ScoutReport? report) {
  if (report != null) {
    return _worth((report.low + report.high) / 2,
        (report.futureLow + report.futureHigh) / 2);
  }
  final s = prospect.player.season;
  if (prospect.player.position == Position.g) {
    return ratingLift + (s.gp == 0 ? 45 : 48 + (s.savePct - .89) * 200);
  }
  final perGame = s.gp == 0 ? 0 : s.points / s.gp;
  return ratingLift + 46 + math.min(12, perGame * 8);
}
