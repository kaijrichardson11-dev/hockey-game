// ignore_for_file: avoid_print
// How much do skill, line fit and tiredness change who wins? Each club in four
// generated leagues plays every other, with one thing changed about it. From
// packages/hockey_core:
//   dart run tool/impact.dart [games against each opponent]
import 'dart:math' as math;

import 'package:hockey_core/src/generator.dart';
import 'package:hockey_core/src/lineup.dart';
import 'package:hockey_core/src/models/player.dart';
import 'package:hockey_core/src/models/ratings.dart';
import 'package:hockey_core/src/models/team.dart';
import 'package:hockey_core/src/rng.dart';
import 'package:hockey_core/src/sim/match.dart';
import 'package:hockey_core/src/synergy.dart';

const secrets = ['impact-1', 'impact-2', 'impact-3', 'impact-4'];

class Field {
  Field(this.teams, this.vault);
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
      autoPlan(team);
    }
    return Field(generated.teams, generated.vault);
  }
}

int ratingOf(List<Player> unit, LineSlot slot) => synergyFor(
      unit.map((p) => p.role),
      slot: slot,
      teamPlayers: unit.where((p) => p.traits.contains(Trait.teamPlayer)).length,
      duals: [
        for (final p in unit)
          if (p.secondRole != null) (p.role, p.secondRole!)
      ],
      outOfPosition:
          slot.defense ? 0 : playersOutOfPosition([for (final p in unit) p.position]),
    ).rating;

List<List<T>> orders<T>(List<T> items) => items.length <= 1
    ? [items]
    : [
        for (var i = 0; i < items.length; i++)
          for (final rest in orders([...items]..removeAt(i))) [items[i], ...rest]
      ];

/// Rearranges the players already dressed so that the shown line ratings add up
/// to the most ([best]) or the least.
void arrangeLines(Team team, {required bool best}) {
  final plan = team.plan;
  final sign = best ? 1 : -1;

  // Forwards: every way to split nine into three ordered lines.
  final forwards = [for (final l in plan.forwardLines) ...l].map(team.player).toList();
  List<List<Player>>? chosen;
  var top = double.negativeInfinity;
  void lines(List<Player> left, List<List<Player>> done, double sum) {
    if (done.length == 3) {
      if (sum > top) {
        top = sum;
        chosen = [...done];
      }
      return;
    }
    final slot = LineSlot.forwards(done.length);
    for (var a = 0; a < left.length; a++) {
      for (var b = a + 1; b < left.length; b++) {
        for (var c = b + 1; c < left.length; c++) {
          final three = [left[a], left[b], left[c]];
          // Within a line, put each where they are least out of position.
          final ordered = orders(three)
            ..sort((x, y) => playersOutOfPosition([for (final p in x) p.position])
                .compareTo(playersOutOfPosition([for (final p in y) p.position])));
          final line = best ? ordered.first : ordered.last;
          lines([
            for (final p in left)
              if (!three.contains(p)) p
          ], [...done, line], sum + sign * ratingOf(line, slot));
        }
      }
    }
  }

  lines(forwards, [], 0);
  for (var i = 0; i < 3; i++) {
    plan.forwardLines[i] = [for (final p in chosen![i]) p.id];
  }

  final defense = [for (final l in plan.defensePairs) ...l].map(team.player).toList();
  List<List<Player>>? pairs;
  var topPairs = double.negativeInfinity;
  for (final order in orders(defense)) {
    final tried = [for (var i = 0; i < 3; i++) [order[2 * i], order[2 * i + 1]]];
    var sum = 0.0;
    for (var i = 0; i < 3; i++) {
      sum += sign * ratingOf(tried[i], LineSlot.pair(i));
    }
    if (sum > topPairs) {
      topPairs = sum;
      pairs = tried;
    }
  }
  for (var i = 0; i < 3; i++) {
    plan.defensePairs[i] = [for (final p in pairs![i]) p.id];
  }
}

