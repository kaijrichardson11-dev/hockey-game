/// How players improve, decline and feel. Server only: how far someone can
/// still go is secret.
library;

import 'dart:math' as math;

import '../models/player.dart';
import '../models/ratings.dart';
import '../models/team.dart';
import '../rng.dart';
import 'contracts.dart';

/// The share of a year's development that happens during the regular season,
/// a little after each round. The rest comes over the summer.
const seasonShare = .6;

/// The course of one player's career. Nobody is told: it only shows in how
/// they play.
class CareerArc {
  const CareerArc(this.growthEnds, this.declineStarts, this.steepness);

  /// The age from which they stop improving.
  final int growthEnds;

  /// The age at which they begin to slip, never before [growthEnds].
  final int declineStarts;

  /// How fast they slip compared with others.
  final double steepness;
}

/// Every player ages on their own timetable. Most start to slip around 31, but
/// some as early as 27 and others not until their late 30s. Goalies tend to
/// last a year longer.
CareerArc careerArc(String secret, Player player) {
  final rng = Rng.keyed(secret, 'arc:${player.id}');
  final growth = (26.5 + rng.gaussian(0, 1.8)).round().clamp(23, 31);
  final decline =
      (31 + rng.gaussian(0, 2.4) + (player.position == Position.g ? 1 : 0))
          .round()
          .clamp(27, 38);
  return CareerArc(math.min(growth, decline), decline,
      math.exp(rng.gaussian(0, .35)).clamp(.5, 1.9));
}

/// How much of the gap to their potential a player closes in a typical year.
double _growthShare(int age, CareerArc arc) {
  if (age >= arc.growthEnds) return 0;
  final share = age <= 21
      ? .17
      : age <= 23
          ? .13
          : .09;
  // Growth tails off in the last year of it.
  return age == arc.growthEnds - 1 ? share * .6 : share;
}

/// Overall points lost in a typical year.
double _declinePoints(int age, CareerArc arc) {
  final years = age - arc.declineStarts;
  if (years < 0) return 0;
  const losses = [.4, .8, 1.2, 1.6, 2.0, 2.4];
  return (years < losses.length ? losses[years] : 2.8) * arc.steepness;
}

/// How playing a round affects how much a player learns from it. [minutes] is
/// null for someone who did not dress.
double roundExperience(Position position, double? minutes) {
  if (minutes == null) return .75;
  if (position == Position.g) return 1.2;
  return (.7 + minutes / 50).clamp(.75, 1.2);
}

/// The same measure for a whole season, from the share of games played.
double seasonExperience(double share) => .75 + .35 * share.clamp(0.0, 1.0);

/// Prospects learn outside the league, at a steady rate.
const prospectExperience = .95;

/// Moves [player]'s ability by [part] of a year's development. [experience] is
/// how much they have been playing, and [facility] the training centre level.
/// Returns the change in overall points as managers see it.
int develop(
  String secret,
  int season,
  Player player,
  Ratings ratings, {
  required double part,
  required double experience,
  required int facility,
}) {
  // Every player has better and worse years, which is where late bloomers and
  // disappointments come from.
  final rng = Rng.keyed(secret, 'develop:$season:${player.id}');
  final year = math.exp(rng.gaussian(0, .6)).clamp(.2, 2.5);
  final hard = player.traits.contains(Trait.workhorse);

  final arc = careerArc(secret, player);
  final now = ratings.overall(player.position);
  var points = 0.0;
  final gap = ratings.potential - now;
  if (gap > 0) {
    points = math.min(
        gap,
        gap *
            _growthShare(player.age, arc) *
            year *
            experience *
            (1 + (facility - 1) * .05) *
            (hard ? 1.15 : 1) *
            part);
  }
  points -= _declinePoints(player.age, arc) *
      // A good year slows the slide.
      (2 - year).clamp(.4, 1.6) *
      (hard ? .8 : 1) *
      part;
  if (points == 0) return 0;

  final before = player.overall;
  ratings.shift(points, player.position);
  player.overall = ratings.overallFor(player.position);
  return player.overall - before;
}

/// The players a club's best lineup would use: each of them expects to play.
Set<String> expectedRegulars(Team team) {
  Iterable<String> best(bool Function(Player) test, int count) => ([
        for (final p in team.roster)
          if (test(p)) p
      ]..sort((a, b) => a.overall != b.overall
              ? b.overall.compareTo(a.overall)
              : a.id.compareTo(b.id)))
      .take(count)
      .map((p) => p.id);
  return {
    ...best((p) => p.position.isForward, 9),
    ...best((p) => p.position == Position.d, 6),
    ...best((p) => p.position == Position.g, 1),
  };
}

/// Where [player]'s morale is heading, from how things are going for them.
double moraleTarget(Team team, Player player, {required bool regular}) {
  var good = 0.0;
  var bad = 0.0;
  void feel(double amount) =>
      amount >= 0 ? good += amount : bad += amount;

  // Winning.
  final record = team.record;
  if (record.gp >= 3) feel((record.points / (record.gp * 2) - .5) * 50);

  // Ice time, once there has been enough of it to judge.
  if (player.healthyGames >= 3) {
    final share = player.dressedGames / player.healthyGames;
    if (!regular) {
      feel(share * 8);
    } else if (share >= .8) {
      feel(6);
    } else {
      feel(-(.8 - share) *
          60 *
          (player.traits.contains(Trait.superstar) ? 1.5 : 1));
    }
  }

  // Money, and how talks have gone.
  final going = marketSalary(player.overall, player.age);
  if (player.contract.salary < going * .7) feel(-10);
  if (player.contract.salary > going * 1.2) feel(5);
  feel(-6.0 * player.contract.rejections);

  if (player.traits.contains(Trait.leader)) good += 5;
  if (player.traits.contains(Trait.teamPlayer)) bad *= .5;
  if (player.traits.contains(Trait.hothead)) bad *= 1.4;
  return (startingMorale + good + bad).clamp(0, 100);
}

/// A round's worth of the way from how a player felt to how things are.
void settleMorale(Player player, double target) =>
    player.morale += (target - player.morale) * .15;

/// Whether [player] hangs up their skates when their contract runs out this
/// summer, having aged a year since the season. Nobody retires young. From 33
/// the chance grows each year, faster for players who are slipping or no longer
/// good. Goalies last longer. Everyone is done by 38.
bool retiresAfterSeason(String secret, int season, Player player) {
  if (player.age >= 38) return true;
  if (player.age < 33) return false;
  final rng = Rng.keyed(secret, 'retire:$season:${player.id}');
  var chance = (player.age - 32) * .12;
  if (player.position == Position.g) chance *= .7;
  if (player.change < 0) chance += .1;
  if (player.overall < 50) chance += .15;
  return rng.chance(chance.clamp(0.0, .9));
}
