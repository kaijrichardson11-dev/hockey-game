import 'models/player.dart';
import 'models/team.dart';
import 'synergy.dart';

/// How many points of overall the coaches give up to keep a forward in their
/// own position.
const _worthMoving = 9;

/// Builds a full plan from the best players by overall rating. It ignores how
/// roles fit together, so a manager who works that out can do better.
GamePlan autoPlan(Team team, {int round = 0}) {
  int value(Player p) => p.rank;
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

  final lines = List.generate(3, (_) => List.filled(3, ''));
  final pool = [...forwards];
  for (var line = 0; line < 3; line++) {
    for (var s = 0; s < 3; s++) {
      if (pool.isEmpty) break;
      // Whoever plays this position, unless they are clearly weaker than the
      // best forward left, or hurt when that one is not.
      final best = pool.first;
      final natural = pool.indexWhere((p) => p.position == lineSpots[s]);
      final use = natural >= 0 &&
          value(pool[natural]) >= value(best) - _worthMoving &&
          (pool[natural].returnRound <= round || best.returnRound > round);
      lines[line][s] = pool.removeAt(use ? natural : 0).id;
    }
  }
  final pairs = [
    for (var i = 0; i < 3; i++) [defense[i * 2].id, defense[i * 2 + 1].id]
  ];

  List<String> ids(Iterable<Player> p) => p.map((e) => e.id).toList();
  final plan = GamePlan(
    forwardLines: lines,
    defensePairs: pairs,
    goalies: ids(goalies.take(2)),
    powerPlay: [],
    penaltyKill: [],
  );
  fillRoles(team, plan);
  buildSpecialTeams(team, plan);
  return plan;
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
/// Those in [hurt] cannot play at all, so a tired spare takes their place.
GameLineup resolveLineup(Team team, GamePlan saved, Set<String> out,
    {bool swapGoalies = false, Set<String> hurt = const {}}) {
  final plan = saved.copy();
  final replacements = <String, String>{};
  double value(Player p) =>
      p.rank - (out.contains(p.id) ? 1000.0 : 0);

  void fill(List<List<String>> group, bool Function(Player) fits,
      {bool forwards = false}) {
    final used = {for (final l in group) ...l};
    for (final line in group) {
      for (var i = 0; i < line.length; i++) {
        final current = team.maybePlayer(line[i]);
        if (current != null && !out.contains(current.id)) continue;
        var options = team.roster
            .where((p) => fits(p) && !used.contains(p.id) && !out.contains(p.id))
            .toList();
        // With nobody rested to spare, a tired player still has to play.
        if (options.isEmpty && current != null && !hurt.contains(current.id)) {
          continue;
        }
        if (options.isEmpty) {
          options = team.roster
              .where((p) =>
                  fits(p) && !used.contains(p.id) && !hurt.contains(p.id))
              .toList();
        }
        // A replacement who plays that position is preferred.
        double suits(Player p) =>
            value(p) +
            (forwards && p.position == lineSpots[i] ? _worthMoving : 0);
        options.sort((a, b) => suits(b).compareTo(suits(a)));
        if (options.isEmpty) continue;
        final chosen = options.first.id;
        if (current != null) {
          replacements[current.id] = chosen;
          // Someone rested here can still cover for the injured elsewhere.
          used.remove(current.id);
        }
        line[i] = chosen;
        used.add(chosen);
      }
    }
  }

  fill(plan.forwardLines, (p) => p.position.isForward, forwards: true);
  fill(plan.defensePairs, (p) => p.position == Position.d);
  final goalieGroup = [plan.goalies];
  fill(goalieGroup, (p) => p.position == Position.g);
  if (swapGoalies) {
    final starter = plan.goalies[0];
    plan.goalies[0] = plan.goalies[1];
    plan.goalies[1] = starter;
  }

  // Nobody picks special teams: they come from whoever is dressed.
  fillRoles(team, plan);
  buildSpecialTeams(team, plan);
  return GameLineup(plan, replacements);
}

/// Gives any role that has nobody, or somebody who has left, to the best
/// candidate. A manager's own choices are left alone.
void fillRoles(Team team, GamePlan plan) {
  final skaters = [
    for (final p in team.roster)
      if (p.position != Position.g) p
  ];
  plan.roles.removeWhere(
      (_, id) => !skaters.any((player) => player.id == id));
  final lettered = {
    for (final e in plan.roles.entries)
      if (e.key.isLetter) e.value
  };
  // Leaders, experience and ability, in that spirit.
  int standing(Player p) =>
      p.rank +
      (p.traits.contains(Trait.leader) ? 15 : 0) +
      (p.age.clamp(18, 33) - 18) ~/ 2;
  Player? bestOf(Iterable<Player> list, int Function(Player) score) {
    Player? best;
    for (final p in list) {
      if (best == null || score(p) > score(best)) best = p;
    }
    return best;
  }

  for (final role in TeamRole.values) {
    if (plan.roles.containsKey(role)) continue;
    final Player? pick;
    if (role.isLetter) {
      pick = bestOf(skaters.where((p) => !lettered.contains(p.id)), standing);
      if (pick != null) lettered.add(pick.id);
    } else if (role == TeamRole.quarterback) {
      const movers = {Role.playmaker, Role.puckMover, Role.offensiveD};
      pick = bestOf(
          skaters, (p) => p.rank + (movers.contains(p.role) ? 12 : 0));
    } else {
      const stoppers = {Role.defensiveD, Role.defensiveForward, Role.twoWay};
      pick = bestOf(
          skaters,
          (p) =>
              p.rank +
              (stoppers.contains(p.role) ? 12 : 0) -
              (p.id == plan.roles[TeamRole.quarterback] ? 30 : 0));
    }
    if (pick != null) plan.roles[role] = pick.id;
  }


  // Anyone who has left drops out of the shootout order, and the coaches fill
  // it back up with likely scorers from the lineup.
  final seen = <String>{};
  plan.shootout.removeWhere(
      (id) => !skaters.any((p) => p.id == id) || !seen.add(id));
  const scorers = {Role.sharpshooter, Role.playmaker, Role.speedster};
  int knack(Player p) => p.rank + (scorers.contains(p.role) ? 8 : 0);
  final dressed = {
    ...plan.forwardLines.expand((l) => l),
    ...plan.defensePairs.expand((l) => l),
  };
  final spare = [
    for (final p in skaters)
      if (dressed.contains(p.id) && !seen.contains(p.id)) p
  ]..sort((a, b) =>
      knack(a) != knack(b) ? knack(b) - knack(a) : a.id.compareTo(b.id));
  for (final p in spare) {
    if (plan.shootout.length >= shootoutPicks) break;
    plan.shootout.add(p.id);
  }
}

/// Two power plays of three forwards and two defensemen, and two penalty kills
/// of two and two, from the best of the dressed skaters. The quarterback leads
/// the first power play and the anchor the first penalty kill.
void buildSpecialTeams(Team team, GamePlan plan) {
  List<Player> best(Iterable<List<String>> group) => [
        for (final id in group.expand((l) => l))
          if (team.maybePlayer(id) case final p?) p
      ]..sort((a, b) => a.rank != b.rank
          ? b.rank - a.rank
          : a.id.compareTo(b.id));
  final forwards = best(plan.forwardLines);
  final defense = best(plan.defensePairs);
  if (forwards.length < 9 || defense.length < 4) return;

  /// [list] with [leader] moved to the front, if they are in it.
  List<Player> led(List<Player> list, String? leader) => [
        ...list.where((p) => p.id == leader),
        ...list.where((p) => p.id != leader),
      ];
  List<String> ids(Iterable<Player> players) => [for (final p in players) p.id];

  final qb = plan.roles[TeamRole.quarterback];
  final f = led(forwards, qb), d = led(defense, qb);
  plan.powerPlay
    ..clear()
    ..add([...ids(f.take(3)), ...ids(d.take(2))])
    ..add([...ids(f.skip(3).take(3)), ...ids(d.skip(2).take(2))]);

  final anchor = plan.roles[TeamRole.anchor];
  // The best scorers rest while short handed, unless one is the anchor.
  final checkers = led([...forwards.skip(4), ...forwards.take(4)], anchor);
  final back = led(defense, anchor);
  plan.penaltyKill
    ..clear()
    ..add([...ids(checkers.take(2)), ...ids(back.take(2))])
    ..add([...ids(checkers.skip(2).take(2)), ...ids(back.skip(2).take(2))]);
}
