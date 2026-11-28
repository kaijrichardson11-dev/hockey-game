/// How well the roles in a group fit together. The engine adds [Synergy.score]
/// to its odds of completing passes, entering the zone and creating good shots,
/// so everything explained here really happens in games.
library;

import 'dart:math' as math;

import 'line_jobs.dart';
import 'models/player.dart';
import 'role_pairs.dart';

export 'line_jobs.dart';
export 'role_pairs.dart';

class Synergy {
  const Synergy(this.score, this.rating, this.notes);

  /// What the engine uses: roughly -0.08 (clashing) to +0.13 (excellent).
  final double score;

  /// 1 to 10, ranked against every possible group with the same number of
  /// forwards and defensemen in the same place in the lineup, so every line
  /// can score highly. 4 or 5 is typical; high ratings are rare.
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

/// Share of a second skill's helpful pairings that counts toward the group.
const dualShare = .5;

/// What one two-skill player's second role adds: how well it works with the
/// others of its group on the ice. Only helpful pairings count.
double _secondSkillValue(List<Role> roles, Role primary, Role second) {
  final group = Role.forwards.contains(second) ? Role.forwards : Role.defense;
  final others = [
    for (final r in roles)
      if (group.contains(r)) r
  ]..remove(primary);
  var sum = 0.0;
  for (final r in others) {
    sum += math.max(0, _pairValues[second.index][r.index]);
  }
  return sum * dualShare;
}

/// Just [Synergy.score], without the explanations. The engine calls this at
/// every line change, so it has to be quick. [duals] are players with a second
/// skill, as (primary role, second role).
double synergyScore(List<Role> roles,
    {int teamPlayers = 0,
    LineSlot? slot,
    List<(Role, Role)> duals = const []}) {
  // Forwards and defensemen do not affect each other: each side is judged
  // among its own.
  final forwards = [
    for (final r in roles)
      if (Role.forwards.contains(r)) r
  ];
  final defense = [
    for (final r in roles)
      if (Role.defense.contains(r)) r
  ];
  var second = 0.0;
  for (final (primary, skill) in duals) {
    second += _secondSkillValue(roles, primary, skill);
  }
  return (_pairings(forwards) + _pairings(defense))
          .clamp(-.1, .13)
          .toDouble() +
      (slot == null ? 0 : lineJobScore(slot, roles)) +
      teamPlayers * _teamPlayerBonus +
      second;
}

double _pairings(List<Role> roles) {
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
  return sum * _scale(roles.length);
}

final Map<(int, int, LineSlot?), List<double>> _distributions = {};

/// The score of every possible assignment of roles to this many forwards and
/// defensemen, lowest first.
List<double> _distribution(int forwards, int defense, LineSlot? slot) =>
    _distributions.putIfAbsent((forwards, defense, slot), () {
      final scores = <double>[];
      final chosen = <Role>[];
      void fill(int f, int d) {
        if (f == 0 && d == 0) {
          scores.add(synergyScore(chosen, slot: slot));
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

int _ratingFor(double score, List<Role> roles, LineSlot? slot,
    {bool dual = false}) {
  final defense = roles.where(Role.defense.contains).length;
  final all = _distribution(roles.length - defense, defense, slot);
  // Sums taken in a different order can differ in the last decimal places.
  const slack = 1e-9;
  // Only a two-skill player can take a group past the best single-role group.
  if (score >= all.last - slack) {
    return dual && score > all.last + slack ? 11 : 10;
  }
  if (score <= all.first + slack) return 1;
  final beaten = _below(all, score - slack);
  final tied = _below(all, score + slack) - beaten;
  final share = (beaten + tied / 2) / all.length;
  final step = _ratingCutoffs.indexWhere((cutoff) => share < cutoff);
  return step < 0 ? 9 : step + 1;
}

/// [roles] is any group of skaters: a forward line, a pair, or a five-man unit.
/// [teamPlayers] is how many of them have the Team Player trait, which only
/// their own manager knows. [slot] is the forward line or pair they make up,
/// whose job counts too; leave it null for special teams.
Synergy synergyFor(Iterable<Role> roles,
    {int teamPlayers = 0,
    LineSlot? slot,
    int outOfPosition = 0,
    List<(Role, Role)> duals = const []}) {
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
    for (final (primary, second) in duals)
      SynergyNote(
          'Two skills: ${primary.label} and ${second.label}',
          'Their second job fits the others on the ice.',
          _secondSkillValue(list, primary, second),
          [primary, second]),
    if (teamPlayers > 0)
      SynergyNote(
          teamPlayers == 1 ? 'Team Player' : '$teamPlayers Team Players',
          'Their attitude helps the group click.',
          teamPlayers * _teamPlayerBonus),
  ]..sort((a, b) => b.value.compareTo(a.value));

  final score = synergyScore(list,
      teamPlayers: teamPlayers, slot: slot, duals: duals);
  // Playing out of position is not ruinous, only not ideal.
  final rating = (_ratingFor(score, list, slot, dual: duals.isNotEmpty) -
          outOfPosition * outOfPositionPoints)
      .clamp(1, duals.isEmpty ? 10 : 11);
  return Synergy(score, rating, notes);
}

/// The positions along a forward line, in the order a game plan lists them.
const lineSpots = [Position.lw, Position.c, Position.rw];

/// Points each player in the wrong spot takes off a forward line's rating.
const outOfPositionPoints = 3;

/// What each one takes from the line's play at even strength.
const outOfPositionPenalty = .012;

/// How many of a forward line, listed from left wing to right wing, are not in
/// their own position.
int playersOutOfPosition(List<Position> line) {
  var count = 0;
  for (var i = 0; i < line.length && i < lineSpots.length; i++) {
    if (line[i] != lineSpots[i]) count++;
  }
  return count;
}

