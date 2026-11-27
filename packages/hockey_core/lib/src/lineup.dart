import 'models/player.dart';
import 'models/team.dart';

/// Builds a full plan from the best players by overall rating. It ignores how
/// roles fit together, so a manager who works that out can do better.
GamePlan autoPlan(Team team, {int round = 0}) {
  int value(Player p) => p.overall;
  List<Player> ranked(bool Function(Player) test) {
    final list = team.roster.where(test).toList();
    list.sort((a, b) {
      final healthyA = a.returnRound <= round ? 0 : 1;
      final healthyB = b.returnRound <= round ? 0 : 1;
      if (healthyA != healthyB) return healthyA - healthyB;
      return value(b).compareTo(value(a));
    });
    return list;
  }

  final forwards = ranked((p) => p.position.isForward);
  final defense = ranked((p) => p.position == Position.d);
  final goalies = ranked((p) => p.position == Position.g);

  final lines = List.generate(4, (_) => List.filled(3, ''));
  final pool = forwards.take(12).toList();
  const slots = [Position.lw, Position.c, Position.rw];
  for (var line = 0; line < 4; line++) {
    for (var s = 0; s < 3; s++) {
      if (pool.isEmpty) break;
      // Prefer a natural fit among the next best few.
      var pick = pool.take(4).toList().indexWhere((p) => p.position == slots[s]);
      if (pick < 0) pick = 0;
      lines[line][s] = pool.removeAt(pick).id;
    }
  }
  final pairs = [
    for (var i = 0; i < 3; i++) [defense[i * 2].id, defense[i * 2 + 1].id]
  ];

  List<String> ids(Iterable<Player> p) => p.map((e) => e.id).toList();
  return GamePlan(
    forwardLines: lines,
    defensePairs: pairs,
    goalies: ids(goalies.take(2)),
    powerPlay: [
      [...ids(forwards.take(3)), ...ids(defense.take(2))],
      [...ids(forwards.skip(3).take(3)), ...ids(defense.skip(2).take(2))],
    ],
    penaltyKill: [
      [...ids(forwards.skip(6).take(2)), ...ids(defense.take(2))],
      [...ids(forwards.skip(8).take(2)), ...ids(defense.skip(2).take(2))],
    ],
  );
}

/// The lineup actually dressed for a game, after injuries and automation.
class GameLineup {
  GameLineup(this.plan, this.replacements);

  /// A copy of the saved plan with unavailable players swapped out.
  final GamePlan plan;

  /// Unavailable player id to the id of whoever took their place.
  final Map<String, String> replacements;

  Set<String> get dressed => {
        for (final l in plan.forwardLines) ...l,
        for (final l in plan.defensePairs) ...l,
        ...plan.goalies,
      };
}

/// Decides who must sit out. Evaluated once, when the game opens.
Set<String> unavailableFor(Team team, int round) {
  final plan = team.plan;
  final out = <String>{
    for (final p in team.roster)
      if (p.returnRound > round) p.id
  };
  final rest = plan.automation.restBelowCondition;
  if (rest > 0) {
    for (final p in team.roster) {
      if (p.position != Position.g && p.condition < rest) out.add(p.id);
    }
  }
  return out;
}

/// Applies [out] to a saved plan. Used again when a player is hurt mid-game.
GameLineup resolveLineup(Team team, GamePlan saved, Set<String> out,
    {bool swapGoalies = false}) {
  final plan = saved.copy();
  final replacements = <String, String>{};
  double value(Player p) =>
      p.overall - (out.contains(p.id) ? 1000.0 : 0);

  void fill(List<List<String>> group, bool Function(Player) fits) {
    final used = {for (final l in group) ...l};
    for (final line in group) {
      for (var i = 0; i < line.length; i++) {
        final current = team.maybePlayer(line[i]);
        if (current != null && !out.contains(current.id)) continue;
        var options = team.roster
            .where((p) => fits(p) && !used.contains(p.id) && !out.contains(p.id))
            .toList();
        // With nobody rested to spare, a tired player still has to play.
        if (options.isEmpty && current != null) continue;
        if (options.isEmpty) {
          options = team.roster
              .where((p) => fits(p) && !used.contains(p.id))
              .toList();
        }
        options.sort((a, b) => value(b).compareTo(value(a)));
        final chosen = options.first.id;
        if (current != null) replacements[current.id] = chosen;
        line[i] = chosen;
        used.add(chosen);
      }
    }
  }

  fill(plan.forwardLines, (p) => p.position.isForward);
  fill(plan.defensePairs, (p) => p.position == Position.d);
  final goalieGroup = [plan.goalies];
  fill(goalieGroup, (p) => p.position == Position.g);
  if (swapGoalies) {
    final starter = plan.goalies[0];
    plan.goalies[0] = plan.goalies[1];
    plan.goalies[1] = starter;
  }

  // Special teams may only use dressed skaters.
  final dressed = [
    for (final l in plan.forwardLines) ...l,
    for (final l in plan.defensePairs) ...l,
  ];
  for (final unit in [...plan.powerPlay, ...plan.penaltyKill]) {
    for (var i = 0; i < unit.length; i++) {
      var id = unit[i];
      if (dressed.contains(id)) continue;
      id = replacements[id] ?? id;
      if (!dressed.contains(id) || unit.contains(id)) {
        id = dressed.firstWhere((d) => !unit.contains(d));
      }
      unit[i] = id;
    }
  }
  return GameLineup(plan, replacements);
}
