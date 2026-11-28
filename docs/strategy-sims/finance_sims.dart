// ignore_for_file: avoid_print
/// Staff experiments: per-game effects of a coach or a doctor, against the same
/// club with no staff hired. Each condition hires one staff member for the
/// subject club only, with the given star rating, and is paired with the same
/// club without them, using the same random streams.
///
/// Run from the project root:
///   dart run docs/strategy-sims/finance_sims.dart <condition> [gamesPerOpponent]
import 'dart:io';

import 'package:hockey_core/src/models/operations.dart';
import 'package:hockey_core/src/models/team.dart';

import 'common.dart';

void _hire(Team t, StaffRole role, int stars) {
  t.operations.staff[role] = StaffMember(
      'staff-${role.name}-$stars', '${role.name} $stars-star', role, stars);
}

final conditions = <String, void Function(Team t)>{
  'coach_5_stars': (t) => _hire(t, StaffRole.coach, 5),
  'coach_1_star': (t) => _hire(t, StaffRole.coach, 1),
  'doctor_5_stars': (t) => _hire(t, StaffRole.doctor, 5),
  'doctor_1_star': (t) => _hire(t, StaffRole.doctor, 1),
};

void main(List<String> args) {
  final name = args.isEmpty ? 'coach_5_stars' : args[0];
  final per = args.length > 1 ? int.parse(args[1]) : 10;
  final hire = conditions[name];
  if (hire == null) {
    print('Unknown condition $name. Known: ${conditions.keys.join(', ')}');
    exit(1);
  }
  final base = pooledGames(per);
  final alt = pooledGames(per, change: hire);
  print(compare(name, base, alt));
  print(summary('  no staff', base));
  print(summary('  $name', alt));
  final inj = pairedDiff(base, alt, (r) => r.injuries);
  final injRate = statOf(base, (r) => r.injuries);
  print('  injured players per game: no staff ${injRate.mean.toStringAsFixed(4)}, '
      'change ${inj.show}');
}
