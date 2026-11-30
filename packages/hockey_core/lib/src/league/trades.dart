/// How computer clubs judge trades. Server only.
library;

import 'dart:math' as math;

import '../models/player.dart';
import '../models/team.dart';
import '../models/trade.dart';
import '../rng.dart';
import 'contracts.dart';

/// What a thousand dollars of cash is worth to a computer club, in the same
/// points a salary saving counts for: $5M is about a 70 rated player.
const cashPoints = 3.0;

/// The rating a club's first round pick is worth, at the best club (whose pick
/// comes last) and at the worst (whose pick comes first). Later rounds and
/// later years are worth less.
const _firstRound = (70.0, 90.0);
const _secondRound = (60.0, 68.0);
const _thirdRound = (55.0, 62.0);

/// A contract that suggests a player's rating, for a club that has not watched
/// them. It is the rating whose going rate is nearest [pay], which is what
/// they are paid unless given.
double salaryGuess(Player player, [int? pay]) {
  var best = 50;
  var gap = double.infinity;
  for (var rating = 30; rating <= 99; rating++) {
    final off = (marketSalary(rating, player.age) -
            (pay ?? player.contract.salary))
        .abs()
        .toDouble();
    if (off < gap) {
      gap = off;
      best = rating;
    }
  }
  return best.toDouble();
}

/// What [player] is worth to the computer club [teamId], judging them at
/// [overall] (the club's own estimate). Stars count for far more than several
/// lesser players put together, and a contract above the going rate counts
/// against a player, even below zero. Each club's taste differs a little.
double tradeValue(String secret, String teamId, Player player,
    {required double overall}) {
  final talent = math.max(1.0, overall - 45);
  final age = player.age <= 23
      ? 1.2
      : player.age <= 29
          ? 1.1
          : player.age <= 32
              ? 1.0
              : player.age <= 35
                  ? .8
                  : .6;
  final bargain = marketSalary(overall.round(), player.age) -
      player.contract.salary;
  final value = talent * talent * talent * age + 3 * bargain;
  final taste =
      .95 + Rng.keyed(secret, 'taste:$teamId:${player.id}').nextDouble() * .1;
  return value * taste;
}

/// How good the lineup [roster] could dress is, judging each player at
/// [overall].
double lineupStrength(
    Iterable<Player> roster, double Function(Player) overall) {
  List<double> best(bool Function(Player) test, int count) => ([
        for (final p in roster)
          if (test(p)) overall(p)
      ]..sort((a, b) => b.compareTo(a)))
          .take(count)
          .toList();
  final goalies = best((p) => p.position == Position.g, 2);
  return [
        ...best((p) => p.position.isForward, 9),
        ...best((p) => p.position == Position.d, 6),
      ].fold(0.0, (a, b) => a + b) +
      // One goalie plays nearly every minute.
      (goalies.isEmpty ? 0 : goalies.first * 3) +
      goalies.skip(1).fold(0.0, (a, b) => a + b);
}

/// What a draft pick is worth to the computer club [teamId]. [rank] is where
/// the club the pick belongs to stands, 1 being best, so the best club's pick
/// is the last of the round and the worst club's the first. A pick in a later
/// year is judged at the middle of its range, then discounted for the wait.
double pickValue(String secret, String teamId, PickRef pick,
    {required int yearsAway, required int rank, required int teamCount}) {
  final range = switch (pick.round) {
    1 => _firstRound,
    2 => _secondRound,
    _ => _thirdRound,
  };
  final spot = yearsAway == 0 ? (rank - 1) / (teamCount - 1) : .5;
  final rating = range.$1 + (range.$2 - range.$1) * (teamCount == 1 ? 0 : spot);
  final taste =
      .95 + Rng.keyed(secret, 'taste:$teamId:${pick.id}').nextDouble() * .1;
  return tradeValueOfRating(rating) * math.pow(.85, yearsAway) * taste;
}

/// The points a player of [rating] is worth at a neutral age, before contract
/// and taste: the same cubic scale [tradeValue] uses.
double tradeValueOfRating(double rating) {
  final talent = math.max(1.0, rating - 45);
  return talent * talent * talent;
}

/// How much weaker a computer club will let its lineup get for draft picks,
/// in rating points added across the lineup.
const _sellingRoom = 10;

/// Why the computer club [club] turns down a trade, or null if it accepts.
/// It gives [leaving] and picks worth [picksOut] for [arriving] and picks
/// worth [picksIn], and would be left with the roster [after]. It judges every
/// player by [estimate], what its own scouts make of them. It wants to come out
/// ahead, and only weakens its lineup, a little, when picks come back.
String? computerRefusal(
  String secret,
  Team club,
  List<Player> leaving,
  List<Player> arriving, {
  required List<Player> after,
  required double Function(Player) estimate,
  double picksOut = 0,
  double picksIn = 0,
}) {
  double total(List<Player> players) => players.fold(
      0, (sum, p) => sum + tradeValue(secret, club.id, p, overall: estimate(p)));
  final given = total(leaving) + picksOut;
  if (total(arriving) + picksIn < given + math.max(200, given.abs() * .05)) {
    return 'The ${club.name} turn it down. They want more in return.';
  }
  final allowed = picksIn > picksOut ? _sellingRoom : 0;
  if (lineupStrength(after, estimate) <
      lineupStrength(club.roster, estimate) - allowed) {
    return 'The ${club.name} turn it down. It would weaken their lineup.';
  }
  return null;
}

/// How many trades a computer club aims to propose in a season.
const minBotTrades = 1;
const maxBotTrades = 3;

/// How many other clubs a computer club asks in one round before it gives up.
const botTargetsTried = 3;

/// The regular-season rounds, out of [rounds], in which [teamId] proposes a
/// trade this season. It aims for one to three, each in its own stretch of the
/// season.
List<int> botTradeRounds(String secret, int season, String teamId, int rounds) {
  final rng = Rng.keyed(secret, 'bot-trades:$season:$teamId');
  final aims = minBotTrades + rng.nextInt(maxBotTrades - minBotTrades + 1);
  final due = <int>[];
  for (var k = 0; k < aims; k++) {
    final from = k * rounds ~/ aims;
    final to = math.max(from + 1, (k + 1) * rounds ~/ aims);
    due.add(from + rng.nextInt(to - from));
  }
  return due;
}

/// Whether two players play the same kind of position: both goalies, both
/// defensemen, or both forwards.
bool sameSpot(Player a, Player b) =>
    (a.position == Position.g) == (b.position == Position.g) &&
    (a.position == Position.d) == (b.position == Position.d);
