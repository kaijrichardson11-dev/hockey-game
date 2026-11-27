/// HIDDEN DATA. This library is deliberately not exported by `hockey_core.dart`.
/// UI code must never import it. In the online version it stays on the server.
library;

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

  /// Ceiling on overall ability. Used by player development in a later phase.
  final double potential;

  double operator [](Attr a) => _values[a.index];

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
