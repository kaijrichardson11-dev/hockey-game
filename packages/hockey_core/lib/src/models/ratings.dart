/// HIDDEN DATA. This library is deliberately not exported by `hockey_core.dart`.
/// UI code must never import it. In the online version it stays on the server.
library;

import 'dart:math' as math;

import '../scale.dart';
import 'player.dart';

enum Attr {
  shotPower,
  shotAccuracy,
  passAccuracy,
  passPower,
  vision,
  speed,
  acceleration,
  agility,
  strength,
  balance,
  defPositioning,
  interceptions,
  blocking,
  endurance,
  faceoff,
  discipline,
  reflexes,
  goaliePositioning,
  reboundControl,
}

class Ratings {
  Ratings(this._values, {required this.potential});

  final List<double> _values;

  /// The most overall ability this player can grow to.
  final double potential;

  double operator [](Attr a) => _values[a.index];

  Ratings withPotential(double ceiling) =>
      Ratings(_values, potential: ceiling.clamp(25.0, 99.0));

  /// A copy with every attribute moved by [points].
  Ratings shifted(double points) => Ratings(
      [for (final v in _values) (v + points).clamp(25.0, 99.0)],
      potential: potential);

  /// Spreads players further apart, with most of them higher: moves the
  /// overall to [widenOverall] of what it was, and the ceiling with it.
  Ratings widened(Position position) {
    final now = overall(position);
    final moved = shifted(widenOverall(now) - now);
    return moved.withPotential(
        math.max(widenOverall(potential), moved.overall(position)));
  }

  /// Moves ability by about [points] of overall. Growth is even; in decline,
  /// a skater's legs go first.
  void shift(double points, Position position) {
    for (final a in Attr.values) {
      var step = points;
      if (points < 0 && position != Position.g) {
        final legs = a == Attr.speed ||
            a == Attr.acceleration ||
            a == Attr.agility;
        step *= legs ? 1.4 : .9;
      }
      _values[a.index] = (_values[a.index] + step).clamp(25.0, 98.0);
    }
  }

  double _avg(List<Attr> attrs) =>
      attrs.fold(0.0, (sum, a) => sum + this[a]) / attrs.length;

  double get shooting => this[Attr.shotAccuracy] * .65 + this[Attr.shotPower] * .35;
  double get playmaking => this[Attr.passAccuracy] * .5 + this[Attr.vision] * .5;
  double get passing => this[Attr.passAccuracy] * .65 + this[Attr.passPower] * .35;
  double get skating =>
      _avg(const [Attr.speed, Attr.acceleration, Attr.agility]);
  double get physical => _avg(const [Attr.strength, Attr.balance]);
  double get defending =>
      this[Attr.defPositioning] * .6 + this[Attr.interceptions] * .4;
  double get goaltending =>
      this[Attr.reflexes] * .5 +
      this[Attr.goaliePositioning] * .4 +
      this[Attr.reboundControl] * .1;

  /// The one number managers see. Every attribute behind it stays hidden.
  int overallFor(Position p) => overall(p).round().clamp(1, 99);

  double overall(Position p) {
    if (p == Position.g) return goaltending;
    if (p == Position.d) {
      return defending * .38 +
          passing * .18 +
          skating * .18 +
          physical * .12 +
          shooting * .08 +
          this[Attr.blocking] * .06;
    }
    return shooting * .26 +
        playmaking * .24 +
        skating * .22 +
        physical * .12 +
        defending * .16;
  }
}

/// Keyed by player id.
typedef RatingsVault = Map<String, Ratings>;

/// For the server's database only. Never send this to a client.
Map<String, dynamic> ratingsToJson(Ratings r) => {
      'v': [for (final a in Attr.values) r[a]],
      'p': r.potential,
    };

Ratings ratingsFromJson(Map<String, dynamic> j) => Ratings(
      [for (final v in j['v'] as List) (v as num).toDouble()],
      potential: (j['p'] as num).toDouble(),
    );
