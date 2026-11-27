/// How well the roles in a group fit together. The engine adds [Synergy.score]
/// to its odds of completing passes, entering the zone and creating good shots,
/// so everything explained here really happens in games.
library;

import 'models/player.dart';
import 'role_pairs.dart';

export 'role_pairs.dart';

class Synergy {
  const Synergy(this.score, this.rating, this.notes);

  /// What the engine uses: roughly -0.08 (clashing) to +0.13 (excellent).
  final double score;

  /// 1 to 10, ranked against every possible group with the same number of
  /// forwards and defensemen. 4 or 5 is typical; high ratings are rare.
  final int rating;

  /// Every interaction in the group, most helpful first.
  final List<SynergyNote> notes;

  List<SynergyNote> get works => [
        for (final n in notes)
          if (n.value > 0) n
      ];

  /// Most harmful first.
  List<SynergyNote> get problems => [
        for (final n in notes.reversed)
          if (n.value < 0) n
      ];

  String get label => rating >= 9
      ? 'Excellent'
      : rating >= 7
          ? 'Good'
          : rating >= 5
              ? 'Average'
              : rating >= 3
                  ? 'Weak'
                  : 'Poor';
}

class SynergyNote {
  const SynergyNote(this.title, this.why, this.value, [this.roles = const []]);
  final String title;
  final String why;
  final double value;

  /// The two roles involved, when the note is about a pair of them.
  final List<Role> roles;

  /// Small, medium or big, in words.
  String get strength => effectStrength(value);
}

const _teamPlayerBonus = .006;

/// Indexed by role on both sides. Goalies have no entry here.
final List<List<double>> _pairValues = () {
  final table = [
    for (var i = 0; i < Role.values.length; i++)
      List.filled(Role.values.length, 0.0)
  ];
  for (final c in roleCombos) {
    table[c.a.index][c.b.index] = c.value;
    table[c.b.index][c.a.index] = c.value;
  }
  return table;
}();

/// Two players in the same job. Forwards get in each other's way more.
double _overlap(Role role) => Role.defense.contains(role) ? -.025 : -.035;

/// A larger group has many more pairs, so each counts for less.
double _scale(int size) => size <= 3 ? 1 : (size == 4 ? .65 : .5);

/// Just [Synergy.score], without the explanations. The engine calls this at
/// every line change, so it has to be quick.
double synergyScore(List<Role> roles, {int teamPlayers = 0}) {
  var sum = 0.0;
  for (var i = 0; i < roles.length; i++) {
    final role = roles[i];
    // Each different pairing counts once, however many players share a role.
    // Repeats are punished instead of rewarded twice.
    if (roles.indexOf(role) != i) {
      sum += _overlap(role);
      continue;
    }
    for (var j = 0; j < i; j++) {
      if (roles.indexOf(roles[j]) == j) {
        sum += _pairValues[role.index][roles[j].index];
      }
    }
  }
  return (sum * _scale(roles.length)).clamp(-.1, .13).toDouble() +
      teamPlayers * _teamPlayerBonus;
}

final Map<(int, int), List<double>> _distributions = {};

/// The score of every possible assignment of roles to this many forwards and
/// defensemen, lowest first.
List<double> _distribution(int forwards, int defense) =>
    _distributions.putIfAbsent((forwards, defense), () {
      final scores = <double>[];
      final chosen = <Role>[];
      void fill(int f, int d) {
        if (f == 0 && d == 0) {
          scores.add(synergyScore(chosen));
          return;
        }
        for (final role in f > 0 ? Role.forwards : Role.defense) {
          chosen.add(role);
          fill(f > 0 ? f - 1 : 0, f > 0 ? d : d - 1);
          chosen.removeLast();
        }
      }

      fill(forwards, defense);
      return scores..sort();
    });

/// A rating of 1 is given below the first of these, 2 below the second, and so
/// on. Each is the share of all possible groups that a score has to beat, so
/// only about one random group in seven rates 7 or better.
const _ratingCutoffs = [.07, .18, .34, .55, .72, .85, .92, .96, .99];

/// How many entries of [sorted] are below [value].
int _below(List<double> sorted, double value) {
  var low = 0, high = sorted.length;
  while (low < high) {
    final middle = (low + high) ~/ 2;
    if (sorted[middle] < value) {
      low = middle + 1;
    } else {
      high = middle;
    }
  }
  return low;
}

int _ratingFor(double score, List<Role> roles) {
  final defense = roles.where(Role.defense.contains).length;
  final all = _distribution(roles.length - defense, defense);
  // Sums taken in a different order can differ in the last decimal places.
  const slack = 1e-9;
  if (score >= all.last - slack) return 10;
  if (score <= all.first + slack) return 1;
  final beaten = _below(all, score - slack);
  final tied = _below(all, score + slack) - beaten;
  final share = (beaten + tied / 2) / all.length;
  final step = _ratingCutoffs.indexWhere((cutoff) => share < cutoff);
  return step < 0 ? 9 : step + 1;
}

/// [roles] is any group of skaters: a forward line, a pair, or a five-man unit.
/// [teamPlayers] is how many of them have the Team Player trait, which only
/// their own manager knows.
Synergy synergyFor(Iterable<Role> roles, {int teamPlayers = 0}) {
  final list = roles.toList();
  final counts = <Role, int>{};
  for (final r in list) {
    counts[r] = (counts[r] ?? 0) + 1;
  }
  final notes = <SynergyNote>[
    for (final c in roleCombos)
      if (counts.containsKey(c.a) && counts.containsKey(c.b))
        SynergyNote(c.title, c.why, c.value, [c.a, c.b]),
    for (final entry in counts.entries)
      if (entry.value >= 2)
        SynergyNote(
            '${entry.value} x ${entry.key.label}',
            Role.defense.contains(entry.key)
                ? 'Two defensemen doing the same job leave other jobs undone.'
                : 'Players doing the same job get in each other\'s way.',
            _overlap(entry.key) * (entry.value - 1),
            [entry.key, entry.key]),
    if (teamPlayers > 0)
      SynergyNote(
          teamPlayers == 1 ? 'Team Player' : '$teamPlayers Team Players',
          'Their attitude helps the group click.',
          teamPlayers * _teamPlayerBonus),
  ]..sort((a, b) => b.value.compareTo(a.value));

  final score = synergyScore(list, teamPlayers: teamPlayers);
  final rating = _ratingFor(score, list);
  return Synergy(score, rating, notes);
}

/// What a goalie style gains or loses from the defensemen on the ice. Positive
/// makes shots less likely to go in.
double goalieFitScore(Role goalie, Iterable<Role> onIce) {
  var sum = 0.0;
  for (final fit in goalieFits) {
    if (fit.goalie == goalie && onIce.contains(fit.defense)) sum += fit.value;
  }
  return sum;
}
