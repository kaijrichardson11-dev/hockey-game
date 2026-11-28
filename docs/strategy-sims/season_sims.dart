// ignore_for_file: avoid_print
/// Whole-season experiments through the real League engine. The subject club
/// ('t0') is claimed as a manager's club and given the named settings before
/// the first game; the other fifteen clubs run as computer clubs. One CSV row is
/// printed per season, so two runs can be paired by seed with season_compare.dart.
///
/// Run from the project root:
///   dart run docs/strategy-sims/season_sims.dart <condition> [seeds] > out.csv
import 'dart:io';

import 'package:hockey_core/engine.dart';
import 'package:hockey_core/src/models/player.dart';
import 'package:hockey_core/src/models/team.dart';

typedef Setup = void Function(Team t);

void standardTactics(Team t) {
  t.plan.tactics
    ..offense = OffenseSystem.balanced
    ..defense = DefenseSystem.zone
    ..pressure = 3
    ..physicality = 2
    ..usage = LineUsage.balanced
    ..shadowLine = null
    ..pullGoalieAt = 90;
}

final conditions = <String, Setup>{
  // The game's defaults: skaters rest under 50, goalies rotate after 4 starts.
  'base': (t) {},
  'goalies_never_rotate': (t) => t.plan.automation.rotateGoalieAfter = 0,
  'goalies_rotate_every_other': (t) => t.plan.automation.rotateGoalieAfter = 1,
  'rest_off_everyone': (t) => t.plan.automation.restBelowCondition = 0,
  'skaters_rest_under_70': (t) => t.plan.automation.restBelowCondition = 70,
  'usage_ride_stars': (t) => t.plan.tactics.usage = LineUsage.ride,
  'usage_topheavy': (t) => t.plan.tactics.usage = LineUsage.topHeavy,
  'pull_never': (t) => t.plan.tactics.pullGoalieAt = 0,
};

/// Plays one regular season and returns the CSV row for the subject.
String runSeason(String condition, int seed, Setup setup) {
  final league = League.create(secret: 'season-$seed');
  league.applyCommand({'type': 'claim', 'team': 't0'});
  final subject = league.team('t0');
  standardTactics(subject);
  setup(subject);

  var goalieShots = 0, goalieGoals = 0, gf = 0, ga = 0, backupStarts = 0;
  final goalieIds = {
    for (final p in subject.roster)
      if (p.position == Position.g) p.id
  };
  final starter = subject.plan.goalies.first;

  while (league.phase == SeasonPhase.regular) {
    league.advanceTo(league.worldMs + 18 * hour);
  }
  for (final round in league.rounds.where((r) => r.label.startsWith('Round '))) {
    for (final f in round.games) {
      if (!f.involves('t0')) continue;
      final d = f.result!;
      final mine = f.homeId == 't0' ? d.home : d.away;
      final theirs = f.homeId == 't0' ? d.away : d.home;
      gf += mine.goals;
      ga += theirs.goals;
      final used = d.startingGoalies[f.homeId == 't0' ? 0 : 1];
      if (used != starter) backupStarts++;
      for (final id in goalieIds) {
        final line = d.stats[id];
        if (line != null) {
          goalieShots += line.shotsAgainst;
          goalieGoals += line.goalsAgainst;
        }
      }
    }
  }
  final record = league.standings().firstWhere((t) => t.id == 't0').record;
  return '$seed,${record.points},${record.wins},$gf,$ga,$goalieShots,'
      '$goalieGoals,$backupStarts';
}

void main(List<String> args) {
  final name = args.isEmpty ? 'base' : args[0];
  final seeds = args.length > 1 ? int.parse(args[1]) : 120;
  final setup = conditions[name];
  if (setup == null) {
    stderr.writeln('Unknown condition $name. Known: ${conditions.keys.join(', ')}');
    exit(1);
  }
  print('seed,points,wins,gf,ga,goalieShots,goalieGoals,backupStarts');
  for (var seed = 1; seed <= seeds; seed++) {
    print(runSeason(name, seed, (t) => setup(t)));
  }
}
