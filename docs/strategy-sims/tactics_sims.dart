// ignore_for_file: avoid_print
/// Per-game tactics experiments. Each condition changes ONE setting on one club
/// (the subject) against sixteen-club fields in four leagues, paired with the
/// same club on standard settings.
///
/// Run from the project root:
///   dart run docs/strategy-sims/tactics_sims.dart <condition> [gamesPerOpponent]
import 'dart:io';

import 'package:hockey_core/src/models/team.dart';

import 'common.dart';

/// Defaults for the subject, so a change is measured against a known setup.
void standard(Team t) {
  t.plan.tactics
    ..offense = OffenseSystem.balanced
    ..defense = DefenseSystem.zone
    ..pressure = 3
    ..physicality = 2
    ..usage = LineUsage.balanced
    ..shadowLine = null
    ..pullGoalieAt = 90;
}

final conditions = <String, void Function(Tactics k)>{
  'off_cycle': (k) => k.offense = OffenseSystem.cycle,
  'off_rush': (k) => k.offense = OffenseSystem.rush,
  'off_shootonsight': (k) => k.offense = OffenseSystem.shootOnSight,
  'def_forecheck': (k) => k.defense = DefenseSystem.forecheck,
  'def_trap': (k) => k.defense = DefenseSystem.trap,
  'def_mantoman': (k) => k.defense = DefenseSystem.manToMan,
  'pressure_1': (k) => k.pressure = 1,
  'pressure_2': (k) => k.pressure = 2,
  'pressure_4': (k) => k.pressure = 4,
  'pressure_5': (k) => k.pressure = 5,
  'phys_1': (k) => k.physicality = 1,
  'phys_3': (k) => k.physicality = 3,
  'usage_topheavy': (k) => k.usage = LineUsage.topHeavy,
  'usage_ride': (k) => k.usage = LineUsage.ride,
  'shadow_line0': (k) => k.shadowLine = 0,
  'shadow_line1': (k) => k.shadowLine = 1,
  'shadow_line2': (k) => k.shadowLine = 2,
  'pull_never': (k) => k.pullGoalieAt = 0,
  'pull_150': (k) => k.pullGoalieAt = 150,
  'pull_240': (k) => k.pullGoalieAt = 240,
};

void main(List<String> args) {
  final name = args.isEmpty ? 'off_cycle' : args[0];
  final per = args.length > 1 ? int.parse(args[1]) : 10;
  final set = conditions[name];
  if (set == null) {
    print('Unknown condition $name. Known: ${conditions.keys.join(', ')}');
    exit(1);
  }
  final base = pooledGames(per, change: standard);
  final alt = pooledGames(per, change: (t) {
    standard(t);
    set(t.plan.tactics);
  });
  print(compare(name, base, alt));
  print(summary('  base', base));
  print(summary('  $name', alt));
  final pim = pairedDiff(base, alt, (r) => r.pim);
  final inj = pairedDiff(base, alt, (r) => r.injuries);
  final shots = pairedDiff(base, alt, (r) => r.shotsFor);
  final shotsA = pairedDiff(base, alt, (r) => r.shotsAgainst);
  print('  PIM change ${pim.show}, injuries change ${inj.show}, '
      'shots for ${shots.show}, shots against ${shotsA.show}');
}