double averageRating(Team team) {
  var sum = 0;
  for (var i = 0; i < 3; i++) {
    sum += ratingOf(team.plan.forwardLines[i].map(team.player).toList(), LineSlot.forwards(i));
    sum += ratingOf(team.plan.defensePairs[i].map(team.player).toList(), LineSlot.pair(i));
  }
  return sum / 6;
}

class Result {
  int games = 0, wins = 0, gf = 0, ga = 0;
  double fit = 0;
  int clubs = 0;
}

Result run(int perOpponent, void Function(Team subject, RatingsVault vault) change) {
  final result = Result();
  for (final secret in secrets) {
    for (var i = 0; i < 16; i++) {
      final field = Field.make(secret);
      final subject = field.teams[i];
      for (final t in field.teams) {
        // Resting rules off, so that only the thing being measured changes.
        t.plan.automation.restBelowCondition = 0;
        t.plan.automation.rotateGoalieAfter = 0;
      }
      change(subject, field.vault);
      result.fit += averageRating(subject);
      result.clubs++;
      for (var j = 0; j < 16; j++) {
        if (j == i) continue;
        final other = field.teams[j];
        for (var g = 0; g < perOpponent; g++) {
          // The same dice in every condition.
          final home = g.isEven ? subject : other;
          final away = g.isEven ? other : subject;
          final key = '$secret:$i:$j:$g';
          final data = (MatchSim(
            id: key,
            home: home,
            away: away,
            vault: field.vault,
            rng: Rng.keyed('impact', key),
            round: 0,
            isPlayoff: true, // overtime until someone scores, so no shootouts
          )..runToEnd())
              .snapshot(keyEventsOnly: true);
          final mine = g.isEven ? data.home : data.away;
          final theirs = g.isEven ? data.away : data.home;
          result.games++;
          if (mine.goals > theirs.goals) result.wins++;
          result.gf += mine.goals;
          result.ga += theirs.goals;
        }
      }
    }
  }
  return result;
}

Iterable<Player> dressedSkaters(Team t) => [
      for (final l in t.plan.forwardLines) ...l,
      for (final l in t.plan.defensePairs) ...l,
    ].map(t.player);

void main(List<String> args) {
  final per = args.isEmpty ? 2 : int.parse(args.first);
  void report(String label, Result r) => print(
      '${label.padRight(46)} wins ${(r.wins * 100 / r.games).toStringAsFixed(1)}%'
      '  goals ${(r.gf / r.games).toStringAsFixed(2)}-${(r.ga / r.games).toStringAsFixed(2)}'
      '  avg line score ${(r.fit / r.clubs).toStringAsFixed(1)}/10');

  final clock = Stopwatch()..start();
  report('usual lines (by overall)', run(per, (t, v) {}));
  print('-- line fit: the same 18 skaters, only rearranged');
  report('arranged for the highest line scores',
      run(per, (t, v) => arrangeLines(t, best: true)));
  report('arranged for the lowest line scores',
      run(per, (t, v) => arrangeLines(t, best: false)));
  print('-- tiredness: every dressed skater starts at this condition');
  for (final c in [75.0, 50.0, 30.0]) {
    report('skaters at ${c.round()}%', run(per, (t, v) {
      for (final p in dressedSkaters(t)) {
        p.condition = c;
      }
    }));
  }
  for (final c in [75.0, 50.0]) {
    report('starting goalie at ${c.round()}%',
        run(per, (t, v) => t.player(t.plan.goalies.first).condition = c));
  }
  print('-- skill: every skater and goalie made better or worse');
  for (final shift in [-4.0, -2.0, 2.0, 4.0]) {
    report('all ratings ${shift > 0 ? '+' : ''}${shift.round()}', run(per, (t, v) {
      for (final p in t.roster) {
        v[p.id] = v[p.id]!.shifted(shift);
      }
    }));
  }
  print('${run(per, (t, v) {}).games} games each, '
      '${math.max(1, clock.elapsed.inSeconds)}s in all');
}
