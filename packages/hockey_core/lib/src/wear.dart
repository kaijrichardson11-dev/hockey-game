/// How quickly each skater tires in one game. Most players are close to the
/// usual rate, but every game a few skaters on each club tire much faster or
/// much slower, so the bench has to be used.
library;

import 'models/player.dart';
import 'rng.dart';

/// Each skater's rate of tiring for one game of [teamId], as a multiple of the
/// usual. Keyed to the game, so a replay gives the same numbers.
Map<String, double> wearFactors(
    String secret, String fixtureId, String teamId, Iterable<Player> roster) {
  // Sorted, so the roster's order does not matter.
  final skaters = [
    for (final p in roster)
      if (p.position != Position.g) p.id
  ]..sort();
  final rng = Rng.keyed(secret, 'wear:$fixtureId:$teamId');
  final factors = {
    for (final id in skaters) id: .85 + .3 * rng.nextDouble(),
  };
  final pool = [...skaters];
  for (var i = 0; i < swingingSkaters && pool.isNotEmpty; i++) {
    final id = pool.removeAt(rng.nextInt(pool.length));
    factors[id] = rng.chance(.5)
        // Tires fast: nearly twice the usual rate.
        ? 1.8 + .6 * rng.nextDouble()
        // Tires slowly: well under half.
        : .3 + .2 * rng.nextDouble();
  }
  return factors;
}

/// How many skaters per club swing fast or slow in each game.
const swingingSkaters = 3;
